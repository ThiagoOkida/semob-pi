import 'dart:async';
import 'dart:io';

import 'package:shelf/shelf.dart';
import 'package:shelf/shelf_io.dart' as io;
import 'package:shelf_router/shelf_router.dart';

import 'package:semob_api/banco.dart';
import 'package:semob_api/config.dart';
import 'package:semob_api/cripto.dart';
import 'package:semob_api/rotas/auth.dart';
import 'package:semob_api/rotas/importacoes.dart';
import 'package:semob_api/rotas/indicadores.dart';
import 'package:semob_api/rotas/paineis.dart';
import 'package:semob_api/rotas/usuarios.dart';
import 'package:semob_api/seguranca.dart';
import 'package:semob_api/servico.dart';
import 'package:semob_api/util.dart';

/// O Atlas derruba conexões paradas. O driver então solta um erro fora de qualquer pedido,
/// que derrubaria o processo. Aqui ele só é registrado; a conexão é reaberta no próximo pedido.
void main() {
  runZonedGuarded(() async {
    try {
      await _iniciar();
    } catch (e) {
      stderr.writeln('Não foi possível iniciar a API: $e');
      exit(1);
    }
  }, (erro, _) {
    stderr.writeln('Erro de conexão ignorado (a API continua no ar): ${erro.toString().split('\n').first}');
  });
}

Future<void> _iniciar() async {
  final config = Config.carregar();
  final cripto = await Cripto.criar(config.encryptionKey);
  stdout.writeln('Conectando ao MongoDB...');
  final banco = await Banco.conectar(config.mongoUri, config.mongoDb);
  final servico = Servico(config, banco, cripto);

  final router = Router(notFoundHandler: (Request r) => json(404, {'erro': 'Rota não encontrada'}));
  router.get('/saude', (Request r) => json(200, {'ok': true}));
  rotasAuth(router, servico);
  rotasUsuarios(router, servico);
  rotasIndicadores(router, servico);
  rotasPaineis(router, servico);
  rotasImportacoes(router, servico);

  final handler = const Pipeline()
      .addMiddleware(cors(config))
      .addMiddleware(cabecalhosSeguranca())
      .addMiddleware(tratarErros())
      .addMiddleware(garantirBanco(banco))
      .addHandler(router.call);

  final server = await io.serve(handler, config.host, config.port);
  stdout.writeln('API no ar em http://${server.address.host}:${server.port}');

  ProcessSignal.sigint.watch().listen((_) async {
    stdout.writeln('Encerrando...');
    await server.close();
    await banco.fechar();
    exit(0);
  });
}
