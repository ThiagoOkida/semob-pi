import '../core/filtro.dart';
import '../core/format.dart';
import 'api.dart';
import 'modelos.dart' show Kpi, DayPoint, ReceitaDia, LinhaKm, Ocorrencia, TvCard, TvAlert;

double _n(Object? v) => v is num ? v.toDouble() : 0.0;

DateTime _dia(Object? v) {
  final p = (v as String).split('-');
  return DateTime(int.parse(p[0]), int.parse(p[1]), int.parse(p[2]));
}

String _periodo(Object? p) {
  final m = p as Map;
  return '${fmtDay(_dia(m['de']))} a ${fmtDate(_dia(m['ate']))}';
}

String _variacao(Object? v, [String contra = 'sobre o período anterior']) {
  if (v is! num) return 'Sem período anterior para comparar';
  final x = v.toDouble();
  final sinal = x > 0 ? '+' : (x < 0 ? '−' : '');
  return '$sinal${fmtDec(x.abs(), 1)}% $contra';
}

String _periodoTexto(String t) => t.replaceAllMapped(
      RegExp(r'(\d{4})-(\d{2})-(\d{2})'),
      (m) => '${m[3]}/${m[2]}/${m[1]}',
    );

String _f(String caminho) => Filtro.iso == null ? caminho : '$caminho?ate=${Filtro.iso}';

Map<String, dynamic> _m(Object? v) => (v as Map).cast<String, dynamic>();
List<Map<String, dynamic>> _lista(Object? v) => [for (final e in (v as List)) _m(e)];

//  Conferência
class RegraConf {
  RegraConf(this.titulo, this.detalhe, this.ok, this.pendente);
  final String titulo, detalhe;
  final bool ok, pendente;
}

class ConferenciaDados {
  ConferenciaDados(this.periodo, this.regras);
  final String periodo;
  final List<RegraConf> regras;
  int get conferidas => regras.where((r) => r.ok).length;
}

//  Visão geral
class VisaoGeralDados {
  VisaoGeralDados(this.periodo, this.kpis, this.serie, this.conferencia);
  final String periodo;
  final List<Kpi> kpis;
  final List<DayPoint> serie; 
  final ConferenciaDados conferencia;
}

//  Demanda
class DemandaDados {
  DemandaDados(this.periodo, this.total, this.pagantes, this.gratuidades, this.serie, this.comparativo);
  final String periodo;
  final double total, pagantes, gratuidades;
  final List<DayPoint> serie; 
  final List<({DateTime data, double total})> comparativo;
}

//  Receita
class ReceitaDados {
  ReceitaDados(this.periodo, this.kpis, this.dias, this.credito, this.creditoDatas, this.diasDeUso);
  final String periodo;
  final List<Kpi> kpis;
  final List<ReceitaDia> dias; 
  final List<double> credito; 
  final List<DateTime> creditoDatas;
  final double? diasDeUso;
}

//   Quilometragem
class KmDados {
  KmDados(this.periodo, this.kpis, this.linhas);
  final String periodo;
  final List<Kpi> kpis;
  final List<LinhaKm> linhas;
}

//   Ocorrências
class OcorrenciasDados {
  OcorrenciasDados(this.periodo, this.total, this.naoRealizadas, this.naoTerminadas, this.naoIniciadas, this.itens);
  final String periodo;
  final int total, naoRealizadas, naoTerminadas, naoIniciadas;
  final List<Ocorrencia> itens;
}

//   Modo TV
class TvPainel {
  TvPainel(this.nome, this.titulo, this.cards, this.graficoTitulo, this.legenda, this.alertas, this.valores, this.rotulos);
  final String nome, titulo, graficoTitulo, legenda;
  final List<TvCard> cards;
  final List<TvAlert> alertas;
  final List<double> valores;
  final List<String> rotulos;
}

class TvDados {
  TvDados(this.paineis, this.dadosAte);
  final List<TvPainel> paineis;
  final String dadosAte;
}

class Repositorio {
  static Future<ConferenciaDados> conferencia() async {
    final j = await Api.obter(_f('/indicadores/conferencia'));
    return _conferencia(j);
  }

  static ConferenciaDados _conferencia(Map<String, dynamic> j) => ConferenciaDados(
        _periodo(j['periodo']),
        [
          for (final r in _lista(j['regras']))
            RegraConf(r['titulo'] as String, r['detalhe'] as String, r['ok'] == true, r['pendente'] == true),
        ],
      );

