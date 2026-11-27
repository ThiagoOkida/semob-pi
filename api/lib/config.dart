import 'dart:convert';
import 'dart:io';

/// Configuração lida do arquivo api/.env (e de variáveis de ambiente, que têm prioridade).
class Config {
  Config({
    required this.mongoUri,
    required this.mongoDb,
    required this.encryptionKey,
    required this.jwtSecret,
    required this.jwtExpiraMin,
    required this.host,
    required this.port,
    required this.corsOrigins,
    required this.permitirLocalhost,
    required this.tarifa,
  });

  final String mongoUri, mongoDb, encryptionKey, jwtSecret, host;
  final int jwtExpiraMin, port;
  final List<String> corsOrigins;
  final bool permitirLocalhost;
  final double tarifa; // valor da passagem usado nas estimativas de receita

  static Map<String, String> _lerArquivo(String caminho) {
    final f = File(caminho);
    if (!f.existsSync()) return {};
    final out = <String, String>{};
    for (final bruta in f.readAsLinesSync()) {
      final l = bruta.trim();
      if (l.isEmpty || l.startsWith('#')) continue;
      final i = l.indexOf('=');
      if (i <= 0) continue;
      var v = l.substring(i + 1).trim();
      if (v.length >= 2 &&
          ((v.startsWith('"') && v.endsWith('"')) || (v.startsWith("'") && v.endsWith("'")))) {
        v = v.substring(1, v.length - 1);
      }
      out[l.substring(0, i).trim()] = v;
    }
    return out;
  }

  factory Config.carregar() {
    final env = <String, String>{..._lerArquivo('.env'), ...Platform.environment};
    final faltando = <String>[
      for (final k in ['MONGODB_URI', 'ENCRYPTION_KEY', 'JWT_SECRET'])
        if ((env[k] ?? '').isEmpty) k,
    ];
    if (faltando.isNotEmpty) {
      throw StateError('Faltam variáveis no api/.env: ${faltando.join(', ')}');
    }
    if (env['JWT_SECRET']!.length < 32) {
      throw StateError('JWT_SECRET muito curto (use: openssl rand -base64 48).');
    }
    if (base64.decode(env['ENCRYPTION_KEY']!).length != 32) {
      throw StateError('ENCRYPTION_KEY inválida (precisa ser base64 de 32 bytes).');
    }
    return Config(
      mongoUri: env['MONGODB_URI']!,
      mongoDb: (env['MONGODB_DB'] ?? '').isEmpty ? 'semob' : env['MONGODB_DB']!,
      encryptionKey: env['ENCRYPTION_KEY']!,
      jwtSecret: env['JWT_SECRET']!,
      jwtExpiraMin: int.tryParse(env['JWT_EXPIRA_MIN'] ?? '') ?? 60,
      host: (env['API_HOST'] ?? '').isEmpty ? '127.0.0.1' : env['API_HOST']!,
      port: int.tryParse(env['API_PORT'] ?? '') ?? 8080,
      corsOrigins: (env['CORS_ORIGINS'] ?? '')
          .split(',')
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList(),
      permitirLocalhost: (env['PERMITIR_LOCALHOST'] ?? 'true').toLowerCase() != 'false',
      tarifa: double.tryParse((env['TARIFA'] ?? '').replaceAll(',', '.')) ?? 5.0,
    );
  }
}
