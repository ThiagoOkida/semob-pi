import 'package:flutter/material.dart';
import '../core/filtro.dart';
import '../core/format.dart';
import '../core/sessao.dart';
import '../core/theme.dart';
import '../data/repositorio.dart';

class NavItem {
  const NavItem(this.route, this.label, this.icon);
  final String route, label;
  final IconData icon;
}

const navItems = [
  NavItem('/visao-geral', 'Visão geral', Icons.dashboard_outlined),
  NavItem('/demanda', 'Demanda', Icons.groups_outlined),
  NavItem('/receita', 'Receita e créditos', Icons.payments_outlined),
  NavItem('/quilometragem', 'Quilometragem', Icons.route_outlined),
  NavItem('/ocorrencias', 'Ocorrências', Icons.warning_amber_rounded),
  NavItem('/conferencia', 'Conferência', Icons.fact_check_outlined),
  NavItem('/importacoes', 'Importações', Icons.upload_file_outlined),
  NavItem('/usuarios', 'Usuários', Icons.manage_accounts_outlined),
];

String _iniciais(String email) {
  final local = email.split('@').first;
  final partes = local.split(RegExp(r'[._-]+')).where((p) => p.isNotEmpty).toList();
  if (partes.length >= 2) return (partes[0][0] + partes[1][0]).toUpperCase();
  if (local.length >= 2) return local.substring(0, 2).toUpperCase();
  return local.toUpperCase();
}

class AppShell extends StatelessWidget {
  const AppShell({super.key, required this.route, required this.title, required this.child, this.actions = const [], this.dataSelecionavel = true});
  final String route, title;
  final bool dataSelecionavel;
  final Widget child;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= Bp.desktop;
    final body = _Body(route: route, title: title, wide: wide, actions: actions, selecionavel: dataSelecionavel, child: child);
    if (wide) {
      return Scaffold(
        backgroundColor: AppColors.bg,
        body: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          SizedBox(width: 248, child: _Sidebar(route: route, inDrawer: false)),
          Expanded(child: body),
        ]),
      );
    }
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        backgroundColor: AppColors.sidebar,
        foregroundColor: Colors.white,
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
        actions: [
          IconButton(
            tooltip: 'Modo TV',
            icon: const Icon(Icons.tv_outlined),
            onPressed: () => Navigator.of(context).pushNamed('/tv'),
          ),
        ],
      ),
      drawer: Drawer(
        backgroundColor: AppColors.sidebar,
        child: _Sidebar(route: route, inDrawer: true),
      ),
      body: body,
    );
  }
}

class _Body extends StatelessWidget {
  const _Body({required this.route, required this.title, required this.wide, required this.actions, required this.selecionavel, required this.child});
  final String route, title;
  final bool selecionavel;
  final bool wide;
  final List<Widget> actions;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final pad = wide ? 28.0 : 16.0;
    return SingleChildScrollView(
      padding: EdgeInsets.all(pad),
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1560),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 12,
                runSpacing: 10,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (wide)
                    Text(title,
                        style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800, color: AppColors.ink)),
                  _ChipData(route: route, selecionavel: selecionavel),
                  ...actions,
                ],
              ),
              const SizedBox(height: 20),
              child,
              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }
}

class _Sidebar extends StatelessWidget {
  const _Sidebar({required this.route, required this.inDrawer});
  final String route;
  final bool inDrawer;

