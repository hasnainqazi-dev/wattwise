import 'package:flutter/material.dart';

import '../api.dart';
import '../main.dart';
import '../widgets.dart';

/// Readings: a calendar per month. Tap a day to add, change or delete its kWh, or paste many days at once.
class ReadingsScreen extends StatefulWidget {
  const ReadingsScreen({super.key, required this.app});

  final AppState app;

  @override
  State<ReadingsScreen> createState() => _ReadingsScreenState();
}

class _ReadingsScreenState extends State<ReadingsScreen> {
  final paste = TextEditingController();
  Map<String, double>? readings; // date -> kWh
  String? error;
  String? month; // "YYYY-MM" shown in the calendar

  String get url => '/households/${widget.app.householdId}/readings';
  String get today => DateTime.now().toIso8601String().substring(0, 10);

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void dispose() {
    paste.dispose();
    super.dispose();
  }

  Future<void> load() async {
    try {
      final result = await widget.app.api.get(url) as List;
      if (!mounted) return;
      setState(() {
        readings = {for (final r in result) r['date'] as String: d(r['kwh'])};
        month ??= readings!.isEmpty ? today.substring(0, 7) : readings!.keys.reduce((a, b) => a.compareTo(b) > 0 ? a : b).substring(0, 7);
        error = null;
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => error = e.message);
    }
  }

  void _show(String text) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  void _move(int months) {
    final m = DateTime(int.parse(month!.substring(0, 4)), int.parse(month!.substring(5)) + months);
    setState(() => month = '${m.year}-${m.month.toString().padLeft(2, '0')}');
  }

  /// Dialog to set or delete one day.
  Future<void> editDay(String date) async {
    if (date.compareTo(today) > 0) {
      _show('${niceDate(date)} is in the future.');
      return;
    }
    final current = readings![date];
    final field = TextEditingController(text: current?.toString() ?? '');
    final action = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(niceDate(date)),
        content: SizedBox(
          width: 360,
          child: TextField(
            controller: field,
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(labelText: 'kWh used on this day', suffixText: 'kWh'),
            onSubmitted: (_) => Navigator.pop(context, 'save'),
          ),
        ),
        actions: [
          if (current != null)
            TextButton(
              onPressed: () => Navigator.pop(context, 'delete'),
              style: TextButton.styleFrom(foregroundColor: AppColors.danger),
              child: const Text('Delete'),
            ),
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(context, 'save'), child: const Text('Save')),
        ],
      ),
    );
    final text = field.text.trim();
    try {
      if (action == 'delete') {
        await widget.app.api.delete('$url/$date');
        _show('Deleted the reading for ${niceDate(date)}.');
      } else if (action == 'save') {
        final value = double.tryParse(text);
        if (value == null || value < 0) {
          _show('Enter a number of kWh, for example 9.5.');
          return;
        }
        await widget.app.api.post(url, {'date': date, 'kwh': value});
        _show('Saved ${value.toStringAsFixed(1)} kWh for ${niceDate(date)}.');
      } else {
        return;
      }
      await load();
    } on ApiException catch (e) {
      _show(e.message);
    }
  }

  /// Lines like "2024-11-01 9.5" (also with a comma or tab). Returns the good lines and the line numbers with problems.
  (List<Map<String, Object>>, List<int>) _parse(String text) {
    final good = <Map<String, Object>>[];
    final bad = <int>[];
    final lines = text.split('\n');
    for (var i = 0; i < lines.length; i++) {
      final line = lines[i].trim();
      if (line.isEmpty) continue;
      final parts = line.split(RegExp(r'[\s,;]+'));
      final date = parts.isNotEmpty ? DateTime.tryParse(parts[0]) : null;
      final kwh = parts.length > 1 ? double.tryParse(parts[1]) : null;
      if (date == null || kwh == null || kwh < 0 || parts[0].length != 10) {
        bad.add(i + 1);
      } else {
        good.add({'date': parts[0], 'kwh': kwh});
      }
    }
    return (good, bad);
  }

  Future<void> importPasted() async {
    final (good, bad) = _parse(paste.text);
    if (good.isEmpty || bad.isNotEmpty) return;
    try {
      await widget.app.api.post(url, good);
      paste.clear();
      _show('Saved ${good.length} days.');
      await load();
    } on ApiException catch (e) {
      _show(e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (error != null) return EmptyState(text: error!, icon: Icons.cloud_off, onPressed: load);
    final readings = this.readings;
    final month = this.month;
    if (readings == null || month == null) return const Center(child: CircularProgressIndicator());

    final Map<String, double> inMonth = {for (final e in readings.entries) if (e.key.startsWith(month)) e.key: e.value};
    final lastDay = month == today.substring(0, 7) ? today : '$month-31';
    final daysInMonth = DateTime(int.parse(month.substring(0, 4)), int.parse(month.substring(5)) + 1, 0).day;
    final firstReading = readings.isEmpty ? null : readings.keys.reduce((a, b) => a.compareTo(b) < 0 ? a : b);
    final missing = [
      for (var day = 1; day <= daysInMonth; day++)
        if (!inMonth.containsKey('$month-${day.toString().padLeft(2, '0')}') &&
            '$month-${day.toString().padLeft(2, '0')}'.compareTo(lastDay) <= 0 &&
            firstReading != null &&
            '$month-${day.toString().padLeft(2, '0')}'.compareTo(firstReading) >= 0)
          day,
    ];
    final (good, bad) = _parse(paste.text);

    return AppPage(
      title: 'Readings',
      description: 'Tap a day to add, change or delete its kWh. The forecast needs every day from the 1st of the month.',
      children: [
        Columns(
          minWidth: 480,
          children: [
            AppCard(
              title: niceMonth(month),
              subtitle: '${inMonth.length} of $daysInMonth days recorded',
              action: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(tooltip: 'Previous month', icon: const Icon(Icons.chevron_left), onPressed: () => _move(-1)),
                  IconButton(
                    tooltip: 'Next month',
                    icon: const Icon(Icons.chevron_right),
                    onPressed: month.compareTo(today.substring(0, 7)) >= 0 ? null : () => _move(1),
                  ),
                ],
              ),
              child: MonthCalendar(month: month, recorded: inMonth, onTap: editDay, lastDay: lastDay),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AppCard(
                  title: 'This month',
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      AmountRow('Days recorded', '${inMonth.length}'),
                      AmountRow('Units recorded', kwh(inMonth.values.fold<double>(0.0, (a, b) => a + b))),
                      AmountRow(
                        'Average per day',
                        inMonth.isEmpty ? '–' : kwh(inMonth.values.fold<double>(0.0, (a, b) => a + b) / inMonth.length),
                      ),
                      const SizedBox(height: 10),
                      if (missing.isNotEmpty)
                        Notice(
                          tone: Tone.warn,
                          icon: Icons.warning_amber_rounded,
                          text: '${missing.length} day(s) without a reading: ${missing.take(8).join(', ')}'
                              '${missing.length > 8 ? '…' : ''}. Tap them in the calendar to add them.',
                        )
                      else
                        const Notice(tone: Tone.good, icon: Icons.check_circle_outline, text: 'No missing days.'),
                    ],
                  ),
                ),
                gap,
                AppCard(
                  title: 'Paste many days',
                  subtitle: 'One day per line: date and kWh, for example 2024-11-01 9.5',
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      TextField(
                        controller: paste,
                        minLines: 4,
                        maxLines: 8,
                        onChanged: (_) => setState(() {}),
                        style: const TextStyle(fontFamily: 'monospace', fontSize: 13),
                        decoration: const InputDecoration(hintText: '2024-11-01 9.5\n2024-11-02 10.2'),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              bad.isNotEmpty
                                  ? 'Check line(s) ${bad.take(6).join(', ')}: they need a date (YYYY-MM-DD) and a number.'
                                  : good.isEmpty
                                  ? 'Nothing to import yet.'
                                  : '${good.length} day(s) ready. Existing days are replaced.',
                              style: TextStyle(color: bad.isNotEmpty ? AppColors.danger : AppColors.muted, fontSize: 13),
                            ),
                          ),
                          const SizedBox(width: 12),
                          FilledButton(
                            onPressed: good.isEmpty || bad.isNotEmpty ? null : importPasted,
                            child: Text(good.isEmpty ? 'Import' : 'Import ${good.length}'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      ],
    );
  }
}
