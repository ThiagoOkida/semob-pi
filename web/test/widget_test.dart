import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:semob_painel/main.dart';

void main() {
  testWidgets('o app abre na tela de login', (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(const SemobApp());
    await tester.pump();

    expect(find.text('Entrar'), findsWidgets);
    expect(find.text('E-mail'), findsWidgets);
    expect(find.text('Senha'), findsWidgets);
  });
}
