import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

/// Colours of the app: neutral greys, one brand colour (teal) and three status colours.
class AppColors {
  static const background = Color(0xFFF6F7F9);
  static const surface = Colors.white;
  static const border = Color(0xFFE4E7EC);
  static const text = Color(0xFF101828);
  static const muted = Color(0xFF667085);
  static const faint = Color(0xFFF2F4F7);
  static const brand = Color(0xFF0F766E);
  static const brandSoft = Color(0xFFE6F4F2);
  static const forecast = Color(0xFF2E90FA);
  static const success = Color(0xFF067647);
  static const successSoft = Color(0xFFDCFAE6);
  static const warning = Color(0xFFB54708);
  static const warningSoft = Color(0xFFFEF0C7);
  static const danger = Color(0xFFB42318);
  static const dangerSoft = Color(0xFFFEE4E2);
}

ThemeData buildTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: AppColors.brand,
    primary: AppColors.brand,
    surface: AppColors.surface,
    error: AppColors.danger,
  );
  final outline = OutlineInputBorder(
    borderRadius: BorderRadius.circular(8),
    borderSide: const BorderSide(color: AppColors.border),
  );
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: AppColors.background,
    appBarTheme: const AppBarTheme(
      backgroundColor: AppColors.surface,
      foregroundColor: AppColors.text,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
    ),
    inputDecorationTheme: InputDecorationTheme(
      isDense: true,
      filled: true,
      fillColor: AppColors.surface,
      border: outline,
      enabledBorder: outline,
      focusedBorder: outline.copyWith(borderSide: const BorderSide(color: AppColors.brand, width: 1.5)),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(0, 44),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 44),
        side: const BorderSide(color: AppColors.border),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
    ),
    dividerTheme: const DividerThemeData(color: AppColors.border, space: 1),
    tabBarTheme: const TabBarThemeData(
      labelColor: AppColors.brand,
      unselectedLabelColor: AppColors.muted,
      indicatorColor: AppColors.brand,
      dividerColor: AppColors.border,
    ),
  );
}

// ------------------------------------------------------------------ formatting

/// JSON numbers can be int or double; this always gives a double.
double d(Object? value) => (value as num?)?.toDouble() ?? 0;

/// Rupees with thousands separators, for example "Rs 1,157".
String rs(Object? value, {int decimals = 0}) {
  final parts = d(value).toStringAsFixed(decimals).split('.');
  final whole = parts[0].replaceAllMapped(RegExp(r'(\d)(?=(\d{3})+$)'), (m) => '${m[1]},');
  return 'Rs $whole${parts.length > 1 ? '.${parts[1]}' : ''}';
}

String kwh(Object? value) => '${d(value).toStringAsFixed(1)} kWh';

/// "2013-11-15" -> "15 Nov 2013" (or "15 Nov" without the year).
String niceDate(String iso, {bool year = true}) {
  const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  final parts = iso.split('-');
  final text = '${int.parse(parts[2])} ${months[int.parse(parts[1]) - 1]}';
  return year ? '$text ${parts[0]}' : text;
}

/// "2013-11" -> "Nov 2013".
String niceMonth(String iso) {
  const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  return '${months[int.parse(iso.substring(5, 7)) - 1]} ${iso.substring(0, 4)}';
}

/// The row of a results table whose name starts with [name].
List<dynamic> rowOf(Map<String, dynamic> table, String name) =>
    (table['rows'] as List).cast<List<dynamic>>().firstWhere((row) => (row[0] as String).startsWith(name));

// ------------------------------------------------------------------ page layout

/// A page: title, one line saying what the page is for, optional buttons, then the content.
class AppPage extends StatelessWidget {
  const AppPage({super.key, required this.title, required this.description, this.actions = const [], required this.children});

  final String title;
  final String description;
  final List<Widget> actions;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.fromLTRB(20, 24, 20, 48),
    children: [
      Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1200),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.end,
                spacing: 16,
                runSpacing: 12,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(title, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700, color: AppColors.text)),
                      const SizedBox(height: 4),
                      Text(description, style: const TextStyle(fontSize: 14, color: AppColors.muted)),
                    ],
                  ),
                  if (actions.isNotEmpty) Wrap(spacing: 8, runSpacing: 8, children: actions),
                ],
              ),
              const SizedBox(height: 20),
              ...children,
            ],
          ),
        ),
      ),
    ],
  );
}

