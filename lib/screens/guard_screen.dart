import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config/app_config.dart';
import '../services/alert_history_service.dart';
import '../services/app_nav.dart';
import '../services/guard_service.dart';
import '../services/monitoring_service.dart';
import 'status_board.dart';

enum GuardSection { alerts, house, vigia, connection }

class GuardScreen extends StatefulWidget {
  const GuardScreen({
    super.key,
    this.focusEventId,
    this.section = GuardSection.alerts,
    this.embedded = false,
  });

  /// Evento do push do Guard. A aba de alertas abre a foto desse id.
  final int? focusEventId;
  final GuardSection section;
  final bool embedded;

  @override
  State<GuardScreen> createState() => _GuardScreenState();
}

class _GuardScreenState extends State<GuardScreen> {
  static const _dayNames = ['Seg', 'Ter', 'Qua', 'Qui', 'Sex', 'Sáb', 'Dom'];

  final _service = GuardService();
  GuardStatus? _status;
  bool _scheduleEnabled = false;
  List<GuardWindow> _windows = [];
  Map<String, dynamic> _settings = {};
  List<Map<String, dynamic>> _events = [];
  List<Map<String, dynamic>> _cameras = [];
  bool _showAll = false;
  Map<String, String> _headers = {};
  String _baseUrl = '';
  bool _doorbell = false;
  bool _loading = true;
  bool _needsSetup = false;
  bool _editingConnection = false;
  String? _error;
  bool _openedFocus = false;
  bool? _phoneOnline;
  bool _guardOnline = false;
  final _urlCtrl = TextEditingController();
  final _tokenCtrl = TextEditingController();

  int? get _focusId => widget.focusEventId ?? AppNav.focusEventId.value;

