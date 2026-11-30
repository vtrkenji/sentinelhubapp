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
Future<void> applyLiveStreamProperties(Player player) async {
  if (kIsWeb) return;
  final dynamic native = player.platform;
  if (native.runtimeType.toString() != 'NativePlayer') return;
  await native.setProperty('hwdec', 'no');
  await native.setProperty('force-seekable', 'yes');
  await native.setProperty('untimed', 'yes');
  await native.setProperty('demuxer-lavf-o', 'rtsp_transport=tcp');
  await native.setProperty('network-timeout', '5');
}
