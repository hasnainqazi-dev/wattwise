import 'package:flutter/material.dart';

import '../api.dart';
import '../main.dart';
import '../widgets.dart';

/// Forecast tool: use seven recent days to estimate daily use through month-end.
class PredictScreen extends StatefulWidget {
  const PredictScreen({super.key, required this.app});

  final AppState app;

  @override
  State<PredictScreen> createState() => _PredictScreenState();
}

class _PredictScreenState extends State<PredictScreen> {
  static const examples = {
    'London home, 15 Nov 2013': (date: '2013-11-15', days: [3.75, 3.03, 3.19, 1.7, 3.39, 3.96, 3.6], soFar: 47.35),
    'Steady-use example': (date: '2024-11-15', days: [8.2, 8.7, 9.1, 8.6, 9.0, 8.4, 8.8], soFar: 132.0),
  };

  final days = List.generate(7, (_) => TextEditingController());
  final soFar = TextEditingController();
  DateTime date = DateTime(2013, 11, 15);
  Map<String, dynamic>? result;
  String? error;
  bool busy = false;

  String get isoDate => date.toIso8601String().substring(0, 10);

  @override
  void initState() {
    super.initState();
    _apply(examples.keys.first);
  }

  @override
  void dispose() {
    for (final field in [...days, soFar]) {
      field.dispose();
    }
    super.dispose();
  }

  void _apply(String name) {
    final example = examples[name]!;
    for (var i = 0; i < 7; i++) {
      days[i].text = '${example.days[i]}';
    }
    soFar.text = '${example.soFar}';
    date = DateTime.parse(example.date);
    result = null;
  }

  Future<void> pickDate() async {
    final picked = await showDatePicker(context: context, initialDate: date, firstDate: DateTime(2010), lastDate: DateTime(2035));
    if (picked != null && mounted) setState(() => date = picked);
  }

  Future<void> predict() async {
    final values = [for (final field in days) double.tryParse(field.text.trim())];
    final units = double.tryParse(soFar.text.trim());
    if (values.contains(null) || units == null) {
      setState(() => error = 'Fill in all seven days and the units used so far.');
      return;
    }
    setState(() => busy = true);
    try {
      final answer = await widget.app.api.post('/predict', {'date': isoDate, 'last_7_days': values, 'units_so_far': units});
      if (mounted) {
        setState(() {
          result = answer as Map<String, dynamic>;
          error = null;
        });
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => error = e.message);
    }
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) => AppPage(
    title: 'Forecast tool',
    description: 'Enter recent daily use to estimate the rest of a month.',
    children: [
      AppCard(
        title: 'Inputs',
        subtitle: 'The UK-trained model predicts one day at a time; those estimates are added to month-to-date use.',
        action: PopupMenuButton<String>(
          tooltip: 'Load an example',
          onSelected: (name) => setState(() => _apply(name)),
          itemBuilder: (context) => [for (final name in examples.keys) PopupMenuItem(value: name, child: Text(name))],
          child: const Padding(
            padding: EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('Load example', style: TextStyle(color: AppColors.brand, fontWeight: FontWeight.w600)),
                Icon(Icons.expand_more, color: AppColors.brand),
              ],
            ),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: AppColors.brandSoft, borderRadius: BorderRadius.circular(8)),
              child: const Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Icon(Icons.info_outline, size: 18, color: AppColors.brand),
                SizedBox(width: 9),
                Expanded(child: Text('The model was trained on UK households. Results for other regions are not validated.',
                    style: TextStyle(color: AppColors.text, height: 1.4, fontSize: 13))),
              ]),
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                SizedBox(
                  width: 220,
                  child: OutlinedButton.icon(
                    onPressed: pickDate,
                    icon: const Icon(Icons.calendar_today_outlined, size: 18),
                    label: Text('Last day: ${niceDate(isoDate)}'),
                  ),
                ),
                SizedBox(
                  width: 220,
                  child: TextField(
                    controller: soFar,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(labelText: 'Units used since the 1st', suffixText: 'kWh'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            const Text('kWh used on each of the last 7 days', style: TextStyle(fontSize: 13, color: AppColors.muted)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                for (var i = 0; i < 7; i++)
                  SizedBox(
                    width: 108,
                    child: TextField(
                      controller: days[i],
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: InputDecoration(
                        labelText: niceDate(date.subtract(Duration(days: 6 - i)).toIso8601String().substring(0, 10), year: false),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                FilledButton(onPressed: busy ? null : predict, child: Text(busy ? 'Forecasting…' : 'Forecast the month')),
                if (error != null) ...[
                  const SizedBox(width: 12),
                  Expanded(child: Text(error!, style: const TextStyle(color: AppColors.danger))),
                ],
              ],
            ),
          ],
        ),
      ),
      if (result != null) ...[gap, ..._result(result!)],
    ],
  );

