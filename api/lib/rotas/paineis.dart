import 'package:mongo_dart/mongo_dart.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import '../apoio.dart';
import '../servico.dart';
import '../util.dart';

/// Demanda, Receita, Quilometragem, Ocorrências e Conferência.
/// Disponíveis para qualquer usuário logado (admin e funcionário). Nenhuma delas devolve dado pessoal.
void rotasPaineis(Router r, Servico s) {
  r.get('/indicadores/demanda', (Request q) => s.protegido(q, (rq, u) => _demanda(s, rq)));
  r.get('/indicadores/receita', (Request q) => s.protegido(q, (rq, u) => _receita(s, rq)));
  r.get('/indicadores/quilometragem', (Request q) => s.protegido(q, (rq, u) => _quilometragem(s, rq)));
  r.get('/indicadores/ocorrencias', (Request q) => s.protegido(q, (rq, u) => _ocorrencias(s, rq)));
  r.get('/indicadores/conferencia', (Request q) => s.protegido(q, (rq, u) => _conferencia(s, rq)));
}

Response _vazio() => json(200, {'vazio': true, 'mensagem': 'Ainda não há dados importados'});

DateTime _utc(Object? v) => (v as DateTime).toUtc();

// ---------------------------------------------------------------- Demanda
Future<Response> _demanda(Servico s, Request req) async {
  final p = await resolverPeriodo(s, req, diasPadrao: 42);
  if (p == null) return _vazio();

  final pass = await buscar(s, 'passageiros_diario', p.de, p.ate);
  final ant = await buscar(s, 'passageiros_diario', p.antDe, p.antAte);

  final total = soma(pass, 'total');
  final pagantes = soma(pass, 'catraca') + soma(pass, 'antecipados');
  final gratuidades = soma(pass, 'naoPagantes');
  final diasUteis = pass.where((m) => _utc(m['data']).weekday <= 5).toList();

  // Mesmo dia da semana do último dia do período, nas últimas 6 semanas (ex.: todas as quintas).
  final dow = p.ate.weekday;
  final janela = await buscar(s, 'passageiros_diario', p.ate.subtract(const Duration(days: 35)), p.ate);
  final comparativo = [
    for (final m in janela)
      if (_utc(m['data']).weekday == dow) {'data': isoDe(_utc(m['data'])), 'total': numDe(m['total'])},
  ];

  return json(200, {
    'periodo': {'de': isoDe(p.de), 'ate': isoDe(p.ate), 'dias': p.dias},
    'kpis': {
      'total': {'valor': total, 'variacaoPct': variacao(total, soma(ant, 'total'))},
      'pagantes': {
        'valor': pagantes,
        'variacaoPct': variacao(pagantes, soma(ant, 'catraca') + soma(ant, 'antecipados')),
      },
      'gratuidades': {'valor': gratuidades, 'variacaoPct': variacao(gratuidades, soma(ant, 'naoPagantes'))},
      'mediaDiaUtil': diasUteis.isEmpty ? null : soma(diasUteis, 'total') / diasUteis.length,
    },
    'serie': [
      for (final m in pass)
        {
          'data': isoDe(_utc(m['data'])),
          'total': numDe(m['total']),
          'pagantes': numDe(m['catraca']) + numDe(m['antecipados']),
          'gratuidades': numDe(m['naoPagantes']),
        },
    ],
    'comparativoMesmoDiaSemana': comparativo,
  });
}