const gap = SizedBox(height: 16);

/// White card with a thin border and an optional header.
class AppCard extends StatelessWidget {
  const AppCard({super.key, this.title, this.subtitle, this.action, required this.child, this.padding = 20});

  final String? title;
  final String? subtitle;
  final Widget? action;
  final Widget child;
  final double padding;

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: AppColors.border),
    ),
    padding: EdgeInsets.all(padding),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (title != null) ...[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title!, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: AppColors.text)),
                    if (subtitle != null) ...[
                      const SizedBox(height: 2),
                      Text(subtitle!, style: const TextStyle(fontSize: 13, color: AppColors.muted)),
                    ],
                  ],
                ),
              ),
              if (action != null) action!,
            ],
          ),
          const SizedBox(height: 16),
        ],
        child,
      ],
    ),
  );
}

/// Places children in columns on wide screens and under each other on narrow ones.
class Columns extends StatelessWidget {
  const Columns({super.key, required this.children, this.minWidth = 260, this.spacing = 16});

  final List<Widget> children;
  final double minWidth;
  final double spacing;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, size) {
      final perRow = (size.maxWidth / minWidth).floor().clamp(1, children.length);
      final width = (size.maxWidth - spacing * (perRow - 1)) / perRow;
      return Wrap(
        spacing: spacing,
        runSpacing: spacing,
        children: [for (final child in children) SizedBox(width: width, child: child)],
      );
    },
  );
}

enum Tone { neutral, good, warn, bad, info }

Color toneColor(Tone tone) => switch (tone) {
  Tone.neutral => AppColors.text,
  Tone.good => AppColors.success,
  Tone.warn => AppColors.warning,
  Tone.bad => AppColors.danger,
  Tone.info => AppColors.forecast,
};

Color toneSoft(Tone tone) => switch (tone) {
  Tone.neutral => AppColors.faint,
  Tone.good => AppColors.successSoft,
  Tone.warn => AppColors.warningSoft,
  Tone.bad => AppColors.dangerSoft,
  Tone.info => const Color(0xFFEFF8FF),
};

/// A key number: small label, big value, short caption.
class Kpi extends StatelessWidget {
  const Kpi({super.key, required this.label, required this.value, required this.caption, this.tone = Tone.neutral});

  final String label;
  final String value;
  final String caption;
  final Tone tone;

  @override
  Widget build(BuildContext context) => AppCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(fontSize: 13, color: AppColors.muted, fontWeight: FontWeight.w500)),
        const SizedBox(height: 8),
        Text(value, style: TextStyle(fontSize: 26, fontWeight: FontWeight.w700, color: toneColor(tone))),
        const SizedBox(height: 4),
        Text(caption, style: const TextStyle(fontSize: 13, color: AppColors.muted)),
      ],
    ),
  );
}

/// A small coloured label.
class StatusPill extends StatelessWidget {
  const StatusPill(this.text, {super.key, this.tone = Tone.neutral});

  final String text;
  final Tone tone;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
    decoration: BoxDecoration(color: toneSoft(tone), borderRadius: BorderRadius.circular(6)),
    child: Text(text, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: toneColor(tone))),
  );
}

/// A coloured message box, for example a warning.
class Notice extends StatelessWidget {
  const Notice({super.key, required this.text, this.tone = Tone.info, this.icon = Icons.info_outline});

  final String text;
  final Tone tone;
  final IconData icon;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(color: toneSoft(tone), borderRadius: BorderRadius.circular(10)),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 20, color: toneColor(tone)),
        const SizedBox(width: 10),
        Expanded(child: Text(text, style: const TextStyle(color: AppColors.text, height: 1.4))),
      ],
    ),
  );
}

