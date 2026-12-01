import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:semob_painel/core/routes.dart';
import 'package:semob_painel/core/sessao.dart';
import 'package:semob_painel/features/home_page.dart';
import 'package:semob_painel/features/login_page.dart';
import 'package:semob_painel/features/usuarios_page.dart';

Future<Widget> _paginaDe(WidgetTester tester, String rota) async {
  final route = generateRoute(RouteSettings(name: rota)) as PageRouteBuilder<void>;
  late Widget pagina;
  await tester.pumpWidget(Builder(builder: (ctx) {
    pagina = route.pageBuilder(
      ctx,
      const AlwaysStoppedAnimation<double>(1),
      const AlwaysStoppedAnimation<double>(0),
    );
    return const SizedBox();
  }));
  return pagina;
}

void main() {
  setUp(Sessao.encerrar);
  tearDown(Sessao.encerrar);

  testWidgets('sem login, qualquer rota leva ao login', (tester) async {
    expect(await _paginaDe(tester, '/demanda'), isA<LoginPage>());
    expect(await _paginaDe(tester, '/usuarios'), isA<LoginPage>());
  });

  testWidgets('logado, a visão geral abre normalmente', (tester) async {
    Sessao.iniciar(token: 't', email: 'b@b.com', nome: 'Beto', perfil: 'funcionario');
    expect(await _paginaDe(tester, '/visao-geral'), isA<HomePage>());
  });

  testWidgets('funcionário não acessa a tela de usuários', (tester) async {
    Sessao.iniciar(token: 't', email: 'b@b.com', nome: 'Beto', perfil: 'funcionario');
    expect(await _paginaDe(tester, '/usuarios'), isA<HomePage>());
  });

  testWidgets('administrador acessa a tela de usuários', (tester) async {
    Sessao.iniciar(token: 't', email: 'a@b.com', nome: 'Ana', perfil: 'admin');
    expect(await _paginaDe(tester, '/usuarios'), isA<UsuariosPage>());
  });

  testWidgets('rota desconhecida cai no login', (tester) async {
    Sessao.iniciar(token: 't', email: 'a@b.com', nome: 'Ana', perfil: 'admin');
    expect(await _paginaDe(tester, '/nao-existe'), isA<LoginPage>());
  });
}
