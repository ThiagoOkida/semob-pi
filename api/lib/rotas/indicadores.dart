import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import '../apoio.dart';
import '../servico.dart';
import '../util.dart';

/// Indicadores que as telas usam. Disponível para admin e funcionário (qualquer usuário autenticado).
void rotasIndicadores(Router r, Servico s) {
  r.get('/indicadores/visao-geral', (Request req) => s.protegido(req, (rq, u) => _visaoGeral(s, rq)));
}

Future<Response> _visaoGeral(Servico s, Request req) async {
  final p = await resolverPeriodo(s, req);
  if (p == null) return json(200, {'vazio': true, 'mensagem': 'Ainda não há dados importados'});
  final de = p.de, ate = p.ate, dias = p.dias, antDe = p.antDe, antAte = p.antAte;

  final resumo = await buscar(s, 'resumo_diario', de, ate);
  final pass = await buscar(s, 'passageiros_diario', de, ate);
  final resumoAnt = await buscar(s, 'resumo_diario', antDe, antAte);
  final passAnt = await buscar(s, 'passageiros_diario', antDe, antAte);

  final km = soma(resumo, 'kmProd');
  final prog = soma(resumo, 'nrViagensProgr');
  final real = soma(resumo, 'nrViagensRealiz');
  final catraca = soma(pass, 'catraca');
  final antecip = soma(pass, 'antecipados');
  final naoPag = soma(pass, 'naoPagantes');
  final total = soma(pass, 'total');

  final kmAnt = soma(resumoAnt, 'kmProd');
  final realAnt = soma(resumoAnt, 'nrViagensRealiz');
  final pagAnt = soma(passAnt, 'catraca') + soma(passAnt, 'antecipados');
  final gratAnt = soma(passAnt, 'naoPagantes');
  final totAnt = soma(passAnt, 'total');

  final porDia = <String, Map<String, dynamic>>{};
  for (final m in resumo) {
    final k = isoDe(m['data'] as DateTime);
    porDia[k] = {
      'data': k,
      'kmProd': numDe(m['kmProd']),
      'viagensProgramadas': numDe(m['nrViagensProgr']),
      'viagensRealizadas': numDe(m['nrViagensRealiz']),
    };
  }
  for (final m in pass) {
    final k = isoDe(m['data'] as DateTime);
    final d = porDia.putIfAbsent(k, () => {'data': k});
    d['pagantes'] = numDe(m['catraca']) + numDe(m['antecipados']);
    d['gratuidades'] = numDe(m['naoPagantes']);
    d['passageiros'] = numDe(m['total']);
  }
  final serie = porDia.values.toList()..sort((a, b) => (a['data'] as String).compareTo(b['data'] as String));

  return json(200, {
    'periodo': {'de': isoDe(de), 'ate': isoDe(ate), 'dias': dias},
    'anterior': {'de': isoDe(antDe), 'ate': isoDe(antAte)},
    'kpis': {
      'kmProdutivo': {'valor': km, 'variacaoPct': variacao(km, kmAnt)},
      'viagensRealizadas': {
        'valor': real,
        'programadas': prog,
        'cumprimentoPct': prog > 0 ? real / prog * 100 : null,
        'variacaoPct': variacao(real, realAnt),
      },
      'passageirosPagantes': {'valor': catraca + antecip, 'variacaoPct': variacao(catraca + antecip, pagAnt)},
      'gratuidades': {'valor': naoPag, 'variacaoPct': variacao(naoPag, gratAnt)},
      'totalPassageiros': {'valor': total, 'variacaoPct': variacao(total, totAnt)},
    },
    'serie': serie,
  });
}
