// Criptografia de campos pessoais (ex.: código do motorista - LGPD).
// - cifrar(): AES-256-GCM (confidencialidade + integridade). Formato: base64(iv[12] | tag[16] | texto cifrado)
// - indice(): HMAC-SHA256 (determinístico) para poder BUSCAR/AGRUPAR por motorista sem guardar o valor em claro.
// Duas subchaves derivadas (HKDF) da ENCRYPTION_KEY: uma para cifrar, outra para o índice.
import { createCipheriv, createDecipheriv, createHmac, hkdfSync, randomBytes } from 'node:crypto';

export function criarCripto(chaveBase64) {
  const mestre = Buffer.from(chaveBase64 ?? '', 'base64');
  if (mestre.length !== 32) throw new Error('ENCRYPTION_KEY inválida: precisa ser base64 de 32 bytes (openssl rand -base64 32).');
  const derivar = (info) => Buffer.from(hkdfSync('sha256', mestre, Buffer.alloc(0), info, 32));
  const kEnc = derivar('semob-aes-gcm-v1');
  const kIdx = derivar('semob-hmac-index-v1');

  return {
    cifrar(texto) {
      if (texto == null || texto === '') return null;
      const iv = randomBytes(12);
      const c = createCipheriv('aes-256-gcm', kEnc, iv);
      const ct = Buffer.concat([c.update(String(texto), 'utf8'), c.final()]);
      return Buffer.concat([iv, c.getAuthTag(), ct]).toString('base64');
    },
    decifrar(b64) {
      if (!b64) return null;
      const buf = Buffer.from(b64, 'base64');
      const d = createDecipheriv('aes-256-gcm', kEnc, buf.subarray(0, 12));
      d.setAuthTag(buf.subarray(12, 28));
      return Buffer.concat([d.update(buf.subarray(28)), d.final()]).toString('utf8');
    },
    indice(texto) {
      if (texto == null || texto === '') return null;
      return createHmac('sha256', kIdx).update(String(texto)).digest('hex');
    },
  };
}
