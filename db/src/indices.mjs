// Cria índices e regras de validação. Rode uma vez depois da primeira importação: node src/indices.mjs
import { join, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';
const aqui = dirname(fileURLToPath(import.meta.url));
try { process.loadEnvFile(join(aqui, '../.env')); } catch {}
const { MongoClient } = await import('mongodb');
const client = new MongoClient(process.env.MONGODB_URI);
await client.connect();
const db = client.db(process.env.MONGODB_DB || 'semob');
const idx = {
  resumo_diario: [{ data: 1 }],
  cumprimento_turno: [{ data: 1 }],
  linhas_diario: [{ data: 1, linha: 1 }, { linha: 1 }],
  resumo_faixa: [{ data: 1 }],
  partidas_faixa: [{ data: 1, linha: 1 }],
  viagens: [{ data: 1, linha: 1 }, { prefixo: 1, data: 1 }],
  viagens_excecoes: [{ data: 1, tipo: 1 }, { motoristaIdx: 1 }],
  passageiros_diario: [{ data: 1 }],
  saldos_diario: [{ data: 1 }],
  vendas_diario: [{ data: 1 }],
};
for (const [c, lista] of Object.entries(idx)) for (const k of lista) await db.collection(c).createIndex(k);
// índice único de usuarios.emailIdx já é criado pelo script criar-usuario.mjs
await db.collection('auditoria').createIndex({ quando: -1 });
console.log('Índices criados.');
await client.close();
