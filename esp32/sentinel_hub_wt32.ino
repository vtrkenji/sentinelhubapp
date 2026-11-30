#include <Arduino.h>
#include <WiFi.h>
#include <WiFiClientSecure.h>
#include <WiFiClient.h>
#include <HTTPClient.h>
#include <WiFiManager.h>
#include <WebServer.h>
#include <WiFiUdp.h>
#include <Preferences.h>
#include <ArduinoJson.h>
#include <RCSwitch.h>
#include <esp_mac.h>
#include <esp_wifi.h>

#define ENABLE_SERVICE_AUTH
#define ENABLE_MESSAGING
#include <FirebaseClient.h>

// ==========================================
// FIREBASE
// ==========================================

// Credenciais ficam em firebase_credentials.h (fora do git). Copie de firebase_credentials.example.h.
#include "firebase_credentials.h"

// ==========================================
// HARDWARE / REDE
// ==========================================
constexpr uint8_t PINO_RF = 35;
constexpr unsigned long INTERVALO_COOLDOWN_MS = 3000;
constexpr uint8_t REPETICOES_MINIMAS = 3;
constexpr unsigned long JANELA_REPETICAO_MS = 1500;
constexpr uint16_t HTTP_PORT = 80;
constexpr uint16_t DISCOVERY_PORT = 4210;

const char* MODULE_TYPE = "wt32-eth01";
const char* DEVICE_NAME = "SentinelHub WT32";
const char* DISCOVERY_PROTOCOL = "SENTINEL_DISCOVER_V1";

RCSwitch receptorRF;
WebServer server(HTTP_PORT);
WiFiUDP udp;
Preferences preferencias;

WiFiClientSecure sslClient;
using AsyncClient = AsyncClientClass;
AsyncClient asyncClient(sslClient);

FirebaseApp app;
Messaging messaging;

ServiceAuth serviceAuth(
  FIREBASE_CLIENT_EMAIL,
  FIREBASE_PROJECT_ID,
  FIREBASE_PRIVATE_KEY,
  3000
);

bool firebasePronto = false;
bool firebaseInicializado = false;
unsigned long ultimoDisparo = 0;
unsigned long codigoRepetido = 0;
unsigned long codigoRepetidoMs = 0;
uint8_t repeticoes = 0;
unsigned long proximoDuckMs = 0;
unsigned long proximaWifiMs = 0;
wl_status_t ultimoWifi = WL_IDLE_STATUS;
String duckdnsLast = "";
String ipPublicoVisto = "";
bool ntpPedido = false;

// Configuração persistida, exposta via /status e /salvar
String fcmTopic = "campainha";
String storedDuckdom;
String storedDucktok;
String storedCamp1;
String storedCamp2;

// ==========================================
// UTILITARIOS
// ==========================================
String getWifiMac() {
  uint8_t mac[6];
  esp_read_mac(mac, ESP_MAC_WIFI_STA);

  char macText[18];

  snprintf(
    macText,
    sizeof(macText),
    "%02X:%02X:%02X:%02X:%02X:%02X",
    mac[0], mac[1], mac[2],
    mac[3], mac[4], mac[5]
  );

  return String(macText);
}

void printResult(AsyncResult &resultado) {
  if (!resultado.isResult()) {
    return;
  }

  if (resultado.isError()) {
    Serial.printf(
      "[Firebase] Erro - tarefa: %s, codigo: %d, mensagem: %s\n",
      resultado.uid().c_str(),
      resultado.error().code(),
      resultado.error().message().c_str()
    );
  }

  if (resultado.available()) {
    Serial.printf(
      "[Firebase] Resposta - tarefa: %s, payload: %s\n",
      resultado.uid().c_str(),
      resultado.c_str()
    );
  }
}

// Valida o formato do tópico FCM (mesmas regras usadas pelo app e pelo gateway ESP32-C6)
bool validateFcmTopic(const String& topic) {
  if (topic.isEmpty() || topic.length() > 900) {
    return false;
  }
  for (int i = 0; i < topic.length(); i++) {
    char c = topic[i];
    bool valid = (c >= 'a' && c <= 'z') ||
                 (c >= 'A' && c <= 'Z') ||
                 (c >= '0' && c <= '9') ||
                 c == '_' || c == '-' || c == '.' || c == '~' || c == '%';
    if (!valid) return false;
  }
  return true;
}

// ==========================================
// PREFERENCIAS
// ==========================================
void carregarPreferencias() {
  preferencias.begin("sentinel", false);
  fcmTopic = preferencias.getString("fcmtopic", "campainha");
  storedDuckdom = preferencias.getString("duckdom", "");
  storedDucktok = preferencias.getString("ducktok", "");
  storedCamp1 = preferencias.getString("camp1", "");
  storedCamp2 = preferencias.getString("camp2", "");
}

