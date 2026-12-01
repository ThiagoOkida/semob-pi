import 'package:flutter_test/flutter_test.dart';
import 'package:semob_painel/core/format.dart';

void main() {
  group('fmtInt (inteiro com ponto de milhar)', () {
    test('formata milhares', () {
      expect(fmtInt(0), '0');
      expect(fmtInt(999), '999');
      expect(fmtInt(1000), '1.000');
      expect(fmtInt(236165), '236.165');
    });

    test('formata negativos e arredonda', () {
      expect(fmtInt(-43780), '-43.780');
      expect(fmtInt(1234.6), '1.235');
    });
  });

  group('fmtDec (decimal com vírgula)', () {
    test('usa vírgula decimal e ponto de milhar', () {
      expect(fmtDec(261886.8), '261.886,8');
      expect(fmtDec(7.48, 2), '7,48');
    });

    test('negativos', () {
      expect(fmtDec(-1234.5), '-1.234,5');
    });

    test('sem casas decimais', () {
      expect(fmtDec(1234.4, 0), '1.234');
    });
  });

  group('datas', () {
    test('two completa com zero', () {
      expect(two(5), '05');
      expect(two(12), '12');
    });

    test('fmtDay e fmtDate', () {
      final d = DateTime(2026, 9, 5);
      expect(fmtDay(d), '05/09');
      expect(fmtDate(d), '05/09/2026');
    });
  });
}
