import 'filtro.dart';

class Sessao {
  static String? token;
  static String email = '';
  static String nome = '';
  static String perfil = '';

  static bool get logado => token != null;
  static bool get ehAdmin => perfil == 'admin';
  static String get perfilRotulo => ehAdmin ? 'Administrador' : 'Funcionário';

  static void iniciar({required String token, required String email, required String nome, required String perfil}) {
    Sessao.token = token;
    Sessao.email = email;
    Sessao.nome = nome;
    Sessao.perfil = perfil;
  }

  static void encerrar() {
    token = null;
    email = '';
    nome = '';
    perfil = '';
    Filtro.limpar();
  }
}
