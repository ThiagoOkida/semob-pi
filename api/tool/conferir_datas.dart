import 'dart:convert';
import 'dart:io';

Future<Map<String, dynamic>?> pegar(HttpClient c, String url, String token) async {
  final r = await c.openUrl('GET', Uri.parse(url));
  r.headers.set('authorization', 'Bearer $token');
  final res = await r.close();
  final txt = await res.transform(utf8.decoder).join();
  if (res.statusCode != 200) {
    stdout.writeln('  ! $url -> ${res.statusCode}');
    return null;
  }
  return (jsonDecode(txt) as Map).cast<String, dynamic>();
}

String n(Object? v, [int d = 0]) => v is num ? v.toStringAsFixed(d) : '-';
Object? kpi(Map<String, dynamic> j, String k) {
  final v = (j['kpis'] as Map?)?[k];
  return v is Map ? v['valor'] : v;
}

Future<void> main() async {
  const base = 'http://127.0.0.1:8080';
  final c = HttpClient();
  stdout.write('E-mail: ');
  final email = (stdin.readLineSync() ?? '').trim();
  stdout.write('Senha (não aparece): ');
  stdin.echoMode = false;
  final senha = stdin.readLineSync() ?? '';
  stdin.echoMode = true;
  stdout.writeln();

  final r = await c.openUrl('POST', Uri.parse('$base/auth/login'));
  r.headers.contentType = ContentType.json;
  r.write(jsonEncode({'email': email, 'senha': senha}));
  final res = await r.close();
  final txt = await res.transform(utf8.decoder).join();
  if (res.statusCode != 200) {
    stdout.writeln('Login falhou (${res.statusCode})');
    exit(1);
  }
  final token = (jsonDecode(txt) as Map)['token'] as String;

  stdout.writeln('VISÃO GERAL (14 dias)');
  stdout.writeln('ate        | de         | kmProd   | progr | real  | pagantes | gratuid. | total');
  for (final a in ['2026-09-14', '2026-09-05', '2026-08-31', '2026-08-20', '2026-08-03', '2026-07-31', '2026-07-20', '2026-07-10']) {
    final j = await pegar(c, '$base/indicadores/visao-geral?ate=$a', token);
    if (j == null) continue;
    final vg = (j['kpis'] as Map)['viagensRealizadas'] as Map;
    stdout.writeln('$a | ${(j['periodo'] as Map)['de']} | ${n(kpi(j, 'kmProdutivo'), 1).padLeft(8)} | '
        '${n(vg['programadas']).padLeft(5)} | ${n(vg['valor']).padLeft(5)} | ${n(kpi(j, 'passageirosPagantes')).padLeft(8)} | '
        '${n(kpi(j, 'gratuidades')).padLeft(8)} | ${n(kpi(j, 'totalPassageiros')).padLeft(8)}');
  }

  stdout.writeln('\nDEMANDA (42 dias)');
  stdout.writeln('ate        | de         | total    | pagantes | gratuid.');
  for (final a in ['2026-09-14', '2026-09-05', '2026-08-20', '2026-07-31']) {
    final j = await pegar(c, '$base/indicadores/demanda?ate=$a', token);
    if (j == null) continue;
    stdout.writeln('$a | ${(j['periodo'] as Map)['de']} | ${n(kpi(j, 'total')).padLeft(8)} | '
        '${n(kpi(j, 'pagantes')).padLeft(8)} | ${n(kpi(j, 'gratuidades')).padLeft(8)}');
  }

  stdout.writeln('\nQUILOMETRAGEM (31 dias)');
  stdout.writeln('ate        | de         | kmProd   | viagens');
  for (final a in ['2026-09-14', '2026-09-05', '2026-08-20', '2026-07-31']) {
    final j = await pegar(c, '$base/indicadores/quilometragem?ate=$a', token);
    if (j == null) continue;
    stdout.writeln('$a | ${(j['periodo'] as Map)['de']} | ${n(kpi(j, 'kmProdutivo'), 1).padLeft(8)} | ${n(kpi(j, 'viagensRealizadas')).padLeft(7)}');
  }
  c.close();
}