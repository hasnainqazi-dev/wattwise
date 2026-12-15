import 'package:flutter_test/flutter_test.dart';
import 'package:wattwise_app/widgets.dart';

void main() {
  test('rupees get thousands separators', () {
    expect(rs(1157.35), 'Rs 1,157');
    expect(rs(18309.8, decimals: 2), 'Rs 18,309.80');
    expect(rs(604), 'Rs 604');
  });

  test('JSON numbers become doubles', () {
    expect(d(3), 3.0);
    expect(d(null), 0.0);
    expect(kwh(47.346), '47.3 kWh');
  });
}