String duckdnsHost() {
  String host = storedDuckdom;
  host.toLowerCase();
  host.replace("https://", "");
  host.replace("http://", "");
  host.replace(".duckdns.org", "");
  int slash = host.indexOf('/');
  if (slash >= 0) {
    host = host.substring(0, slash);
  }
  host.trim();
  return host;
}

// Atualiza o A record com o IPv4 público do modem. A luz voltar ou o IP mudar
// não derruba o Wi-Fi da casa, então isto roda de novo sozinho.
void updateDuckDNS(bool force) {
  if (storedDuckdom.isEmpty() || storedDucktok.isEmpty()) {
    return;
  }
  if (WiFi.status() != WL_CONNECTED) {
    return;
  }
  const unsigned long agora = millis();
  if (!force && agora < proximoDuckMs) {
    return;
  }

  const String host = duckdnsHost();
  if (host.isEmpty()) {
    return;
  }

  WiFiClient client;
  HTTPClient http;
  http.setTimeout(8000);
  http.setConnectTimeout(8000);
  const String url = "http://www.duckdns.org/update?domains=" + host + "&token=" + storedDucktok + "&verbose=true";
  if (!http.begin(client, url)) {
    duckdnsLast = "begin_fail";
    proximoDuckMs = agora + 15000;
    Serial.println("[DuckDNS] falha ao iniciar HTTP");
    return;
  }
  const int code = http.GET();
  String body = http.getString();
  http.end();
  body.trim();
  const int nl = body.indexOf('\n');
  String status = nl < 0 ? body : body.substring(0, nl);
  String ip = nl < 0 ? "" : body.substring(nl + 1);
  status.trim();
  ip.trim();
  const bool ok = (code == 200 && status == "OK");
  duckdnsLast = String(code) + " " + (ok ? "OK" : body);
  if (ok && ip.length() > 0 && ip != ipPublicoVisto) {
    Serial.printf("[DuckDNS] IPv4 publico agora %s\n", ip.c_str());
    ipPublicoVisto = ip;
  } else {
    Serial.printf("[DuckDNS] %s\n", duckdnsLast.c_str());
  }
  proximoDuckMs = agora + (ok ? 45000UL : 15000UL);
}

void manterWiFi() {
  if (WiFi.status() == WL_CONNECTED) {
    return;
  }
  const unsigned long agora = millis();
  if (agora < proximaWifiMs) {
    return;
  }
  proximaWifiMs = agora + 10000;
  Serial.println("[NET] Wi-Fi caiu ou o roteador ainda nao voltou. Tentando de novo...");
  WiFi.mode(WIFI_STA);
  WiFi.reconnect();
  if (WiFi.status() != WL_CONNECTED) {
    WiFi.begin();
  }
}

void tickDuckDNS() {
  manterWiFi();
  const wl_status_t st = WiFi.status();
  const bool reconectou = (st == WL_CONNECTED && ultimoWifi != WL_CONNECTED);
  if (st != WL_CONNECTED) {
    ntpPedido = false;
  }
  ultimoWifi = st;
  updateDuckDNS(reconectou);
}

// ==========================================
// WIFI
// ==========================================
bool temWifiSalvo() {
  wifi_config_t conf = {};
  return esp_wifi_get_config(WIFI_IF_STA, &conf) == ESP_OK && conf.sta.ssid[0] != 0;
}

void conectarWiFi() {
  WiFi.mode(WIFI_STA);
  WiFi.setAutoReconnect(true);
  WiFi.persistent(true);
  WiFi.setSleep(false);

  Serial.print("[NET] MAC Wi-Fi: ");
  Serial.println(getWifiMac());

  // Rede salva: espera o roteador subir depois da queda de luz.
  // Se mesmo assim nao entrar, abre o portal para a instalacao no cliente.
  if (temWifiSalvo()) {
    Serial.println("[NET] Rede salva. Aguardando o roteador...");
    WiFi.begin();
    const unsigned long inicio = millis();
    while (WiFi.status() != WL_CONNECTED && millis() - inicio < 45000) {
      delay(250);
    }
    if (WiFi.status() == WL_CONNECTED) {
      Serial.print("[NET] IP local: ");
      Serial.println(WiFi.localIP());
      return;
    }
    Serial.println("[NET] Sem conexao. Abrindo portal para configurar.");
  }

  WiFiManager wm;
  wm.setConnectTimeout(30);
  wm.setConfigPortalTimeout(temWifiSalvo() ? 180 : 0);
  String portalInfo =
    "<p><b>WT32-ETH01 - MAC Wi-Fi:</b> " +
    getWifiMac() +
    "</p>"
    "<p>Use este MAC para criar uma reserva DHCP no roteador.</p>";
  wm.setCustomHeadElement(portalInfo.c_str());

  Serial.println("[NET] Portal SentinelHub-WT32-Setup");
  if (!wm.autoConnect("SentinelHub-WT32-Setup")) {
    Serial.println("[NET] Portal encerrou sem rede nova. Sigo tentando a rede salva.");
    return;
  }

  Serial.println("[NET] Wi-Fi conectado!");
  Serial.print("[NET] IP local: ");
  Serial.println(WiFi.localIP());
}

