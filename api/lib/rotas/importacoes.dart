import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:mongo_dart/mongo_dart.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import '../apoio.dart';
import '../modelos.dart';
import '../relatorio.dart';
import '../servico.dart';
import '../util.dart';

const _limiteBytes = 40 * 1024 * 1024; // o maior relatório (Viagens) tem ~14 MB
final _reSha = RegExp(r'^[a-f0-9]{64}$');
const _pasta = 'uploads';

/// Fluxo: funcionário ou admin envia o relatório (fica PENDENTE no servidor) -> admin aprova (dados vão para o banco)
/// ou recusa (arquivo descartado). Qualquer usuário logado pode ver a lista.
void rotasImportacoes(Router r, Servico s) {
  r.get('/importacoes', (Request q) => s.protegido(q, (rq, u) => _listar(s)));
  // Qualquer usuário logado pode ENVIAR; só o administrador aprova ou recusa.
  r.post('/importacoes', (Request q) => s.protegido(q, (rq, u) => _enviar(s, rq, u)));
  // Só o administrador baixa o arquivo enviado, para conferir o que será aplicado antes de aprovar.
  r.get('/importacoes/<id>/arquivo', (Request q, String id) => s.protegido(q, (rq, u) => _baixar(s, u, id), admin: true));
  r.post('/importacoes/<id>/aprovar', (Request q, String id) => s.protegido(q, (rq, u) => _aprovar(s, u, id), admin: true));
  r.post('/importacoes/<id>/recusar', (Request q, String id) => s.protegido(q, (rq, u) => _recusar(s, u, id), admin: true));
}

String _nomeSeguro(String? bruto) {
  var n = (bruto ?? 'relatorio.html').split(RegExp(r'[\\/]')).last;
  n = n.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
  if (n.length > 120) n = n.substring(0, 120);
  return n.isEmpty ? 'relatorio.html' : n;
}

Future<Uint8List> _lerCorpo(Request req) async {
  final buf = BytesBuilder(copy: false);
  await for (final pedaco in req.read()) {
    buf.add(pedaco);
    if (buf.length > _limiteBytes) throw const FormatException('Arquivo maior que 40 MB');
  }
  return buf.takeBytes();
}

String _situacao(Object? status) => switch (status) {
      'pendente' => 'Pendente',
      'aprovada' || 'ok' => 'Aprovada',
      'rejeitada' => 'Rejeitada',
      'importando' => 'Importando',
      'erro' => 'Erro',
      _ => status?.toString() ?? '',
    };

// ---------------------------------------------------------------- listar
Future<Response> _listar(Servico s) async {
  final docs = await s.banco.col('importacoes').find().toList();
  DateTime quando(Map<String, dynamic> d) => (d['enviadoEm'] ?? d['importadoEm'] ?? DateTime.utc(2000)) as DateTime;
  docs.sort((a, b) => quando(b).compareTo(quando(a)));

  // Nome de quem decidiu (colegas de equipe) — resolvido uma vez por pessoa.
  final nomes = <String, String>{};
  for (final d in docs) {
    for (final campo in const ['decididoPor', 'enviadoPor']) {
      final id = d[campo];
      if (id is String && !nomes.containsKey(id)) {
        try {
          final u = await s.usuarios.findOne(where.id(ObjectId.fromHexString(id)));
          if (u != null) nomes[id] = (await s.paraUsuario(u)).nome;
        } catch (_) {}
      }
    }
  }

  String periodo(Map<String, dynamic> d) {
    final p = d['periodo'];
    if (p is Map && p['de'] is DateTime && p['ate'] is DateTime) return '${isoDe(p['de'])} a ${isoDe(p['ate'])}';
    return '';
  }

  return json(200, {
    'importacoes': [
      for (final d in docs)
        {
          'id': d['_id'],
          'arquivo': d['arquivo'],
          'tipo': ((d['tipos'] as List?) ?? const []).map((t) => rotulosTipo[t] ?? t.toString()).join(' + '),
          'periodo': periodo(d),
          'registros': d['registros'],
          'situacao': _situacao(d['status']),
          'por': d['status'] == 'ok' ? 'Importação inicial' : nomes[d['decididoPor']],
          'enviadoPor': d['status'] == 'ok' ? 'Sistema' : (nomes[d['enviadoPor']] ?? '—'),
          'enviadoEm': quando(d).toIso8601String(),
          if (d['erroMsg'] != null) 'erro': d['erroMsg'],
        },
    ],
  });
}

