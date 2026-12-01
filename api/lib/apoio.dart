import 'package:mongo_dart/mongo_dart.dart';
import 'package:shelf/shelf.dart';

import 'servico.dart';

final _reData = RegExp(r'^\d{4}-\d{2}-\d{2}$');

DateTime? diaDe(String? s) {
  if (s == null || !_reData.hasMatch(s)) return null;
  return DateTime.tryParse('${s}T00:00:00Z');
}

String isoDe(DateTime d) => d.toUtc().toIso8601String().substring(0, 10);
double numDe(Object? v) => v is num ? v.toDouble() : 0.0;
double? variacao(double atual, double anterior) => anterior > 0 ? ((atual - anterior) / anterior) * 100 : null;

double soma(List<Map<String, dynamic>> l, String campo) => l.fold(0.0, (a, m) => a + numDe(m[campo]));

Future<List<Map<String, dynamic>>> buscar(Servico s, String colecao, DateTime de, DateTime ate) {
  return s.banco.col(colecao).find(where.gte('data', de).lte('data', ate).sortBy('data')).toList();
}

class Periodo {
  Periodo(this.de, this.ate);
  final DateTime de, ate;
  int get dias => ate.difference(de).inDays + 1;
  DateTime get antAte => de.subtract(const Duration(days: 1));
  DateTime get antDe => antAte.subtract(Duration(days: dias - 1));
}

/// Lê ?de=AAAA-MM-DD&ate=AAAA-MM-DD. Sem parâmetros: os últimos [diasPadrao] dias com dados.
/// Devolve null se ainda não há dados. Datas inválidas viram erro 400 (FormatException).
Future<Periodo?> resolverPeriodo(Servico s, Request req, {int diasPadrao = 14}) async {
  final q = req.url.queryParameters;
  var ate = diaDe(q['ate']);
  var de = diaDe(q['de']);
  if ((q['ate'] != null && ate == null) || (q['de'] != null && de == null)) {
    throw const FormatException('use datas no formato AAAA-MM-DD');
  }
  if (ate == null) {
    final ult = await s.banco.col('resumo_diario').find(where.sortBy('data', descending: true).limit(1)).toList();
    if (ult.isEmpty) return null;
    ate = (ult.first['data'] as DateTime).toUtc();
  }
  de ??= ate.subtract(Duration(days: diasPadrao - 1));
  if (de.isAfter(ate)) throw const FormatException('a data inicial é posterior à final');
  if (ate.difference(de).inDays + 1 > 366) throw const FormatException('período máximo de 366 dias');
  return Periodo(de, ate);
}

/// Nome da linha a partir do atendimento (ex.: "BARCELONA CIRCULAR SENTIDO IDA" -> "BARCELONA CIRCULAR").
String nomeDaLinha(String? atendimento) {
  if (atendimento == null || atendimento.isEmpty) return '';
  final i = atendimento.toUpperCase().indexOf(' SENTIDO');
  return (i > 0 ? atendimento.substring(0, i) : atendimento).trim();
}