/// Loading, error (with a button) or empty state.
class EmptyState extends StatelessWidget {
  const EmptyState({super.key, required this.text, this.icon = Icons.info_outline, this.onPressed, this.button = 'Try again'});

  final String text;
  final IconData icon;
  final VoidCallback? onPressed;
  final String button;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(40),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 40, color: AppColors.muted),
          const SizedBox(height: 12),
          Text(text, textAlign: TextAlign.center, style: const TextStyle(color: AppColors.text)),
          if (onPressed != null) ...[
            const SizedBox(height: 16),
            FilledButton(onPressed: onPressed, child: Text(button)),
          ],
        ],
      ),
    ),
  );
}

/// One label-value line, for example in a bill breakdown.
class AmountRow extends StatelessWidget {
  const AmountRow(this.label, this.value, {super.key, this.bold = false});

  final String label;
  final String value;
  final bool bold;

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(
      fontSize: bold ? 16 : 14,
      fontWeight: bold ? FontWeight.w700 : FontWeight.w400,
      color: bold ? AppColors.text : AppColors.muted,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          Expanded(child: Text(label, style: style)),
          Text(value, style: style.copyWith(color: AppColors.text)),
        ],
      ),
    );
  }
}

// ------------------------------------------------------------------ tables

/// A plain table. [rows] are lists of cells (strings or numbers).
class SimpleTable extends StatelessWidget {
  const SimpleTable({super.key, required this.columns, required this.rows, this.highlight, this.numeric = true});

  final List<String> columns;
  final List<List<Object?>> rows;
  final String? highlight; // first-cell text of a row to highlight
  final bool numeric; // right-align every column except the first

  /// Builds the table from a server results table; columns in [percent] are shown as %.
  factory SimpleTable.results(Map<String, dynamic> table, {Set<String> percent = const {}, String? highlight}) {
    final columns = List<String>.from(table['columns'] as List);
    columns[0] = columns[0].isEmpty ? 'Model' : columns[0];
    String show(int i, Object? v) {
      if (v is String || v == null) return v as String? ?? '–';
      return percent.contains(columns[i]) ? '${(d(v) * 100).toStringAsFixed(1)}%' : d(v).toStringAsFixed(3);
    }

    return SimpleTable(
      columns: columns,
      rows: [
        for (final row in (table['rows'] as List).cast<List<dynamic>>()) [for (var i = 0; i < row.length; i++) show(i, row[i])],
      ],
      highlight: highlight,
    );
  }

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    child: DataTable(
      headingRowHeight: 40,
      dataRowMinHeight: 40,
      dataRowMaxHeight: 44,
      horizontalMargin: 12,
      columnSpacing: 28,
      headingRowColor: const WidgetStatePropertyAll(AppColors.faint),
      headingTextStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.muted),
      dataTextStyle: const TextStyle(fontSize: 13, color: AppColors.text),
      border: TableBorder(horizontalInside: BorderSide(color: AppColors.border.withValues(alpha: 0.7))),
      columns: [
        for (var i = 0; i < columns.length; i++) DataColumn(label: Text(columns[i]), numeric: numeric && i > 0),
      ],
      rows: [
        for (final row in rows)
          DataRow(
            color: WidgetStatePropertyAll(highlight != null && row[0] == highlight ? AppColors.brandSoft : null),
            cells: [for (final cell in row) DataCell(Text('${cell ?? '–'}'))],
          ),
      ],
    ),
  );
}

// ------------------------------------------------------------------ charts

/// One line of a line chart.
class LineSeries {
  const LineSeries(this.name, this.color, this.values, {this.dashed = false, this.start = 0});

  final String name;
  final Color color;
  final List<double> values;
  final bool dashed;
  final int start; // x position of the first value (to continue another line)
}

const _axis = TextStyle(fontSize: 11, color: AppColors.muted);

