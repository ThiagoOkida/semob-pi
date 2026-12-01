import 'dart:convert';
import 'dart:typed_data';

import 'package:semob_api/relatorio.dart';
import 'package:test/test.dart';

Uint8List _html(String s) => Uint8List.fromList(latin1.encode(s));

void main() {
  group('numBR (número no formato brasileiro)', () {
    test('converte milhar e decimal', () {
      expect(numBR('1.234,56'), 1234.56);
      expect(numBR('261.886,8'), 261886.8);
      expect(numBR('12,5'), 12.5);
    });

    test('ignora espaços e aceita negativo', () {
      expect(numBR(' 43.780 '), 43780);
      expect(numBR('-5,5'), -5.5);
    });

    test('valores vazios ou inválidos viram nulo', () {
      expect(numBR(null), isNull);
      expect(numBR(''), isNull);
      expect(numBR('-'), isNull);
      expect(numBR('abc'), isNull);
    });
  });

  group('datas dos relatórios', () {
    test('dataBR lê dd/mm/aaaa em UTC', () {
      expect(dataBR('15/09/2026'), DateTime.utc(2026, 9, 15));
    });

    test('dataBR rejeita outros formatos', () {
      expect(dataBR('2026-09-15'), isNull);
      expect(dataBR('15/9/2026'), isNull);
      expect(dataBR(null), isNull);
    });

    test('dataHora soma 3 horas (ajuste de fuso do relatório)', () {
      expect(dataHora('2026-09-15 08:30:00'), DateTime.utc(2026, 9, 15, 11, 30, 0));
    });

    test('dataHora rejeita formato inválido', () {
      expect(dataHora('15/09/2026'), isNull);
      expect(dataHora(null), isNull);
    });
  });

  group('lerLinhas (tabelas HTML)', () {
    const html = '''
<html><body><h1>Mensal - Agosto 2026</h1>
<table>
<tr><th>Data</th><th>Catraca</th><th>Antecipados</th></tr>
<tr><td>01/08/2026</td><td>1.000</td><td>200</td></tr>
<tr><td>02/08/2026</td><td>900</td><td>&nbsp;</td></tr>
<tr><td>Fim &amp; Cia</td><td></td><td></td></tr>
<tr><td>&nbsp;</td><td></td></tr>
</table></body></html>
''';

    test('extrai o título do relatório', () {
      expect(lerLinhas(_html(html)).titulo, 'Agosto 2026');
    });

    test('extrai cabeçalho e linhas, e descarta linhas totalmente vazias', () {
      final l = lerLinhas(_html(html)).linhas;
      expect(l.length, 4);
      expect(l[0], ['Data', 'Catraca', 'Antecipados']);
      expect(l[1], ['01/08/2026', '1.000', '200']);
    });

    test('célula só com &nbsp; vira texto vazio', () {
      final l = lerLinhas(_html(html)).linhas;
      expect(l[2], ['02/08/2026', '900', '']);
    });

    test('decodifica entidades HTML', () {
      final l = lerLinhas(_html(html)).linhas;
      expect(l[3][0], 'Fim & Cia');
    });

    test('arquivo sem tabela gera lista vazia', () {
      final r = lerLinhas(_html('<html><body>nada</body></html>'));
      expect(r.linhas, isEmpty);
      expect(r.titulo, '');
    });
  });

  group('detectar (tipo de cada tabela)', () {
    test('separa as tabelas concatenadas e define início e fim de cada uma', () {
      final linhas = <List<String>>[
        ['Data', 'nrVeiculos', 'nrMaxVeicFx', 'x'],
        ['01/09/2026', '10', '12', 'a'],
        ['02/09/2026', '11', '12', 'a'],
        ['Data', 'Linha', 'kmTotal', 'nrViagens'],
        ['01/09/2026', '01', '100,5', '20'],
      ];
      final segs = detectar(linhas, 'Mensal');
      expect(segs.length, 2);
      expect(segs[0].tipo, 'resumo_diario');
      expect(segs[0].inicio, 1);
      expect(segs[0].fim, 3);
      expect(segs[1].tipo, 'linhas_diario');
      expect(segs[1].inicio, 4);
      expect(segs[1].fim, 5);
    });

    test('reconhece a tabela de passageiros', () {
      final segs = detectar([
        ['Catraca', 'Antecipados', 'Gratuidades'],
        ['1', '2', '3'],
      ], 'Mensal');
      expect(segs.single.tipo, 'passageiros');
    });

    test('tabela desconhecida é ignorada', () {
      expect(detectar([['foo', 'bar'], ['1', '2']], 'Mensal'), isEmpty);
    });

    test('ocorrências: o título define se foi não realizada, não terminada ou não iniciada', () {
      final cab = <List<String>>[
        ['Data', 'Motorista', 'statusSaida'],
      ];
      expect(detectar(cab, 'Viagens nao realizadas').single.sub, 'nao_realizada');
      expect(detectar(cab, 'Viagens nao terminadas').single.sub, 'nao_terminada');
      expect(detectar(cab, 'Viagens nao iniciadas').single.sub, 'nao_iniciada');
      expect(detectar(cab, 'Outro titulo').single.sub, isNull);
    });
  });
}