  static Future<({DateTime min, DateTime max})>? _limites;

  static Future<({DateTime min, DateTime max})> limitesDatas() {
    return _limites ??= Api.obter('/indicadores/conferencia').then((j) {
      final p = _m(j['periodo']);
      return (min: _dia(p['de']), max: _dia(p['ate']));
    }).catchError((Object e) {
      _limites = null;
      throw e;
    });
  }

  static Future<VisaoGeralDados> visaoGeral() async {
    final r = await Future.wait([
      Api.obter(_f('/indicadores/visao-geral')),
      Api.obter(_f('/indicadores/conferencia')),
    ]);
    final j = r[0];
    final k = _m(j['kpis']);
    final km = _m(k['kmProdutivo']);
    final viag = _m(k['viagensRealizadas']);
    final pag = _m(k['passageirosPagantes']);
    final grat = _m(k['gratuidades']);
    final tot = _m(k['totalPassageiros']);
    final cumpr = viag['cumprimentoPct'];
    return VisaoGeralDados(
      _periodo(j['periodo']),
      [
        Kpi('Quilometragem produtiva', fmtDec(_n(km['valor']), 1), _variacao(km['variacaoPct']), unit: 'km'),
        Kpi(
          'Viagens realizadas',
          fmtInt(_n(viag['valor'])),
          cumpr is num ? '${fmtDec(cumpr.toDouble(), 1)}% do programado' : _variacao(viag['variacaoPct']),
          of: 'de ${fmtInt(_n(viag['programadas']))}',
        ),
        Kpi('Passageiros pagantes', fmtInt(_n(pag['valor'])), _variacao(pag['variacaoPct'])),
        Kpi('Gratuidades', fmtInt(_n(grat['valor'])), _variacao(grat['variacaoPct'])),
        Kpi('Total de passageiros', fmtInt(_n(tot['valor'])), _variacao(tot['variacaoPct'])),
      ],
      [
        for (final d in _lista(j['serie']))
          if (d['passageiros'] != null)
            DayPoint(_dia(d['data']), _n(d['passageiros']) / 1000, _n(d['gratuidades']) / 1000, _n(d['pagantes']) / 1000),
      ],
      _conferencia(r[1]),
    );
  }

  static Future<DemandaDados> demanda() async {
    final j = await Api.obter(_f('/indicadores/demanda'));
    final k = _m(j['kpis']);
    return DemandaDados(
      _periodo(j['periodo']),
      _n(_m(k['total'])['valor']),
      _n(_m(k['pagantes'])['valor']),
      _n(_m(k['gratuidades'])['valor']),
      [
        for (final d in _lista(j['serie']))
          DayPoint(_dia(d['data']), _n(d['total']) / 1000, _n(d['gratuidades']) / 1000, _n(d['pagantes']) / 1000),
      ],
      [
        for (final d in _lista(j['comparativoMesmoDiaSemana'])) (data: _dia(d['data']), total: _n(d['total'])),
      ],
    );
  }

  static Future<ReceitaDados> receita() async {
    final j = await Api.obter(_f('/indicadores/receita'));
    final k = _m(j['kpis']);
    final catraca = _m(k['receitaCatracaEstimada']);
    final venda = _m(k['vendaAntecipada']);
    final uso = _m(k['usoCreditos']);
    final circ = _m(k['creditoCirculante']);
    final per = _m(j['periodo']);
    final dias = _n(per['dias']);
    final tarifa = _n(j['tarifa']);
    final credito = circ['valor'];
    final usoPorDia = dias > 0 ? _n(uso['valor']) / dias : 0.0;
    final diasDeUso = (credito is num && usoPorDia > 0) ? credito.toDouble() / usoPorDia : null;
    final serie = _lista(j['serie']);
    return ReceitaDados(
      _periodo(per),
      [
        Kpi(
          'Receita de catraca (estimada)',
          'R\$ ${fmtInt(_n(catraca['valor']))}',
          '${_variacao(catraca['variacaoPct'])}.\nPassageiros de catraca × R\$ ${fmtDec(tarifa, 2)}',
          conferido: false,
        ),
        Kpi('Venda antecipada', 'R\$ ${fmtInt(_n(venda['valor']))}', _variacao(venda['variacaoPct']), conferido: false),
        Kpi('Uso de créditos', 'R\$ ${fmtInt(_n(uso['valor']))}', 'Antecipados × tarifa. ${_variacao(uso['variacaoPct'])}'),
        Kpi(
          'Crédito circulante',
          credito is num ? 'R\$ ${fmtInt(credito)}' : '—',
          diasDeUso == null ? 'Sem vendas importadas' : 'Cerca de ${fmtDec(diasDeUso, 1)} dias de uso',
          conferido: false,
        ),
      ],
      [
        for (final d in serie) ReceitaDia(_dia(d['data']), _n(d['receitaCatraca']) / 1000, _n(d['vendaAntecipada']) / 1000),
      ],
      [
        for (final d in serie)
          if (d['creditoCirculante'] is num) _n(d['creditoCirculante']) / 1000,
      ],
      [
        for (final d in serie)
          if (d['creditoCirculante'] is num) _dia(d['data']),
      ],
      diasDeUso,
    );
  }

