import 'package:semob_api/apoio.dart';
import 'package:test/test.dart';

void main() {
  group('diaDe e isoDe', () {
    test('lê AAAA-MM-DD como data UTC', () {
      expect(diaDe('2026-09-15'), DateTime.utc(2026, 9, 15));
    });

    test('rejeita formatos inválidos', () {
      expect(diaDe(null), isNull);
      expect(diaDe('15/09/2026'), isNull);
      expect(diaDe('2026-9-5'), isNull);
      expect(diaDe(''), isNull);
    });

    test('isoDe devolve AAAA-MM-DD com zeros à esquerda', () {
      expect(isoDe(DateTime.utc(2026, 9, 5)), '2026-09-05');
    });
  });

  group('numDe e soma', () {
    test('numDe converte números e devolve 0 para o resto', () {
      expect(numDe(5), 5.0);
      expect(numDe(2.5), 2.5);
      expect(numDe('x'), 0.0);
      expect(numDe(null), 0.0);
    });

    test('soma ignora valores ausentes ou não numéricos', () {
      final l = <Map<String, dynamic>>[
        {'v': 1},
        {'v': 2.5},
        {'v': 'x'},
        {},
      ];
      expect(soma(l, 'v'), 3.5);
    });

    test('soma de lista vazia é zero', () {
      expect(soma(<Map<String, dynamic>>[], 'v'), 0.0);
    });
  });

  group('variacao (comparação com o período anterior)', () {
    test('calcula o percentual de aumento e de queda', () {
      expect(variacao(110, 100), closeTo(10.0, 1e-9));
      expect(variacao(50, 100), closeTo(-50.0, 1e-9));
    });

    test('sem base de comparação, fica indisponível (nulo)', () {
      expect(variacao(5, 0), isNull);
      expect(variacao(5, -1), isNull);
    });
  });

  group('Periodo', () {
    test('conta os dias incluindo as duas pontas', () {
      final p = Periodo(DateTime.utc(2026, 9, 8), DateTime.utc(2026, 9, 14));
      expect(p.dias, 7);
    });

    test('período anterior tem o mesmo tamanho e termina na véspera', () {
      final p = Periodo(DateTime.utc(2026, 9, 8), DateTime.utc(2026, 9, 14));
      expect(p.antAte, DateTime.utc(2026, 9, 7));
      expect(p.antDe, DateTime.utc(2026, 9, 1));
    });

    test('período de um único dia', () {
      final p = Periodo(DateTime.utc(2026, 9, 8), DateTime.utc(2026, 9, 8));
      expect(p.dias, 1);
      expect(p.antDe, p.antAte);
    });
  });

  group('nomeDaLinha', () {
    test('corta a partir de SENTIDO', () {
      expect(nomeDaLinha('LINHA 01 SENTIDO BAIRRO'), 'LINHA 01');
      expect(nomeDaLinha('linha 01 sentido centro'), 'linha 01');
    });

    test('sem SENTIDO devolve o texto; vazio ou nulo devolve vazio', () {
      expect(nomeDaLinha('Circular'), 'Circular');
      expect(nomeDaLinha(''), '');
      expect(nomeDaLinha(null), '');
    });
  });
}
