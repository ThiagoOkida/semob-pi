// Importador dos relatórios Smart Report -> MongoDB Atlas.
//   node src/importar.mjs --dry-run          (só lê e conta; não conecta no banco)
//   node src/importar.mjs                    (importa de verdade)
//   Opções: --dir <pasta dos relatórios>  --force (reimporta arquivos já importados)
// Idempotente: usa _id determinístico + upsert, então rodar duas vezes não duplica nada.
import { readdirSync, statSync, existsSync } from 'node:fs';
import { join, basename, dirname, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { criarCripto } from './cripto.mjs';
import { lerLinhas, detectar, converter } from './parse.mjs';

const aqui = dirname(fileURLToPath(import.meta.url));
const args = process.argv.slice(2);
const DRY = args.includes('--dry-run');
const FORCE = args.includes('--force');
const pasta = resolve(args.includes('--dir') ? args[args.indexOf('--dir') + 1] : join(aqui, '../../../../Dados de Utilização do Transporte Municipal'));

try { process.loadEnvFile(join(aqui, '../.env')); } catch { /* .env opcional se as variáveis já estiverem no ambiente */ }
const { MONGODB_URI, MONGODB_DB = 'semob', ENCRYPTION_KEY } = process.env;
if (!DRY && !MONGODB_URI) { console.error('Faltou MONGODB_URI no db/.env'); process.exit(1); }
const cripto = criarCripto(ENCRYPTION_KEY);

function listar(dir) {
  return readdirSync(dir).flatMap((n) => {
    const p = join(dir, n);
    return statSync(p).isDirectory() ? listar(p) : /\.html?$/i.test(n) ? [p] : [];
  });
}
if (!existsSync(pasta)) { console.error(`Pasta não encontrada: ${pasta}\nUse --dir "<caminho>"`); process.exit(1); }
// Quinzenal primeiro, Mensal depois: o mensal (mais completo/recente) prevalece nos dias repetidos.
const arquivos = listar(pasta).sort((a, b) => (/Quinzenal/i.test(b) - /Quinzenal/i.test(a)) || a.localeCompare(b));
console.log(`${DRY ? '[SIMULAÇÃO] ' : ''}${arquivos.length} arquivos em ${pasta}\n`);

let client, db;
if (!DRY) {
  const { MongoClient } = await import('mongodb');
  client = new MongoClient(MONGODB_URI, { maxPoolSize: 5, socketTimeoutMS: 120000, retryWrites: true });
  await client.connect();
  db = client.db(MONGODB_DB);
  console.log(`Conectado ao Atlas, banco "${MONGODB_DB}".\n`);
}

const totais = {};
for (const caminho of arquivos) {
  const nome = basename(caminho);
  const { linhas, titulo, sha256, bytes } = lerLinhas(caminho);
  const segs = detectar(linhas, titulo);
  if (!segs.length) { console.log(`?  ${nome}: tipo não reconhecido, ignorado`); continue; }

  if (!DRY && !FORCE && (await db.collection('importacoes').findOne({ _id: sha256 }))) {
    console.log(`=  ${nome}: já importado (mesmo conteúdo), pulando`); continue;
  }
  const docs = segs.flatMap((s) => converter(linhas, s, cripto));
  const porColecao = {};
  for (const d of docs) (porColecao[d.colecao] ??= []).push(d);
  const resumo = Object.entries(porColecao).map(([c, v]) => `${c}=${v.length}`).join(', ');
  console.log(`${DRY ? '~' : '+'}  ${nome} (${(bytes / 1e6).toFixed(1)} MB) -> ${resumo || 'nenhum registro'}`);
  for (const [c, v] of Object.entries(porColecao)) totais[c] = (totais[c] ?? 0) + v.length;

  if (DRY) continue;
  for (const [c, v] of Object.entries(porColecao)) {
    const LOTE = 500;
    for (let i = 0; i < v.length; i += LOTE) {
      const ops = v.slice(i, i + LOTE).map(({ colecao, ...doc }) => ({ replaceOne: { filter: { _id: doc._id }, replacement: doc, upsert: true } }));
      // A conexão pode cair (EPIPE, timeout) em gravações longas: tenta de novo. É seguro, pois o upsert é idempotente.
      for (let tentativa = 1; ; tentativa++) {
        try { await db.collection(c).bulkWrite(ops, { ordered: false }); break; }
        catch (e) {
          if (tentativa >= 6) throw e;
          const espera = 2000 * tentativa;
          console.log(`   ! falha de conexão (${e.code ?? e.name}); tentativa ${tentativa}/5 em ${espera / 1000}s...`);
          await new Promise((r) => setTimeout(r, espera));
        }
      }
      if (v.length > 5000 && (i / LOTE) % 20 === 19) console.log(`   ... ${c}: ${Math.min(i + LOTE, v.length)}/${v.length}`);
    }
  }
  await db.collection('importacoes').replaceOne({ _id: sha256 }, {
    _id: sha256, arquivo: nome, tipos: segs.map((s) => s.sub ?? s.tipo), registros: docs.length, bytes, importadoEm: new Date(), status: 'ok',
  }, { upsert: true });
}

console.log('\nTotal por coleção (somando todos os arquivos, antes de remover repetidos):');
console.table(totais);
if (client) await client.close();
if (DRY) console.log('Simulação concluída. Nada foi gravado.');
