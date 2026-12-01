import 'package:flutter/material.dart';
import 'sessao.dart';
import '../features/conferencia_page.dart';
import '../features/demanda_page.dart';
import '../features/home_page.dart';
import '../features/importacao_page.dart';
import '../features/login_page.dart';
import '../features/ocorrencia_page.dart';
import '../features/quilometragem_page.dart';
import '../features/receitas_page.dart';
import '../features/tv_page.dart';
import '../features/usuarios_page.dart';

Route<dynamic> generateRoute(RouteSettings s) {
  final Widget page;
  var nome = s.name;
  if (nome != '/login' && !Sessao.logado) nome = '/login';
  if (nome == '/usuarios' && !Sessao.ehAdmin) nome = '/visao-geral';
  switch (nome) {
    case '/visao-geral':
      page = const HomePage();
      break;
    case '/demanda':
      page = const DemandaPage();
      break;
    case '/receita':
      page = const ReceitasPage();
      break;
    case '/quilometragem':
      page = const QuilometragemPage();
      break;
    case '/ocorrencias':
      page = const OcorrenciaPage();
      break;
    case '/conferencia':
      page = const ConferenciaPage();
      break;
    case '/importacoes':
      page = const ImportacaoPage();
      break;
    case '/usuarios':
      page = const UsuariosPage();
      break;
    case '/tv':
      page = const TvPage();
      break;
    default:
      page = const LoginPage();
  }
  return PageRouteBuilder<void>(
    settings: s,
    pageBuilder: (_, __, ___) => page,
    transitionDuration: Duration.zero,
    reverseTransitionDuration: Duration.zero,
  );
}
