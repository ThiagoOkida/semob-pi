// Testa as rotas da API com um login real. Uso (com a API ligada):  dart run tool/testar.dart
// A senha é digitada sem aparecer na tela. O resumo não mostra dados pessoais.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

Future<({int status, Object? corpo})> pedir(HttpClient c, String metodo, String url,
    {String? token, Object? corpo}) async {
  final r = await c.openUrl(metodo, Uri.parse(url));
  if (token != null) r.headers.set('authorization', 'Bearer $token');
  if (corpo != null) {
    r.headers.contentType = ContentType.json;
    r.write(jsonEncode(corpo));
  }
  final res = await r.close();
  final txt = await res.transform(utf8.decoder).join();
  Object? j;
  try {
    j = jsonDecode(txt);
  } catch (_) {}
  return (status: res.statusCode, corpo: j);
}

Future<({int status, Object? corpo})> enviarArquivo(HttpClient c, String url, String token, String nome, Uint8List bytes) async {
  final r = await c.openUrl('POST', Uri.parse(url));
  r.headers.set('authorization', 'Bearer $token');
  r.headers.set('x-nome-arquivo', nome);
  r.headers.contentType = ContentType('application', 'octet-stream');
  r.add(bytes);
  final res = await r.close();
  final txt = await res.transform(utf8.decoder).join();
  Object? j;
  try {
    j = jsonDecode(txt);
  } catch (_) {}
  return (status: res.statusCode, corpo: j);
}