// ---------------------------------------------------------------- Receita
Future<Response> _receita(Servico s, Request req) async {
  final p = await resolverPeriodo(s, req, diasPadrao: 28);
  if (p == null) return _vazio();
  final tarifa = s.config.tarifa;

  final pass = await buscar(s, 'passageiros_diario', p.de, p.ate);
  final ven = await buscar(s, 'vendas_diario', p.de, p.ate);
  final passAnt = await buscar(s, 'passageiros_diario', p.antDe, p.antAte);
  final venAnt = await buscar(s, 'vendas_diario', p.antDe, p.antAte);

  // No relatório, "Crédito circulante" de cada dia é (vendas - utilização) DAQUELE dia.
  // O crédito circulante de verdade é o acumulado desses valores desde o primeiro dia importado.
  final todasVendas = await buscar(s, 'vendas_diario', DateTime.utc(2000, 1, 1), p.ate);
  final acumulado = <String, double>{};
  var saldo = 0.0;
  for (final m in todasVendas) {
    saldo += numDe(m['creditoCirculante']);
    acumulado[isoDe(_utc(m['data']))] = saldo;
  }

  final porDia = <String, Map<String, dynamic>>{};
  for (final m in pass) {
    final k = isoDe(_utc(m['data']));
    porDia[k] = {
      'data': k,
      'receitaCatraca': numDe(m['catraca']) * tarifa,
      'usoCreditos': numDe(m['antecipados']) * tarifa,
    };
  }
  for (final m in ven) {
    final k = isoDe(_utc(m['data']));
    final d = porDia.putIfAbsent(k, () => {'data': k});
    d['vendaAntecipada'] = numDe(m['totalVendas']);
    d['variacaoCredito'] = numDe(m['creditoCirculante']);
    d['creditoCirculante'] = acumulado[k];
  }
  final serie = porDia.values.toList()..sort((a, b) => (a['data'] as String).compareTo(b['data'] as String));

  final receitaCatraca = soma(pass, 'catraca') * tarifa;
  final usoCreditos = soma(pass, 'antecipados') * tarifa;
  final venda = soma(ven, 'totalVendas');

  return json(200, {
    'periodo': {'de': isoDe(p.de), 'ate': isoDe(p.ate), 'dias': p.dias},
    'tarifa': tarifa,
    'observacao': 'Receita de catraca é uma ESTIMATIVA: passageiros de catraca x tarifa.',
    'kpis': {
      'receitaCatracaEstimada': {'valor': receitaCatraca, 'variacaoPct': variacao(receitaCatraca, soma(passAnt, 'catraca') * tarifa)},
      'vendaAntecipada': {'valor': venda, 'variacaoPct': variacao(venda, soma(venAnt, 'totalVendas'))},
      'usoCreditos': {'valor': usoCreditos, 'variacaoPct': variacao(usoCreditos, soma(passAnt, 'antecipados') * tarifa)},
      'creditoCirculante': {'valor': todasVendas.isEmpty ? null : saldo},
    },
    'serie': serie,
  });
}

// ---------------------------------------------------------------- Quilometragem
Future<Response> _quilometragem(Servico s, Request req) async {
  final p = await resolverPeriodo(s, req, diasPadrao: 31);
  if (p == null) return _vazio();

  final resumo = await buscar(s, 'resumo_diario', p.de, p.ate);
  final ant = await buscar(s, 'resumo_diario', p.antDe, p.antAte);
  final linhas = await buscar(s, 'linhas_diario', p.de, p.ate);

  // O relatório de linhas só traz o código; o nome vem do atendimento das ocorrências.
  final nomes = <String, String>{};
  for (final e in await s.banco.col('viagens_excecoes').find().toList()) {
    final cod = e['linha']?.toString() ?? '';
    final n = nomeDaLinha(e['atendimento']?.toString());
    if (cod.isNotEmpty && n.isNotEmpty) nomes.putIfAbsent(cod, () => n);
  }

  final porLinha = <String, Map<String, double>>{};
  for (final m in linhas) {
    final cod = m['linha'].toString();
    final l = porLinha.putIfAbsent(cod, () => {'km': 0.0, 'viagens': 0.0});
    l['km'] = l['km']! + numDe(m['kmTotal']);
    l['viagens'] = l['viagens']! + numDe(m['nrViagens']);
  }
  final lista = [
    for (final e in porLinha.entries)
      {'linha': e.key, 'nome': nomes[e.key] ?? 'Linha ${e.key}', 'km': e.value['km'], 'viagens': e.value['viagens']},
  ]..sort((a, b) => (a['linha'] as String).compareTo(b['linha'] as String));

  final kmProd = soma(resumo, 'kmProd');
  final kmImp = soma(resumo, 'kmImprod');
  final prog = soma(resumo, 'nrViagensProgr');
  final real = soma(resumo, 'nrViagensRealiz');

  return json(200, {
    'periodo': {'de': isoDe(p.de), 'ate': isoDe(p.ate), 'dias': p.dias},
    'kpis': {
      'kmProdutivo': {'valor': kmProd, 'variacaoPct': variacao(kmProd, soma(ant, 'kmProd'))},
      'kmImprodutivo': {'valor': kmImp, 'percentualDoTotal': (kmProd + kmImp) > 0 ? kmImp / (kmProd + kmImp) * 100 : null},
      'viagensRealizadas': {'valor': real, 'programadas': prog, 'cumprimentoPct': prog > 0 ? real / prog * 100 : null},
      'kmMedioPorViagem': real > 0 ? kmProd / real : null,
    },
    'linhas': lista,
  });
}

