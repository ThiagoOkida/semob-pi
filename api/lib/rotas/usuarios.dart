import 'package:mongo_dart/mongo_dart.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import '../modelos.dart';
import '../servico.dart';
import '../util.dart';

/// Todas as rotas de usuários são SOMENTE para administrador (checado no servidor).
void rotasUsuarios(Router r, Servico s) {
  r.get('/usuarios', (Request req) => s.protegido(req, (rq, u) => _listar(s), admin: true));
  r.post('/usuarios', (Request req) => s.protegido(req, (rq, u) => _criar(s, rq, u), admin: true));
  r.patch(
    '/usuarios/<id>',
    (Request req, String id) => s.protegido(req, (rq, u) => _atualizar(s, rq, u, id), admin: true),
  );
}

Future<Response> _listar(Servico s) async {
  final docs = await s.usuarios.find(where.sortBy('criadoEm')).toList();
  final lista = <Map<String, dynamic>>[];
  for (final d in docs) {
    lista.add((await s.paraUsuario(d)).toJson());
  }
  return json(200, {'usuarios': lista});
}

String? _validarSenha(String senha) {
  if (senha.length < 10) return 'A senha precisa ter pelo menos 10 caracteres';
  if (senha.length > 72) return 'A senha pode ter no máximo 72 caracteres';
  return null;
}

Future<Response> _criar(Servico s, Request req, Usuario admin) async {
  final c = await lerJson(req);
  final nome = (c['nome']?.toString() ?? '').trim();
  final email = (c['email']?.toString() ?? '').trim().toLowerCase();
  final perfil = (c['perfil']?.toString() ?? '').trim();
  final senha = c['senha']?.toString() ?? '';

  if (nome.length < 2 || nome.length > 120) return json(400, {'erro': 'Nome inválido'});
  if (!emailValido(email)) return json(400, {'erro': 'E-mail inválido'});
  if (!perfisValidos.contains(perfil)) return json(400, {'erro': 'Perfil deve ser admin ou funcionario'});
  final erroSenha = _validarSenha(senha);
  if (erroSenha != null) return json(400, {'erro': erroSenha});

  final idx = await s.cripto.indice(email);
  if (await s.usuarios.findOne(where.eq('emailIdx', idx)) != null) {
    return json(409, {'erro': 'Já existe um usuário com esse e-mail'});
  }
  final novoOid = ObjectId();
  final doc = <String, dynamic>{
    '_id': novoOid,
    'nomeCif': await s.cripto.cifrar(nome),
    'emailCif': await s.cripto.cifrar(email),
    'emailIdx': idx,
    'senhaHash': Servico.hashSenha(senha),
    'perfil': perfil,
    'ativo': true,
    'criadoEm': DateTime.now().toUtc(),
  };
  await s.usuarios.insertOne(doc);
  final novoId = novoOid.toHexString();
  await s.auditar('usuario_criado', usuarioId: admin.id, extra: {'alvo': novoId, 'perfil': perfil});
  return json(201, Usuario(novoId, nome, email, perfil, true).toJson());
}

Future<Response> _atualizar(Servico s, Request req, Usuario admin, String id) async {
  ObjectId oid;
  try {
    oid = ObjectId.fromHexString(id);
  } catch (_) {
    return json(400, {'erro': 'Identificador inválido'});
  }
  final c = await lerJson(req);
  final alterar = <String, dynamic>{};

  if (c.containsKey('ativo')) {
    if (c['ativo'] is! bool) return json(400, {'erro': 'ativo deve ser verdadeiro ou falso'});
    alterar['ativo'] = c['ativo'];
  }
  if (c.containsKey('perfil')) {
    final p = c['perfil']?.toString() ?? '';
    if (!perfisValidos.contains(p)) return json(400, {'erro': 'Perfil deve ser admin ou funcionario'});
    alterar['perfil'] = p;
  }
  if (c.containsKey('nome')) {
    final n = (c['nome']?.toString() ?? '').trim();
    if (n.length < 2 || n.length > 120) return json(400, {'erro': 'Nome inválido'});
    alterar['nomeCif'] = await s.cripto.cifrar(n);
  }
  if (c.containsKey('senha')) {
    final senha = c['senha']?.toString() ?? '';
    final erro = _validarSenha(senha);
    if (erro != null) return json(400, {'erro': erro});
    alterar['senhaHash'] = Servico.hashSenha(senha);
  }
  if (alterar.isEmpty) return json(400, {'erro': 'Nada para alterar'});

  // Evita o administrador se trancar para fora do sistema.
  if (id == admin.id && (alterar['ativo'] == false || (alterar.containsKey('perfil') && alterar['perfil'] != 'admin'))) {
    return json(400, {'erro': 'Você não pode desativar nem rebaixar a si mesmo'});
  }

  final doc = await s.usuarios.findOne(where.id(oid));
  if (doc == null) return json(404, {'erro': 'Usuário não encontrado'});

  var mod = modify;
  alterar.forEach((k, v) => mod = mod.set(k, v));
  await s.usuarios.updateOne(where.id(oid), mod);

  await s.auditar('usuario_alterado', usuarioId: admin.id, extra: {
    'alvo': id,
    'campos': alterar.keys.map((k) => k == 'senhaHash' ? 'senha' : k).toList(),
  });
  final atualizado = await s.usuarios.findOne(where.id(oid));
  return json(200, (await s.paraUsuario(atualizado!)).toJson());
}
