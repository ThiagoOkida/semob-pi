import 'package:semob_api/seguranca.dart';
import 'package:semob_api/util.dart';
import 'package:test/test.dart';

void main() {
  group('LimiteTentativas (proteção contra força bruta)', () {
    test('bloqueia só depois de atingir o máximo de falhas', () {
      final l = LimiteTentativas(maxFalhas: 3);
      expect(l.bloqueado('ip'), isFalse);
      l.falha('ip');
      l.falha('ip');
      expect(l.bloqueado('ip'), isFalse);
      l.falha('ip');
      expect(l.bloqueado('ip'), isTrue);
    });

    test('cada chave é contada separadamente', () {
      final l = LimiteTentativas(maxFalhas: 1);
      l.falha('a');
      expect(l.bloqueado('a'), isTrue);
      expect(l.bloqueado('b'), isFalse);
    });

    test('limpar remove o bloqueio (login bem-sucedido)', () {
      final l = LimiteTentativas(maxFalhas: 1);
      l.falha('a');
      l.limpar('a');
      expect(l.bloqueado('a'), isFalse);
    });

    test('o bloqueio expira depois da janela de tempo', () async {
      final l = LimiteTentativas(maxFalhas: 1, janela: const Duration(milliseconds: 50));
      l.falha('a');
      expect(l.bloqueado('a'), isTrue);
      await Future<void>.delayed(const Duration(milliseconds: 120));
      expect(l.bloqueado('a'), isFalse);
    });
  });

  group('emailValido', () {
    test('aceita e-mails bem formados', () {
      expect(emailValido('aluno@maua.br'), isTrue);
      expect(emailValido('nome.sobrenome@semob.exemplo'), isTrue);
    });

    test('rejeita e-mails malformados', () {
      expect(emailValido('sem-arroba'), isFalse);
      expect(emailValido('a@b'), isFalse);
      expect(emailValido('a b@c.com'), isFalse);
      expect(emailValido('a@@b.com'), isFalse);
      expect(emailValido(''), isFalse);
    });

    test('limite de 254 caracteres', () {
      expect(emailValido('${'a' * 248}@x.com'), isTrue);
      expect(emailValido('${'a' * 249}@x.com'), isFalse);
    });
  });
}
