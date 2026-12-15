import 'package:flutter/material.dart';

import '../api.dart';
import '../main.dart';
import '../tariff.dart';
import '../widgets.dart';

/// Appliances: what each appliance uses per month and its share of the slab bill.
class AppliancesScreen extends StatefulWidget {
  const AppliancesScreen({super.key, required this.app});

  final AppState app;

  @override
  State<AppliancesScreen> createState() => _AppliancesScreenState();
}

class _AppliancesScreenState extends State<AppliancesScreen> {
  static const presets = [
    ('Ceiling fan', 80, 12),
    ('LED bulb', 12, 6),
    ('Refrigerator', 150, 10),
    ('Air conditioner (1.5 ton)', 1500, 8),
    ('Television', 100, 5),
    ('Water pump', 750, 1),
    ('Iron', 1000, 0.5),
    ('Washing machine', 500, 1),
  ];

  late final tariff = Tariff(widget.app.project!['tariff'] as Map<String, dynamic>);
  final name = TextEditingController();
  final watts = TextEditingController();
  final hours = TextEditingController();
  Map<String, dynamic>? data;
  String? error;

  String get url => '/households/${widget.app.householdId}/appliances';

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void dispose() {
    name.dispose();
    watts.dispose();
    hours.dispose();
    super.dispose();
  }

  Future<void> load() async {
    try {
      final result = await widget.app.api.get(url);
      if (mounted) {
        setState(() {
          data = result as Map<String, dynamic>;
          error = null;
        });
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => error = e.message);
    }
  }

  /// Sends a change and reloads. Returns false (and shows the error) if it failed.
  Future<bool> run(Future<dynamic> Function() action) async {
    try {
      await action();
      await load();
      return true;
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
      return false;
    }
  }

