import 'package:flutter/foundation.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';

/// Android usa decode em software.
///
/// `hwdec=auto-safe` com `vo=gpu` abre o MediaCodec e um contexto OpenGL do
/// mpv no mesmo processo do Flutter. No One UI isso derruba o app (SIGSEGV)
/// e o sistema mostra "Sentinel-Hub está falhando".
VideoControllerConfiguration getVideoControllerConfiguration() {
  if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
    return const VideoControllerConfiguration(
      enableHardwareAcceleration: false,
      hwdec: 'no',
      vo: 'gpu',
      androidAttachSurfaceAfterVideoParameters: true,
    );
  }

  return const VideoControllerConfiguration(
    enableHardwareAcceleration: false,
    hwdec: 'no',
    vo: 'libmpv',
    scale: 1.0,
  );
}

/// Aplica as mesmas opções de RTSP em todas as telas, depois do player existir.
/// O `hwdec` da configuração sozinho não impede um `setProperty` posterior.
///
/// A sonda continua curta para o primeiro quadro aparecer rápido. Um cache
/// pequeno segura o jitter do Wi-Fi e do DNS. O áudio começa desligado: se a
/// câmera anuncia a faixa e não envia pacote, o mpv congela no primeiro quadro.
Future<void> applyLiveStreamProperties(Player player) async {
  if (kIsWeb) return;
  final dynamic native = player.platform;
  if (native.runtimeType.toString() != 'NativePlayer') return;
  await native.setProperty('hwdec', 'no');
  await native.setProperty('untimed', 'yes');
  await native.setProperty('video-sync', 'desync');
  // A Varanda2 anuncia PCM A-law e não manda pacote de áudio. O mpv espera
  // esse áudio e congela no primeiro quadro. Sem faixa de áudio o vídeo segue.
  await native.setProperty('aid', 'no');
  // Só descarta na hora de desenhar. Descartar no decoder pode perder o
  // quadro-chave de um substream com menos de 15 fps e a tela fica preta.
  await native.setProperty('framedrop', 'vo');
  await native.setProperty('cache', 'yes');
  await native.setProperty('cache-on-disk', 'no');
  await native.setProperty('cache-secs', '2');
  await native.setProperty('cache-pause', 'no');
  await native.setProperty('cache-pause-initial', 'no');
  await native.setProperty('demuxer-readahead-secs', '1');
  await native.setProperty('demuxer-lavf-analyzeduration', '0.5');
  await native.setProperty(
    'demuxer-lavf-o',
    'rtsp_transport=tcp,stimeout=20000000',
  );
  await native.setProperty('network-timeout', '20');
}

/// Religa o áudio só quando o usuário pede som. Sem isso o mpv volta a
/// esperar a faixa muda e o vídeo da lâmpada para.
Future<void> setLiveAudioEnabled(Player player, bool enabled) async {
  if (kIsWeb) return;
  final dynamic native = player.platform;
  if (native.runtimeType.toString() != 'NativePlayer') return;
  await native.setProperty('aid', enabled ? 'auto' : 'no');
}

/// Assinatura do avanço do vídeo ao vivo. Nula quando o mpv ainda não expõe
/// nenhum contador útil.
Future<String?> livePlaybackProgress(Player player) async {
  if (kIsWeb) return null;
  final dynamic native = player.platform;
  if (native.runtimeType.toString() != 'NativePlayer') return null;

  final parts = <String>[];
  for (final name in const ['estimated-frame-number', 'time-pos', 'video-pts']) {
    try {
      final value = await native.getProperty(name);
      if (value is String && value.isNotEmpty && value != 'none') {
        parts.add('$name=$value');
      }
    } catch (_) {
      // Propriedade ausente neste fluxo: tenta a próxima.
    }
  }
  if (parts.isEmpty) return null;
  return parts.join('|');
}

bool livePictureReady(Player player) {
  final width = player.state.width;
  if (width != null && width > 0) return true;
  // No Android o dw/dh às vezes chega como double e o player não preenche
  // state.width. A imagem já está na tela, mas o app achava que não havia vídeo.
  final params = player.state.videoParams;
  bool positive(int? value) => value != null && value > 0;
  return positive(params.dw) ||
      positive(params.dh) ||
      positive(params.w) ||
      positive(params.h);
}
