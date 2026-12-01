import 'dart:convert';

import 'package:semob_api/cripto.dart';
import 'package:test/test.dart';

String _chave([int deslocamento = 0]) =>
    base64.encode(List<int>.generate(32, (i) => i + deslocamento));

void main() {
  test('cifrar e decifrar devolve o texto original', () async {
    final c = await Cripto.criar(_chave());
    final cif = await c.cifrar('Maria Souza');
    expect(cif, isNot(contains('Maria')));
    expect(await c.decifrar(cif), 'Maria Souza');
  });

  test('o mesmo texto cifrado duas vezes produz resultados diferentes', () async {
    final c = await Cripto.criar(_chave());
    expect(await c.cifrar('igual'), isNot(equals(await c.cifrar('igual'))));
  });

  test('outra chave não consegue decifrar', () async {
    final c1 = await Cripto.criar(_chave());
    final c2 = await Cripto.criar(_chave(1));
    final cif = await c1.cifrar('segredo');
    await expectLater(c2.decifrar(cif), throwsA(anything));
  });

  test('dado adulterado é recusado', () async {
    final c = await Cripto.criar(_chave());
    final bytes = base64.decode(await c.cifrar('segredo'));
    bytes[bytes.length - 1] ^= 0xFF;
    await expectLater(c.decifrar(base64.encode(bytes)), throwsA(anything));
  });

  test('índice de busca é determinístico, em hexadecimal e sem revelar o texto', () async {
    final c = await Cripto.criar(_chave());
    final a = await c.indice('ana@semob.exemplo');
    expect(a, await c.indice('ana@semob.exemplo'));
    expect(a, isNot(equals(await c.indice('beto@semob.exemplo'))));
    expect(RegExp(r'^[0-9a-f]{64}$').hasMatch(a), isTrue);
  });

  test('chave que não tem 32 bytes é recusada', () async {
    final curta = base64.encode(List<int>.filled(16, 1));
    await expectLater(Cripto.criar(curta), throwsA(isA<StateError>()));
  });
}