FlTitlesData _titles(List<String> labels, int every, double leftWidth) => FlTitlesData(
  topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
  rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
  leftTitles: AxisTitles(
    sideTitles: SideTitles(
      showTitles: true,
      reservedSize: leftWidth,
      getTitlesWidget: (value, meta) {
        if (value == meta.max && value != meta.min) return const SizedBox.shrink();
        return SideTitleWidget(meta: meta, child: Text(meta.formattedValue, style: _axis));
      },
    ),
  ),
  bottomTitles: AxisTitles(
    sideTitles: SideTitles(
      showTitles: true,
      reservedSize: 26,
      interval: 1,
      getTitlesWidget: (value, meta) {
        final i = value.toInt();
        if (value != i || i < 0 || i >= labels.length || i % every != 0) return const SizedBox.shrink();
        return SideTitleWidget(meta: meta, child: Text(labels[i], style: _axis));
      },
    ),
  ),
);

FlGridData _grid() => FlGridData(
  drawVerticalLine: false,
  getDrawingHorizontalLine: (_) => const FlLine(color: AppColors.border, strokeWidth: 1),
);

/// ChartLegend: a coloured mark and a name for each series.
class ChartLegend extends StatelessWidget {
  const ChartLegend(this.items, {super.key});

  final List<(String, Color, bool)> items; // name, colour, dashed

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 18,
    runSpacing: 6,
    children: [
      for (final (name, color, dashed) in items)
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 16,
              height: 3,
              decoration: BoxDecoration(color: dashed ? color.withValues(alpha: 0.5) : color, borderRadius: BorderRadius.circular(2)),
            ),
            const SizedBox(width: 6),
            Text(name, style: const TextStyle(fontSize: 12, color: AppColors.muted)),
          ],
        ),
    ],
  );
}

/// Line chart. All series share the same x labels.
class LineChartView extends StatelessWidget {
  const LineChartView({super.key, required this.series, required this.labels, this.every = 1, this.height = 260, this.unit = ''});

  final List<LineSeries> series;
  final List<String> labels;
  final int every;
  final double height;
  final String unit;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      if (series.length > 1) ...[ChartLegend([for (final s in series) (s.name, s.color, s.dashed)]), const SizedBox(height: 12)],
      SizedBox(
        height: height,
        child: LineChart(
          LineChartData(
            minY: 0,
            gridData: _grid(),
            borderData: FlBorderData(show: false),
            titlesData: _titles(labels, every, 44),
            lineTouchData: LineTouchData(
              touchTooltipData: LineTouchTooltipData(
                getTooltipColor: (spot) => AppColors.text,
                getTooltipItems: (spots) => [
                  for (final spot in spots)
                    LineTooltipItem(
                      '${spot.x.toInt() < labels.length ? labels[spot.x.toInt()] : ''}  ${spot.y.toStringAsFixed(2)} $unit',
                      const TextStyle(color: Colors.white, fontSize: 12),
                    ),
                ],
              ),
            ),
            lineBarsData: [
              for (final s in series)
                LineChartBarData(
                  spots: [for (var i = 0; i < s.values.length; i++) FlSpot((s.start + i).toDouble(), s.values[i])],
                  color: s.color,
                  barWidth: 2,
                  isCurved: true,
                  preventCurveOverShooting: true,
                  dashArray: s.dashed ? [6, 4] : null,
                  dotData: const FlDotData(show: false),
                ),
            ],
          ),
        ),
      ),
    ],
  );
}

/// Bar chart: one bar per value.
class BarChartView extends StatelessWidget {
  const BarChartView({super.key, required this.values, required this.labels, this.colors, this.every = 1, this.height = 240});

  final List<double> values;
  final List<String> labels;
  final List<Color>? colors; // default: brand colour
  final int every;
  final double height;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: height,
    child: BarChart(
      BarChartData(
        gridData: _grid(),
        borderData: FlBorderData(show: false),
        titlesData: _titles(labels, every, 44),
        barTouchData: BarTouchData(
          touchTooltipData: BarTouchTooltipData(
            getTooltipColor: (group) => AppColors.text,
            getTooltipItem: (group, groupIndex, rod, rodIndex) => BarTooltipItem(
              '${labels[group.x]}\n${rod.toY.toStringAsFixed(2)}',
              const TextStyle(color: Colors.white, fontSize: 12),
            ),
          ),
        ),
        barGroups: [
          for (var i = 0; i < values.length; i++)
            BarChartGroupData(
              x: i,
              barRods: [
                BarChartRodData(
                  toY: values[i],
                  color: colors == null ? AppColors.brand : colors![i],
                  width: values.length > 16 ? 8 : 20,
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(3)),
                ),
              ],
            ),
        ],
      ),
    ),
  );
}