  static Future<KmDados> quilometragem() async {
    final j = await Api.obter(_f('/indicadores/quilometragem'));
    final k = _m(j['kpis']);
    final prod = _m(k['kmProdutivo']);
    final imp = _m(k['kmImprodutivo']);
    final viag = _m(k['viagensRealizadas']);
    final medio = k['kmMedioPorViagem'];
    final pctImp = imp['percentualDoTotal'];
    final cumpr = viag['cumprimentoPct'];
    return KmDados(
      _periodo(j['periodo']),
      [
        Kpi('Km produtivo', fmtDec(_n(prod['valor']), 1), _variacao(prod['variacaoPct']), unit: 'km'),
        Kpi(
          'Km improdutivo',
          fmtDec(_n(imp['valor']), 1),
          pctImp is num ? '${fmtDec(pctImp.toDouble(), 1)}% do total. Não remunerado' : 'Não remunerado',
          unit: 'km',
          conferido: false,
        ),
        Kpi(
          'Viagens realizadas',
          fmtInt(_n(viag['valor'])),
          cumpr is num ? '${fmtDec(cumpr.toDouble(), 2)}% do programado' : '',
          of: 'de ${fmtInt(_n(viag['programadas']))}',
        ),
        Kpi('Km médio por viagem', medio is num ? fmtDec(medio.toDouble(), 2) : '—', 'Todas as linhas', unit: 'km', conferido: false),
      ],
      [
        for (final l in _lista(j['linhas']))
          LinhaKm(l['linha'] as String, l['nome'] as String, _n(l['viagens']).round(), _n(l['km'])),
      ],
    );
  }

  static Future<OcorrenciasDados> ocorrencias() async {
    final j = await Api.obter(_f('/indicadores/ocorrencias'));
    final t = _m(j['totais']);
    return OcorrenciasDados(
      _periodo(j['periodo']),
      _n(t['total']).round(),
      _n(t['naoRealizadas']).round(),
      _n(t['naoTerminadas']).round(),
      _n(t['naoIniciadas']).round(),
      [
        for (final o in _lista(j['ocorrencias']))
          Ocorrencia(fmtDate(_dia(o['data'])), o['linha'] as String, o['nome'] as String, o['situacao'] as String,
              o['horario'] as String),
      ],
    );
  }

  //  Modo TV
  static String _kindVar(Object? v) => v is! num ? 'neutral' : (v >= 0 ? 'ok' : 'warn');

  static Future<List<int>> baixarRelatorio(String id) => Api.baixar('/importacoes/$id/arquivo');

