import 'dart:io';

import 'package:mongo_dart/mongo_dart.dart';

class Banco {
  Banco._(this._uri, this.db);

  final String _uri;
  Db db;
  Future<void>? _reconectando;

  /// Conecta ao Atlas. Se a URI não trouxer o nome do banco, usa [nome].
  static Future<Banco> conectar(String uri, String nome) async {
    final u = _comNomeDoBanco(uri, nome);
    final db = await Db.create(u);
    await db.open();
    return Banco._(u, db);
  }

  DbCollection col(String nome) => db.collection(nome);

  /// O driver não reconecta sozinho quando o servidor (Atlas) ou a rede derruba a conexão ociosa.
  /// Antes de cada pedido fazemos uma consulta mínima; se falhar, abrimos uma conexão nova.
  Future<void> garantir() async {
    // Se já há uma reconexão em andamento, todos esperam por ela em vez de testar a conexão quebrada.
    if (_reconectando != null) {
      await _reconectando;
      return;
    }
    try {
      await col('usuarios').findOne(where.eq('emailIdx', '__ping__'));
      return;
    } catch (e) {
      stderr.writeln('Conexão com o MongoDB indisponível ($e). Reconectando...');
    }
    // Vários pedidos ao mesmo tempo esperam a mesma reconexão.
    _reconectando ??= _reabrir().whenComplete(() => _reconectando = null);
    await _reconectando;
  }

  Future<void> _reabrir() async {
    try {
      await db.close();
    } catch (_) {}
    final novo = await Db.create(_uri);
    await novo.open();
    db = novo;
    stderr.writeln('Reconectado ao MongoDB.');
  }

  Future<void> fechar() => db.close();

  static String _comNomeDoBanco(String uri, String nome) {
    final q = uri.indexOf('?');
    final esquerda = q == -1 ? uri : uri.substring(0, q);
    final resto = q == -1 ? '' : uri.substring(q);
    final aposEsquema = esquerda.indexOf('://') + 3;
    final barra = esquerda.indexOf('/', aposEsquema);
    if (barra == -1 || barra == esquerda.length - 1) {
      final semBarra = barra == -1 ? esquerda : esquerda.substring(0, esquerda.length - 1);
      return '$semBarra/$nome$resto';
    }
    return uri; // já traz o nome do banco
  }
}
