import 'package:semob_api/modelos.dart';
import 'package:semob_api/servico.dart';
import 'package:test/test.dart';

void main() {
  group('senha com bcrypt', () {
    test('a senha correta confere e a errada não', () {
      final hash = Servico.hashSenha('SenhaForte#2026');
      expect(hash, startsWith(r'$2'));
      expect(hash, contains(r'$12$'));
      expect(Servico.confereSenha('SenhaForte#2026', hash), isTrue);
      expect(Servico.confereSenha('senhaerrada', hash), isFalse);
    }, timeout: const Timeout(Duration(seconds: 60)));

    test('o mesmo texto gera hashes diferentes (salt) e o hash não contém a senha', () {
      final a = Servico.hashSenha('SenhaForte#2026');
      final b = Servico.hashSenha('SenhaForte#2026');
      expect(a, isNot(equals(b)));
      expect(a, isNot(contains('SenhaForte')));
    }, timeout: const Timeout(Duration(seconds: 60)));

    test('hash inválido nunca autentica', () {
      expect(Servico.confereSenha('qualquer', 'isto-nao-e-um-hash'), isFalse);
      expect(Servico.confereSenha('qualquer', ''), isFalse);
    });
  });

  group('perfis de acesso', () {
    test('só o perfil admin é administrador', () {
      expect(Usuario('1', 'Ana', 'a@b.com', 'admin', true).ehAdmin, isTrue);
      expect(Usuario('2', 'Beto', 'b@b.com', 'funcionario', true).ehAdmin, isFalse);
    });

    test('perfis válidos são admin e funcionario', () {
      expect(perfisValidos, containsAll(['admin', 'funcionario']));
      expect(perfisValidos, isNot(contains('root')));
    });

    test('toJson devolve os campos esperados e nenhum segredo', () {
      final j = Usuario('1', 'Ana', 'a@b.com', 'admin', true).toJson();
      expect(j.keys, containsAll(['id', 'nome', 'email', 'perfil', 'ativo']));
      expect(j.containsKey('senhaHash'), isFalse);
    });
  });
}