// ------------------------------------------------------------------ slabs, calendar and running total

/// One colour per slab, from green (cheapest) through amber to red (most expensive).
Color slabColor(int slab, int slabs) {
  const stops = [Color(0xFF12B76A), Color(0xFFF79009), Color(0xFFD92D20)];
  final t = slabs <= 1 ? 0.0 : (slab - 1) / (slabs - 1);
  return t < 0.5 ? Color.lerp(stops[0], stops[1], t * 2)! : Color.lerp(stops[1], stops[2], (t - 0.5) * 2)!;
}

/// A small label like "Slab 3" in the slab's colour.
class SlabChip extends StatelessWidget {
  const SlabChip(this.slab, this.slabs, {super.key, this.text});

  final int slab;
  final int slabs;
  final String? text;

  @override
  Widget build(BuildContext context) {
    final color = slabColor(slab, slabs);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: color.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(6)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(width: 8, height: 8, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
          const SizedBox(width: 6),
          Text(text ?? 'Slab $slab', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.text)),
        ],
      ),
    );
  }
}

/// A month as a calendar: recorded days show their kWh, forecast days are blue, missing days are red.
class MonthCalendar extends StatelessWidget {
  const MonthCalendar({
    super.key,
    required this.month,
    required this.recorded,
    this.forecast = const {},
    this.onTap,
    this.lastDay,
  });

  final String month; // "YYYY-MM"
  final Map<String, double> recorded; // "YYYY-MM-DD" -> kWh
  final Map<String, double> forecast;
  final void Function(String date)? onTap;
  final String? lastDay; // days after this are "not yet" instead of "missing"