// ---------------------------------------------------------------- Ocorrências
const _rotulos = {
  'nao_realizada': 'Não realizada',
  'nao_terminada': 'Não terminada',
  'nao_iniciada': 'Não iniciada',
};

Future<Response> _ocorrencias(Servico s, Request req) async {
  final p = await resolverPeriodo(s, req, diasPadrao: 31);
  if (p == null) return _vazio();
  final limite = (int.tryParse(req.url.queryParameters['limite'] ?? '') ?? 200).clamp(1, 1000).toInt();

  final docs = await buscar(s, 'viagens_excecoes', p.de, p.ate);
  String hora(Object? v) {
    if (v is! DateTime) return '';
    final h = v.toUtc().subtract(const Duration(hours: 3)); // horário de Brasília
    return '${h.hour.toString().padLeft(2, '0')}:${h.minute.toString().padLeft(2, '0')}';
  }

  final itens = [
    for (final m in docs)
      {
        'data': isoDe(_utc(m['data'])),
        'linha': m['linha']?.toString() ?? '',
        'nome': nomeDaLinha(m['atendimento']?.toString()),
        'situacao': _rotulos[m['tipo']] ?? m['tipo'].toString(),
        'horario': hora(m['inicioProgramado']),
      },
  ]..sort((a, b) {
      final c = (b['data'] as String).compareTo(a['data'] as String);
      return c != 0 ? c : (b['horario'] as String).compareTo(a['horario'] as String);
    });

  int conta(String t) => docs.where((m) => m['tipo'] == t).length;
  return json(200, {
    'periodo': {'de': isoDe(p.de), 'ate': isoDe(p.ate), 'dias': p.dias},
    'totais': {
      'naoRealizadas': conta('nao_realizada'),
      'naoTerminadas': conta('nao_terminada'),
      'naoIniciadas': conta('nao_iniciada'),
      'total': docs.length,
    },
    'ocorrencias': itens.take(limite).toList(),
  });
}