String _kpis(Object? j) {
  if (j is! Map || j['kpis'] is! Map) return '';
  final k = j['kpis'] as Map;
  return k.entries.map((e) {
    final v = e.value;
    final valor = v is Map ? v['valor'] : v;
    return '${e.key}=${valor is num ? valor.toStringAsFixed(1) : valor}';
  }).join(' | ');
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

  final login = await pedir(c, 'POST', '$base/auth/login', corpo: {'email': email, 'senha': senha});
  if (login.status != 200) {
    stdout.writeln('Login falhou (${login.status}): ${login.corpo}');
    exit(1);
  }
  final token = (login.corpo as Map)['token'] as String;
  final perfil = ((login.corpo as Map)['usuario'] as Map)['perfil'];
  stdout.writeln('Login OK. Perfil: $perfil\n');

  for (final rota in [
    '/auth/me',
    '/indicadores/visao-geral',
    '/indicadores/demanda',
    '/indicadores/receita',
    '/indicadores/quilometragem',
    '/indicadores/ocorrencias',
    '/indicadores/conferencia',
    '/usuarios',
    '/importacoes',
  ]) {
    final r = await pedir(c, 'GET', '$base$rota', token: token);
    stdout.writeln('${r.status}  $rota');
    final j = r.corpo;
    if (j is Map) {
      if (j['periodo'] != null) stdout.writeln('     período: ${j['periodo']}');
      final k = _kpis(j);
      if (k.isNotEmpty) stdout.writeln('     $k');
      if (j['regras'] is List) {
        for (final g in j['regras'] as List) {
          stdout.writeln('     ${(g['ok'] == true) ? "OK " : "-- "} ${g['titulo']}: ${g['detalhe']}');
        }
      }
      if (j['linhas'] is List) stdout.writeln('     linhas: ${(j['linhas'] as List).length}');
      if (j['ocorrencias'] is List) stdout.writeln('     ocorrências: ${(j['ocorrencias'] as List).length}  totais: ${j['totais']}');
      if (j['serie'] is List) stdout.writeln('     dias na série: ${(j['serie'] as List).length}');
      if (j['usuarios'] is List) {
        final u = j['usuarios'] as List;
        stdout.writeln('     usuários: ${u.length} (perfis: ${u.map((e) => e['perfil']).toList()})');
      }
      if (j['importacoes'] is List) {
        for (final i in (j['importacoes'] as List).take(5)) {
          stdout.writeln('     ${i['situacao']}  ${i['arquivo']}  (${i['registros']} registros)${i['erro'] != null ? '  motivo: ${i['erro']}' : ''}');
        }
        stdout.writeln('     (mostrando as 5 mais recentes de ${(j['importacoes'] as List).length})');
      }
      if (j['erro'] != null) stdout.writeln('     erro: ${j['erro']}');
    }
  }

  if (perfil == 'admin') {
    stdout.write('\nTestar o envio e a aprovação de uma importação (usa uma cópia de relatório já importado)? [s/N] ');
    if ((stdin.readLineSync() ?? '').trim().toLowerCase() == 's') {
      final orig = File('../../../Dados de Utilização do Transporte Municipal/Setembro_2026/Quinzenal/Passageiros_Quinzenal.html');
      if (!orig.existsSync()) {
        stdout.writeln('Arquivo de teste não encontrado: ${orig.path}');
      } else {
        final original = await orig.readAsBytes();
        Uint8List copia(String marca) => (BytesBuilder()
              ..add(original)
              ..add(utf8.encode('\n<!-- copia de teste $marca ${DateTime.now().toIso8601String()} -->')))
            .takeBytes();
        final enviado = copia('aprovar');
        final env = await enviarArquivo(c, '$base/importacoes', token, 'Passageiros_Quinzenal_TESTE.html', enviado);
        stdout.writeln('${env.status}  POST /importacoes  ->  ${env.corpo}');
        if (env.status == 201) {
          final id = (env.corpo as Map)['id'];
          final ap = await pedir(c, 'POST', '$base/importacoes/$id/aprovar', token: token);
          stdout.writeln('${ap.status}  aprovar  ->  ${ap.corpo}');
          await Future.delayed(const Duration(seconds: 6));
          final l = await pedir(c, 'GET', '$base/importacoes', token: token);
          for (final i in (l.corpo as Map)['importacoes'] as List) {
            if (i['id'] == id) {
              stdout.writeln('     situação final: ${i['situacao']} (${i['registros']} registros)');
              if (i['erro'] != null) stdout.writeln('     motivo do erro: ${i['erro']}');
            }
          }
        }

        stdout.writeln('\nVerificações extras de importação:');
        final igual = await enviarArquivo(c, '$base/importacoes', token, 'Passageiros_Quinzenal_TESTE.html', enviado);
        stdout.writeln('${igual.status}  reenviar o mesmo arquivo (esperado 409)');
        final lixo = await enviarArquivo(c, '$base/importacoes', token, 'qualquer.html', Uint8List.fromList(utf8.encode('<html><body>nao e um relatorio</body></html>')));
        stdout.writeln('${lixo.status}  arquivo que não é relatório (esperado 422)');
        final rec = await enviarArquivo(c, '$base/importacoes', token, 'Passageiros_Quinzenal_RECUSA.html', copia('recusar'));
        stdout.writeln('${rec.status}  enviar outro arquivo para recusar (esperado 201)');
        if (rec.status == 201) {
          final rid = (rec.corpo as Map)['id'];
          final r1 = await pedir(c, 'POST', '$base/importacoes/$rid/recusar', token: token);
          stdout.writeln('${r1.status}  recusar (esperado 200)  ->  ${r1.corpo}');
          final r2 = await pedir(c, 'POST', '$base/importacoes/$rid/aprovar', token: token);
          stdout.writeln('${r2.status}  aprovar depois de recusada (esperado 409)');
          final l2 = await pedir(c, 'GET', '$base/importacoes', token: token);
          for (final i in (l2.corpo as Map)['importacoes'] as List) {
            if (i['id'] == rid) stdout.writeln('     situação do recusado: ${i['situacao']}');
          }
          final existe = File('uploads/$rid.html').existsSync();
          stdout.writeln('     arquivo do recusado ainda em uploads/? ${existe ? "SIM (deveria ter sido apagado)" : "não (correto)"}');
        }
      }
    }
  }

  if (perfil != 'admin') {
    stdout.writeln('\nImportações com perfil $perfil (enviar é permitido; aprovar e recusar devem dar 403):');
    final falso = 'a' * 64;
    final e1 = await enviarArquivo(c, '$base/importacoes', token, 'x.html', Uint8List.fromList(utf8.encode('<html></html>')));
    stdout.writeln('${e1.status}  enviar arquivo (esperado 422: passou da permissão, mas não é um relatório)');
    final e2 = await pedir(c, 'POST', '$base/importacoes/$falso/aprovar', token: token);
    stdout.writeln('${e2.status}  aprovar');
    final e3 = await pedir(c, 'POST', '$base/importacoes/$falso/recusar', token: token);
    stdout.writeln('${e3.status}  recusar');
  }

  stdout.writeln('\nSem token (deve dar 401):');
  stdout.writeln('${(await pedir(c, "GET", "$base/usuarios")).status}  /usuarios');
  c.close();
}
