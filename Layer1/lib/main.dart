import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api.dart';
import 'screens/appliances.dart';
import 'screens/calculator.dart';
import 'screens/dashboard.dart';
import 'screens/overview.dart';
import 'screens/predict.dart';
import 'screens/readings.dart';
import 'screens/usage.dart';
import 'widgets.dart';

void main() => runApp(const WattWiseApp());

/// What the whole app shares: the server address, the households and the selected household.
class AppState extends ChangeNotifier {
  String serverUrl = 'http://127.0.0.1:5000';
  List<Map<String, dynamic>> households = [];
  int? householdId;
  String? error;
  bool loading = true;
  int version = 0; // increased on every refresh or household change, so the screens reload
  Map<String, dynamic>? project; // datasets and model results (loaded once)

  Api get api => Api(serverUrl);

  Future<void> start() async {
    final prefs = await SharedPreferences.getInstance();
    serverUrl = prefs.getString('server') ?? serverUrl;
    householdId = prefs.getInt('household');
    await refresh();
  }

  Future<void> refresh() async {
    loading = true;
    notifyListeners();
    try {
      households = List<Map<String, dynamic>>.from(await api.get('/households') as List);
      project = await api.get('/project') as Map<String, dynamic>;
      if (!households.any((h) => h['id'] == householdId)) {
        householdId = households.isEmpty ? null : households.first['id'] as int;
      }
      error = null;
    } on ApiException catch (e) {
      error = e.message;
    }
    loading = false;
    version++;
    notifyListeners();
  }

  Future<void> select(int id) async {
    householdId = id;
    version++;
    notifyListeners();
    await (await SharedPreferences.getInstance()).setInt('household', id);
  }

  Future<void> setServer(String url) async {
    serverUrl = url.trim();
    await (await SharedPreferences.getInstance()).setString('server', serverUrl);
    await refresh();
  }

  Future<void> addHousehold(String name) async {
    final home = await api.post('/households', {'name': name}) as Map<String, dynamic>;
    await refresh();
    await select(home['id'] as int);
  }
}

class WattWiseApp extends StatelessWidget {
  const WattWiseApp({super.key});

  @override
  Widget build(BuildContext context) =>
      MaterialApp(title: 'WattWise', debugShowCheckedModeBanner: false, theme: buildTheme(), home: const HomePage());
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> with SingleTickerProviderStateMixin {
  final app = AppState();
  late final TabController tabs = TabController(length: pages.length, vsync: this)..addListener(_onTab);

  static const pages = ['Home', 'Readings', 'Usage', 'Appliances', 'Bill calculator', 'Forecast tool', 'Model report'];
  static const pageIcons = [
    Icons.space_dashboard_outlined,
    Icons.edit_calendar_outlined,
    Icons.insights_outlined,
    Icons.devices_other_outlined,
    Icons.receipt_long_outlined,
    Icons.auto_graph_outlined,
    Icons.model_training_outlined,
  ];

  void _onTab() {
    if (!tabs.indexIsChanging) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    app.start();
  }

  @override
  void dispose() {
    tabs.dispose();
    app.dispose();
    super.dispose();
  }

  void open(int page) => tabs.animateTo(page);

  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: app, builder: (context, _) => _scaffold(context));

