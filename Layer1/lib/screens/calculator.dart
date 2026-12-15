import 'package:flutter/material.dart';

import '../tariff.dart';
import '../widgets.dart';

/// Bill calculator: type or slide a number of units and see the slab bill step by step.
class CalculatorScreen extends StatefulWidget {
  const CalculatorScreen({super.key, required this.project});

  final Map<String, dynamic> project;

  @override
  State<CalculatorScreen> createState() => _CalculatorScreenState();
}

class _CalculatorScreenState extends State<CalculatorScreen> {
  late final tariff = Tariff(widget.project['tariff'] as Map<String, dynamic>);
  final field = TextEditingController(text: '250');
  double units = 250;

  @override
  void dispose() {
    field.dispose();
    super.dispose();
  }

  void setUnits(double value, {bool fromField = false}) {
    setState(() => units = value.clamp(0, 5000).toDouble());
    if (!fromField) field.text = units.toStringAsFixed(0);
  }

  @override
  Widget build(BuildContext context) {
    final bill = tariff.bill(units);
    final slab = tariff.slabOf(units);
    final perSlab = tariff.unitsPerSlab(units);
    final to = tariff.slabs[slab - 1]['to'] as num?;
    final nextUnitRate = (to != null && units >= to) ? tariff.rate(slab + 1) : tariff.rate(slab);
    final tenMore = tariff.bill(units + 10).total - bill.total;

    return AppPage(
      title: 'Bill calculator',
      description: 'Each slab\'s units are charged at that slab\'s rate, then a fixed charge and tax are added.',
      children: [
        Columns(
          minWidth: 460,
          children: [
            AppCard(
              title: 'Units used in the month',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    controller: field,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(labelText: 'Units (kWh)', suffixText: 'kWh'),
                    onChanged: (text) {
                      final value = double.tryParse(text);
                      if (value != null) setUnits(value, fromField: true);
                    },
                  ),
                  const SizedBox(height: 8),
                  Slider(value: units.clamp(0, 1000).toDouble(), min: 0, max: 1000, divisions: 200, onChanged: setUnits),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final preset in [100, 200, 300, 500, 700])
                        ActionChip(label: Text('$preset units'), onPressed: () => setUnits(preset.toDouble())),
                    ],
                  ),
                  const SizedBox(height: 20),
                  Columns(
                    minWidth: 140,
                    spacing: 12,
                    children: [
                      _figure('Slab', '$slab', slab >= 4 ? Tone.warn : Tone.good),
                      _figure('Next unit costs', rs(nextUnitRate, decimals: 2), Tone.neutral),
                      _figure('10 more units add', rs(tenMore), Tone.bad),
                    ],
                  ),
                ],
              ),
            ),
            AppCard(
              title: 'Bill breakdown',
              child: Column(
                children: [
                  for (var i = 0; i < perSlab.length; i++)
                    if (perSlab[i] > 0)
                      AmountRow(
                        'Slab ${i + 1}   ${perSlab[i].toStringAsFixed(1)} × ${rs(tariff.rate(i + 1), decimals: 2)}',
                        rs(perSlab[i] * tariff.rate(i + 1), decimals: 2),
                      ),
                  const SizedBox(height: 6),
                  const Divider(),
                  const SizedBox(height: 6),
                  AmountRow('Energy charge', rs(bill.energy, decimals: 2)),
                  AmountRow('Fixed charge', rs(tariff.fixedCharge, decimals: 2)),
                  AmountRow('Tax (${tariff.taxPercent.toStringAsFixed(0)}%)', rs(bill.tax, decimals: 2)),
                  const SizedBox(height: 6),
                  const Divider(),
                  const SizedBox(height: 6),
                  AmountRow('Total', rs(bill.total, decimals: 2), bold: true),
                ],
              ),
            ),
          ],
        ),
        gap,
        AppCard(
          title: 'Tariff',
          subtitle: 'Illustrative rates for the demo. Confirm your utility tariff for accurate bill estimates.',
          child: SimpleTable(
            columns: const ['Slab', 'Units', 'Rate per unit', 'Your units here', 'Charge'],
            highlight: 'Slab $slab',
            rows: [
              for (var i = 0; i < tariff.slabs.length; i++)
                [
                  'Slab ${i + 1}',
                  '${tariff.slabs[i]['from']}–${tariff.slabs[i]['to'] ?? 'above'}',
                  rs(tariff.rate(i + 1), decimals: 2),
                  perSlab[i] > 0 ? perSlab[i].toStringAsFixed(1) : '–',
                  perSlab[i] > 0 ? rs(perSlab[i] * tariff.rate(i + 1), decimals: 2) : '–',
                ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _figure(String label, String value, Tone tone) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(color: AppColors.faint, borderRadius: BorderRadius.circular(8)),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(fontSize: 12, color: AppColors.muted)),
        const SizedBox(height: 4),
        Text(value, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: toneColor(tone))),
      ],
    ),
  );
}
