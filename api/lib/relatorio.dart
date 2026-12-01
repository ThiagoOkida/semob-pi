// Leitura dos relatórios Smart Report (HTML ISO-8859-1, números no formato brasileiro).
// Porte do importador em Node (db/src/parse.mjs): os _id gerados são IGUAIS, então importar pela API
// ou pelo script grava nos mesmos documentos (sem duplicar).
import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import 'cripto.dart';

class Leitura {
  Leitura(this.linhas, this.titulo);
  final List<List<String>> linhas;
  final String titulo;
}

class Segmento {
  Segmento(this.tipo, this.sub, this.cab, this.inicio, this.fim);
  final String tipo;
  final String? sub;
  final List<String> cab;
  final int inicio;
  int fim;
}

final _reEntidade = RegExp(r'&nbsp;|&gt;|&lt;|&amp;|&quot;|&#39;');
const _entidades = {'&nbsp;': ' ', '&gt;': '>', '&lt;': '<', '&amp;': '&', '&quot;': '"', '&#39;': "'"};

String _limpar(String s) {
  final semTags = s.replaceAll(RegExp(r'<[^>]+>'), '');
  final dec = semTags.replaceAllMapped(_reEntidade, (m) => _entidades[m[0]]!);
  return dec.replaceAll(RegExp(r'\s+'), ' ').trim();
}

/// Roda em um isolate (arquivos de ~14 MB): só devolve texto.
Leitura lerLinhas(Uint8List bytes) {
  // No Smart Report os <th> vêm soltos (fora de <tr>): envolvemos cada sequência em um <tr>.
  final html = latin1
      .decode(bytes)
      .replaceAllMapped(RegExp(r'((?:<th\b[^>]*>[\s\S]*?<\/th>\s*)+)', caseSensitive: false), (m) => '<tr>${m[1]}</tr>');
  final reTr = RegExp(r'<tr\b((?:(?!<tr\b)[\s\S])*?)<\/tr>', caseSensitive: false);
  final reTd = RegExp(r'<t[dh]\b[^>]*>([\s\S]*?)<\/t[dh]>', caseSensitive: false);
  final linhas = <List<String>>[];
  for (final m in reTr.allMatches(html)) {
    final celulas = [for (final c in reTd.allMatches(m[1]!)) _limpar(c[1]!)];
    if (celulas.isNotEmpty && celulas.any((c) => c != '')) linhas.add(celulas);
  }
  final t = RegExp(r'<h1>\s*(?:Mensal|Quinzenal)\s*-\s*([^<]+)<\/h1>', caseSensitive: false).firstMatch(html);
  return Leitura(linhas, t?[1]?.trim() ?? '');
}

double? numBR(String? s) {
  if (s == null) return null;
  final t = s.replaceAll(RegExp(r'\s'), '');
  if (t.isEmpty || t == '-') return null;
  final n = double.tryParse(t.replaceAll('.', '').replaceAll(',', '.'));
  return (n == null || n.isNaN || n.isInfinite) ? null : n;
}

DateTime? dataBR(String? s) {
  final m = RegExp(r'^(\d{2})\/(\d{2})\/(\d{4})$').firstMatch(s ?? '');
  return m == null ? null : DateTime.utc(int.parse(m[3]!), int.parse(m[2]!), int.parse(m[1]!));
}

/// "2026-08-02 14:10:06" (horário de Brasília) -> DateTime em UTC.
DateTime? dataHora(String? s) {
  final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2}) (\d{2}):(\d{2}):(\d{2})$').firstMatch(s ?? '');
  if (m == null) return null;
  return DateTime.utc(int.parse(m[1]!), int.parse(m[2]!), int.parse(m[3]!), int.parse(m[4]!) + 3, int.parse(m[5]!), int.parse(m[6]!));
}

String _dia(DateTime d) => d.toUtc().toIso8601String().substring(0, 10);

bool _h(List<String> cab, List<String> nomes) => nomes.every(cab.contains);

String? _tipoDaLinha(List<String> c) {
  if (_h(c, ['Data', 'nrVeiculos', 'nrMaxVeicFx'])) return 'resumo_diario';
  if (_h(c, ['Data', 'manha_p', 'tarde_r'])) return 'cumprimento_turno';
  if (_h(c, ['Data', 'Linha', 'Fx_Hor', 'Partidas'])) return 'partidas_faixa';
  if (_h(c, ['Data', 'Linha', 'kmTotal', 'nrViagens'])) return 'linhas_diario';
  if (_h(c, ['Data', 'Fx_Hor', 'Nr_Veiculos', 'Nr_Viagens'])) return 'resumo_faixa';
  if (_h(c, ['Data', 'Motorista', 'statusSaida'])) return 'excecao';
  if (_h(c, ['Data', 'Prefixo', 'Fx_Hor', 'inicioRealizado'])) return 'viagens';
  if (_h(c, ['Catraca', 'Antecipados'])) return 'passageiros';
  if (_h(c, ['Série', 'Saldo Final'])) return 'saldos_serie';
  if (_h(c, ['Total Vendas', 'Crédito Circulante'])) return 'vendas_diario';
  return null;
}

