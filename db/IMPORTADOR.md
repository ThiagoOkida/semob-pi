# Importador de relatórios → MongoDB Atlas

Lê os relatórios Smart Report (HTML) da SEMOB e grava no MongoDB.

## Uso
```
cd db
npm install
npm run simular      # só lê e conta, não conecta no banco
npm run importar     # importa de verdade (idempotente)
npm run indices      # cria índices (1x, depois da primeira importação)
```
Opções: `--dir "<pasta>"` (padrão: `../../../Dados de Utilização do Transporte Municipal`), `--force` (reimporta arquivo já importado).

## Coleções
| Coleção | Origem | _id |
|---|---|---|
| resumo_diario | *_AAAAMM (Resumo Geral) | AAAA-MM-DD |
| cumprimento_turno | *_FCV | AAAA-MM-DD |
| linhas_diario | *_Linhas | data\|linha |
| resumo_faixa | *_Resumo_FxHr | data\|faixa |
| partidas_faixa | *_FxHr | data\|linha\|faixa |
| viagens | *_Viagens | hash do conteúdo |
| viagens_excecoes | *_Viag_NRealiz / NTerm / Ninic (campo `tipo`) | tipo\|hash |
| passageiros_diario | Passageiros* | AAAA-MM-DD |
| saldos_diario | Saldos* (série) | data\|série |
| vendas_diario | Saldos* (vendas) | AAAA-MM-DD |
| importacoes | controle (SHA-256 do arquivo) | sha256 |

## Segurança / LGPD
- `motorista` (código) é dado pessoal: guardado só cifrado (`motoristaCif`, AES-256-GCM) e como índice HMAC (`motoristaIdx`) para buscas. Nunca em claro.
- Chaves ficam em `db/.env` (ignorado pelo Git). Perder a `ENCRYPTION_KEY` = perder o acesso aos dados cifrados.
- Linhas de total dos relatórios não são gravadas (recalculáveis).