  static Future<TvDados> tv() async {
    final r = <Map<String, dynamic>>[
      await Api.obter(_f('/indicadores/visao-geral')),
      await Api.obter(_f('/indicadores/demanda')),
      await Api.obter(_f('/indicadores/quilometragem')),
      await Api.obter(_f('/indicadores/ocorrencias')),
      await Api.obter(_f('/indicadores/conferencia')),
    ];
    final vg = r[0], dem = r[1], km = r[2], oc = r[3], conf = r[4];

    final itensOc = _lista(oc['ocorrencias']);
    final porLinha = <String, int>{};
    for (final o in itensOc) {
      final l = (o['linha'] ?? '') as String;
      porLinha[l] = (porLinha[l] ?? 0) + 1;
    }
    final linhasOc = porLinha.keys.toList()..sort((a, b) => porLinha[b]!.compareTo(porLinha[a]!));
    final totaisOc = _m(oc['totais']);

    //  1. Visão geral
    final k = _m(vg['kpis']);
    final kTot = _m(k['totalPassageiros']);
    final kPag = _m(k['passageirosPagantes']);
    final kGra = _m(k['gratuidades']);
    final kKm = _m(k['kmProdutivo']);
    final kVia = _m(k['viagensRealizadas']);
    final cumpr = kVia['cumprimentoPct'];
    final serieVg = _lista(vg['serie']);
    final comPass = [for (final d in serieVg) if (d['passageiros'] != null) d];
    final alertasVg = <TvAlert>[
      for (final rg in _lista(conf['regras']))
        if (rg['ok'] != true) TvAlert('Conferência', rg['detalhe'] as String, rg['pendente'] == true ? 'warn' : 'bad'),
    ];
    if (alertasVg.isEmpty) alertasVg.add(const TvAlert('Conferência', 'Todas as regras conferidas', 'ok'));
    for (final l in linhasOc.take(2)) {
      alertasVg.add(TvAlert('Linha $l', '${porLinha[l]} viagens com ocorrência no período', 'bad'));
    }
    final painelVg = TvPainel(
      'Visão geral',
      'Visão geral da operação',
      [
        TvCard('Passageiros', fmtInt(_n(kTot['valor'])), _variacao(kTot['variacaoPct'], 'vs período anterior'), _kindVar(kTot['variacaoPct'])),
        TvCard('Pagantes', fmtInt(_n(kPag['valor'])), _variacao(kPag['variacaoPct'], 'vs período anterior'), _kindVar(kPag['variacaoPct'])),
        TvCard('Gratuidades', fmtInt(_n(kGra['valor'])), _variacao(kGra['variacaoPct'], 'vs período anterior'), _kindVar(kGra['variacaoPct'])),
        TvCard('Km produtivo', fmtInt(_n(kKm['valor'])), _variacao(kKm['variacaoPct'], 'vs período anterior'), _kindVar(kKm['variacaoPct'])),
        TvCard(
          'Viagens realizadas',
          cumpr is num ? '${fmtDec(cumpr.toDouble(), 1)}%' : '—',
          '${fmtInt(_n(kVia['valor']))} de ${fmtInt(_n(kVia['programadas']))} programadas',
          cumpr is num && cumpr >= 99 ? 'ok' : 'warn',
        ),
      ],
      'Passageiros por dia · ${_periodo(vg['periodo'])}',
      'Passageiros (mil)',
      alertasVg.take(4).toList(),
      [for (final d in comPass) _n(d['passageiros']) / 1000],
      [for (final d in comPass) fmtDay(_dia(d['data']))],
    );

    //  2. Demanda
    final kd = _m(dem['kpis']);
    final total = _n(_m(kd['total'])['valor']);
    final pagantes = _n(_m(kd['pagantes'])['valor']);
    final gratuidades = _n(_m(kd['gratuidades'])['valor']);
    final media = kd['mediaDiaUtil'];
    final serieDem = _lista(dem['serie']);
    final comp = _lista(dem['comparativoMesmoDiaSemana']);
    String pct(double v) => total > 0 ? '${fmtDec(v / total * 100, 0)}%' : '—';
    final alertasDem = <TvAlert>[];
    if (comp.length >= 3) {
      final antes = [for (final c in comp.sublist(0, comp.length - 1)) _n(c['total'])]..sort();
      final m = antes.length ~/ 2;
      final med = antes.length.isOdd ? antes[m] : (antes[m - 1] + antes[m]) / 2;
      if (med > 0) {
        final v = (_n(comp.last['total']) / med - 1) * 100;
        alertasDem.add(TvAlert(
          'Último dia útil comparado',
          '${fmtDec(v.abs(), 1)}% ${v < 0 ? 'abaixo' : 'acima'} da mediana do mesmo dia da semana',
          v < -10 ? 'bad' : (v < 0 ? 'warn' : 'ok'),
        ));
      }
    }
    if (serieDem.isNotEmpty) {
      final ordenada = [...serieDem]..sort((a, b) => _n(b['total']).compareTo(_n(a['total'])));
      alertasDem.add(TvAlert('Maior demanda', '${fmtDate(_dia(ordenada.first['data']))} · ${fmtInt(_n(ordenada.first['total']))} passageiros', 'ok'));
      alertasDem.add(TvAlert('Menor demanda', '${fmtDate(_dia(ordenada.last['data']))} · ${fmtInt(_n(ordenada.last['total']))} passageiros', 'neutral'));
    }
    final painelDem = TvPainel(
      'Demanda',
      'Demanda de passageiros',
      [
        TvCard('Passageiros', fmtInt(total), _variacao(_m(kd['total'])['variacaoPct'], 'vs período anterior'), _kindVar(_m(kd['total'])['variacaoPct'])),
        TvCard('Média por dia útil', media is num ? fmtInt(media) : '—', 'no período'),
        TvCard('Pagantes', pct(pagantes), '${fmtInt(pagantes)} passageiros'),
        TvCard('Gratuidades', pct(gratuidades), '${fmtInt(gratuidades)} passageiros'),
        TvCard(
          'Último dia',
          serieDem.isEmpty ? '—' : fmtInt(_n(serieDem.last['total'])),
          serieDem.isEmpty ? '' : fmtDate(_dia(serieDem.last['data'])),
        ),
      ],
      'Passageiros por dia · ${_periodo(dem['periodo'])}',
      'Passageiros (mil)',
      alertasDem,
      [for (final d in serieDem) _n(d['total']) / 1000],
      [for (final d in serieDem) fmtDay(_dia(d['data']))],
    );

    //  3. Quilometragem
    final kk = _m(km['kpis']);
    final kProd = _m(kk['kmProdutivo']);
    final kImp = _m(kk['kmImprodutivo']);
    final kVi = _m(kk['viagensRealizadas']);
    final cumprKm = kVi['cumprimentoPct'];
    final medio = kk['kmMedioPorViagem'];
    final linhasKm = _lista(km['linhas'])..sort((a, b) => _n(b['km']).compareTo(_n(a['km'])));
    final alertasKm = <TvAlert>[
      TvAlert(
        'Cumprimento das viagens',
        cumprKm is num ? '${fmtDec(cumprKm.toDouble(), 2)}% do programado' : 'Sem programação no período',
        cumprKm is num && cumprKm >= 99 ? 'ok' : 'warn',
      ),
      for (final l in linhasKm.take(3))
        TvAlert('Linha ${l['linha']}', '${fmtInt(_n(l['km']))} km · ${fmtInt(_n(l['viagens']))} viagens', 'neutral'),
    ];
    final painelKm = TvPainel(
      'Quilometragem',
      'Quilometragem da frota',
      [
        TvCard('Km produtivo', fmtInt(_n(kProd['valor'])), _variacao(kProd['variacaoPct'], 'vs período anterior'), _kindVar(kProd['variacaoPct'])),
        TvCard(
          'Km improdutivo',
          fmtInt(_n(kImp['valor'])),
          kImp['percentualDoTotal'] is num ? '${fmtDec((kImp['percentualDoTotal'] as num).toDouble(), 1)}% do total' : '',
          'warn',
        ),
        TvCard(
          'Viagens realizadas',
          fmtInt(_n(kVi['valor'])),
          'de ${fmtInt(_n(kVi['programadas']))} programadas',
          cumprKm is num && cumprKm >= 99 ? 'ok' : 'warn',
        ),
        TvCard('Km médio por viagem', medio is num ? fmtDec(medio.toDouble(), 2) : '—', 'todas as linhas'),
        TvCard('Linhas em operação', '${linhasKm.length}', 'com viagens no período'),
      ],
      'Km produtivo por dia · ${_periodo(vg['periodo'])}',
      'Km produtivo (mil)',
      alertasKm,
      [for (final d in serieVg) if (d['kmProd'] != null) _n(d['kmProd']) / 1000],
      [for (final d in serieVg) if (d['kmProd'] != null) fmtDay(_dia(d['data']))],
    );

    //  4. Ocorrências
    final perOc = _m(oc['periodo']);
    final deOc = _dia(perOc['de']);
    final ateOc = _dia(perOc['ate']);
    final porDia = <String, int>{};
    for (final o in itensOc) {
      final d = o['data'] as String;
      porDia[d] = (porDia[d] ?? 0) + 1;
    }
    final valoresOc = <double>[];
    final rotulosOc = <String>[];
    for (var d = deOc; !d.isAfter(ateOc); d = DateTime(d.year, d.month, d.day + 1)) {
      final chave = '${d.year}-${two(d.month)}-${two(d.day)}';
      valoresOc.add((porDia[chave] ?? 0).toDouble());
      rotulosOc.add(fmtDay(d));
    }
    final maisLinha = linhasOc.isEmpty ? null : linhasOc.first;
    final alertasOc = <TvAlert>[
      for (final l in linhasOc.take(3))
        TvAlert('Linha $l', '${porLinha[l]} viagens com ocorrência', (porLinha[l] ?? 0) >= 5 ? 'bad' : 'warn'),
      if (itensOc.isNotEmpty)
        TvAlert(
          'Mais recente',
          '${fmtDate(_dia(itensOc.first['data']))} · linha ${itensOc.first['linha']} · ${itensOc.first['horario']} · ${itensOc.first['situacao']}',
          'neutral',
        ),
    ];
    if (alertasOc.isEmpty) alertasOc.add(const TvAlert('Ocorrências', 'Nenhuma ocorrência no período', 'ok'));
    final nOc = _n(totaisOc['total']).round();
    final painelOc = TvPainel(
      'Ocorrências',
      'Ocorrências no período',
      [
        TvCard('Viagens com ocorrência', '$nOc', _periodo(perOc), nOc > 0 ? 'warn' : 'ok'),
        TvCard('Não realizadas', '${_n(totaisOc['naoRealizadas']).round()}', 'viagem que não saiu', 'bad'),
        TvCard('Não terminadas', '${_n(totaisOc['naoTerminadas']).round()}', 'viagem interrompida', 'warn'),
        TvCard('Não iniciadas', '${_n(totaisOc['naoIniciadas']).round()}', 'viagem sem início', 'warn'),
        TvCard('Linha com mais casos', maisLinha ?? '—', maisLinha == null ? 'sem ocorrências' : '${porLinha[maisLinha]} viagens', maisLinha == null ? 'ok' : 'bad'),
      ],
      'Ocorrências por dia · ${_periodo(perOc)}',
      'Viagens com ocorrência',
      alertasOc,
      valoresOc,
      rotulosOc,
    );

    return TvDados([painelVg, painelDem, painelKm, painelOc], fmtDate(_dia(_m(vg['periodo'])['ate'])));
  }

