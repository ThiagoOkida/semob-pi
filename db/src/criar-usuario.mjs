import { join, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';
import { createInterface } from 'node:readline/promises';
import bcrypt from 'bcryptjs';
import { criarCripto } from './cripto.mjs';

const aqui = dirname(fileURLToPath(import.meta.url));
try { process.loadEnvFile(join(aqui, '../.env')); } catch {}
const { MONGODB_URI, MONGODB_DB = 'semob', ENCRYPTION_KEY } = process.env;
if (!MONGODB_URI) { console.error('Faltou MONGODB_URI no db/.env'); process.exit(1); }
const cripto = criarCripto(ENCRYPTION_KEY);

const PERFIS = ['admin', 'funcionario'];

function lerSenha(pergunta) {
  return new Promise((resolve) => {
    process.stdout.write(pergunta);
    const stdin = process.stdin;
    stdin.setRawMode(true); stdin.resume(); stdin.setEncoding('utf8');
    let s = '';
    const fim = () => { stdin.setRawMode(false); stdin.pause(); stdin.off('data', onData); process.stdout.write('\n'); resolve(s); };
    const onData = (chunk) => {
      for (const ch of chunk) {
        if (ch === '\r' || ch === '\n') return fim();
        if (ch === '\u0003') { process.stdout.write('\n'); process.exit(1); }
        if (ch === '\u007f') s = s.slice(0, -1); else s += ch;
      }
    };
    stdin.on('data', onData);
  });
}

const rl = createInterface({ input: process.stdin, output: process.stdout });
const nome = (await rl.question('Nome completo: ')).trim();
const email = (await rl.question('E-mail (será o login): ')).trim().toLowerCase();
const perfil = (await rl.question(`Perfil (${PERFIS.join(' / ')}): `)).trim().toLowerCase();
rl.close();

if (!nome || !/^[^@\s]+@[^@\s]+\.[^@\s]+$/.test(email)) { console.error('Nome ou e-mail inválido.'); process.exit(1); }
if (!PERFIS.includes(perfil)) { console.error(`Perfil deve ser: ${PERFIS.join(' ou ')}.`); process.exit(1); }

const senha = await lerSenha('Senha (mín. 10 caracteres): ');
const senha2 = await lerSenha('Repita a senha: ');
if (senha !== senha2) { console.error('As senhas não são iguais.'); process.exit(1); }
if (senha.length < 10) { console.error('Senha muito curta (mínimo 10 caracteres).'); process.exit(1); }

const { MongoClient } = await import('mongodb');
const client = new MongoClient(MONGODB_URI);
await client.connect();
const db = client.db(MONGODB_DB);

const existentes = await db.listCollections({ name: 'usuarios' }).toArray();
if (!existentes.length) {
  await db.createCollection('usuarios', {
    validator: { $jsonSchema: { bsonType: 'object', required: ['emailIdx', 'senhaHash', 'perfil', 'ativo'],
      properties: { perfil: { enum: PERFIS }, ativo: { bsonType: 'bool' } } } },
  });
}
const usuarios = db.collection('usuarios');
await usuarios.createIndex({ emailIdx: 1 }, { unique: true });

const emailIdx = cripto.indice(email);
if (await usuarios.findOne({ emailIdx })) { console.error('Já existe um usuário com esse e-mail.'); await client.close(); process.exit(1); }

await usuarios.insertOne({
  nomeCif: cripto.cifrar(nome),
  emailCif: cripto.cifrar(email),
  emailIdx,
  senhaHash: await bcrypt.hash(senha, 12),
  perfil,
  ativo: true,
  criadoEm: new Date(),
});
await db.collection('auditoria').insertOne({ quando: new Date(), acao: 'usuario_criado', perfil, por: 'script criar-usuario' });
console.log(`\nUsuário criado (${perfil}). A senha não foi guardada em lugar nenhum além do hash.`);
await client.close();
