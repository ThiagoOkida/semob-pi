import 'dart:convert';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

/// Mesmo esquema do importador (db/src/cripto.mjs), para a API conseguir ler o que ele gravou:
/// - subchaves derivadas da ENCRYPTION_KEY com HKDF-SHA256 (info 'semob-aes-gcm-v1' e 'semob-hmac-index-v1')
/// - cifrar: AES-256-GCM, formato base64(iv[12] | tag[16] | texto cifrado)
/// - indice: HMAC-SHA256 em hexadecimal (permite buscar sem guardar o valor em claro)
class Cripto {
  Cripto._(this._kEnc, this._kIdx);

  final SecretKey _kEnc;
  final SecretKey _kIdx;
  static final AesGcm _aes = AesGcm.with256bits();

  static Future<Cripto> criar(String chaveBase64) async {
    final mestre = base64.decode(chaveBase64);
    if (mestre.length != 32) {
      throw StateError('ENCRYPTION_KEY inválida: precisa ter 32 bytes.');
    }
    final hkdf = Hkdf(hmac: Hmac.sha256(), outputLength: 32);
    Future<SecretKey> derivar(String info) => hkdf.deriveKey(
          secretKey: SecretKey(mestre),
          nonce: const <int>[],
          info: utf8.encode(info),
        );
    return Cripto._(await derivar('semob-aes-gcm-v1'), await derivar('semob-hmac-index-v1'));
  }

  Future<String> cifrar(String texto) async {
    final box = await _aes.encrypt(utf8.encode(texto), secretKey: _kEnc);
    final saida = BytesBuilder()
      ..add(box.nonce)
      ..add(box.mac.bytes)
      ..add(box.cipherText);
    return base64.encode(saida.toBytes());
  }

  Future<String> decifrar(String b64) async {
    final buf = base64.decode(b64);
    final box = SecretBox(
      buf.sublist(28),
      nonce: buf.sublist(0, 12),
      mac: Mac(buf.sublist(12, 28)),
    );
    final claro = await _aes.decrypt(box, secretKey: _kEnc);
    return utf8.decode(claro);
  }

  Future<String> indice(String texto) async {
    final mac = await Hmac.sha256().calculateMac(utf8.encode(texto), secretKey: _kIdx);
    return mac.bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  }
}