  List<Widget> _result(Map<String, dynamic> r) {
    final monthEnd = r['month_end'] as Map<String, dynamic>;
    final slab = r['slab'] as Map<String, dynamic>;
    final bill = r['bill'] as Map<String, dynamic>;
    final forecast = monthEnd['daily_forecast'] as List;
    final typed = [for (final field in days) double.tryParse(field.text) ?? 0];
    final labels = [
      for (var i = 6; i >= 0; i--) niceDate(date.subtract(Duration(days: i)).toIso8601String().substring(0, 10), year: false),
      for (final f in forecast) niceDate(f['date'] as String, year: false),
    ];
    final toNext = slab['units_to_next_slab'];
    return [
      Columns(
        minWidth: 230,
        children: [
          Kpi(label: 'Month-end units', value: kwh(monthEnd['projected_total']), caption: '${kwh(monthEnd['units_so_far'])} so far', tone: Tone.info),
          Kpi(label: 'Estimated bill', value: rs(bill['total']), caption: 'example tariff, incl. tax'),
          Kpi(
            label: 'Slab at month end',
            value: 'Slab ${slab['slab']}',
            caption: toNext == null ? 'highest slab' : '${d(toNext).toStringAsFixed(0)} units before the next slab',
            tone: toNext != null && d(toNext) < 20 ? Tone.warn : Tone.neutral,
          ),
          Kpi(label: 'Forecast method', value: 'Linear Regression', caption: 'trained on UK data'),
        ],
      ),
      gap,
      Columns(
        minWidth: 460,
        children: [
          AppCard(
            title: 'Daily forecast',
            subtitle: 'Your 7 days, then the model\'s forecast for the rest of ${niceMonth(monthEnd['month'] as String)}',
            child: forecast.isEmpty
                ? const Text('The last day is the end of the month, so there is nothing left to forecast.')
                : LineChartView(
                    series: [
                      LineSeries('Your input', AppColors.brand, typed),
                      LineSeries('Forecast', AppColors.forecast, [typed.last, for (final f in forecast) d(f['kwh'])],
                          dashed: true, start: 6),
                    ],
                    labels: labels,
                    every: 4,
                    unit: 'kWh',
                  ),
          ),
          AppCard(
            title: 'Bill for ${kwh(bill['units'])}',
            child: Column(
              children: [
                for (final row in bill['slabs'] as List)
                  AmountRow('Slab ${row['slab']}   ${d(row['units']).toStringAsFixed(1)} × ${rs(row['rate'], decimals: 2)}',
                      rs(row['amount'], decimals: 2)),
                const Divider(),
                AmountRow('Fixed charge', rs(bill['fixed_charge'], decimals: 2)),
                AmountRow('Tax', rs(bill['tax'], decimals: 2)),
                const Divider(),
                AmountRow('Total', rs(bill['total'], decimals: 2), bold: true),
              ],
            ),
          ),
        ],
      ),
    ];
  }
}
