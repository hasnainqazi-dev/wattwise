import 'package:flutter/material.dart';

import '../api.dart';
import '../main.dart';
import '../tariff.dart';
import '../widgets.dart';

/// Usage: every month coloured by its slab, the weekly pattern, the recent trend and a bill for each month.
class UsageScreen extends StatefulWidget {
  const UsageScreen({super.key, required this.app});

  final AppState app;

  @override
  State<UsageScreen> createState() => _UsageScreenState();
}

class _UsageScreenState extends State<UsageScreen> {
  late final tariff = Tariff(widget.app.project!['tariff'] as Map<String, dynamic>);
  List<(String, double)>? days; // oldest first
  String? error;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final result = await widget.app.api.get('/households/${widget.app.householdId}/readings') as List;
      if (mounted) {
        setState(() {
          days = [for (final r in result.reversed) (r['date'] as String, d(r['kwh']))];
          error = null;
        });
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => error = e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (error != null) return EmptyState(text: error!, icon: Icons.cloud_off, onPressed: load);
    final days = this.days;
    if (days == null) return const Center(child: CircularProgressIndicator());
    if (days.isEmpty) return const EmptyState(text: 'No readings yet, so there is nothing to chart.', icon: Icons.bar_chart);

    // Units and recorded days per month.
    final months = <String, (double, int)>{};
    for (final (date, value) in days) {
      final key = date.substring(0, 7);
      final (units, count) = months[key] ?? (0.0, 0);
      months[key] = (units + value, count + 1);
    }
    int daysIn(String m) => DateTime(int.parse(m.substring(0, 4)), int.parse(m.substring(5)) + 1, 0).day;

    // Average per weekday (Monday first).
    final sums = List.filled(7, 0.0);
    final counts = List.filled(7, 0);
    for (final (date, value) in days) {
      final weekday = DateTime.parse(date).weekday - 1;
      sums[weekday] += value;
      counts[weekday]++;
    }
    final weekdayAverage = [for (var i = 0; i < 7; i++) counts[i] == 0 ? 0.0 : sums[i] / counts[i]];
    final recent = days.length > 90 ? days.sublist(days.length - 90) : days;
    final total = days.fold<double>(0.0, (sum, day) => sum + day.$2);

    return AppPage(
      title: 'Usage',
      description: '${widget.app.households.firstWhere((h) => h['id'] == widget.app.householdId)['name']} · '
          '${days.length} days from ${niceDate(days.first.$1)} to ${niceDate(days.last.$1)}',
      children: [
        Columns(
          minWidth: 230,
          children: [
            Kpi(label: 'Average per day', value: kwh(total / days.length), caption: 'over all recorded days'),
            Kpi(label: 'Highest day', value: kwh(days.map((day) => day.$2).reduce((a, b) => a > b ? a : b)), caption: 'single day'),
            Kpi(label: 'Busiest weekday', value: const ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'][weekdayAverage.indexOf(weekdayAverage.reduce((a, b) => a > b ? a : b))], caption: 'highest average use'),
            Kpi(label: 'Months', value: '${months.length}', caption: '${months.keys.where((m) => months[m]!.$2 == daysIn(m)).length} complete'),
          ],
        ),
        gap,
        Columns(
          minWidth: 480,
          children: [
            AppCard(
              title: 'Units per month',
              subtitle: 'Coloured by the slab each month falls in; pale = month not complete',
              child: BarChartView(
                values: [for (final e in months.entries) e.value.$1],
                labels: [for (final m in months.keys) niceMonth(m)],
                colors: [
                  for (final e in months.entries)
                    slabColor(tariff.slabOf(e.value.$1), tariff.slabs.length)
                        .withValues(alpha: e.value.$2 == daysIn(e.key) ? 1 : 0.35),
                ],
              ),
            ),
            AppCard(
              title: 'Average by weekday',
              subtitle: 'kWh per day',
              child: BarChartView(values: weekdayAverage, labels: const ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun']),
            ),
          ],
        ),
        gap,
        AppCard(
          title: 'Daily use, last ${recent.length} days',
          child: LineChartView(
            series: [LineSeries('kWh', AppColors.brand, [for (final day in recent) day.$2])],
            labels: [for (final day in recent) niceDate(day.$1, year: false)],
            every: 14,
            unit: 'kWh',
          ),
        ),
        gap,
        AppCard(
          title: 'Monthly statement',
          subtitle: 'Example tariff bill for each month (incomplete months show the bill so far)',
          child: SimpleTable(
            columns: const ['Month', 'Days', 'Units', 'Slab', 'Bill'],
            rows: [
              for (final e in months.entries.toList().reversed)
                [
                  niceMonth(e.key),
                  '${e.value.$2} / ${daysIn(e.key)}',
                  e.value.$1.toStringAsFixed(1),
                  '${tariff.slabOf(e.value.$1)}',
                  rs(tariff.bill(e.value.$1).total),
                ],
            ],
          ),
        ),
      ],
    );
  }
}
