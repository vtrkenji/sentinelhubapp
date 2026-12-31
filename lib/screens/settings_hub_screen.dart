import 'package:flutter/material.dart';

import '../config/app_config.dart';
import '../services/update_service.dart';
import 'guard_screen.dart';
import 'modules_and_cameras_screen.dart';
import 'update_screen.dart';

class SettingsHubScreen extends StatefulWidget {
  const SettingsHubScreen({super.key});

  @override
  State<SettingsHubScreen> createState() => _SettingsHubScreenState();
}

class _SettingsHubScreenState extends State<SettingsHubScreen> {
  bool _updateAvailable = false;

  @override
  void initState() {
    super.initState();
    _refreshUpdate();
  }

  Future<void> _refreshUpdate() async {
    final available = await UpdateService.hasUpdate();
    if (mounted) setState(() => _updateAvailable = available);
  }

  Future<void> _open(Widget page) async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));
    await _refreshUpdate();
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
      children: [
        _section('Vigia'),
        _tile(
          icon: Icons.shield_rounded,
          title: 'Funções e horários',
          subtitle: 'Agenda, varanda, portão e sensibilidade',
          onTap: () => _open(const GuardScreen(section: GuardSection.vigia)),
        ),
        _tile(
          icon: Icons.link_rounded,
          title: 'Conexão do Guard',
          subtitle: 'Endereço e token deste aparelho',
          onTap: () => _open(const GuardScreen(section: GuardSection.connection)),
        ),
        const SizedBox(height: 14),
        _section('Casa'),
        _tile(
          icon: Icons.videocam_rounded,
          title: 'Câmeras',
          subtitle: 'Cadastrar, agrupar e ligar ou desligar',
          onTap: () => _open(const ModulesAndCamerasScreen(initialTabIndex: 0)),
        ),
        _tile(
          icon: Icons.memory_rounded,
          title: 'Módulos ESP32',
          subtitle: 'Campainha, relé e rede dos módulos',
          onTap: () => _open(const ModulesAndCamerasScreen(initialTabIndex: 1)),
        ),
        const SizedBox(height: 14),
        _section('Aplicativo'),
        _tile(
          icon: Icons.system_update_alt_rounded,
          title: 'Atualizações',
          subtitle: _updateAvailable
              ? 'Há uma versão nova'
              : 'Ver se este aparelho está atualizado',
          update: _updateAvailable,
          onTap: () => _open(const UpdateScreen()),
        ),
      ],
    );
  }

  Widget _section(String title) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8, left: 2),
      child: Text(
        title,
        style: const TextStyle(
          color: AppConfig.accentColor,
          fontSize: 12,
          fontWeight: FontWeight.w700,
          letterSpacing: 1.1,
        ),
      ),
    );
  }

  Widget _tile({
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
    bool update = false,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: AppConfig.cardColor,
        child: ListTile(
          leading: Icon(icon, color: AppConfig.accentColor),
          title: Text(title),
          subtitle: Text(subtitle),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (update)
                const Padding(
                  padding: EdgeInsets.only(right: 8),
                  child: UpdateBadge(),
                ),
              const Icon(Icons.chevron_right, color: AppConfig.mutedTextColor),
            ],
          ),
          onTap: onTap,
        ),
      ),
    );
  }
}
