import 'dart:io';

import 'package:bcrypt/bcrypt.dart';
import 'package:dart_jsonwebtoken/dart_jsonwebtoken.dart';
import 'package:mongo_dart/mongo_dart.dart';
import 'package:shelf/shelf.dart';

import 'banco.dart';
import 'config.dart';
import 'cripto.dart';
import 'modelos.dart';
import 'seguranca.dart';
import 'util.dart';

typedef Acao = Future<Response> Function(Request req, Usuario usuario);

/// Reúne o que as rotas precisam: banco, criptografia, token e controle de acesso.
class Servico {
  Servico(this.config, this.banco, this.cripto) : hashFalso = hashSenha('senha-falsa-para-igualar-tempo');

  final Config config;
  final Banco banco;
  final Cripto cripto;
  final LimiteTentativas limite = LimiteTentativas();
  final String hashFalso;

  DbCollection get usuarios => banco.col('usuarios');

  // ---------- senhas (bcrypt) ----------
  static String hashSenha(String senha) => BCrypt.hashpw(senha, BCrypt.gensalt(logRounds: 12));

  /// O importador em Node gera hashes "$2b$"; a biblioteca Dart entende "$2a$" (mesmo algoritmo).
  static bool confereSenha(String senha, String hash) {
    try {
      return BCrypt.checkpw(senha, hash.replaceFirst(r'$2b$', r'$2a$'));
    } catch (_) {
      return false;
    }
  }

  // ---------- token ----------
  String gerarToken(Usuario u) => JWT({'sub': u.id, 'perfil': u.perfil})
      .sign(SecretKey(config.jwtSecret), expiresIn: Duration(minutes: config.jwtExpiraMin));

  String? _idDoToken(String token) {
    try {
      final jwt = JWT.verify(token, SecretKey(config.jwtSecret));
      final sub = (jwt.payload as Map)['sub'];
      return sub is String ? sub : null;
    } catch (_) {
      return null; // inválido ou expirado
    }
  }

  // ---------- usuários ----------
  Future<Usuario> paraUsuario(Map<String, dynamic> d) async => Usuario(
        (d['_id'] as ObjectId).toHexString(),
        await cripto.decifrar(d['nomeCif'] as String),
        await cripto.decifrar(d['emailCif'] as String),
        d['perfil'] as String,
        d['ativo'] == true,
      );

  /// Confere o token, recarrega o usuário do banco (perfil/ativo valem NA HORA, não só o do token)
  /// e aplica a regra de perfil NO SERVIDOR.
  Future<Response> protegido(Request req, Acao acao, {bool admin = false}) async {
    final cab = req.headers['authorization'];
    if (cab == null || !cab.startsWith('Bearer ')) {
      return json(401, {'erro': 'Não autenticado'});
    }
    final id = _idDoToken(cab.substring(7).trim());
    if (id == null) return json(401, {'erro': 'Sessão inválida ou expirada'});

    Map<String, dynamic>? doc;
    var falhouBanco = true;
    for (var i = 0; i < 3 && falhouBanco; i++) {
      try {
        doc = await usuarios.findOne(where.id(ObjectId.fromHexString(id)));
        falhouBanco = false;
      } catch (e) {
        // Erro de conexão NÃO é sessão expirada: reconecta e tenta de novo.
        stderr.writeln('Falha ao consultar usuário (tentativa ${i + 1}): $e');
        try {
          await banco.garantir();
        } catch (_) {}
        await Future<void>.delayed(const Duration(milliseconds: 400));
      }
    }
    if (falhouBanco) {
      return json(503, {'erro': 'Banco de dados indisponível no momento. Tente de novo em instantes.'});
    }
    if (doc == null || doc['ativo'] != true) {
      return json(401, {'erro': 'Sessão inválida ou expirada'});
    }
    final u = await paraUsuario(doc);
    if (admin && !u.ehAdmin) {
      await auditar('acesso_negado', usuarioId: u.id, extra: {'rota': '/${req.url.path}'});
      return json(403, {'erro': 'Acesso restrito a administradores'});
    }
    return acao(req, u);
  }

  // ---------- auditoria (sem dados pessoais) ----------
  Future<void> auditar(String acao, {String? usuarioId, Map<String, dynamic> extra = const {}}) async {
    try {
      await banco.col('auditoria').insertOne(<String, dynamic>{
        'quando': DateTime.now().toUtc(),
        'acao': acao,
        'usuarioId': usuarioId,
        ...extra,
      });
    } catch (e) {
      stderr.writeln('Falha ao gravar auditoria: $e');
    }
  }
}
