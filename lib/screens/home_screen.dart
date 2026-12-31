import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_background_service/flutter_background_service.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../config/app_config.dart';
import '../models/camera.dart';
import '../services/alert_history_service.dart';
import '../services/app_nav.dart';
import '../services/camera_service.dart';
import '../services/update_service.dart';
import '../utils/camera_grouping.dart';
import 'guard_screen.dart';
import 'home/camera_group_card.dart';
import 'home/camera_stream_tile.dart';
import 'modules_and_cameras_screen.dart';
import 'update_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late Future<List<Camera>> _camerasFuture;
  bool _updateAvailable = false;

  @override
  void initState() {
    super.initState();
    _loadCameras();
    _stopLegacyForegroundService();
    _refreshUpdateBadge();
    AppNav.tab.addListener(_onNav);
    AppNav.focusEventId.addListener(_onNav);
  }

  Future<void> _refreshUpdateBadge() async {
    final available = await UpdateService.hasUpdate();
    if (!mounted) return;
    setState(() => _updateAvailable = available);
  }

  @override
  void dispose() {
    AppNav.tab.removeListener(_onNav);
    AppNav.focusEventId.removeListener(_onNav);
    super.dispose();
  }

  void _onNav() {
    if (mounted) setState(() {});
  }

  Future<void> _stopLegacyForegroundService() async {
    if (!Platform.isAndroid) return;
    final service = FlutterBackgroundService();
    if (await service.isRunning()) {
      service.invoke('stopService');
    }
  }

  void _loadCameras() {
    setState(() {
      _camerasFuture = CameraService().getCameras();
    });
  }

  Future<void> _openUpdates() async {
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const UpdateScreen()),
    );
    await _refreshUpdateBadge();
  }

  @override
  Widget build(BuildContext context) {
    final tab = AppNav.tab.value;
    return Scaffold(
      backgroundColor: AppConfig.backgroundColor,
      appBar: AppBar(
        backgroundColor: const Color(0xFF090E13),
        elevation: 0,
        automaticallyImplyLeading: false,
        toolbarHeight: tab == AppNav.cameras ? 76 : 64,
        title: tab == AppNav.cameras
            ? FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: SvgPicture.asset(
                  'assets/logo/sentinelhub_logo.svg',
                  width: 280,
                  height: 46,
                  semanticsLabel: 'kTsentinel logo',
                ),
              )
            : Text(_titleFor(tab)),
        actions: [
          if (tab == AppNav.cameras)
            IconButton(
              onPressed: _openUpdates,
              tooltip: 'Atualizações',
              iconSize: 26,
              icon: Stack(
                clipBehavior: Clip.none,
                children: [
                  const Icon(Icons.system_update_alt_rounded,
                      color: AppConfig.accentColor),
                  if (_updateAvailable)
                    const Positioned(
                      right: -6,
                      top: -6,
                      child: UpdateBadge(),
                    ),
                ],
              ),
            ),
          const SizedBox(width: 14),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: tab,
        backgroundColor: const Color(0xFF090E13),
        indicatorColor: AppConfig.accentColor.withAlpha(40),
        onDestinationSelected: (index) {
          AppNav.tab.value = index;
          if (index == AppNav.cameras) {
            _loadCameras();
            _refreshUpdateBadge();
          }
          if (index == AppNav.alerts) {
            AlertHistoryService.instance.markAllRead();
          }
        },
        destinations: [
          const NavigationDestination(
            icon: Icon(Icons.videocam_outlined),
            selectedIcon: Icon(Icons.videocam_rounded),
            label: 'Câmeras',
          ),
          NavigationDestination(
            icon: AnimatedBuilder(
              animation: AlertHistoryService.instance,
              builder: (context, _) {
                final count = AlertHistoryService.instance.unreadCount;
                return Badge(
                  isLabelVisible: count > 0,
                  label: Text(count > 9 ? '9+' : '$count'),
                  child: const Icon(Icons.notifications_outlined),
                );
              },
            ),
            selectedIcon: const Icon(Icons.notifications_rounded),
            label: 'Alertas',
          ),
          const NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home_rounded),
            label: 'Casa',
          ),
          const NavigationDestination(
            icon: Icon(Icons.tune_outlined),
            selectedIcon: Icon(Icons.tune_rounded),
            label: 'Ajustes',
          ),
        ],
      ),
      body: switch (tab) {
        AppNav.alerts => GuardScreen(
            embedded: true,
            section: GuardSection.alerts,
            focusEventId: AppNav.focusEventId.value,
          ),
        AppNav.house => const GuardScreen(
            embedded: true,
            section: GuardSection.house,
          ),
        AppNav.settings => const ModulesAndCamerasScreen(embedded: true),
        _ => _camerasBody(),
      },
    );
  }

  String _titleFor(int tab) {
    return switch (tab) {
      AppNav.alerts => 'Alertas',
      AppNav.house => 'Casa',
      AppNav.settings => 'Ajustes',
      _ => 'Câmeras',
    };
  }

  Widget _camerasBody() {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(left: 4.0, bottom: 18.0),
              child: Text(
                'Monitoramento',
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      color: AppConfig.textColor,
                      fontWeight: FontWeight.w700,
                    ),
              ),
            ),
            Expanded(
              child: FutureBuilder<List<Camera>>(
                future: _camerasFuture,
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return const Center(child: CircularProgressIndicator());
                  }

                  final cameras = (snapshot.data ?? const <Camera>[])
                      .where((camera) => camera.isActive)
                      .toList();

                  if (cameras.isEmpty) {
                    return Center(
                      child: Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(22),
                        decoration: BoxDecoration(
                          color: const Color(0xFF101C20),
                          border: Border.all(color: const Color(0xFF1E2E32)),
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 58,
                              height: 58,
                              decoration: BoxDecoration(
                                color: AppConfig.accentColor.withAlpha(20),
                                border: Border.all(
                                    color: AppConfig.accentColor.withAlpha(120)),
                              ),
                              child: const Icon(
                                Icons.videocam_off_rounded,
                                color: AppConfig.accentColor,
                                size: 28,
                              ),
                            ),
                            const SizedBox(height: 18),
                            const Text(
                              'Nenhuma câmera cadastrada',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: AppConfig.textColor,
                                fontWeight: FontWeight.w700,
                                fontSize: 18,
                              ),
                            ),
                            const SizedBox(height: 8),
                            const Text(
                              'Cadastre as câmeras para começar o monitoramento.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: AppConfig.mutedTextColor,
                                fontSize: 12,
                              ),
                            ),
                            const SizedBox(height: 18),
                            ElevatedButton.icon(
                              onPressed: () =>
                                  AppNav.tab.value = AppNav.settings,
                              icon: const Icon(Icons.add_rounded),
                              label: const Text('Cadastrar câmeras'),
                            ),
                          ],
                        ),
                      ),
                    );
                  }

                  final entries = buildHomeCameraEntries(cameras);

                  return LayoutBuilder(
                    builder: (context, constraints) {
                      final width = constraints.maxWidth;
                      final crossAxisCount =
                          width < 600 ? 1 : (width < 1100 ? 2 : 3);
                      const spacing = 12.0;
                      final tileWidth =
                          (width - spacing * (crossAxisCount - 1)) /
                              crossAxisCount;
                      final tileHeight = tileWidth / 1.55;

                      return SingleChildScrollView(
                        child: Wrap(
                          spacing: spacing,
                          runSpacing: spacing,
                          children: [
                            for (final entry in entries)
                              if (entry.isGroup)
                                SizedBox(
                                  width: width,
                                  child: CameraGroupCard(
                                    groupName: entry.groupName!,
                                    cameras: entry.cameras,
                                  ),
                                )
                              else
                                SizedBox(
                                  width: tileWidth,
                                  height: tileHeight,
                                  child: CameraStreamTile(
                                    key: ValueKey(entry.cameras.first.id),
                                    camera: entry.cameras.first,
                                  ),
                                ),
                          ],
                        ),
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
