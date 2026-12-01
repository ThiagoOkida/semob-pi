import 'dart:io';

import 'package:shelf/shelf.dart';

import 'banco.dart';
import 'config.dart';
import 'util.dart';

/// Cabeçalhos que reduzem a superfície de ataque (a API só devolve JSON).
Middleware cabecalhosSeguranca() => (Handler inner) => (Request req) async {
      final res = await inner(req);
      return res.change(headers: {
        'X-Content-Type-Options': 'nosniff',
        'X-Frame-Options': 'DENY',
        'Referrer-Policy': 'no-referrer',
        'Cache-Control': 'no-store',
        'Content-Security-Policy': "default-src 'none'",
        'Strict-Transport-Security': 'max-age=31536000; includeSubDomains',
      });
    };

bool _origemPermitida(String origem, Config c) {
  if (c.corsOrigins.contains(origem)) return true;
  if (c.permitirLocalhost) {
    return origem.startsWith('http://localhost:') || origem.startsWith('http://127.0.0.1:');
  }
  return false;
}

/// CORS restrito: só ecoa origens da lista (nunca '*').
Middleware cors(Config c) => (Handler inner) => (Request req) async {
      final origem = req.headers['origin'];
      final permitida = origem != null && _origemPermitida(origem, c);
      final base = <String, String>{
        'Vary': 'Origin',
        if (permitida) 'Access-Control-Allow-Origin': origem!,
      };
      if (req.method == 'OPTIONS') {
        return Response(permitida ? 204 : 403, headers: {
          ...base,
          'Access-Control-Allow-Methods': 'GET, POST, PATCH, OPTIONS',
          'Access-Control-Allow-Headers': 'Authorization, Content-Type, X-Nome-Arquivo',
          'Access-Control-Max-Age': '600',
        });
      }
      final res = await inner(req);
      return res.change(headers: base);
    };

/// Garante que a conexão com o MongoDB está viva antes de tratar o pedido (reconecta se tiver caído).
Middleware garantirBanco(Banco banco) => (Handler inner) => (Request req) async {
      if (req.url.path != 'saude') await banco.garantir();
      return inner(req);
    };

/// Nunca devolve detalhes internos ao cliente; registra no console do servidor.
Middleware tratarErros() => (Handler inner) => (Request req) async {
      try {
        return await inner(req);
      } on FormatException catch (e) {
        return json(400, {'erro': 'Requisição inválida: ${e.message}'});
      } catch (e, st) {
        stderr.writeln('ERRO ${req.method} /${req.url.path}: $e\n$st');
        return json(500, {'erro': 'Erro interno do servidor'});
      }
    };

/// Limite de tentativas de login (contra força bruta): 5 falhas => bloqueio de 15 minutos.
class LimiteTentativas {
  LimiteTentativas({this.maxFalhas = 5, this.janela = const Duration(minutes: 15)});

  final int maxFalhas;
  final Duration janela;
  final Map<String, _Estado> _mapa = {};

  bool bloqueado(String chave) {
    final e = _mapa[chave];
    if (e == null) return false;
    if (DateTime.now().isAfter(e.expira)) {
      _mapa.remove(chave);
      return false;
    }
    return e.falhas >= maxFalhas;
  }

  void falha(String chave) {
    final agora = DateTime.now();
    final e = _mapa[chave];
    if (e == null || agora.isAfter(e.expira)) {
      _mapa[chave] = _Estado(1, agora.add(janela));
    } else {
      e.falhas++;
      if (e.falhas >= maxFalhas) e.expira = agora.add(janela);
    }
  }

  void limpar(String chave) => _mapa.remove(chave);
}

class _Estado {
  _Estado(this.falhas, this.expira);
  int falhas;
  DateTime expira;
}