// ==========================================
// NTP
// ==========================================
bool horaPronta() {
  return time(nullptr) > 1700000000L;
}

void pedirHora() {
  if (ntpPedido || WiFi.status() != WL_CONNECTED) {
    return;
  }
  configTzTime(
    "BRT3BRST,M10.3.0/0,M2.3.0/0",
    "time.google.com",
    "pool.ntp.org",
    "time.cloudflare.com"
  );
  ntpPedido = true;
  Serial.println("[NTP] Sincronizando hora...");
}

// ==========================================
// FIREBASE / FCM
// ==========================================
void iniciarFirebase() {
  sslClient.setInsecure();

  app.setTime(time(nullptr));

  Serial.println("[FCM] Inicializando Firebase...");

  initializeApp(
    asyncClient,
    app,
    getAuth(serviceAuth),
    printResult,
    "authTask"
  );

  app.getApp<Messaging>(messaging);
  firebaseInicializado = true;
}

void enviarAlertaFCM(const String &mensagem) {
  if (!firebaseInicializado || !app.ready()) {
    Serial.println("[FCM] Firebase ainda nao esta pronto.");
    return;
  }

  Messages::Message mensagemFcm;
  mensagemFcm.topic(fcmTopic);

  Messages::Notification notificacao;
  notificacao
    .title("kTsentinel - Casa")
    .body(mensagem.c_str());

  mensagemFcm.notification(notificacao);

  Serial.println("[FCM] Enviando alerta...");

  messaging.send(
    asyncClient,
    Messages::Parent(FIREBASE_PROJECT_ID),
    mensagemFcm,
    printResult,
    "fcmSendTask"
  );
}

// ==========================================
// HTTP (/status e /salvar)
// ==========================================
void handleStatus() {
  DynamicJsonDocument doc(512);
  doc["status"] = "online";
  doc["device"] = DEVICE_NAME;
  doc["moduleType"] = MODULE_TYPE;
  doc["mac"] = getWifiMac();
  doc["duckdom"] = storedDuckdom;
  doc["camp1"] = storedCamp1;
  doc["camp2"] = storedCamp2;
  doc["fcmtopic"] = fcmTopic;
  doc["duckdns"] = duckdnsLast;

  String payload;
  serializeJson(doc, payload);
  server.send(200, "application/json", payload);
}

void handleSalvar() {
  String duckdom;
  String ducktok;
  String camp1;
  String camp2;
  String novoFcmTopic;

  if (server.hasArg("plain") && server.arg("plain").length() > 0) {
    DynamicJsonDocument bodyDoc(512);
    DeserializationError error = deserializeJson(bodyDoc, server.arg("plain"));
    if (error) {
      server.send(400, "application/json", "{\"error\": \"Payload JSON inválido\"}");
      return;
    }
    duckdom = bodyDoc["duckdom"].as<String>();
    ducktok = bodyDoc["ducktok"].as<String>();
    camp1 = bodyDoc["camp1"].as<String>();
    camp2 = bodyDoc["camp2"].as<String>();
    novoFcmTopic = bodyDoc["fcmtopic"].as<String>();
  } else {
    duckdom = server.arg("duckdom");
    ducktok = server.arg("ducktok");
    camp1 = server.arg("camp1");
    camp2 = server.arg("camp2");
    novoFcmTopic = server.arg("fcmtopic");
  }

  if (!validateFcmTopic(novoFcmTopic)) {
    DynamicJsonDocument errorDoc(256);
    errorDoc["error"] = "Tópico FCM inválido. Máximo 900 caracteres. Apenas letras, números, _, -, ., ~, %.";
    String payload;
    serializeJson(errorDoc, payload);
    server.send(400, "application/json", payload);
    return;
  }

  preferencias.putString("duckdom", duckdom);
  preferencias.putString("ducktok", ducktok);
  preferencias.putString("camp1", camp1);
  preferencias.putString("camp2", camp2);
  preferencias.putString("fcmtopic", novoFcmTopic);

  storedDuckdom = duckdom;
  storedDucktok = ducktok;
  storedCamp1 = camp1;
  storedCamp2 = camp2;
  fcmTopic = novoFcmTopic;

  server.send(200, "application/json", "{\"success\": true}");

  delay(500);
  ESP.restart();
}

