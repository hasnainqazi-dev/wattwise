import 'package:flutter/material.dart';

import '../api.dart';
import '../main.dart';
import '../tariff.dart';
import '../widgets.dart';

/// Home: where this month's bill is heading, what to do about it, and the days behind it.
class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key, required this.app, required this.open});

  final AppState app;
  final void Function(int page) open;

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  late final tariff = Tariff(widget.app.project!['tariff'] as Map<String, dynamic>);
  Map<String, dynamic>? data;
  String? error;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    if (error != null) setState(() => error = null);
    try {
      final result = await widget.app.api.get('/households/${widget.app.householdId}/dashboard');
      if (mounted) setState(() => data = result as Map<String, dynamic>);
    } on ApiException catch (e) {
      if (mounted) setState(() => error = e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (error != null) return EmptyState(text: error!, icon: Icons.cloud_off, onPressed: load);
    final data = this.data;
    if (data == null) return const Center(child: CircularProgressIndicator());
    final name = data['household']['name'] as String;
    if (data['readings'] == 0) {
      return EmptyState(
        text: '$name has no readings yet. Add the kWh used each day to see the bill and the forecast.',
        icon: Icons.speed,
        onPressed: () => widget.open(1),
        button: 'Add readings',
      );
    }

    final bill = data['bill_so_far'] as Map<String, dynamic>;
    final monthEnd = data['month_end'] as Map<String, dynamic>?;
    final slab = data['slab'] as Map<String, dynamic>?;
    final thisMonth = [for (final r in data['this_month'] as List) (r['date'] as String, d(r['kwh']))];
    final forecast = [for (final r in (monthEnd?['daily_forecast'] as List?) ?? []) (r['date'] as String, d(r['kwh']))];
    final lastDay = thisMonth.last.$1;
    final month = lastDay.substring(0, 7);
    final monthlyClass = data['monthly_classification'] as Map<String, dynamic>?;
    final usageGroup = data['usage_group'] as Map<String, dynamic>?;

    return RefreshIndicator(
      onRefresh: load,
      child: AppPage(
        title: niceMonth(month),
        description: '$name · ${thisMonth.length} of ${DateTime(int.parse(month.substring(0, 4)), int.parse(month.substring(5)) + 1, 0).day} '
            'days recorded · last reading ${niceDate(lastDay)}',
        actions: [
          OutlinedButton.icon(onPressed: () => widget.open(1), icon: const Icon(Icons.edit_calendar_outlined, size: 18), label: const Text('Readings')),
        ],
        children: [
          for (final note in data['notes'] as List) ...[Notice(text: '$note', tone: Tone.warn), gap],
          if (monthEnd != null && slab != null) ...[
            _headline(bill, monthEnd, slab),
            gap,
            Columns(
              minWidth: 480,
              children: [
                AppCard(
                  title: 'Running total',
                  subtitle: _crossingText(thisMonth, forecast, d(bill['units'])),
                  child: RunningTotalChart(
                    recorded: thisMonth,
                    forecast: forecast,
                    limits: [for (var s = 1; s < tariff.slabs.length; s++) (s, tariff.limit(s)!)],
                  ),
                ),
                AppCard(
                  title: 'Plan the rest of the month',
                  subtitle: 'Choose a daily use for the remaining days and see the bill',
                  child: _Planner(tariff: tariff, monthEnd: monthEnd, nowSlab: d(bill['slab']).toInt(), projectedBill: d(slab['projected_bill'])),
                ),
              ],
            ),
          ] else
            Kpi(label: 'Bill so far', value: rs(bill['total']), caption: '${kwh(bill['units'])} this month'),
          gap,
          Columns(
            minWidth: 480,
            children: [
              AppCard(
                title: 'Monthly usage category',
                subtitle: 'Logistic Regression uses the first seven days',
                child: monthlyClass == null
                    ? const Text('Add complete readings for days 1 to 7 to see whether this month may finish above the UK training median.')
                    : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(monthlyClass['label'] as String, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
                        const SizedBox(height: 6),
                        Text('Model probability: ${((monthlyClass['predicted_high'] == true ? d(monthlyClass['probability_high']) : 1 - d(monthlyClass['probability_high'])) * 100).toStringAsFixed(1)}%'),
                        Text('First-week use: ${kwh(monthlyClass['first_week_kwh'])} · UK training median: ${kwh(monthlyClass['training_median_kwh'])}'),
                      ]),
              ),
              AppCard(
                title: 'Recent usage pattern',
                subtitle: 'K-means group based on 28 complete days',
                child: usageGroup == null
                    ? const Text('Add 28 consecutive daily readings to see the household usage pattern.')
                    : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(usageGroup['label'] as String, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
                        const SizedBox(height: 6),
                        Text('Average use in this period: ${kwh(usageGroup['mean_daily_kwh'])} per day.'),
                        const SizedBox(height: 4),
                        const Text('This describes recent use; it is not a bill or a forecast.'),
                      ]),
              ),
            ],
          ),
          gap,
          Columns(
            minWidth: 480,
            children: [
              AppCard(
                title: 'Calendar',
                subtitle: 'kWh per day · blue = forecast · red = missing',
                action: TextButton(onPressed: () => widget.open(1), child: const Text('Edit days')),
                child: MonthCalendar(
                  month: month,
                  recorded: {for (final day in thisMonth) day.$1: day.$2},
                  forecast: {for (final day in forecast) day.$1: day.$2},
                  lastDay: lastDay,
                ),
              ),
              AppCard(
                title: 'Ways to save',
                subtitle: 'Rules applied to the forecast and your appliances',
                child: Column(
                  children: [for (final tip in data['tips'] as List) _bullet(Icons.lightbulb_outline, AppColors.brand, '$tip')],
                ),
              ),
            ],
          ),
          gap,
          Columns(
            minWidth: 480,
            children: [
              AppCard(title: 'Unusual days', subtitle: 'Days that used far more than the model expected', child: _unusual(data)),
              AppCard(title: 'Daily average', subtitle: 'This household’s recorded use', child: _average(data)),
            ],
          ),
        ],
      ),
    );
  }

  /// The big answer first: the expected bill and what it means for the slab.
  Widget _headline(Map<String, dynamic> bill, Map<String, dynamic> monthEnd, Map<String, dynamic> slab) {
    final nowSlab = d(bill['slab']).toInt();
    final endSlab = d(slab['slab']).toInt();
    final soFar = d(monthEnd['units_so_far']);
    final daysLeft = d(monthEnd['days_in_month']).toInt() - d(monthEnd['day']).toInt();
    final toNext = slab['units_to_next_slab'];
    final limit = tariff.limit(nowSlab);

    final Widget status;
    if (endSlab > nowSlab && limit != null && daysLeft > 0) {
      final allowance = (limit - soFar) / daysLeft;
      final saving = d(slab['projected_bill']) - tariff.bill(limit).total;
      status = Notice(
        tone: Tone.warn,
        icon: Icons.trending_up,
        text: allowance > 0
            ? 'Heading from slab $nowSlab into slab $endSlab. Keep to ${allowance.toStringAsFixed(1)} kWh a day for the last '
                  '$daysLeft days to stay in slab $nowSlab – about ${rs(saving)} less.'
            : 'Heading into slab $endSlab: the slab $nowSlab limit of ${limit.toStringAsFixed(0)} units is already used up.',
      );
    } else if (toNext == null) {
      status = const Notice(tone: Tone.bad, icon: Icons.warning_amber_rounded, text: 'At this rate the month ends in the highest slab.');
    } else if (d(toNext) < 20) {
      status = Notice(
        tone: Tone.warn,
        icon: Icons.warning_amber_rounded,
        text: 'Close to slab ${endSlab + 1}: only ${d(toNext).toStringAsFixed(0)} units of room, then '
            '${rs(slab['next_slab_rate'], decimals: 2)} per unit.',
      );
    } else {
      status = Notice(
        tone: Tone.good,
        icon: Icons.check_circle_outline,
        text: 'On track for slab $endSlab, with ${d(toNext).toStringAsFixed(0)} units of room before slab ${endSlab + 1}.',
      );
    }

    return AppCard(
      child: Columns(
        minWidth: 300,
        spacing: 24,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Estimated bill this month', style: TextStyle(fontSize: 13, color: AppColors.muted, fontWeight: FontWeight.w500)),
              const SizedBox(height: 6),
              Text(rs(slab['projected_bill']), style: const TextStyle(fontSize: 40, fontWeight: FontWeight.w800, color: AppColors.text, height: 1.1)),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text('for about ${kwh(monthEnd['projected_total'])}', style: const TextStyle(color: AppColors.muted)),
                  SlabChip(endSlab, tariff.slabs.length, text: 'Slab $endSlab · ${rs(slab['slab_rate'], decimals: 2)}/unit'),
                ],
              ),
              const SizedBox(height: 14),
              status,
            ],
          ),
          Column(
            children: [
              _figure('Used so far', kwh(soFar), 'day ${monthEnd['day']} of ${monthEnd['days_in_month']}'),
              _figure('Bill so far', rs(bill['total']), 'slab $nowSlab'),
              _figure('Days left', '$daysLeft', 'forecast by ${monthEnd['method']}'),
              _figure('Forecast model', 'UK Linear Regression', 'trained and tested on UK household data'),
            ],
          ),
        ],
      ),
    );
  }

  Widget _figure(String label, String value, String note) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: const TextStyle(fontSize: 13, color: AppColors.muted)),
              Text(note, style: const TextStyle(fontSize: 12, color: AppColors.muted)),
            ],
          ),
        ),
        Text(value, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: AppColors.text)),
      ],
    ),
  );

  String _crossingText(List<(String, double)> recorded, List<(String, double)> forecast, double soFar) {
    final all = [...recorded, ...forecast];
    final nowSlab = tariff.slabOf(soFar);
    final limit = tariff.limit(nowSlab);
    if (limit == null) return 'Units used this month, day by day';
    final date = crossingDate(all, limit);
    if (date == null) return 'Stays under the slab $nowSlab limit of ${limit.toStringAsFixed(0)} units';
    return 'Expected to pass ${limit.toStringAsFixed(0)} units (slab ${nowSlab + 1}) on ${niceDate(date, year: false)}';
  }

  Widget _unusual(Map<String, dynamic> data) {
    final unusual = data['unusual_days'] as List;
    if (unusual.isEmpty) {
      return _bullet(Icons.check_circle_outline, AppColors.success, 'None in the last 30 days: every day stayed close to its forecast.');
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final day in unusual)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(niceDate(day['date'] as String), style: const TextStyle(fontWeight: FontWeight.w600, color: AppColors.text)),
                const SizedBox(height: 4),
                _bar('Used', d(day['actual_kwh']), d(day['actual_kwh']), AppColors.danger),
                _bar('Expected', d(day['predicted_kwh']), d(day['actual_kwh']), AppColors.forecast),
              ],
            ),
          ),
        const Text('Check for an appliance left on or a faulty device on these days.', style: TextStyle(color: AppColors.muted)),
      ],
    );
  }

  Widget _bar(String label, double value, double max, Color color) => Padding(
    padding: const EdgeInsets.only(top: 3),
    child: Row(
      children: [
        SizedBox(width: 70, child: Text(label, style: const TextStyle(fontSize: 12, color: AppColors.muted))),
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(3),
            child: LinearProgressIndicator(value: max == 0 ? 0 : value / max, minHeight: 8, color: color, backgroundColor: AppColors.faint),
          ),
        ),
        SizedBox(width: 80, child: Text(kwh(value), textAlign: TextAlign.right, style: const TextStyle(fontSize: 12))),
      ],
    ),
  );

  Widget _average(Map<String, dynamic> data) {
    final average = d(data['summary']['average_daily_kwh']);
    final top = average > 0 ? average * 1.15 : 1.0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _bar('This home', average, top, AppColors.text),
        const SizedBox(height: 10),
        const Text('Calculated from the readings entered for this household.',
            style: TextStyle(color: AppColors.muted, height: 1.4)),
      ],
    );
  }

  Widget _bullet(IconData icon, Color color, String text) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 18, color: color),
        const SizedBox(width: 10),
        Expanded(child: Text(text, style: const TextStyle(color: AppColors.text, height: 1.45))),
      ],
    ),
  );
}

