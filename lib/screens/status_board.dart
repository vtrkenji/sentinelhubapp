import 'dart:io';

import 'package:flutter/material.dart';

import '../config/app_config.dart';
import '../services/guard_service.dart';

class StatusBoard extends StatelessWidget {
  const StatusBoard({
    super.key,
    required this.loading,
    required this.guardOnline,
    required this.phoneOnline,
    required this.status,
    required this.error,
    required this.onRefresh,
  });

  final bool loading;
  final bool guardOnline;
  final bool? phoneOnline;
  final GuardStatus? status;
  final String? error;
  final Future<void> Function() onRefresh;

  @override
  Widget build(BuildContext context) {
    final pieces = _pieces();
    final cams = status?.cameraStates ?? const <Map<String, dynamic>>[];
    final camDown = guardOnline
        ? cams.where((c) {
            final active = c['isActive'] != false;
            final state = (c['state'] ?? '').toString();
            return active && state != 'online' && state != 'degraded' && state != 'connecting';
          }).length
        : 0;
    final camWait = guardOnline
        ? cams.where((c) => c['isActive'] != false && (c['state'] ?? '') == 'connecting').length
        : 0;
    final down = pieces.where((p) => p.tone == _Tone.bad).length + camDown;
    final unknown = pieces.where((p) => p.tone == _Tone.unknown).length + camWait;
    final headline = !guardOnline
        ? 'Guard sem resposta'
        : down > 0
            ? (down == 1 ? '1 item fora do ar' : '$down itens fora do ar')
            : unknown > 0
                ? 'Casa no ar, falta confirmar um ponto'
                : 'Tudo no ar';
    final accent = !guardOnline || down > 0
        ? AppConfig.alertColor
        : unknown > 0
            ? AppConfig.accentColor
            : const Color(0xFF3DDC97);

    return RefreshIndicator(
      color: AppConfig.accentColor,
      onRefresh: onRefresh,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
            decoration: BoxDecoration(
              color: AppConfig.cardColor,
              border: Border.all(color: accent.withAlpha(90)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'ESTADO DA CASA',
                  style: TextStyle(
                    color: accent,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.4,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  loading && status == null && guardOnline
                      ? 'Consultando o Guard…'
                      : headline,
                  style: const TextStyle(
                    color: AppConfig.textColor,
                    fontSize: 24,
                    fontWeight: FontWeight.w700,
                    height: 1.15,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  _summary(),
                  style: const TextStyle(
                    color: AppConfig.mutedTextColor,
                    fontSize: 13,
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: 1.35,
            children: [
              for (final piece in pieces.where((p) => p.group == 'hub'))
                _tile(piece),
            ],
          ),
          const SizedBox(height: 18),
          const Text(
            'Câmeras',
            style: TextStyle(
              color: AppConfig.textColor,
              fontSize: 16,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          if (!guardOnline)
            _cameraUnknown()
          else if ((status?.cameraStates ?? const []).isEmpty)
            _emptyCameras()
          else
            for (final cam in status!.cameraStates) ...[
              _cameraRow(cam),
              const SizedBox(height: 8),
            ],
          if (guardOnline && (status?.warnings ?? const []).isNotEmpty) ...[
            const SizedBox(height: 10),
            for (final warning in status!.warnings)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppConfig.alertColor.withAlpha(28),
                    border: Border.all(color: AppConfig.alertColor.withAlpha(80)),
                  ),
                  child: Text(
                    friendlyWarning(warning),
                    style: const TextStyle(
                      color: AppConfig.textColor,
                      fontSize: 13,
                    ),
                  ),
                ),
              ),
          ],
          if (error != null && guardOnline) ...[
            const SizedBox(height: 8),
            Text(error!,
                style: const TextStyle(color: AppConfig.alertColor, fontSize: 12)),
          ],
        ],
      ),
    );
  }

  String _summary() {
    if (phoneOnline == false) {
      return 'Este aparelho está sem internet. Confira a conexão daqui antes de olhar a casa.';
    }
    if (!guardOnline) {
      return 'O app não alcança o Guard. O notebook pode estar desligado, sem energia ou sem internet.';
    }
    if (status?.internet == false) {
      return 'A vigia continua em casa, mas o notebook está sem internet. Os avisos no celular e o acesso de fora ficam parados.';
    }
    if (status?.watching == true) {
      return 'A casa está sendo vigiada. Puxe para atualizar.';
    }
    return 'O Guard está no ar e a vigia está desarmada. Puxe para atualizar.';
  }

  List<_Piece> _pieces() {
    return [
      _Piece(
        group: 'hub',
        title: 'Guard',
        detail: guardOnline
            ? (status?.watching == true ? 'Vigiando' : 'No ar, vigia desarmada')
            : 'Sem resposta',
        tone: guardOnline ? _Tone.ok : _Tone.bad,
        icon: Icons.shield_rounded,
      ),
      _Piece(
        group: 'hub',
        title: 'Internet da casa',
        detail: !guardOnline
            ? 'Sem informação'
            : status?.internet == null
                ? 'Sem informação'
                : status!.internet!
                    ? 'Conectada'
                    : 'Sem conexão',
        tone: !guardOnline || status?.internet == null
            ? _Tone.unknown
            : status!.internet!
                ? _Tone.ok
                : _Tone.bad,
        icon: Icons.public_rounded,
      ),
      _Piece(
        group: 'hub',
        title: 'Olho de pessoa',
        detail: !guardOnline
            ? 'Sem informação'
            : switch (status?.personModel) {
                'ok' => 'Confirmando pessoa',
                'off' => 'Desligado',
                'missing' => 'Modelo ausente',
                _ => 'Fora do ar',
              },
        tone: !guardOnline
            ? _Tone.unknown
            : status?.personModel == 'ok' || status?.personModel == 'off'
                ? _Tone.ok
                : _Tone.bad,
        icon: Icons.visibility_rounded,
      ),
      _Piece(
        group: 'hub',
        title: 'Este aparelho',
        detail: phoneOnline == null
            ? 'Verificando…'
            : phoneOnline!
                ? 'Com internet'
                : 'Sem internet',
        tone: phoneOnline == null
            ? _Tone.unknown
            : phoneOnline!
                ? _Tone.ok
                : _Tone.bad,
        icon: Icons.phone_android_rounded,
      ),
    ];
  }

  Widget _tile(_Piece piece) {
    final color = switch (piece.tone) {
      _Tone.ok => const Color(0xFF3DDC97),
      _Tone.bad => AppConfig.alertColor,
      _Tone.unknown => AppConfig.mutedTextColor,
    };
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppConfig.cardColor,
        border: Border.all(color: const Color(0xFF1D2A31)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(piece.icon, color: color, size: 20),
              const Spacer(),
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(color: color, shape: BoxShape.circle),
              ),
            ],
          ),
          const Spacer(),
          Text(
            piece.title,
            style: const TextStyle(
              color: AppConfig.mutedTextColor,
              fontSize: 12,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            piece.detail,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: AppConfig.textColor,
              fontSize: 14,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }

  Widget _cameraRow(Map<String, dynamic> cam) {
    final state = (cam['state'] ?? 'offline').toString();
    final active = cam['isActive'] != false;
    final color = !active
        ? AppConfig.mutedTextColor
        : state == 'online'
            ? const Color(0xFF3DDC97)
            : state == 'degraded' || state == 'connecting'
                ? AppConfig.accentColor
                : AppConfig.alertColor;
    final label = !active
        ? 'Desligada'
        : state == 'online'
            ? 'No ar'
            : state == 'degraded'
                ? 'No ar, olho de pessoa falhou'
                : state == 'connecting'
                    ? 'Conectando'
                    : 'Fora do ar';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: AppConfig.cardColor,
        border: Border(left: BorderSide(color: color, width: 3)),
      ),
      child: Row(
        children: [
          Icon(Icons.videocam_rounded, color: color, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  (cam['name'] ?? 'Câmera').toString(),
                  style: const TextStyle(
                    color: AppConfig.textColor,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  label,
                  style: TextStyle(color: color, fontSize: 12),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _cameraUnknown() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      color: AppConfig.cardColor,
      child: const Text(
        'Sem o Guard, as câmeras não aparecem.',
        style: TextStyle(color: AppConfig.mutedTextColor),
      ),
    );
  }

  Widget _emptyCameras() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      color: AppConfig.cardColor,
      child: const Text(
        'Nenhuma câmera cadastrada no Guard.',
        style: TextStyle(color: AppConfig.mutedTextColor),
      ),
    );
  }
}

enum _Tone { ok, bad, unknown }

class _Piece {
  const _Piece({
    required this.group,
    required this.title,
    required this.detail,
    required this.tone,
    required this.icon,
  });

