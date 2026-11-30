import 'package:flutter/material.dart';
import '../core/theme.dart';
import '../data/repositorio.dart';
import '../shared/app_shell.dart';
import '../shared/carregar.dart';
import '../shared/ui.dart';

class ConferenciaPage extends StatelessWidget {
  const ConferenciaPage({super.key});

  @override
 
 Widget build(BuildContext context) {
    return AppShell(
      route: '/conferencia',
      title: 'Conferência',
      child: Carregar<ConferenciaDados>(
        carregar: Repositorio.conferencia,
        builder: (context, d) {
          final regras = d.regras;
          final avisos = [for (final r in regras) if (!r.ok) r];
          return Column(
            children: [
              Box(
                child: Row(children: [
                  const Icon(Icons.fact_check_outlined, size: 28, color: AppColors.sidebar),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('${d.conferidas} de ${regras.length} regras conferidas',
                          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: AppColors.ink)),
                      const SizedBox(height: 3),
                      Text('Cada regra cruza dois ou mais relatórios para garantir que os números fecham. Período: ${d.periodo}.',
                          style: const TextStyle(fontSize: 13, color: AppColors.muted)),
                    ]),
                  ),
                ]),
              ),
              const SizedBox(height: 16),
              SectionBox(
                title: 'Regras de conferência',
                child: Column(
                  children: [
                    for (var i = 0; i < regras.length; i++)
                      Container(
                        padding: const EdgeInsets.symmetric(vertical: 13),
                        decoration: BoxDecoration(
                          border: i == regras.length - 1 ? null : const Border(bottom: BorderSide(color: AppColors.line)),
                        ),
                        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Icon(
                            regras[i].ok ? Icons.check_circle : (regras[i].pendente ? Icons.schedule : Icons.error_outline),
                            size: 20,
                            color: regras[i].ok ? AppColors.ok : (regras[i].pendente ? AppColors.warn : AppColors.bad),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              cellText(regras[i].titulo, bold: true),
                              const SizedBox(height: 3),
                              cellText(regras[i].detalhe, color: AppColors.muted, size: 12.5),
                            ]),
                          ),
                          const SizedBox(width: 10),
                          regras[i].ok
                              ? const Tag('CONFERIDO', kind: 'ok')
                              : (regras[i].pendente ? const Tag('PENDENTE', kind: 'warn') : const Tag('DIVERGENTE', kind: 'bad')),
                        ]),
                      ),
                  ],
                ),
              ),
              if (avisos.isNotEmpty) ...[
                const SizedBox(height: 16),
                Box(
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Icon(Icons.info_outline, size: 19, color: AppColors.warn),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Regras que pedem atenção: ${avisos.map((r) => r.detalhe).join('; ')}. '
                        'Os indicadores que dependem delas devem ser lidos como estimativa.',
                        style: const TextStyle(fontSize: 13.5, height: 1.45, color: AppColors.ink),
                      ),
                    ),
                  ]),
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}