  Widget _scaffold(BuildContext context) {
    final narrow = MediaQuery.sizeOf(context).width < 600;
    final desktop = MediaQuery.sizeOf(context).width >= 1080;
    final usesHousehold = tabs.index <= 3;
    return Scaffold(
      appBar: AppBar(
        titleSpacing: narrow ? 12 : (desktop ? 24 : 20),
        toolbarHeight: 68,
        title: narrow
            ? const Tooltip(message: 'WattWise', child: Icon(Icons.bolt_rounded, color: AppColors.brand, size: 28))
            : const Row(
          children: [
            DecoratedBox(
              decoration: BoxDecoration(color: AppColors.brandSoft, borderRadius: BorderRadius.all(Radius.circular(10))),
              child: Padding(padding: EdgeInsets.all(7), child: Icon(Icons.bolt_rounded, color: AppColors.brand, size: 22)),
            ),
            SizedBox(width: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('WattWise', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 18, height: 1.1)),
                SizedBox(height: 3),
                Text('ENERGY WORKSPACE', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 9, letterSpacing: 1.1, color: AppColors.muted)),
              ],
            ),
          ],
        ),
        actions: [
          if (usesHousehold && app.households.isNotEmpty) ...[
            ConstrainedBox(
              constraints: BoxConstraints(maxWidth: narrow ? 112 : 260),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<int>(
                  value: app.householdId,
                  isExpanded: true,
                  hint: const Text('Choose home'),
                  icon: const Icon(Icons.expand_more),
                  borderRadius: BorderRadius.circular(8),
                  isDense: true,
                  items: [
                    for (final h in app.households)
                      DropdownMenuItem(
                        value: h['id'] as int,
                        child: Text(h['name'] as String, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14)),
                      ),
                  ],
                  onChanged: (id) {
                    if (id != null) app.select(id);
                  },
                ),
              ),
            ),
            IconButton(tooltip: 'New household', icon: const Icon(Icons.add_home_outlined), onPressed: _newHousehold),
          ],
          IconButton(tooltip: 'Server address', icon: const Icon(Icons.settings_outlined), onPressed: _settings),
          const SizedBox(width: 20),
        ],
        bottom: desktop ? null : TabBar(
          controller: tabs,
          isScrollable: true,
          tabAlignment: TabAlignment.start,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          labelStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
          tabs: [for (var i = 0; i < pages.length; i++) Tab(text: pages[i], icon: Icon(pageIcons[i], size: 18), height: 54)],
        ),
      ),
      body: desktop
          ? Row(children: [
              _desktopNavigation(),
              Expanded(child: _body()),
            ])
          : _body(),
    );
  }

  Widget _desktopNavigation() => Container(
    width: 232,
    decoration: const BoxDecoration(
      color: AppColors.surface,
      border: Border(right: BorderSide(color: AppColors.border)),
    ),
    padding: const EdgeInsets.fromLTRB(14, 24, 14, 18),
    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const Padding(
        padding: EdgeInsets.fromLTRB(12, 0, 12, 12),
        child: Text('WORKSPACE', style: TextStyle(fontSize: 10, letterSpacing: 1.2, fontWeight: FontWeight.w700, color: AppColors.muted)),
      ),
      for (var i = 0; i < pages.length; i++) _navigationItem(i),
      const Spacer(),
      Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: AppColors.brandSoft, borderRadius: BorderRadius.circular(10)),
        child: const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(Icons.insights_outlined, color: AppColors.brand, size: 20),
          SizedBox(height: 10),
          Text('UK usage forecast', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.text)),
          SizedBox(height: 4),
          Text('Three UK models predict daily use, classify monthly totals, and group usage patterns.',
              style: TextStyle(fontSize: 11, height: 1.4, color: AppColors.muted)),
        ]),
      ),
    ]),
  );

  Widget _navigationItem(int index) {
    final selected = tabs.index == index;
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Material(
        color: selected ? AppColors.brandSoft : Colors.transparent,
        borderRadius: BorderRadius.circular(9),
        child: InkWell(
          borderRadius: BorderRadius.circular(9),
          onTap: () => open(index),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
            child: Row(children: [
              Icon(pageIcons[index], size: 19, color: selected ? AppColors.brand : AppColors.muted),
              const SizedBox(width: 12),
              Expanded(child: Text(pages[index], style: TextStyle(
                fontSize: 13,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                color: selected ? AppColors.brand : AppColors.text,
              ))),
              if (selected) Container(width: 5, height: 5, decoration: const BoxDecoration(color: AppColors.brand, shape: BoxShape.circle)),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _body() {
    if (app.loading && app.project == null) return const Center(child: CircularProgressIndicator());
    if (app.error != null) return EmptyState(text: app.error!, icon: Icons.cloud_off, onPressed: app.refresh);
    final project = app.project!;
    final key = ValueKey('${app.householdId}-${app.version}');
    switch (tabs.index) {
      case 4:
        return CalculatorScreen(project: project);
      case 5:
        return PredictScreen(app: app);
      case 6:
        return OverviewScreen(project: project);
    }
    if (app.householdId == null) {
      return EmptyState(text: 'There is no household yet.', onPressed: _newHousehold, button: 'Create a household');
    }
    return switch (tabs.index) {
      0 => DashboardScreen(key: key, app: app, open: open),
      1 => ReadingsScreen(key: key, app: app),
      2 => UsageScreen(key: key, app: app),
      _ => AppliancesScreen(key: key, app: app),
    };
  }

  Future<String?> _ask(String title, String label, String start, {String? helper}) {
    final controller = TextEditingController(text: start);
    return showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: SizedBox(
          width: 420,
          child: TextField(
            controller: controller,
            autofocus: true,
            decoration: InputDecoration(labelText: label, helperText: helper, helperMaxLines: 3),
            onSubmitted: (value) => Navigator.pop(context, value),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(context, controller.text), child: const Text('Save')),
        ],
      ),
    );
  }

  Future<void> _newHousehold() async {
    final name = await _ask('New household', 'Name', '', helper: 'For example "My home". You can add readings next.');
    if (name == null || name.trim().isEmpty) return;
    try {
      await app.addHousehold(name.trim());
      if (tabs.index > 3) open(1);
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  Future<void> _settings() async {
    final url = await _ask(
      'Server address',
      'Address of the Python server',
      app.serverUrl,
      helper: 'Web: http://127.0.0.1:5000 · Android emulator: http://10.0.2.2:5000 · Phone: http://<PC IP>:5000',
    );
    if (url != null && url.trim().isNotEmpty) await app.setServer(url);
  }
}
