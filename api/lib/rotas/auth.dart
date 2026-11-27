import 'package:mongo_dart/mongo_dart.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import '../servico.dart';
import '../util.dart';

void rotasAuth(Router r, Servico s) {
  r.post('/auth/login', (Request req) => _login(s, req));
  r.get('/auth/me', (Request req) => s.protegido(req, (rq, u) async => json(200, u.toJson())));
}

Future<Response> _login(Servico s, Request req) async {
  final corpo = await lerJson(req);
  final email = (corpo['email']?.toString() ?? '').trim().toLowerCase();
  final senha = corpo['senha']?.toString() ?? '';
  final ip = ipDe(req);
  final chaveConta = '$ip|$email';

  if (s.limite.bloqueado(chaveConta) || s.limite.bloqueado(ip)) {
    return json(429, {'erro': 'Muitas tentativas. Tente novamente em alguns minutos.'});
  }

  Map<String, dynamic>? doc;
  if (email.isNotEmpty && email.length <= 254 && senha.isNotEmpty && senha.length <= 72) {
    doc = await s.usuarios.findOne(where.eq('emailIdx', await s.cripto.indice(email)));
  }
  // Sempre confere uma senha (mesmo sem usuário) para o tempo de resposta não revelar se o e-mail existe.
  final hash = (doc?['senhaHash'] as String?) ?? s.hashFalso;
  final senhaOk = Servico.confereSenha(senha, hash);

  if (!senhaOk || doc == null || doc['ativo'] != true) {
    s.limite.falha(chaveConta);
    s.limite.falha(ip);
    await s.auditar('login_falhou', extra: {'ip': ip});
    return json(401, {'erro': 'E-mail ou senha inválidos'});
  }

  s.limite.limpar(chaveConta);
  final u = await s.paraUsuario(doc);
  await s.auditar('login_ok', usuarioId: u.id, extra: {'ip': ip});
  final expira = DateTime.now().toUtc().add(Duration(minutes: s.config.jwtExpiraMin));
  return json(200, {
    'token': s.gerarToken(u),
    'expiraEm': expira.toIso8601String(),
    'usuario': u.toJson(),
  });
}