void iniciarServidorHttp() {
  server.on("/status", HTTP_GET, handleStatus);
  server.on("/salvar", HTTP_POST, handleSalvar);
  server.onNotFound([]() {
    server.send(404, "text/plain", "Not found");
  });
  server.begin();
  Serial.println("[HTTP] Servidor iniciado na porta 80");
}

// ==========================================
// DESCOBERTA UDP
// ==========================================
void iniciarDescobertaUdp() {
  udp.begin(DISCOVERY_PORT);
  Serial.print("[UDP] Descoberta escutando na porta ");
  Serial.println(DISCOVERY_PORT);
}

void tratarDescobertaUdp() {
  int packetSize = udp.parsePacket();
  if (packetSize == 0) {
    return;
  }

  char packetBuffer[128];
  int len = udp.read(packetBuffer, sizeof(packetBuffer) - 1);
  if (len <= 0) {
    return;
  }
  packetBuffer[len] = '\0';

  String request(packetBuffer);
  if (request != DISCOVERY_PROTOCOL) {
    return;
  }

  DynamicJsonDocument doc(512);
  doc["protocol"] = DISCOVERY_PROTOCOL;
  doc["device"] = DEVICE_NAME;
  doc["moduleType"] = MODULE_TYPE;
  doc["name"] = DEVICE_NAME;
  doc["ip"] = WiFi.localIP().toString();
  doc["httpPort"] = HTTP_PORT;
  doc["mac"] = getWifiMac();

  String payload;
  serializeJson(doc, payload);
  udp.beginPacket(udp.remoteIP(), udp.remotePort());
  udp.write(reinterpret_cast<const uint8_t*>(payload.c_str()), payload.length());
  udp.endPacket();
}

// ==========================================
// SETUP
// ==========================================
void setup() {
  Serial.begin(115200);
  delay(500);

  Serial.println("\n[WT32] Iniciando gateway RF");

  carregarPreferencias();

  conectarWiFi();

  iniciarServidorHttp();
  iniciarDescobertaUdp();

  receptorRF.enableReceive(digitalPinToInterrupt(PINO_RF));

  Serial.print("[RF] Receptor iniciado no GPIO ");
  Serial.println(PINO_RF);
  Serial.println("[FCM] Firebase entra quando a internet e o horario estiverem prontos.");
}

// ==========================================
// LOOP
// ==========================================
void tickFirebase() {
  if (WiFi.status() != WL_CONNECTED) {
    return;
  }
  if (!firebaseInicializado) {
    pedirHora();
    if (horaPronta()) {
      Serial.println("[NTP] Hora sincronizada!");
      iniciarFirebase();
    }
    return;
  }
  app.loop();
  if (app.ready() && !firebasePronto) {
    firebasePronto = true;
    Serial.println("[FCM] Firebase autenticado e pronto!");
  }
}

void loop() {
  server.handleClient();
  tratarDescobertaUdp();
  tickDuckDNS();
  tickFirebase();

  if (!receptorRF.available()) {
    return;
  }

  const unsigned long codigo = receptorRF.getReceivedValue();
  receptorRF.resetAvailable();

  if (codigo == 0 || !codigoDaCampainha(codigo)) {
    return;
  }

  const unsigned long agora = millis();
  if (codigo == codigoRepetido && agora - codigoRepetidoMs < JANELA_REPETICAO_MS) {
    if (repeticoes < 255) repeticoes++;
  } else {
    codigoRepetido = codigo;
    repeticoes = 1;
  }
  codigoRepetidoMs = agora;

  if (repeticoes < REPETICOES_MINIMAS) {
    return;
  }
  if (agora - ultimoDisparo < INTERVALO_COOLDOWN_MS) {
    return;
  }

  Serial.printf("[RF] Campainha confirmada: %lu\n", codigo);
  // O código fica no serial. No celular o texto é curto e sempre o mesmo,
  // para o app juntar repetição de FCM num aviso só.
  enviarAlertaFCM("Campainha acionada");
  ultimoDisparo = agora;
  repeticoes = 0;
}

bool codigoDaCampainha(unsigned long codigo) {
  auto bate = [&](const String& salvo) {
    if (salvo.length() == 0) return false;
    char* fim = nullptr;
    const unsigned long valor = strtoul(salvo.c_str(), &fim, 10);
    return fim != salvo.c_str() && valor == codigo;
  };
  return bate(storedCamp1) || bate(storedCamp2);
}