// ---------------------------------------------------------------- enviar
Future<Response> _enviar(Servico s, Request req, Usuario remetente) async {
  final nome = _nomeSeguro(req.headers['x-nome-arquivo']);
  final bytes = await _lerCorpo(req);
  if (bytes.isEmpty) return json(400, {'erro': 'Arquivo vazio'});

  final sha = sha256.convert(bytes).toString();
  final colecao = s.banco.col('importacoes');
  final existente = await colecao.findOne(where.eq('_id', sha));
  if (existente != null && existente['status'] != 'rejeitada') {
    return json(409, {'erro': 'Esse arquivo já foi enviado (${_situacao(existente['status'])}).'});
  }

  // A leitura do HTML grande roda em outro isolate para não travar a API.
  final leitura = await _lerEmIsolate(bytes);
  final segs = detectar(leitura.linhas, leitura.titulo);
  if (segs.isEmpty) return json(422, {'erro': 'Relatório não reconhecido. Envie um arquivo do Smart Report.'});

  final docs = <Map<String, dynamic>>[];
  for (final seg in segs) {
    docs.addAll(await converter(leitura.linhas, seg, s.cripto));
  }
  if (docs.isEmpty) return json(422, {'erro': 'O relatório não tem registros válidos.'});

  DateTime? de, ate;
  for (final d in docs) {
    final x = d['data'];
    if (x is! DateTime) continue;
    if (de == null || x.isBefore(de)) de = x;
    if (ate == null || x.isAfter(ate)) ate = x;
  }

  await Directory(_pasta).create(recursive: true);
  await File('$_pasta/$sha.html').writeAsBytes(bytes);
  if (existente != null) await colecao.deleteOne(where.eq('_id', sha)); // reenvio de um arquivo recusado
  await colecao.insertOne(<String, dynamic>{
    '_id': sha,
    'arquivo': nome,
    'tipos': [for (final g in segs) g.sub ?? g.tipo],
    'registros': docs.length,
    'bytes': bytes.length,
    'periodo': {'de': de, 'ate': ate},
    'status': 'pendente',
    'enviadoPor': remetente.id,
    'enviadoEm': DateTime.now().toUtc(),
  });
  await s.auditar('importacao_enviada', usuarioId: remetente.id, extra: {'arquivo': nome, 'registros': docs.length});
  return json(201, {'id': sha, 'arquivo': nome, 'registros': docs.length, 'situacao': 'Pendente'});
}

// ---------------------------------------------------------------- aprovar / recusar
Future<Response> _aprovar(Servico s, Usuario admin, String id) async {
  if (!_reSha.hasMatch(id)) return json(400, {'erro': 'Identificador inválido'});
  final colecao = s.banco.col('importacoes');
  final doc = await colecao.findOne(where.eq('_id', id));
  if (doc == null) return json(404, {'erro': 'Importação não encontrada'});
  if (doc['status'] != 'pendente') return json(409, {'erro': 'Só é possível aprovar importações pendentes.'});

  await colecao.updateOne(
    where.eq('_id', id),
    modify.set('status', 'importando').set('decididoPor', admin.id).set('decididoEm', DateTime.now().toUtc()),
  );
  await s.auditar('importacao_aprovada', usuarioId: admin.id, extra: {'arquivo': doc['arquivo']});

  // A gravação pode levar minutos (limite de velocidade do plano gratuito do Atlas): roda em segundo plano.
  unawaited(_gravar(s, id));
  return json(202, {'id': id, 'situacao': 'Importando'});
}