  @override
  Widget build(BuildContext context) {
    final year = int.parse(month.substring(0, 4));
    final number = int.parse(month.substring(5, 7));
    final first = DateTime(year, number, 1);
    final days = DateTime(year, number + 1, 0).day;
    final blanks = first.weekday - 1; // Monday first
    final cells = <Widget>[
      for (final name in const ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'])
        Center(child: Text(name, style: const TextStyle(fontSize: 11, color: AppColors.muted, fontWeight: FontWeight.w600))),
      for (var i = 0; i < blanks; i++) const SizedBox.shrink(),
      for (var day = 1; day <= days; day++) _cell('$month-${day.toString().padLeft(2, '0')}', day),
    ];
    return LayoutBuilder(
      builder: (context, size) => GridView.count(
        crossAxisCount: 7,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        mainAxisSpacing: 4,
        crossAxisSpacing: 4,
        childAspectRatio: size.maxWidth / 7 < 70 ? 0.9 : 1.35,
        children: cells,
      ),
    );
  }

  Widget _cell(String date, int day) {
    final value = recorded[date];
    final predicted = forecast[date];
    final missing = value == null && predicted == null && (lastDay == null || date.compareTo(lastDay!) <= 0);
    final Color fill;
    final Color border;
    if (value != null) {
      fill = AppColors.surface;
      border = AppColors.border;
    } else if (predicted != null) {
      fill = const Color(0xFFEFF8FF);
      border = const Color(0xFFB2DDFF);
    } else if (missing) {
      fill = AppColors.dangerSoft;
      border = const Color(0xFFFECDCA);
    } else {
      fill = AppColors.faint;
      border = AppColors.faint;
    }
    final text = value != null
        ? value.toStringAsFixed(1)
        : predicted != null
        ? predicted.toStringAsFixed(1)
        : (missing ? 'missing' : '');
    return InkWell(
      onTap: onTap == null ? null : () => onTap!(date),
      borderRadius: BorderRadius.circular(6),
      child: Container(
        padding: const EdgeInsets.all(5),
        decoration: BoxDecoration(color: fill, borderRadius: BorderRadius.circular(6), border: Border.all(color: border)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('$day', style: const TextStyle(fontSize: 11, color: AppColors.muted)),
            const Spacer(),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                text,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  fontStyle: predicted != null ? FontStyle.italic : FontStyle.normal,
                  color: value != null ? AppColors.text : (predicted != null ? AppColors.forecast : AppColors.danger),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Running total of the month: recorded (solid) then forecast (dashed), with the slab limits as lines.
class RunningTotalChart extends StatelessWidget {
  const RunningTotalChart({super.key, required this.recorded, required this.forecast, required this.limits, this.height = 280});

  final List<(String, double)> recorded; // (date, kWh) in date order
  final List<(String, double)> forecast;
  final List<(int, double)> limits; // (slab, upper limit) of every slab with a limit
  final double height;

  @override
  Widget build(BuildContext context) {
    final labels = [for (final day in [...recorded, ...forecast]) niceDate(day.$1, year: false)];
    final totals = <double>[];
    var sum = 0.0;
    for (final day in [...recorded, ...forecast]) {
      sum += day.$2;
      totals.add(sum);
    }
    final top = totals.isEmpty ? 100.0 : totals.last;
    final shown = [for (final limit in limits) if (limit.$2 <= top * 1.25) limit];
    final maxY = [top, for (final l in shown) l.$2].reduce((a, b) => a > b ? a : b) * 1.12;
    final split = recorded.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ChartLegend([('Recorded', AppColors.brand, false), ('Forecast', AppColors.forecast, true), ('Slab limit', AppColors.muted, true)]),
        const SizedBox(height: 12),
        SizedBox(
          height: height,
          child: LineChart(
            LineChartData(
              minY: 0,
              maxY: maxY,
              gridData: _grid(),
              borderData: FlBorderData(show: false),
              titlesData: _titles(labels, labels.length > 20 ? 5 : 3, 44),
              lineTouchData: LineTouchData(
                touchTooltipData: LineTouchTooltipData(
                  getTooltipColor: (spot) => AppColors.text,
                  getTooltipItems: (spots) => [
                    for (final spot in spots)
                      LineTooltipItem(
                        '${labels[spot.x.toInt()]}  ${spot.y.toStringAsFixed(1)} kWh so far',
                        const TextStyle(color: Colors.white, fontSize: 12),
                      ),
                  ],
                ),
              ),
              extraLinesData: ExtraLinesData(
                horizontalLines: [
                  for (final limit in shown)
                    HorizontalLine(
                      y: limit.$2,
                      color: slabColor(limit.$1 + 1, limits.length + 1).withValues(alpha: 0.7),
                      strokeWidth: 1,
                      dashArray: [4, 4],
                      label: HorizontalLineLabel(
                        show: true,
                        alignment: Alignment.topLeft,
                        style: const TextStyle(fontSize: 10, color: AppColors.muted),
                        labelResolver: (line) => 'slab ${limit.$1 + 1} from ${limit.$2.toStringAsFixed(0)}',
                      ),
                    ),
                ],
              ),
              lineBarsData: [
                LineChartBarData(
                  spots: [for (var i = 0; i < split; i++) FlSpot(i.toDouble(), totals[i])],
                  color: AppColors.brand,
                  barWidth: 2.5,
                  dotData: const FlDotData(show: false),
                  belowBarData: BarAreaData(show: true, color: AppColors.brand.withValues(alpha: 0.08)),
                ),
                if (forecast.isNotEmpty)
                  LineChartBarData(
                    spots: [for (var i = split - 1; i < totals.length; i++) if (i >= 0) FlSpot(i.toDouble(), totals[i])],
                    color: AppColors.forecast,
                    barWidth: 2.5,
                    dashArray: [6, 4],
                    dotData: const FlDotData(show: false),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// The first date on which a running total goes above [limit], or null.
String? crossingDate(List<(String, double)> days, double limit) {
  var sum = 0.0;
  for (final day in days) {
    sum += day.$2;
    if (sum > limit) return day.$1;
  }
  return null;
}