  @override
  void initState() {
    super.initState();
    if (widget.section == GuardSection.alerts) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        AlertHistoryService.instance.markAllRead();
      });
      AppNav.focusEventId.addListener(_onFocusChanged);
    }
    _refresh();
  }

  @override
  void didUpdateWidget(GuardScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.focusEventId != oldWidget.focusEventId) {
      _openedFocus = false;
      _openFocusedEvent();
    }
  }

  void _onFocusChanged() {
    _openedFocus = false;
    _openFocusedEvent();
  }

  @override
  void dispose() {
    if (widget.section == GuardSection.alerts) {
      AppNav.focusEventId.removeListener(_onFocusChanged);
    }
    _urlCtrl.dispose();
    _tokenCtrl.dispose();
    super.dispose();
  }

  Future<void> _openPanel() async {
    final uri = guardPanelUri(await _service.loadUrl());
    if (uri == null) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Informe o endereço do Guard.')),
      );
      return;
    }
    final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Não abriu $uri')),
      );
    }
  }

  Future<void> _refresh() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    _doorbell = await MonitoringService.isEnabled();
    final url = await _service.loadUrl();
    final token = await _service.loadToken();
    _urlCtrl.text = url;
    _tokenCtrl.text = token;
    if (url.isEmpty || token.isEmpty) {
      if (!mounted) return;
      setState(() {
        _needsSetup = true;
        _loading = false;
        _status = null;
        _error = null;
        _urlCtrl.text = url;
        _tokenCtrl.text = token;
      });
      return;
    }
    try {
      final ev = await _service.events();
      _events = ev;
      _headers = await _service.authHeaders();
      _baseUrl = await _service.loadUrl();
      _openFocusedEvent();
    } catch (e) {
      _error = e.toString();
    }
    final phoneOnline = await phoneHasInternet();
    try {
      final st = await _service.status();
      final sch = await _service.loadSchedule();
      final cfg = await _service.loadSettings();
      final cams = await _service.cameras();
      if (!mounted) return;
      setState(() {
        _needsSetup = false;
        _error = null;
        _status = st;
        _guardOnline = true;
        _phoneOnline = phoneOnline;
        _scheduleEnabled = sch.enabled;
        _windows = sch.windows;
        _settings = cfg;
        _cameras = cams;
      });
    } catch (e) {
      if (!mounted) return;
      final msg = e.toString();
      setState(() {
        _error = msg;
        _guardOnline = false;
        _phoneOnline = phoneOnline;
        if (msg.contains('Token') || msg.contains('endereço')) {
          _needsSetup = true;
          _urlCtrl.text = url;
          _tokenCtrl.text = token;
        }
      });
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _run(Future<void> Function() action) async {
    try {
      await action();
      await _refresh();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.toString())));
    }
  }

  Future<void> _setSetting(String key, Object value) async {
    setState(() => _settings[key] = value);
    try {
      final res = await _service.saveSettings({key: value});
      if (mounted) setState(() => _settings = res);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.toString())));
      await _refresh();
    }
  }

  Future<void> _toggleArmed(bool value) => _run(() => _service.setArmed(value));

  Future<void> _saveSchedule() =>
      _run(() => _service.saveSchedule(_scheduleEnabled, _windows));

  Future<void> _pickTime(GuardWindow w, bool isStart) async {
    final cur = (isStart ? w.start : w.end).split(':');
    final t = await showTimePicker(
      context: context,
      initialTime:
          TimeOfDay(hour: int.parse(cur[0]), minute: int.parse(cur[1])),
      builder: (ctx, child) => MediaQuery(
        data: MediaQuery.of(ctx).copyWith(alwaysUse24HourFormat: true),
        child: child!,
      ),
    );
    if (t == null) return;
    final s =
        '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
    setState(() => isStart ? w.start = s : w.end = s);
    await _saveSchedule();
  }

  Future<void> _addWindow() async {
    setState(() => _windows
        .add(GuardWindow(days: {0, 1, 2, 3, 4}, start: '08:00', end: '18:00')));
    await _saveSchedule();
  }

  Future<void> _saveConnection() async {
    final url = _urlCtrl.text.trim();
    final token = _tokenCtrl.text.trim();
    if (!url.startsWith('http://') && !url.startsWith('https://')) {
      setState(() => _error = 'O endereço precisa começar com https://');
      return;
    }
    if (token.isEmpty) {
      setState(() => _error = 'Cole o token da API desse Guard.');
      return;
    }
    await _service.saveConnection(url, token);
    _editingConnection = false;
    await _refresh();
  }

  Widget _connectionForm({required bool firstTime}) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          firstTime ? 'Conectar ao Guard' : 'Conexão com o Guard',
          style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        const Text(
          'Cada casa tem o próprio endereço e token. Preencha os dois para este celular falar com o Guard dela.',
          style: TextStyle(color: AppConfig.mutedTextColor),
        ),
        const SizedBox(height: 16),
        TextField(
          controller: _urlCtrl,
          keyboardType: TextInputType.url,
          autocorrect: false,
          decoration: const InputDecoration(
            labelText: 'Endereço',
            hintText: 'https://seu-dominio:8443',
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _tokenCtrl,
          obscureText: true,
          autocorrect: false,
          decoration: const InputDecoration(
            labelText: 'Token da API',
          ),
        ),
        if (_error != null) ...[
          const SizedBox(height: 12),
          Text(_error!, style: const TextStyle(color: AppConfig.alertColor)),
        ],
        const SizedBox(height: 16),
        FilledButton(
          onPressed: _loading ? null : _saveConnection,
          child: const Text('Entrar'),
        ),
        if (!firstTime)
          TextButton(
            onPressed: () {
              if (widget.section == GuardSection.connection &&
                  Navigator.of(context).canPop()) {
                Navigator.of(context).pop();
                return;
              }
              setState(() {
                _needsSetup = false;
                _editingConnection = false;
                _error = null;
              });
            },
            child: const Text('Cancelar'),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final st = _status;
    final showConnection = _needsSetup ||
        _editingConnection ||
        widget.section == GuardSection.connection;
    final body = showConnection
        ? _connectionForm(firstTime: st == null)
        : _loading && st == null && widget.section != GuardSection.house
            ? const Center(child: CircularProgressIndicator())
            : switch (widget.section) {
                GuardSection.alerts => _alertsTab(),
                GuardSection.house => _houseTab(st),
                GuardSection.vigia => _vigiaTab(st),
                GuardSection.connection =>
                  _connectionForm(firstTime: st == null),
              };

    if (widget.embedded) {
      return ColoredBox(color: AppConfig.backgroundColor, child: body);
    }

    final title = switch (widget.section) {
      GuardSection.alerts => 'Alertas',
      GuardSection.house => 'Casa',
      GuardSection.vigia => 'Funções e horários',
      GuardSection.connection => 'Conexão do Guard',
    };

    return Scaffold(
      backgroundColor: AppConfig.backgroundColor,
      appBar: AppBar(
        title: Text(title),
        actions: [
          if (widget.section != GuardSection.connection)
            IconButton(
                onPressed: _refresh,
                icon: const Icon(Icons.refresh),
                tooltip: 'Atualizar'),
        ],
      ),
      body: body,
    );
  }

  Widget _houseTab(GuardStatus? st) {
    return Column(
      children: [
        if (st != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: Card(
              color: AppConfig.cardColor,
              child: SwitchListTile(
                title: Text(st.armed ? 'Guard armado' : 'Guard desarmado'),
                subtitle: Text(!st.armed
                    ? 'Desarmado. A agenda volta a valer no próximo horário.'
                    : 'Vigiando agora (${st.cameras} câmera(s))'),
                value: st.armed,
                activeThumbColor: AppConfig.accentColor,
                onChanged: _toggleArmed,
              ),
            ),
          ),
        Expanded(
          child: StatusBoard(
            loading: _loading,
            guardOnline: _guardOnline,
            phoneOnline: _phoneOnline,
            status: _status,
            error: _error,
            onRefresh: _refresh,
          ),
        ),
      ],
    );
  }

  Widget _vigiaTab(GuardStatus? st) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (_error != null) _errorCard(),
        Card(
          color: AppConfig.cardColor,
          child: ListTile(
            leading: const Icon(Icons.link_rounded, color: AppConfig.accentColor),
            title: const Text('Conexão do Guard'),
            subtitle: Text(_baseUrl.isEmpty
                ? 'Endereço e token deste aparelho'
                : _baseUrl),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => setState(() {
              _editingConnection = true;
              _error = null;
            }),
          ),
        ),
        const SizedBox(height: 16),
        ..._controlChildren(st, includeArm: false),
        const SizedBox(height: 18),
        const Text('Detecção e avisos',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
        const SizedBox(height: 8),
        ..._settingsChildren(),
      ],
    );
  }

  Widget _alertsTab() {
    return AnimatedBuilder(
      animation: AlertHistoryService.instance,
      builder: (context, _) {
        final items = <({DateTime time, Widget tile})>[];
        for (final a in AlertHistoryService.instance.alerts) {
          if (_coveredByGuardEvent(a)) continue;
          items.add((
            time: a.time,
            tile: ListTile(
              leading: const Icon(Icons.notifications_active_rounded,
                  color: AppConfig.alertColor),
              title: Text(a.title),
              subtitle: Text('${a.body}\n${_fmt(a.time)}'),
            ),
          ));
        }
        for (final e in _events) {
          if (!_showAll && e['notified'] != 1 && e['notified'] != true) continue;
          final t =
              DateTime.tryParse(e['start'] as String? ?? '') ?? DateTime.now();
          items.add((time: t, tile: _eventTile(e, t)));
        }
        items.sort((a, b) => b.time.compareTo(a.time));
        return RefreshIndicator(
          onRefresh: _refresh,
          child: ListView(
            padding: const EdgeInsets.all(8),
            children: [
              if (_error != null) _errorCard(),
              Align(
                alignment: Alignment.centerLeft,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: FilterChip(
                    label: const Text('Ver tudo (inclui descartados)'),
                    selected: _showAll,
                    onSelected: (v) => setState(() => _showAll = v),
                  ),
                ),
              ),
              if (items.isEmpty && _error == null)
                const Padding(
                  padding: EdgeInsets.all(24),
                  child: Text('Nenhum alerta ainda.',
                      style: TextStyle(color: AppConfig.mutedTextColor)),
                ),
              for (final i in items) i.tile,
            ],
          ),
        );
      },
    );
  }

  void _openFocusedEvent() {
    final id = _focusId;
    if (id == null || _openedFocus) return;
    Map<String, dynamic>? event;
    for (final e in _events) {
      if (e['id'] == id) event = e;
    }
    if (event == null) return;
    _openedFocus = true;
    final captured = event;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _showSnapshot(captured);
    });
  }

  void _showSnapshot(Map<String, dynamic> event) {
    final id = event['id'];
    showDialog<void>(
      context: context,
      builder: (_) => Dialog(
        child: InteractiveViewer(
          child: Image.network('$_baseUrl/v1/snapshot?id=$id', headers: _headers),
        ),
      ),
    );
  }

  bool _coveredByGuardEvent(AlertEntry alert) {
    final text = '${alert.title} ${alert.body}'.toLowerCase();
    if (text.contains('fora do ar') || text.contains('campainha')) {
      return false;
    }
    final looksLikeGuard = text.contains('detectad') ||
        text.contains('linha') ||
        text.contains('parada') ||
        text.contains('movimento') ||
        text.contains('pessoa');
    if (!looksLikeGuard) return false;
    for (final event in _events) {
      final camera = (event['cameraName'] ?? '').toString();
      if (camera.isEmpty || !text.contains(camera.toLowerCase())) continue;
      final start = DateTime.tryParse(event['start'] as String? ?? '');
      if (start == null) continue;
      final localDelta = alert.time.difference(start.toLocal()).abs();
      final rawDelta = alert.time.difference(start).abs();
      if (localDelta <= const Duration(minutes: 5) ||
          rawDelta <= const Duration(minutes: 5)) {
        return true;
      }
    }
    return false;
  }

  String _fmt(DateTime t) {
    final l = t.toLocal();
    String two(int v) => v.toString().padLeft(2, '0');
    return '${two(l.day)}/${two(l.month)} ${two(l.hour)}:${two(l.minute)}';
  }

  Widget _eventTile(Map<String, dynamic> e, DateTime t) {
    const kinds = {'tripwire': 'Linha cruzada', 'loiter': 'Pessoa parada'};
    final kind = kinds[e['kind']] ??
        (e['person'] == 1 || e['person'] == true ? 'Pessoa' : 'Movimento');
    final sent = e['notified'] == 1 || e['notified'] == true;
    final id = e['id'] as int;
    return Card(
      color: AppConfig.cardColor,
      child: ListTile(
        leading: SizedBox(
          width: 64,
          height: 48,
          child: _baseUrl.isEmpty
              ? const Icon(Icons.videocam)
              : Image.network(
                  '$_baseUrl/v1/snapshot?id=$id',
                  headers: _headers,
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => const Icon(Icons.videocam_off),
                ),
        ),
        title: Text('$kind • ${e['cameraName'] ?? ''}'),
        subtitle: Text(
            '${_fmt(t)} • ${sent ? 'notificado' : 'só registro (${e['reason'] ?? '-'})'}'),
        onTap: () => _showSnapshot(e),
      ),
    );
  }

  Widget _errorCard() => Card(
        color: AppConfig.alertColor.withAlpha(40),
        child: Padding(padding: const EdgeInsets.all(12), child: Text(_error!)),
      );

  List<Widget> _controlChildren(GuardStatus? st, {required bool includeArm}) {
    if (st == null) return const [];
    return [
      if (includeArm) ...[
        Card(
          color: AppConfig.cardColor,
          child: SwitchListTile(
            title: Text(st.armed ? 'Guard armado' : 'Guard desarmado'),
            subtitle: Text(!st.armed
                ? 'Desarmado. A agenda volta a valer no próximo horário.'
                : 'Vigiando agora (${st.cameras} câmera(s))'),
            value: st.armed,
            activeThumbColor: AppConfig.accentColor,
            onChanged: _toggleArmed,
          ),
        ),
        const SizedBox(height: 16),
      ],
      Card(
        color: AppConfig.cardColor,
        child: ListTile(
          leading:
              const Icon(Icons.open_in_browser, color: AppConfig.accentColor),
          title: const Text('Painel do Guard'),
          subtitle: const Text(
              'Câmeras e zonas no navegador. Fora de casa usa o DuckDNS; o token fica no app e no navegador, fora do link.'),
          trailing: const Icon(Icons.chevron_right),
          onTap: _openPanel,
        ),
      ),
      const SizedBox(height: 16),
      const Text('Funções',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
      const SizedBox(height: 8),
      if (_cameras.isEmpty)
        const Card(
          color: AppConfig.cardColor,
          child: ListTile(
            title: Text('Câmeras'),
            subtitle: Text(
                'Varanda avisa na hora com pessoa. O portão avisa na linha ou após 5 segundos parado.'),
          ),
        )
      else
        for (final cam in _cameras) ...[
          _cameraModeCard(cam),
          const SizedBox(height: 8),
        ],
      const SizedBox(height: 8),
      Card(
        color: AppConfig.cardColor,
        child: SwitchListTile(
          title: const Text('Agenda automática'),
          subtitle: const Text(
              'Ligado: arma e desarma nestes horários. Armar no interruptor liga na hora.'),
          value: _scheduleEnabled,
          activeThumbColor: AppConfig.accentColor,
          onChanged: (v) {
            setState(() => _scheduleEnabled = v);
            _saveSchedule();
          },
        ),
      ),
      for (var i = 0; i < _windows.length; i++) _windowCard(i),
      const SizedBox(height: 8),
      OutlinedButton.icon(
        onPressed: _windows.length >= 20 ? null : _addWindow,
        icon: const Icon(Icons.add),
        label: const Text('Adicionar horário'),
      ),
    ];
  }

  Widget _slider(String title, String key, double min, double max,
      int divisions, String Function(num) fmt,
      {String? hint}) {
    final value = ((_settings[key] ?? min) as num).toDouble().clamp(min, max);
    return Card(
      color: AppConfig.cardColor,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Expanded(child: Text(title)),
              Text(fmt(value),
                  style: const TextStyle(
                      color: AppConfig.accentColor,
                      fontWeight: FontWeight.w700)),
            ]),
            if (hint != null)
              Text(hint,
                  style: const TextStyle(
                      color: AppConfig.mutedTextColor, fontSize: 12)),
            Slider(
              value: value,
              min: min,
              max: max,
              divisions: divisions,
              activeColor: AppConfig.accentColor,
              onChanged: (v) => setState(() => _settings[key] = v),
              onChangeEnd: (v) => _setSetting(key, v.round()),
            ),
          ],
        ),
      ),
    );
  }

  Widget _switch(String title, String subtitle, String key) => Card(
        color: AppConfig.cardColor,
        child: SwitchListTile(
          title: Text(title),
          subtitle: Text(subtitle),
          value: _settings[key] == true,
          activeThumbColor: AppConfig.accentColor,
          onChanged: (v) => _setSetting(key, v),
        ),
      );

  List<Widget> _settingsChildren() {
    if (_settings.isEmpty) return const [];
    return [
      Card(
        color: AppConfig.cardColor,
        child: SwitchListTile(
          title: const Text('Push da campainha'),
          subtitle: const Text('Escuta o aviso da campainha neste aparelho'),
          value: _doorbell,
          activeThumbColor: AppConfig.accentColor,
          onChanged: MonitoringService.supported
              ? (v) async {
                  await MonitoringService.setEnabled(v);
                  if (mounted) setState(() => _doorbell = v);
                }
              : null,
        ),
      ),
      _switch('Enviar notificações', 'Desligado = só registra o histórico',
          'notify'),
      _switch('Só permanência e entrada',
          'Vale só na câmera sem modo próprio. Varanda e portão usam os interruptores acima.',
          'behaviorOnly'),
      _switch('Só avisar com pessoa', 'Ignora carro, gato, pássaro e sombra',
          'requirePerson'),
      _slider('Sensibilidade', 'sensitivity', 1, 10, 9, (v) => '${v.round()}',
          hint: 'Maior = detecta movimentos menores'),
      _slider('Confirmação de pessoa', 'personMinHits', 1, 5, 4,
          (v) => '${v.round()} detecções',
          hint: 'Maior = menos falsos alarmes, mais lento'),
      _slider('Pausa entre avisos', 'cooldownSeconds', 10, 600, 59,
          (v) => '${v.round()} s'),
      _slider('Máx. avisos por hora', 'maxNotificationsPerHour', 1, 60, 59,
          (v) => '${v.round()}'),
      _slider('Guardar fotos por', 'keepDays', 1, 90, 89,
          (v) => '${v.round()} dias'),
      _slider('Espaço máximo das fotos', 'maxSnapshotsMb', 50, 5000, 99,
          (v) => '${v.round()} MB'),
    ];
  }

  Widget _cameraModeCard(Map<String, dynamic> cam) {
    final name = (cam['name'] ?? 'Câmera').toString();
    final balcony = name.toLowerCase().contains('varanda');
    if (balcony) {
      final on = cam['behaviorOnly'] == false;
      return Card(
        color: AppConfig.cardColor,
        child: SwitchListTile(
          title: Text('$name · presença'),
          subtitle: const Text(
              'Ligado: avisa na hora se uma pessoa aparecer. Gato, pássaro e sombra não disparam.'),
          value: on,
          activeThumbColor: AppConfig.accentColor,
          onChanged: (v) => _run(() =>
              _service.saveGeometry(cam, {'behaviorOnly': !v})),
        ),
      );
    }
    final seconds = (cam['loiterSeconds'] as num?)?.round();
    final on = seconds != null;
    return Card(
      color: AppConfig.cardColor,
      child: SwitchListTile(
        title: Text('$name · portão'),
        subtitle: Text(on
            ? 'Ligado: avisa se cruzar a linha ou ficar parado ${seconds}s na frente.'
            : 'Desligado: não avisa permanência. A linha do portão continua.'),
        value: on,
        activeThumbColor: AppConfig.accentColor,
        onChanged: (v) => _run(() => _service.saveGeometry(cam, {
              'loiterSeconds': v ? (seconds ?? 5) : null,
              'behaviorOnly': true,
            })),
      ),
    );
  }

  Widget _windowCard(int i) {
    final w = _windows[i];
    return Card(
      color: AppConfig.cardColor,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 6,
              children: [
                for (var d = 0; d < 7; d++)
                  FilterChip(
                    label: Text(_dayNames[d]),
                    selected: w.days.contains(d),
                    selectedColor: AppConfig.accentColor.withAlpha(90),
                    onSelected: (sel) {
                      if (!sel && w.days.length == 1) return;
                      setState(() => sel ? w.days.add(d) : w.days.remove(d));
                      _saveSchedule();
                    },
                  ),
              ],
            ),
            Row(
              children: [
                TextButton(
                    onPressed: () => _pickTime(w, true),
                    child: Text('Das ${w.start}')),
                TextButton(
                    onPressed: () => _pickTime(w, false),
                    child: Text('às ${w.end}')),
                const Spacer(),
                IconButton(
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () {
                    setState(() => _windows.removeAt(i));
                    _saveSchedule();
                  },
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
