import 'dart:convert';
import 'dart:io';

import 'package:shelf/shelf.dart';

Response json(int status, Object corpo) => Response(
      status,
      body: jsonEncode(corpo),
      headers: {'content-type': 'application/json; charset=utf-8'},
    );

/// Lê o corpo como objeto JSON (limite de 16 KB). Lança FormatException se for inválido.
Future<Map<String, dynamic>> lerJson(Request req) async {
  const limite = 16 * 1024;
  final tam = req.contentLength;
  if (tam != null && tam > limite) throw const FormatException('Corpo muito grande');
  final texto = await req.readAsString();
  if (texto.length > limite) throw const FormatException('Corpo muito grande');
  final v = jsonDecode(texto);
  if (v is! Map<String, dynamic>) throw const FormatException('Esperado um objeto JSON');
  return v;
}

String ipDe(Request req) {
  final info = req.context['shelf.io.connection_info'];
  if (info is HttpConnectionInfo) return info.remoteAddress.address;
  return 'desconhecido';
}

final _reEmail = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');
bool emailValido(String e) => e.length <= 254 && _reEmail.hasMatch(e);