/// Um arquivo pode ter mais de uma tabela (ex.: Saldos). Devolve um segmento por cabeçalho.
List<Segmento> detectar(List<List<String>> linhas, String titulo) {
  final segs = <Segmento>[];
  for (var i = 0; i < linhas.length; i++) {
    final tipo = _tipoDaLinha(linhas[i]);
    if (tipo == null) continue;
    String? sub;
    if (tipo == 'excecao') {
      final t = titulo.toLowerCase();
      sub = RegExp('realizad').hasMatch(t)
          ? 'nao_realizada'
          : RegExp('termin').hasMatch(t)
              ? 'nao_terminada'
              : RegExp('inici').hasMatch(t)
                  ? 'nao_iniciada'
                  : null;
    }
    segs.add(Segmento(tipo, sub, linhas[i], i + 1, linhas.length));
  }
  for (var k = 0; k + 1 < segs.length; k++) {
    segs[k].fim = segs[k + 1].inicio - 1;
  }
  return segs;
}

String _hashLinha(List<String> partes) =>
    sha1.convert(utf8.encode(partes.join('\u0001'))).toString().substring(0, 20);

final _reTotal = RegExp(r'^(total|média|soma)', caseSensitive: false);
final _reMesDia = RegExp(r'^(\d{4})-(\d{2})$');