  final String group;
  final String title;
  final String detail;
  final _Tone tone;
  final IconData icon;
}

String friendlyWarning(String warning) {
  const map = {
    'modelo de pessoa ausente; nenhum aviso até instalar (download_models.sh)':
        'O modelo de pessoa não está instalado. Os avisos de pessoa ficam pausados.',
    'olho de pessoa fora do ar; a confirmação de pessoa falhou':
        'O olho de pessoa está fora do ar. A confirmação de pessoa falhou.',
    'só permanência/entrada ligado, mas nenhuma câmera tem tripwire ou loiter':
        'Só permanência e entrada está ligado, mas nenhuma câmera tem linha ou tempo de permanência.',
    'armado, porém nenhuma câmera online':
        'A vigia está armada, mas nenhuma câmera está no ar.',
    'avisos ligados sem FCM/ntfy configurado':
        'Os avisos estão ligados, mas o envio para o celular não está configurado.',
    'notebook sem internet; o push não sai de casa':
        'O notebook está sem internet. Os avisos não saem de casa.',
  };
  return map[warning] ?? warning;
}

Future<bool> phoneHasInternet() async {
  try {
    final result = await InternetAddress.lookup('one.one.one.one')
        .timeout(const Duration(seconds: 3));
    return result.isNotEmpty && result.first.rawAddress.isNotEmpty;
  } catch (_) {
    return false;
  }
}