  void _go(BuildContext context, String r) {
    final nav = Navigator.of(context);
    if (inDrawer) nav.pop();
    if (r != route) nav.pushReplacementNamed(r);
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      color: AppColors.sidebar,
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(22, 24, 22, 18),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('SEMOB', style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800, letterSpacing: 1)),
                SizedBox(height: 2),
                Text('Painel de Operação', style: TextStyle(color: Color(0xFFC9D4F0), fontSize: 12.5)),
              ]),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                children: [
                  for (final it in navItems.where((i) => i.route != '/usuarios' || Sessao.ehAdmin))
                    Padding(
                      padding: const EdgeInsets.only(bottom: 2),
                      child: Material(
                        color: it.route == route ? Colors.white.withValues(alpha: 0.16) : Colors.transparent,
                        borderRadius: BorderRadius.circular(8),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(8),
                          onTap: () => _go(context, it.route),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
                            child: Row(children: [
                              Icon(it.icon, size: 19, color: Colors.white),
                              const SizedBox(width: 12),
                              Text(it.label,
                                  style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 14,
                                      fontWeight: it.route == route ? FontWeight.w800 : FontWeight.w500)),
                            ]),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 8, 14, 8),
              child: SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.white,
                    side: const BorderSide(color: Color(0x80FFFFFF)),
                    padding: const EdgeInsets.symmetric(vertical: 13),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                  onPressed: () {
                    if (inDrawer) Navigator.of(context).pop();
                    Navigator.of(context).pushNamed('/tv');
                  },
                  icon: const Icon(Icons.tv_outlined, size: 18),
                  label: const Text('Modo TV', style: TextStyle(fontWeight: FontWeight.w700)),
                ),
              ),
            ),
            Container(
              padding: const EdgeInsets.fromLTRB(18, 12, 10, 14),
              decoration: const BoxDecoration(border: Border(top: BorderSide(color: Color(0x33FFFFFF)))),
              child: Row(children: [
                CircleAvatar(
                  radius: 17,
                  backgroundColor: Colors.white,
                  child: Text(_iniciais(Sessao.email),
                      style: const TextStyle(color: AppColors.sidebar, fontWeight: FontWeight.w800, fontSize: 12)),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(Sessao.email,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 13)),
                    Text(Sessao.perfilRotulo, style: const TextStyle(color: Color(0xFFC9D4F0), fontSize: 11.5)),
                  ]),
                ),
                IconButton(
                  tooltip: 'Sair',
                  icon: const Icon(Icons.logout, color: Colors.white, size: 19),
                  onPressed: () {
                    Sessao.encerrar();
                    Navigator.of(context).pushNamedAndRemoveUntil('/login', (_) => false);
                  },
                ),
              ]),
            ),
          ],
        ),
      ),
    );
  }
}

class _ChipData extends StatelessWidget {
  const _ChipData({required this.route, required this.selecionavel});
  final String route;
  final bool selecionavel;

  Future<void> _escolher(BuildContext context) async {
    final nav = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final lim = await Repositorio.limitesDatas();
      final atual = Filtro.ate ?? lim.max;
      final inicial = atual.isAfter(lim.max) ? lim.max : (atual.isBefore(lim.min) ? lim.min : atual);
      if (!context.mounted) return;
      final r = await showDatePicker(
        context: context,
        initialDate: inicial,
        firstDate: lim.min,
        lastDate: lim.max,
        helpText: 'Ver dados até',
        confirmText: 'Aplicar',
        cancelText: 'Cancelar',
      );
      if (r == null) return;
      final novo = DateTime(r.year, r.month, r.day);
      final igualMax = novo == lim.max;
      if ((Filtro.ate == null && igualMax) || novo == Filtro.ate) return;
      Filtro.ate = igualMax ? null : novo;
      nav.pushReplacementNamed(route);
    } catch (_) {
      messenger.showSnackBar(const SnackBar(content: Text('Não foi possível carregar as datas disponíveis.')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final chip = Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: selecionavel ? AppColors.sidebar : AppColors.line),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        const Icon(Icons.event_available_outlined, size: 15, color: AppColors.muted),
        const SizedBox(width: 6),
        FutureBuilder<({DateTime min, DateTime max})>(
          future: Repositorio.limitesDatas(),
          builder: (_, snap) {
            final d = Filtro.ate ?? snap.data?.max;
            return Text(d == null ? 'Dados até …' : 'Dados até ${fmtDate(d)}',
                style: const TextStyle(fontSize: 12.5, color: AppColors.muted, fontWeight: FontWeight.w600));
          },
        ),
        if (selecionavel) ...[
          const SizedBox(width: 4),
          const Icon(Icons.arrow_drop_down, size: 18, color: AppColors.sidebar),
        ],
      ]),
    );
    if (!selecionavel) return chip;
    return Tooltip(
      message: 'Escolher a data dos dados',
      child: InkWell(borderRadius: BorderRadius.circular(20), onTap: () => _escolher(context), child: chip),
    );
  }
}
