import 'package:flutter/material.dart';
import '../core/sessao.dart';
import '../core/theme.dart';
import '../data/api.dart';
import '../data/repositorio.dart';
import '../shared/app_shell.dart';
import '../shared/carregar.dart';
import '../shared/ui.dart';

class UsuariosPage extends StatefulWidget {
  const UsuariosPage({super.key});

  @override
  State<UsuariosPage> createState() => _UsuariosPageState();
}

class _UsuariosPageState extends State<UsuariosPage> {
  int _versao = 0;

  void _recarregar() => setState(() => _versao++);

  void _aviso(String texto) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(texto)));
  }

  Future<void> _alternar(UsuarioApi u) async {
    try {
      await Repositorio.definirAtivo(u.id, !u.ativo);
      _recarregar();
    } on ApiErro catch (e) {
      _aviso(e.mensagem);
    }
  }

  Future<void> _novo() async {
    final nome = TextEditingController();
    final email = TextEditingController();
    final senha = TextEditingController();
    var admin = false;
    String? erro;
    var enviando = false;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: const Text('Novo usuário'),
          content: SizedBox(
            width: 380,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextField(controller: nome, decoration: const InputDecoration(labelText: 'Nome')),
              const SizedBox(height: 12),
              TextField(
                controller: email,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(labelText: 'E-mail (será o login)'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: senha,
                obscureText: true,
                decoration: const InputDecoration(labelText: 'Senha inicial (mínimo 10 caracteres)'),
              ),
              const SizedBox(height: 14),
              Row(children: [
                ChoiceChip(label: const Text('Funcionário'), selected: !admin, onSelected: (_) => setD(() => admin = false)),
                const SizedBox(width: 8),
                ChoiceChip(label: const Text('Administrador'), selected: admin, onSelected: (_) => setD(() => admin = true)),
              ]),
              if (erro != null) ...[
                const SizedBox(height: 12),
                Text(erro!, style: const TextStyle(color: AppColors.bad, fontSize: 13)),
              ],
            ]),
          ),
          actions: [
            TextButton(onPressed: enviando ? null : () => Navigator.of(ctx).pop(), child: const Text('Cancelar')),
            FilledButton(
              onPressed: enviando
                  ? null
                  : () async {
                      setD(() {
                        enviando = true;
                        erro = null;
                      });
                      try {
                        await Repositorio.criarUsuario(
                          nome: nome.text.trim(),
                          email: email.text.trim(),
                          senha: senha.text,
                          perfil: admin ? 'admin' : 'funcionario',
                        );
                        if (ctx.mounted) Navigator.of(ctx).pop();
                        _aviso('Usuário criado.');
                        _recarregar();
                      } on ApiErro catch (e) {
                        setD(() {
                          enviando = false;
                          erro = e.mensagem;
                        });
                      }
                    },
              child: Text(enviando ? 'Criando...' : 'Criar'),
            ),
          ],
        ),
      ),
    );
    nome.dispose();
    email.dispose();
    senha.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AppShell(
      route: '/usuarios',
      dataSelecionavel: false,
      title: 'Usuários',
      actions: [
        FilledButton.icon(
          onPressed: _novo,
          icon: const Icon(Icons.person_add_alt, size: 18),
          label: const Text('Novo usuário'),
        ),
      ],
      child: Carregar<List<UsuarioApi>>(
        key: ValueKey(_versao),
        carregar: Repositorio.usuarios,
        builder: (context, lista) => SectionBox(
          title: 'Acesso ao painel',
          subtitle: 'Somente administradores veem esta tela. A regra é validada também no servidor.',
          child: DataTbl(
            minWidth: 760,
            headers: const ['Nome', 'E-mail', 'Perfil', 'Situação', 'Ação'],
            flex: const [4, 5, 3, 2, 3],
            rows: [
              for (final u in lista)
                [
                  cellText(u.nome, bold: true),
                  cellText(u.email, color: AppColors.muted),
                  Tag(u.perfilRotulo, kind: u.ehAdmin ? 'ok' : 'neutral'),
                  Tag(u.ativo ? 'Ativo' : 'Desativado', kind: u.ativo ? 'ok' : 'bad'),
                  u.email == Sessao.email
                      ? cellText('Você', color: AppColors.muted, size: 12.5)
                      : TextButton(
                          onPressed: () => _alternar(u),
                          style: TextButton.styleFrom(foregroundColor: u.ativo ? AppColors.bad : AppColors.ok),
                          child: Text(u.ativo ? 'Desativar' : 'Reativar'),
                        ),
                ],
            ],
          ),
        ),
      ),
    );
  }
}
