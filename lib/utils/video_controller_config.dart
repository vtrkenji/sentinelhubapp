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
/// Ao vivo não enche buffer antes de mostrar. O FFmpeg, por padrão, sonda o
/// fluxo por vários segundos. No PC e no celular isso é a demora para abrir.
Future<void> applyLiveStreamProperties(Player player) async {
  if (kIsWeb) return;
  final dynamic native = player.platform;
  if (native.runtimeType.toString() != 'NativePlayer') return;
  await native.setProperty('hwdec', 'no');
  await native.setProperty('untimed', 'yes');
  await native.setProperty('video-sync', 'desync');
  // Só descarta na hora de desenhar. Descartar no decoder pode perder o
  // quadro-chave de um substream com menos de 15 fps e a tela fica preta.
  await native.setProperty('framedrop', 'vo');
  await native.setProperty('cache', 'no');
  await native.setProperty('cache-pause', 'no');
  await native.setProperty('cache-pause-initial', 'no');
  await native.setProperty('demuxer-readahead-secs', '0');
  await native.setProperty('demuxer-lavf-analyzeduration', '0.1');
  await native.setProperty('demuxer-lavf-probe-info', 'nostreams');
  await native.setProperty(
    'demuxer-lavf-o',
    'rtsp_transport=tcp,fflags=+nobuffer,flags=low_delay,stimeout=8000000',
  );
  await native.setProperty('network-timeout', '8');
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
