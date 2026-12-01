import 'package:flutter_test/flutter_test.dart';
import 'package:semob_painel/core/filtro.dart';
import 'package:semob_painel/core/sessao.dart';

void main() {
  setUp(() {
    Sessao.encerrar();
    Filtro.limpar();
  });

  group('Filtro de data', () {
    test('começa sem data', () {
      expect(Filtro.ate, isNull);
      expect(Filtro.iso, isNull);
    });

    test('iso usa AAAA-MM-DD com zeros à esquerda', () {
      Filtro.ate = DateTime(2026, 9, 5);
      expect(Filtro.iso, '2026-09-05');
    });

    test('limpar remove a data', () {
      Filtro.ate = DateTime(2026, 9, 5);
      Filtro.limpar();
      expect(Filtro.iso, isNull);
    });
  });

  group('Sessao', () {
    test('começa sem login', () {
      expect(Sessao.logado, isFalse);
    });

    test('administrador', () {
      Sessao.iniciar(token: 't', email: 'a@b.com', nome: 'Ana', perfil: 'admin');
      expect(Sessao.logado, isTrue);
      expect(Sessao.ehAdmin, isTrue);
      expect(Sessao.perfilRotulo, 'Administrador');
    });

    test('funcionário não é administrador', () {
      Sessao.iniciar(token: 't', email: 'b@b.com', nome: 'Beto', perfil: 'funcionario');
      expect(Sessao.ehAdmin, isFalse);
      expect(Sessao.perfilRotulo, 'Funcionário');
    });

    test('encerrar limpa a sessão e o filtro de data', () {
      Sessao.iniciar(token: 't', email: 'a@b.com', nome: 'Ana', perfil: 'admin');
      Filtro.ate = DateTime(2026, 9, 5);
      Sessao.encerrar();
      expect(Sessao.logado, isFalse);
      expect(Sessao.email, '');
      expect(Filtro.ate, isNull);
    });
  });
}