  Future<void> add() async {
    final w = double.tryParse(watts.text.trim());
    final h = double.tryParse(hours.text.trim());
    if (name.text.trim().isEmpty || w == null || h == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Fill in the name, watts and hours per day.')));
      return;
    }
    final added = await run(() => widget.app.api.post(url, {'name': name.text.trim(), 'watts': w, 'hours_per_day': h}));
    if (added) {
      for (final field in [name, watts, hours]) {
        field.clear();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (error != null) return EmptyState(text: error!, icon: Icons.cloud_off, onPressed: load);
    final data = this.data;
    if (data == null) return const Center(child: CircularProgressIndicator());
    final breakdown = data['breakdown'] as Map<String, dynamic>?;
    final rows = breakdown == null ? <dynamic>[] : breakdown['appliances'] as List;

    return AppPage(
      title: 'Appliances',
      description: 'Monthly units = watts × hours per day × 30 ÷ 1000. Each appliance pays its share of the whole slab bill.',
      children: [
        if (breakdown != null) ...[
          Columns(
            minWidth: 230,
            children: [
              Kpi(label: 'Appliance units', value: kwh(breakdown['total_units']), caption: 'per month (30 days)'),
              Kpi(label: 'Their bill', value: rs(breakdown['total_bill']), caption: 'slab ${breakdown['slab']}, incl. fixed charge and tax'),
              Kpi(label: 'Biggest user', value: '${rows.first['name']}', caption: '${rows.first['share_percent']}% of the units'),
              if (data['average_month_units'] != null)
                Kpi(
                  label: 'Explains',
                  value: '${(d(breakdown['total_units']) / d(data['average_month_units']) * 100).clamp(0, 999).toStringAsFixed(0)}%',
                  caption: 'of an average month (${kwh(data['average_month_units'])})',
                ),
            ],
          ),
          gap,
        ],
        AppCard(
          title: 'Your appliances',
          subtitle: rows.isEmpty ? 'Nothing added yet' : 'Sorted from the largest to the smallest user',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (rows.isNotEmpty) ...[
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: DataTable(
                    headingRowHeight: 40,
                    horizontalMargin: 12,
                    columnSpacing: 28,
                    headingRowColor: const WidgetStatePropertyAll(AppColors.faint),
                    headingTextStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.muted),
                    dataTextStyle: const TextStyle(fontSize: 13, color: AppColors.text),
                    columns: const [
                      DataColumn(label: Text('Appliance')),
                      DataColumn(label: Text('Watts'), numeric: true),
                      DataColumn(label: Text('Hours/day'), numeric: true),
                      DataColumn(label: Text('kWh/month'), numeric: true),
                      DataColumn(label: Text('Share')),
                      DataColumn(label: Text('Cost/month'), numeric: true),
                      DataColumn(label: Text('')),
                    ],
                    rows: [
                      for (final a in rows)
                        DataRow(
                          cells: [
                            DataCell(Text('${a['name']}')),
                            DataCell(Text(d(a['watts']).toStringAsFixed(0))),
                            DataCell(Text('${d(a['hours_per_day'])}')),
                            DataCell(Text(d(a['monthly_units']).toStringAsFixed(1))),
                            DataCell(
                              SizedBox(
                                width: 120,
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: ClipRRect(
                                        borderRadius: BorderRadius.circular(3),
                                        child: LinearProgressIndicator(
                                          value: d(a['share_percent']) / 100,
                                          minHeight: 6,
                                          color: AppColors.brand,
                                          backgroundColor: AppColors.faint,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Text('${d(a['share_percent']).toStringAsFixed(0)}%'),
                                  ],
                                ),
                              ),
                            ),
                            DataCell(Text(rs(a['cost']))),
                            DataCell(
                              IconButton(
                                tooltip: 'Delete',
                                icon: const Icon(Icons.delete_outline, size: 20, color: AppColors.muted),
                                onPressed: () => run(() => widget.app.api.delete('$url/${a['id']}')),
                              ),
                            ),
                          ],
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                const Divider(),
                const SizedBox(height: 16),
              ],
              const Text('Add an appliance', style: TextStyle(fontWeight: FontWeight.w600, color: AppColors.text)),
              const SizedBox(height: 4),
              const Text('Start from a common one or type your own. Watts are on the label.',
                  style: TextStyle(fontSize: 13, color: AppColors.muted)),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final (label, w, h) in presets)
                    ActionChip(
                      label: Text(label),
                      onPressed: () => setState(() {
                        name.text = label;
                        watts.text = '$w';
                        hours.text = '$h';
                      }),
                    ),
                ],
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 12,
                runSpacing: 12,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  SizedBox(
                    width: 220,
                    child: TextField(
                      controller: name,
                      onChanged: (_) => setState(() {}),
                      decoration: const InputDecoration(labelText: 'Name, e.g. Ceiling fan'),
                    ),
                  ),
                  SizedBox(width: 120, child: _number(watts, 'Watts')),
                  SizedBox(width: 120, child: _number(hours, 'Hours per day')),
                  FilledButton.icon(onPressed: add, icon: const Icon(Icons.add, size: 18), label: const Text('Add')),
                ],
              ),
              if (_preview(breakdown) != null) ...[const SizedBox(height: 12), Notice(text: _preview(breakdown)!)],
            ],
          ),
        ),
      ],
    );
  }

  /// "Adds about 29 kWh and Rs 412 a month" for the appliance typed in the form.
  String? _preview(Map<String, dynamic>? breakdown) {
    final w = double.tryParse(watts.text.trim());
    final h = double.tryParse(hours.text.trim());
    if (w == null || h == null || w <= 0 || h < 0 || h > 24) return null;
    final units = w * h * 30 / 1000;
    final before = breakdown == null ? 0.0 : d(breakdown['total_units']);
    final extra = tariff.bill(before + units).total - (before == 0 ? 0 : tariff.bill(before).total);
    final label = name.text.trim().isEmpty ? 'This appliance' : name.text.trim();
    return '$label adds about ${units.toStringAsFixed(1)} kWh a month, '
        'which raises the appliance bill by about ${rs(extra)}.';
  }

  Widget _number(TextEditingController controller, String label) => TextField(
    controller: controller,
    onChanged: (_) => setState(() {}),
    keyboardType: const TextInputType.numberWithOptions(decimal: true),
    decoration: InputDecoration(labelText: label),
  );
}