  static Future<List<UsuarioApi>> usuarios() async {
    final j = await Api.obter('/usuarios');
    return [
      for (final u in _lista(j['usuarios']))
        UsuarioApi(u['id'] as String, u['nome'] as String, u['email'] as String, u['perfil'] as String, u['ativo'] == true),
    ];
  }

  static Future<void> criarUsuario({
    required String nome,
    required String email,
    required String senha,
    required String perfil,
  }) async {
    await Api.enviarJson('POST', '/usuarios', {'nome': nome, 'email': email, 'senha': senha, 'perfil': perfil});
  }

  static Future<void> definirAtivo(String id, bool ativo) async {
    await Api.enviarJson('PATCH', '/usuarios/$id', {'ativo': ativo});
  }

  //  Importações
  static Future<List<ImportacaoApi>> importacoes() async {
    final j = await Api.obter('/importacoes');
    return [
      for (final i in _lista(j['importacoes']))
        ImportacaoApi(
          id: i['id'] as String,
          arquivo: (i['arquivo'] ?? '') as String,
          tipo: (i['tipo'] ?? '') as String,
          periodo: _periodoTexto((i['periodo'] ?? '') as String),
          registros: i['registros'] is num ? fmtInt(i['registros'] as num) : '—',
          situacao: (i['situacao'] ?? '') as String,
          por: i['por'] as String?,
          enviadoPor: (i['enviadoPor'] ?? '—') as String,
          enviadoEm: DateTime.tryParse((i['enviadoEm'] ?? '') as String)?.toLocal(),
          erro: i['erro'] as String?,
        ),
    ];
  }

  static Future<void> enviarRelatorio(String nome, List<int> bytes) async {
    await Api.enviarArquivo('/importacoes', nome, bytes);
  }

  static Future<void> aprovarImportacao(String id) async {
    await Api.acionar('/importacoes/$id/aprovar');
  }

  static Future<void> recusarImportacao(String id) async {
    await Api.acionar('/importacoes/$id/recusar');
  }
}

class UsuarioApi {
  UsuarioApi(this.id, this.nome, this.email, this.perfil, this.ativo);
  final String id, nome, email, perfil;
  final bool ativo;
  bool get ehAdmin => perfil == 'admin';
  String get perfilRotulo => ehAdmin ? 'Administrador' : 'Funcionário';
}

class ImportacaoApi {
  ImportacaoApi({
    required this.id,
    required this.arquivo,
    required this.tipo,
    required this.periodo,
    required this.registros,
    required this.situacao,
    this.por,
    this.enviadoPor = '—',
    this.enviadoEm,
    this.erro,
  });
  final String id, arquivo, tipo, periodo, registros, situacao, enviadoPor;
  final String? por, erro;
  final DateTime? enviadoEm;
}
