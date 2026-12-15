/// Client-side slab billing for instant updates in the calculator and planner.
class Tariff {
  Tariff(Map<String, dynamic> json)
    : slabs = List<Map<String, dynamic>>.from(json['slabs'] as List),
      fixedCharge = (json['fixed_charge'] as num).toDouble(),
      taxPercent = (json['tax_percent'] as num).toDouble();

  final List<Map<String, dynamic>> slabs;
  final double fixedCharge;
  final double taxPercent;

  /// Slab number of a monthly total (100 units is slab 1, 100.5 is slab 2).
  int slabOf(double units) {
    for (var i = 0; i < slabs.length; i++) {
      final to = slabs[i]['to'];
      if (to == null || units <= (to as num)) return i + 1;
    }
    return slabs.length;
  }

  /// Units charged in each slab, slab by slab.
  List<double> unitsPerSlab(double units) {
    var remaining = units;
    return [
      for (final slab in slabs)
        () {
          final to = slab['to'];
          final size = to == null ? double.infinity : (to as num) - (slab['from'] as num) + 1;
          final used = remaining < size ? remaining : size.toDouble();
          remaining -= used;
          return used < 0 ? 0.0 : used;
        }(),
    ];
  }

  /// Energy charge, fixed charge, tax and total, rounded like the Python version.
  ({double energy, double tax, double total}) bill(double units) {
    final perSlab = unitsPerSlab(units);
    var energy = 0.0;
    for (var i = 0; i < slabs.length; i++) {
      energy += _round(perSlab[i] * (slabs[i]['rate'] as num));
    }
    energy = _round(energy);
    final tax = _round((energy + fixedCharge) * taxPercent / 100);
    return (energy: energy, tax: tax, total: _round(energy + fixedCharge + tax));
  }

  double rate(int slab) => (slabs[slab - 1]['rate'] as num).toDouble();

  /// Upper limit of a slab in units, or null for the last (open) slab.
  double? limit(int slab) => (slabs[slab - 1]['to'] as num?)?.toDouble();

  static double _round(double value) => (value * 100).roundToDouble() / 100;
}