/// What-if: pick a daily use for the remaining days; the bill is recalculated with the tariff.
class _Planner extends StatefulWidget {
  const _Planner({required this.tariff, required this.monthEnd, required this.nowSlab, required this.projectedBill});

  final Tariff tariff;
  final Map<String, dynamic> monthEnd;
  final int nowSlab;
  final double projectedBill;

  @override
  State<_Planner> createState() => _PlannerState();
}

class _PlannerState extends State<_Planner> {
  double? daily; // null = follow the forecast

  @override
  Widget build(BuildContext context) {
    final soFar = d(widget.monthEnd['units_so_far']);
    final daysLeft = d(widget.monthEnd['days_in_month']).toInt() - d(widget.monthEnd['day']).toInt();
    if (daysLeft == 0) {
      return const Text('The month is fully recorded, so there is nothing left to plan.', style: TextStyle(color: AppColors.muted));
    }
    final forecastDaily = (d(widget.monthEnd['projected_total']) - soFar) / daysLeft;
    final limit = widget.tariff.limit(widget.nowSlab);
    final stayDaily = limit == null ? null : ((limit - soFar) / daysLeft * 10).floor() / 10;
    final max = [forecastDaily * 2, (stayDaily ?? 0) * 1.5, 1.0].reduce((a, b) => a > b ? a : b).ceilToDouble();
    final value = (daily ?? forecastDaily).clamp(0.0, max);
    final total = soFar + value * daysLeft;
    final bill = widget.tariff.bill(total);
    final slab = widget.tariff.slabOf(total);
    final difference = bill.total - widget.projectedBill;
    final presets = [
      ('Forecast', null),
      ('−10%', forecastDaily * 0.9),
      ('−25%', forecastDaily * 0.75),
      if (stayDaily != null && stayDaily > 0 && stayDaily < forecastDaily) ('Stay in slab ${widget.nowSlab}', stayDaily),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Text('Daily use for the last $daysLeft days', style: const TextStyle(color: AppColors.muted)),
            const Spacer(),
            Text('${value.toStringAsFixed(1)} kWh/day', style: const TextStyle(fontWeight: FontWeight.w700, color: AppColors.text)),
          ],
        ),
        Slider(value: value, min: 0, max: max, onChanged: (v) => setState(() => daily = v)),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final (label, target) in presets)
              ChoiceChip(
                label: Text(label),
                selected: target == null ? daily == null : daily != null && (daily! - target).abs() < 0.05,
                onSelected: (_) => setState(() => daily = target),
              ),
          ],
        ),
        const SizedBox(height: 18),
        Columns(
          minWidth: 120,
          spacing: 12,
          children: [
            _result('Month total', kwh(total)),
            _result('Bill', rs(bill.total)),
            _resultWidget('Slab', SlabChip(slab, widget.tariff.slabs.length)),
          ],
        ),
        const SizedBox(height: 14),
        if (difference.abs() >= 1)
          Notice(
            tone: difference < 0 ? Tone.good : Tone.bad,
            icon: difference < 0 ? Icons.savings_outlined : Icons.trending_up,
            text: difference < 0 ? 'Saves about ${rs(-difference)} compared with the forecast.' : 'Costs about ${rs(difference)} more than the forecast.',
          ),
      ],
    );
  }

  Widget _result(String label, String value) => _resultWidget(
    label,
    Text(value, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: AppColors.text)),
  );

  Widget _resultWidget(String label, Widget value) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(color: AppColors.faint, borderRadius: BorderRadius.circular(8)),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(fontSize: 12, color: AppColors.muted)),
        const SizedBox(height: 4),
        value,
      ],
    ),
  );
}
