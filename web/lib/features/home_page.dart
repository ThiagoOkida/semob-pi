import 'package:flutter/material.dart';
import '../core/format.dart';
import '../core/theme.dart';
import '../data/repositorio.dart';
import '../shared/app_shell.dart';
import '../shared/carregar.dart';
import '../shared/charts.dart';
import '../shared/ui.dart';

class HomePage extends StatelessWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context) {
    return AppShell(
      route: '/visao-geral',
      title: 'Visão geral',
      actions: MediaQuery.sizeOf(context).width < Bp.desktop
          ? const []
          : [
              FilledButton.icon(
                onPressed: () => Navigator.of(context).pushNamed('/tv'),
                icon: const Icon(Icons.tv_outlined, size: 18),
                label: const Text('Modo TV'),
              ),
            ],
      child: Carregar<VisaoGeralDados>(
        carregar: Repositorio.visaoGeral,
        builder: (context, d) {
          final conf = d.conferencia;
          final tudoOk = conf.conferidas == conf.regras.length;
          return Column(
            children: [
              KpiGrid(d.kpis, minWidth: 200),
              const SizedBox(height: 16),
              Cols(
                flex: const [3, 2],
                children: [
                  SectionBox(
                    title: 'Passageiros por dia',
                    subtitle: 'Período de ${d.periodo}, em milhares',
                    child: LineChart(
                      series: [Series([for (final p in d.serie) p.total], AppColors.sidebar, fill: true)],
                      xLabels: [for (final p in d.serie) fmtDay(p.date)],
                      yFormat: (v) => fmtInt(v),
                    ),
                  ),
                  SectionBox(
                    title: 'Conferência dos dados',
                    subtitle: 'Regras aplicadas aos relatórios importados',
                    trailing: Tag('${conf.conferidas} de ${conf.regras.length}', kind: tudoOk ? 'ok' : 'warn'),
                    child: Column(
                      children: [
                        for (final r in conf.regras)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 6),
                            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Icon(
                                r.ok ? Icons.check_circle : (r.pendente ? Icons.schedule : Icons.error_outline),
                                size: 18,
                                color: r.ok ? AppColors.ok : (r.pendente ? AppColors.warn : AppColors.bad),
                              ),
                              const SizedBox(width: 10),
                              Expanded(child: cellText(r.titulo)),
                            ]),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              const _Resumos(),
            ],
          );
        },
      ),
    );
  }
}

class _Resumos extends StatefulWidget {
  const _Resumos();

  @override
  State<_Resumos> createState() => _ResumosState();
}

class _ResumosState extends State<_Resumos> {
  late final Future<(KmDados, OcorrenciasDados)> _futuro = _buscar();

  Future<(KmDados, OcorrenciasDados)> _buscar() async {
    final km = await Repositorio.quilometragem();
    final oc = await Repositorio.ocorrencias();
    return (km, oc);
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<(KmDados, OcorrenciasDados)>(
      future: _futuro,
      builder: (context, snap) {
        final d = snap.data;
        if (d == null) return const SizedBox.shrink();
        final linhas = [...d.$1.linhas]..sort((a, b) => b.km.compareTo(a.km));
        final top = linhas.take(5).toList();
        final ocs = d.$2.itens.take(5).toList();
        return Cols(
          flex: const [1, 1],
          children: [
            SectionBox(
              title: 'Linhas com mais quilometragem',
              subtitle: 'Top 5 do período, em km produtivos',
              child: DataTbl(
                minWidth: 320,
                headers: const ['Linha', 'Viagens', 'Km'],
                flex: const [6, 2, 2],
                alignRight: const {1, 2},
                rows: [
                  for (final l in top)
                    [
                      cellText('${l.code} · ${l.nome}', bold: true),
                      cellText(fmtInt(l.viagens)),
                      cellText(fmtDec(l.km, 1)),
                    ],
                ],
              ),
            ),
            SectionBox(
              title: 'Ocorrências recentes',
              subtitle: '${d.$2.total} no período · ${d.$2.naoRealizadas} viagens não realizadas',
              child: ocs.isEmpty
                  ? cellText('Nenhuma ocorrência no período.', color: AppColors.muted)
                  : DataTbl(
                      minWidth: 320,
                      headers: const ['Data', 'Linha', 'Situação'],
                      flex: const [2, 5, 3],
                      rows: [
                        for (final o in ocs)
                          [
                            cellText(o.data),
                            cellText('${o.linha} · ${o.nome}', bold: true),
                            cellText(o.situacao, color: AppColors.muted, size: 12.5),
                          ],
                      ],
                    ),
            ),
          ],
        );
      },
    );
  }
}