Future<void> _gravar(Servico s, String id) async {
  try {
    stdout.writeln('[imp ${id.substring(0, 8)}] iniciando');
    final bytes = await File('$_pasta/$id.html').readAsBytes();
    stdout.writeln('[imp ${id.substring(0, 8)}] arquivo lido (${bytes.length} bytes)');
    final leitura = await _lerEmIsolate(bytes);
    stdout.writeln('[imp ${id.substring(0, 8)}] linhas lidas: ${leitura.linhas.length}');
    var total = 0;
    for (final seg in detectar(leitura.linhas, leitura.titulo)) {
      stdout.writeln('[imp ${id.substring(0, 8)}] convertendo segmento');
      final docs = await converter(leitura.linhas, seg, s.cripto);
      stdout.writeln('[imp ${id.substring(0, 8)}] convertidos: ${docs.length} documentos');
      final porColecao = <String, List<Map<String, dynamic>>>{};
      for (final d in docs) {
        porColecao.putIfAbsent(d['colecao'] as String, () => []).add(d);
      }
      for (final e in porColecao.entries) {
        const lote = 500;
        for (var i = 0; i < e.value.length; i += lote) {
          final fatia = e.value.sublist(i, i + lote > e.value.length ? e.value.length : i + lote);
          stdout.writeln('[imp ${id.substring(0, 8)}] gravando ${fatia.length} em ${e.key}');
          for (final d in fatia) {
            final chave = d['_id'];
            final campos = <String, dynamic>{
              for (final c in d.keys)
                if (c != 'colecao' && c != '_id') c: d[c],
            };
            // updateOne com upsert usa o protocolo moderno (o save() do driver usa o antigo, que o Atlas recusa).
            await _tentar(
              s,
              () => s.banco.col(e.key).updateOne(
                    where.eq('_id', chave),
                    <String, dynamic>{r'$set': campos},
                    upsert: true,
                  ),
            );
          }
          stdout.writeln('Importação $id: ${total + fatia.length} registros gravados (${e.key})');
          total += fatia.length;
        }
      }
    }
    await _tentar(s, () => s.banco.col('importacoes').updateOne(where.eq('_id', id), modify.set('status', 'aprovada').set('registros', total)));
    try {
      await File('$_pasta/$id.html').delete();
    } catch (_) {}
  } catch (e, st) {
    stderr.writeln('Falha ao gravar importação $id: $e\n$st');
    final msg = e.toString();
    try {
      await _tentar(
        s,
        () => s.banco.col('importacoes').updateOne(
          where.eq('_id', id),
          modify.set('status', 'erro').set('erroMsg', msg.length > 400 ? msg.substring(0, 400) : msg),
        ),
      );
    } catch (e2) {
      stderr.writeln('Não foi possível registrar o erro da importação $id: $e2');
    }
  }
}

/// Fica fora de _gravar de propósito: a closure do Isolate só pode enxergar os bytes,
/// nunca a conexão com o banco (que não pode ser enviada a outro isolate).
Future<Leitura> _lerEmIsolate(Uint8List bytes) => Isolate.run(() => lerLinhas(bytes));

/// O Atlas gratuito derruba conexões de vez em quando. Cada operação da importação é
/// repetível (mesmo _id), então em caso de falha reabrimos a conexão e tentamos de novo.
Future<T> _tentar<T>(Servico s, Future<T> Function() op) async {
  for (var n = 1;; n++) {
    try {
      return await op().timeout(const Duration(seconds: 30));
    } catch (e) {
      if (n >= 6) rethrow;
      stderr.writeln('Tentativa $n falhou ($e). Reconectando e tentando de novo...');
      await Future<void>.delayed(Duration(seconds: n));
      try {
        await s.banco.garantir();
      } catch (_) {}
    }
  }
}

Future<Response> _baixar(Servico s, Usuario admin, String id) async {
  if (!_reSha.hasMatch(id)) return json(400, {'erro': 'Identificador inválido'});
  final doc = await s.banco.col('importacoes').findOne(where.eq('_id', id));
  if (doc == null) return json(404, {'erro': 'Importação não encontrada'});
  final arq = File('$_pasta/$id.html');
  if (!await arq.exists()) {
    return json(404, {'erro': 'O arquivo desta importação não está mais disponível (só fica guardado até a decisão).'});
  }
  await s.auditar('importacao_baixada', usuarioId: admin.id, extra: {'arquivo': doc['arquivo']});
  return Response.ok(
    await arq.readAsBytes(),
    headers: {
      'content-type': 'application/octet-stream',
      'content-disposition': 'attachment; filename="${_nomeSeguro(doc['arquivo']?.toString())}"',
      'cache-control': 'no-store',
    },
  );
}

Future<Response> _recusar(Servico s, Usuario admin, String id) async {
  if (!_reSha.hasMatch(id)) return json(400, {'erro': 'Identificador inválido'});
  final colecao = s.banco.col('importacoes');
  final doc = await colecao.findOne(where.eq('_id', id));
  if (doc == null) return json(404, {'erro': 'Importação não encontrada'});
  if (doc['status'] != 'pendente') return json(409, {'erro': 'Só é possível recusar importações pendentes.'});

  await colecao.updateOne(
    where.eq('_id', id),
    modify.set('status', 'rejeitada').set('decididoPor', admin.id).set('decididoEm', DateTime.now().toUtc()),
  );
  try {
    await File('$_pasta/$id.html').delete();
  } catch (_) {}
  await s.auditar('importacao_recusada', usuarioId: admin.id, extra: {'arquivo': doc['arquivo']});
  return json(200, {'id': id, 'situacao': 'Rejeitada'});
}