// ---------------------------------------------------------------- Conferência
Future<Response> _conferencia(Servico s, Request req) async {
  // Sem parâmetros: confere todos os dados importados.
  final q = req.url.queryParameters;
  final ultimo = await s.banco.col('resumo_diario').find(where.sortBy('data', descending: true).limit(1)).toList();
  final primeiro = await s.banco.col('resumo_diario').find(where.sortBy('data').limit(1)).toList();
  if (ultimo.isEmpty) return _vazio();
  final de = diaDe(q['de']) ?? _utc(primeiro.first['data']);
  final ate = diaDe(q['ate']) ?? _utc(ultimo.first['data']);

  final resumo = await buscar(s, 'resumo_diario', de, ate);
  final fcv = {for (final m in await buscar(s, 'cumprimento_turno', de, ate)) isoDe(_utc(m['data'])): m};
  final pass = {for (final m in await buscar(s, 'passageiros_diario', de, ate)) isoDe(_utc(m['data'])): m};
  final ven = {for (final m in await buscar(s, 'vendas_diario', de, ate)) isoDe(_utc(m['data'])): m};

  final kmLinhas = <String, double>{};
  for (final m in await buscar(s, 'linhas_diario', de, ate)) {
    final k = isoDe(_utc(m['data']));
    kmLinhas[k] = (kmLinhas[k] ?? 0) + numDe(m['kmTotal']);
  }
  final ocorrDia = <String, int>{};
  for (final m in await buscar(s, 'viagens_excecoes', de, ate)) {
    final k = isoDe(_utc(m['data']));
    ocorrDia[k] = (ocorrDia[k] ?? 0) + 1;
  }
  final kmViagens = <String, double>{};
  final agg = s.banco.col('viagens').aggregateToStream(<Map<String, Object>>[
    {'\$match': {'data': {'\$gte': de, '\$lte': ate}}},
    {'\$group': {'_id': '\$data', 'km': {'\$sum': '\$kmTotal'}}},
  ]);
  await for (final g in agg) {
    kmViagens[isoDe(_utc(g['_id']))] = numDe(g['km']);
  }

  int r1 = 0, r2 = 0, r3 = 0, r4 = 0, r5 = 0, t5 = 0;
  final semPassageiros = <String>[];
  for (final r in resumo) {
    final k = isoDe(_utc(r['data']));
    if ((numDe(r['kmTotal']) - (kmViagens[k] ?? 0)).abs() < 0.5) r1++;
    if (numDe(r['difViagens']) == (ocorrDia[k] ?? 0)) r2++;
    final f = fcv[k];
    if (f != null &&
        numDe(f['manhaReal']) + numDe(f['tardeReal']) + numDe(f['noiteReal']) == numDe(f['realizadas']) &&
        numDe(f['realizadas']) == numDe(r['nrViagensRealiz']) &&
        numDe(f['programadas']) == numDe(r['nrViagensProgr'])) {
      r3++;
    }
    if (((kmLinhas[k] ?? 0) - numDe(r['kmProd'])).abs() < 0.5) r4++;
    final pa = pass[k];
    final ve = ven[k];
    if (pa == null) semPassageiros.add(k);
    if (pa != null && ve != null) {
      t5++;
      if ((numDe(ve['totalUtilizacao']) - numDe(pa['antecipados']) * s.config.tarifa).abs() < 1) r5++;
    }
  }
  final n = resumo.length;
  Map<String, dynamic> regra(String titulo, String detalhe, bool ok, {bool pendente = false}) =>
      {'titulo': titulo, 'detalhe': detalhe, 'ok': ok, 'pendente': pendente};

  return json(200, {
    'periodo': {'de': isoDe(de), 'ate': isoDe(ate), 'dias': n},
    'regras': [
      regra('Viagens e km do resumo diário batem com o arquivo de viagens', '$r1 de $n dias', r1 == n),
      regra('Programadas menos realizadas batem com as ocorrências registradas', '$r2 de $n dias', r2 == n),
      regra('Manhã, tarde e noite somam o total do dia', '$r3 de $n dias', r3 == n),
      regra('Resumo por linha bate com o km produtivo do dia', '$r4 de $n dias', r4 == n),
      regra('Uso de créditos bate com passageiros antecipados vezes a tarifa', '$r5 de $t5 dias', r5 == t5),
      semPassageiros.isEmpty
          ? regra('Dias com operação e passageiros registrados', 'Todos os dias', true)
          : regra('Dias com operação e passageiros registrados',
              'Faltam passageiros em ${semPassageiros.length} dias (${semPassageiros.first} a ${semPassageiros.last})', false,
              pendente: true),
    ],
  });
}
