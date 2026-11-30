import 'package:flutter/material.dart';
import '../core/format.dart';
import '../core/theme.dart';
import '../data/repositorio.dart';
import '../shared/app_shell.dart';
import '../shared/carregar.dart';
import '../shared/charts.dart';
import '../shared/ui.dart';

const _diasSemana = ['segunda-feira', 'terça-feira', 'quarta-feira', 'quinta-feira', 'sexta-feira', 'sábado', 'domingo'];

double _mediana(List<double> v) {
  final s = [...v]..sort();
  final m = s.length ~/ 2;
  return s.length.isOdd ? s[m] : (s[m - 1] + s[m]) / 2;
}

class DemandaPage extends StatelessWidget {
  const DemandaPage({super.key});

  @override
  Widget build(BuildContext context) {
    return AppShell(
      route: '/demanda',
      title: 'Demanda',
      child: Carregar<DemandaDados>(
        carregar: Repositorio.demanda,
        builder: (context, d) {
          final partes = [
            ('Pagantes (catraca e créditos)', d.pagantes, AppColors.paid),
            ('Gratuidades', d.gratuidades, AppColors.free),
          ];
          String pct(double v) => d.total > 0 ? '${fmtDec(v / d.total * 100, 1)}%' : '—';

          final comp = d.comparativo;
          final nomeDia = comp.isEmpty ? '' : _diasSemana[comp.last.data.weekday - 1];
          double? mediana;
          double? variacao;
          if (comp.length >= 3) {
            mediana = _mediana([for (final c in comp.sublist(0, comp.length - 1)) c.total]);
            variacao = mediana > 0 ? (comp.last.total / mediana - 1) * 100 : null;
          }
          final alerta = variacao != null && variacao < -10;

          return Column(
            children: [
              SectionBox(
                title: 'Composição dos passageiros',
                subtitle: 'Período de ${d.periodo} · total ${fmtInt(d.total)}',
                child: Column(children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: SizedBox(
                      height: 16,
                      child: Row(children: [
                        for (final p in partes)
                          Expanded(flex: p.$2.round() < 1 ? 1 : p.$2.round(), child: Container(color: p.$3)),
                      ]),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Wrap(spacing: 28, runSpacing: 10, children: [
                    for (final p in partes)
                      Row(mainAxisSize: MainAxisSize.min, children: [
                        Container(width: 10, height: 10, decoration: BoxDecoration(color: p.$3, borderRadius: BorderRadius.circular(2))),
                        const SizedBox(width: 8),
                        cellText(p.$1, color: AppColors.muted),
                        const SizedBox(width: 8),
                        cellText(fmtInt(p.$2), bold: true),
                        const SizedBox(width: 6),
                        cellText(pct(p.$2), color: AppColors.muted),
                      ]),
                  ]),
                ]),
              ),
              const SizedBox(height: 16),
              SectionBox(
                title: 'Passageiros por dia',
                subtitle: 'Total, gratuidades e pagantes, em milhares',
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Legend(const [
                    (AppColors.total, 'Total'),
                    (AppColors.free, 'Gratuidades'),
                    (AppColors.paid, 'Pagantes'),
                  ]),
                  const SizedBox(height: 10),
                  LineChart(
                    height: 260,
                    series: [
                      Series([for (final p in d.serie) p.total], AppColors.total),
                      Series([for (final p in d.serie) p.free], AppColors.free),
                      Series([for (final p in d.serie) p.paid], AppColors.paid),
                    ],
                    xLabels: [for (final p in d.serie) fmtDay(p.date)],
                    yFormat: (v) => fmtInt(v),
                  ),
                ]),
              ),
              if (comp.isNotEmpty) ...[
                const SizedBox(height: 16),
                Cols(
                  flex: const [3, 2],
                  children: [
                    SectionBox(
                      title: 'Mesmo dia da semana, semana a semana',
                      subtitle: 'Passageiros totais · $nomeDia',
                      child: BarChart(
                        height: 240,
                        showValues: true,
                        valueFormat: (v) => fmtInt(v),
                        yFormat: (v) => fmtInt(v),
                        groups: [
                          for (var i = 0; i < comp.length; i++)
                            BarGroup(fmtDay(comp[i].data), [comp[i].total],
                                color: (i == comp.length - 1 && alerta) ? AppColors.bad : AppColors.sidebar),
                        ],
                      ),
                    ),
                    SectionBox(
                      title: 'Leitura',
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        if (variacao == null || mediana == null)
                          const Text('Ainda não há semanas suficientes para comparar.',
                              style: TextStyle(fontSize: 14, height: 1.45, color: AppColors.muted))
                        else ...[
                          Tag(alerta ? 'Atenção' : 'Normal', kind: alerta ? 'bad' : 'ok'),
                          const SizedBox(height: 10),
                          Text(
                            '$nomeDia, ${fmtDate(comp.last.data)}, teve ${fmtInt(comp.last.total)} passageiros: '
                            '${fmtDec(variacao.abs(), 1)}% ${variacao < 0 ? 'abaixo' : 'acima'} da mediana '
                            'das semanas anteriores (${fmtInt(mediana)}).',
                            style: const TextStyle(fontSize: 14, height: 1.45, color: AppColors.ink),
                          ),
                          if (alerta) ...[
                            const SizedBox(height: 10),
                            const Text('Confira a tela de Ocorrências para ver se houve viagens não realizadas no dia.',
                                style: TextStyle(fontSize: 13, height: 1.45, color: AppColors.muted)),
                          ],
                        ],
                      ]),
                    ),
                  ],
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}
