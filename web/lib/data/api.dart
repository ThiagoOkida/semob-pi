import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../core/sessao.dart';

class ApiErro implements Exception {
  ApiErro(this.mensagem, {this.sessaoExpirada = false});
  final String mensagem;
  final bool sessaoExpirada;
  @override
  String toString() => mensagem;
}

class Api {
  static const _definida = String.fromEnvironment('API_URL');

  static String get base {
    if (_definida.isNotEmpty) return _definida;
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) return 'http://10.0.2.2:8080';
    return 'http://127.0.0.1:8080';
  }

  static Future<String?> login(String email, String senha) async {
    try {
      final r = await http
          .post(
            Uri.parse('$base/auth/login'),
            headers: {'content-type': 'application/json'},
            body: jsonEncode({'email': email, 'senha': senha}),
          )
          .timeout(const Duration(seconds: 15));
      final corpo = jsonDecode(r.body);
      if (r.statusCode == 200 && corpo is Map) {
        final u = corpo['usuario'] as Map;
        Sessao.iniciar(
          token: corpo['token'] as String,
          email: u['email'] as String,
          nome: u['nome'] as String,
          perfil: u['perfil'] as String,
        );
        return null;
      }
      if (corpo is Map && corpo['erro'] is String) return corpo['erro'] as String;
      return 'Não foi possível entrar.';
    } catch (_) {
      return 'Não foi possível falar com o servidor. Confira se a API está ligada.';
    }
  }
[ApiErro].
  static Future<Map<String, dynamic>> obter(String caminho) => _chamar('GET', caminho);

  static Future<Map<String, dynamic>> enviarJson(String metodo, String caminho, Map<String, dynamic> corpo) =>
      _chamar(metodo, caminho, corpo: corpo);

  static Future<Map<String, dynamic>> acionar(String caminho) => _chamar('POST', caminho);

  static Future<Map<String, dynamic>> enviarArquivo(String caminho, String nome, List<int> bytes) =>
      _chamar('POST', caminho, bytes: bytes, nomeArquivo: nome, limite: const Duration(minutes: 5));

  static Future<List<int>> baixar(String caminho) async {
    try {
      final r = await http
          .get(Uri.parse('$base$caminho'), headers: {'authorization': 'Bearer ${Sessao.token ?? ''}'})
          .timeout(const Duration(minutes: 2));
      if (r.statusCode == 401) throw ApiErro('Sua sessão expirou. Entre novamente.', sessaoExpirada: true);
      if (r.statusCode >= 400) {
        String? msg;
        try {
          final j = jsonDecode(utf8.decode(r.bodyBytes, allowMalformed: true));
          if (j is Map && j['erro'] is String) msg = j['erro'] as String;
        } catch (_) {}
        throw ApiErro(msg ?? 'Erro ${r.statusCode} ao baixar o arquivo.');
      }
      return r.bodyBytes;
    } on ApiErro {
      rethrow;
    } catch (_) {
      throw ApiErro('Não foi possível falar com o servidor. Confira se a API está ligada.');
    }
  }

  static Future<Map<String, dynamic>> _chamar(
    String metodo,
    String caminho, {
    Map<String, dynamic>? corpo,
    List<int>? bytes,
    String? nomeArquivo,
    Duration limite = const Duration(seconds: 30),
  }) async {
    try {
      final req = http.Request(metodo, Uri.parse('$base$caminho'));
      req.headers['authorization'] = 'Bearer ${Sessao.token ?? ''}';
      if (corpo != null) {
        req.headers['content-type'] = 'application/json';
        req.body = jsonEncode(corpo);
      }
      if (bytes != null) {
        req.headers['content-type'] = 'application/octet-stream';
        req.headers['x-nome-arquivo'] = (nomeArquivo ?? 'relatorio.html').replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
        req.bodyBytes = bytes;
      }
      final r = await http.Response.fromStream(await req.send().timeout(limite));
      final texto = utf8.decode(r.bodyBytes, allowMalformed: true);
      final resp = texto.isEmpty ? null : jsonDecode(texto);
      if (r.statusCode == 401) throw ApiErro('Sua sessão expirou. Entre novamente.', sessaoExpirada: true);
      if (r.statusCode >= 400) {
        throw ApiErro(resp is Map && resp['erro'] is String
            ? resp['erro'] as String
            : 'Erro ${r.statusCode} ao falar com a API.');
      }
      if (resp is! Map<String, dynamic>) throw ApiErro('Resposta inesperada da API.');
      if (resp['vazio'] == true) {
        throw ApiErro((resp['mensagem'] as String?) ?? 'Ainda não há dados importados.');
      }
      return resp;
    } on ApiErro {
      rethrow;
    } catch (_) {
      throw ApiErro('Não foi possível falar com o servidor. Confira se a API está ligada.');
    }
  }
}
