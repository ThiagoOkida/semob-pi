import 'package:flutter/material.dart';
import '../core/format.dart';
import '../core/theme.dart';
import '../data/repositorio.dart';
import '../shared/app_shell.dart';
import '../shared/carregar.dart';
import '../shared/charts.dart';
import '../shared/ui.dart';

class ReceitasPage extends StatelessWidget {
  const ReceitasPage({super.key});

  @override
  Widget build(BuildContext context) {
    return AppShell(
      route: '/receita',
      title: 'Receita e créditos',
      child: Carregar<ReceitaDados>(
        carregar: Repositorio.receita,
        builder: (context, d) {
          final alerta = d.diasDeUso != null && d.diasDeUso! > 90;
          return Column(
            children: [
              KpiGrid(d.kpis, minWidth: 220),
              const SizedBox(height: 16),
              SectionBox(
                title: 'Receita por dia',
                subtitle: 'Catraca estimada e venda antecipada, em milhares de reais · ${d.periodo}',
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Legend(const [
                    (AppColors.paid, 'Catraca (estimada)'),
                    (AppColors.free, 'Venda antecipada'),
                  ]),
                  const SizedBox(height: 10),
                  BarChart(
                    height: 260,
                    colors: const [AppColors.paid, AppColors.free],
                    groups: [
                      for (final x in d.dias) BarGroup(fmtDay(x.date), [x.catraca, x.antecipada]),
                    ],
                    yFormat: (v) => 'R\$ ${fmtInt(v)} mil',
                  ),
                ]),
              ),
              const SizedBox(height: 16),
              if (d.credito.length >= 2)
                SectionBox(
                  title: 'Crédito circulante',
                  subtitle: 'Saldo acumulado de créditos em poder dos passageiros, em milhares de reais',
                  trailing: Tag(alerta ? 'Acima de 90 dias de uso' : 'Dentro do limite de 90 dias de uso',
                      kind: alerta ? 'warn' : 'ok'),
                  child: LineChart(
                    height: 240,
                    series: [Series(d.credito, AppColors.sidebar, fill: true)],
                    xLabels: [for (final x in d.creditoDatas) fmtDay(x)],
                    yFormat: (v) => fmtInt(v),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}