/// Converte as linhas em documentos { colecao, _id, ... }. O código do motorista (dado pessoal)
/// só sai cifrado.
Future<List<Map<String, dynamic>>> converter(List<List<String>> linhas, Segmento seg, Cripto cripto) async {
  final out = <Map<String, dynamic>>[];
  final vistos = <String, int>{};
  String idUnico(String base) {
    final n = (vistos[base] ?? 0) + 1;
    vistos[base] = n;
    return n == 1 ? base : '$base#$n';
  }

  final idx = {for (var i = 0; i < seg.cab.length; i++) seg.cab[i]: i};
  String g(List<String> c, String nome) {
    final i = idx[nome];
    return (i == null || i >= c.length) ? '' : c[i];
  }

  DateTime? mesDia(List<String> c) {
    final d = _reMesDia.firstMatch(g(c, 'Mês'));
    final dd = g(c, 'Dia');
    if (d == null || !RegExp(r'^\d{1,2}$').hasMatch(dd)) return null;
    return DateTime.utc(int.parse(d[1]!), int.parse(d[2]!), int.parse(dd));
  }

  for (final c in linhas.sublist(seg.inicio, seg.fim)) {
    if (c.any(_reTotal.hasMatch)) continue; // totais são recalculáveis
    final data = dataBR(g(c, 'Data'));

    switch (seg.tipo) {
      case 'resumo_diario':
        if (data == null) break;
        out.add({
          'colecao': 'resumo_diario', '_id': _dia(data), 'data': data, 'diaSemana': g(c, 'diaSem'),
          'nrVeiculos': numBR(g(c, 'nrVeiculos')), 'nrMaxVeicFx': numBR(g(c, 'nrMaxVeicFx')),
          'nrViagensProgr': numBR(g(c, 'nrViagensProgr')), 'nrViagensRealiz': numBR(g(c, 'nrViagensRealiz')),
          'difViagens': numBR(g(c, 'Dif Viagens')), 'kmProd': numBR(g(c, 'kmProd')),
          'kmImprod': numBR(g(c, 'kmImprod')), 'kmTotal': numBR(g(c, 'kmTotal')),
        });
      case 'cumprimento_turno':
        if (data == null) break;
        out.add({
          'colecao': 'cumprimento_turno', '_id': _dia(data), 'data': data,
          'manhaProg': numBR(g(c, 'manha_p')), 'manhaReal': numBR(g(c, 'manha_r')),
          'tardeProg': numBR(g(c, 'tarde_p')), 'tardeReal': numBR(g(c, 'tarde_r')),
          'noiteProg': numBR(g(c, 'noite_p')), 'noiteReal': numBR(g(c, 'noite_r')),
          'programadas': numBR(g(c, 'programadas')), 'realizadas': numBR(g(c, 'realizadas')),
        });
      case 'linhas_diario':
        if (data == null) break;
        out.add({
          'colecao': 'linhas_diario', '_id': '${_dia(data)}|${g(c, 'Linha')}', 'data': data, 'linha': g(c, 'Linha'),
          'kmTotal': numBR(g(c, 'kmTotal')), 'nrViagens': numBR(g(c, 'nrViagens')),
        });
      case 'resumo_faixa':
        if (data == null) break;
        out.add({
          'colecao': 'resumo_faixa', '_id': '${_dia(data)}|${g(c, 'Fx_Hor')}', 'data': data, 'faixa': g(c, 'Fx_Hor'),
          'nrVeiculos': numBR(g(c, 'Nr_Veiculos')), 'nrViagens': numBR(g(c, 'Nr_Viagens')),
        });
      case 'partidas_faixa':
        if (data == null) break;
        out.add({
          'colecao': 'partidas_faixa', '_id': idUnico('${_dia(data)}|${g(c, 'Linha')}|${g(c, 'Fx_Hor')}'),
          'data': data, 'linha': g(c, 'Linha'), 'faixa': g(c, 'Fx_Hor'),
          'nrVeiculos': numBR(g(c, 'Nr_Veiculos')), 'nrViagens': numBR(g(c, 'Nr_Viagens')), 'partidas': g(c, 'Partidas'),
        });
      case 'viagens':
        if (data == null) break;
        out.add({
          'colecao': 'viagens', '_id': idUnico(_hashLinha(c)), 'data': data, 'linha': g(c, 'Linha'),
          'prefixo': g(c, 'Prefixo'), 'atividade': g(c, 'Atividade'), 'sentido': g(c, 'Sentido'), 'faixa': g(c, 'Fx_Hor'),
          'inicioRealizado': dataHora(g(c, 'inicioRealizado')), 'fimRealizado': dataHora(g(c, 'fimRealizado')),
          'kmProd': numBR(g(c, 'kmProd')), 'kmImprod': numBR(g(c, 'kmImprod')), 'kmTotal': numBR(g(c, 'kmTotal')),
        });
      case 'excecao':
        if (data == null) break;
        final mot = g(c, 'Motorista');
        final sub = seg.sub ?? 'desconhecida';
        out.add({
          'colecao': 'viagens_excecoes', '_id': idUnico('$sub|${_hashLinha(c)}'), 'tipo': sub, 'data': data,
          'linha': g(c, 'Linha'), 'atendimento': g(c, 'Atendimento'), 'prefixo': g(c, 'Prefixo'), 'atividade': g(c, 'Atividade'),
          'motoristaCif': mot.isEmpty ? null : await cripto.cifrar(mot), // PESSOAL: nunca em claro
          'motoristaIdx': mot.isEmpty ? null : await cripto.indice(mot),
          'sentido': g(c, 'Sentido'), 'tabela': g(c, 'Tabela'),
          'statusSaida': g(c, 'statusSaida').isEmpty ? null : g(c, 'statusSaida'),
          'statusChegada': g(c, 'statusChegada').isEmpty ? null : g(c, 'statusChegada'),
          'inicioProgramado': dataHora(g(c, 'inicioProgramado')), 'inicioRealizado': dataHora(g(c, 'inicioRealizado')),
          'fimProgramado': dataHora(g(c, 'fimProgramado')), 'fimRealizado': dataHora(g(c, 'fimRealizado')),
          'kmProd': numBR(g(c, 'kmProd')),
        });
      case 'passageiros':
        final dPass = mesDia(c);
        if (dPass == null) break;
        out.add({
          'colecao': 'passageiros_diario', '_id': _dia(dPass), 'data': dPass, 'catraca': numBR(g(c, 'Catraca')),
          'antecipados': numBR(g(c, 'Antecipados')), 'naoPagantes': numBR(g(c, 'Não Pagantes')),
          'total': numBR(g(c, 'Total Passageiros')),
        });
      case 'saldos_serie':
        final dSaldo = mesDia(c);
        if (dSaldo == null) break;
        out.add({
          'colecao': 'saldos_diario', '_id': '${_dia(dSaldo)}|${g(c, 'Série')}', 'data': dSaldo, 'serie': g(c, 'Série'),
          'creditosTransferidos': c.length > 3 ? numBR(c[3]) : null, 'saldoFinal': numBR(g(c, 'Saldo Final')),
        });
      case 'vendas_diario':
        final dVenda = mesDia(c);
        if (dVenda == null) break;
        out.add({
          'colecao': 'vendas_diario', '_id': _dia(dVenda), 'data': dVenda, 'totalVendas': numBR(g(c, 'Total Vendas')),
          'totalUtilizacao': numBR(g(c, 'Total Utilização')), 'creditoCirculante': numBR(g(c, 'Crédito Circulante')),
        });
    }
  }
  return out;
}

/// Nomes para mostrar na tela.
const rotulosTipo = {
  'resumo_diario': 'Resumo geral',
  'cumprimento_turno': 'Cumprimento',
  'partidas_faixa': 'Partidas por faixa',
  'linhas_diario': 'Linhas',
  'resumo_faixa': 'Faixa horária',
  'viagens': 'Viagens',
  'nao_realizada': 'Não realizadas',
  'nao_terminada': 'Não terminadas',
  'nao_iniciada': 'Não iniciadas',
  'excecao': 'Ocorrências',
  'passageiros': 'Passageiros',
  'saldos_serie': 'Saldos',
  'vendas_diario': 'Vendas',
};
