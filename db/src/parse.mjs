// Leitura dos relatórios Smart Report (HTML, ISO-8859-1, números no formato brasileiro).
import { createHash } from 'node:crypto';
import { readFileSync } from 'node:fs';

const ENT = { '&nbsp;': ' ', '&gt;': '>', '&lt;': '<', '&amp;': '&', '&quot;': '"', '&#39;': "'" };
const limpar = (s) =>
  s.replace(/<[^>]+>/g, '').replace(/&nbsp;|&gt;|&lt;|&amp;|&quot;|&#39;/g, (m) => ENT[m]).replace(/\s+/g, ' ').trim();

// "1.050.248" -> 1050248 ; "6889,4" -> 6889.4 ; "" -> null
export function num(s) {
  if (s == null) return null;
  const t = String(s).replace(/\s/g, '');
  if (t === '' || t === '-') return null;
  const n = Number(t.replace(/\./g, '').replace(',', '.'));
  return Number.isFinite(n) ? n : null;
}
// "dd/mm/aaaa" -> Date (UTC 00:00)
export function dataBR(s) {
  const m = /^(\d{2})\/(\d{2})\/(\d{4})$/.exec(s ?? '');
  return m ? new Date(Date.UTC(+m[3], +m[2] - 1, +m[1])) : null;
}
// "2026-08-02 14:10:06" -> Date (horário local de Brasília, UTC-3, guardado em UTC)
export function dataHora(s) {
  const m = /^(\d{4})-(\d{2})-(\d{2}) (\d{2}):(\d{2}):(\d{2})$/.exec(s ?? '');
  return m ? new Date(Date.UTC(+m[1], +m[2] - 1, +m[3], +m[4] + 3, +m[5], +m[6])) : null;
}
export const dia = (d) => d.toISOString().slice(0, 10);

export function lerLinhas(caminho) {
  const buf = readFileSync(caminho);
  // No Smart Report os <th> vêm soltos (fora de <tr>): envolvemos cada sequência em um <tr>.
  const html = buf.toString('latin1').replace(/((?:<th\b[^>]*>[\s\S]*?<\/th>\s*)+)/gi, '<tr>$1</tr>');
  const linhas = [];
  for (const m of html.matchAll(/<tr\b((?:(?!<tr\b)[\s\S])*?)<\/tr>/gi)) {
    const celulas = [...m[1].matchAll(/<t[dh]\b[^>]*>([\s\S]*?)<\/t[dh]>/gi)].map((c) => limpar(c[1]));
    if (celulas.length && celulas.some((c) => c !== '')) linhas.push(celulas);
  }
  const titulo = (/<h1>\s*(?:Mensal|Quinzenal)\s*-\s*([^<]+)<\/h1>/i.exec(html) || [])[1]?.trim() ?? '';
  return { linhas, titulo, sha256: createHash('sha256').update(buf).digest('hex'), bytes: buf.length };
}

const h = (cab, ...nomes) => nomes.every((n) => cab.includes(n));

// Descobre o tipo olhando as COLUNAS (os nomes de arquivo são inconsistentes).
function tipoDaLinha(c) {
  return h(c, 'Data', 'nrVeiculos', 'nrMaxVeicFx') ? 'resumo_diario'
    : h(c, 'Data', 'manha_p', 'tarde_r') ? 'cumprimento_turno'
    : h(c, 'Data', 'Linha', 'Fx_Hor', 'Partidas') ? 'partidas_faixa'
    : h(c, 'Data', 'Linha', 'kmTotal', 'nrViagens') ? 'linhas_diario'
    : h(c, 'Data', 'Fx_Hor', 'Nr_Veiculos', 'Nr_Viagens') ? 'resumo_faixa'
    : h(c, 'Data', 'Motorista', 'statusSaida') ? 'excecao'
    : h(c, 'Data', 'Prefixo', 'Fx_Hor', 'inicioRealizado') ? 'viagens'
    : h(c, 'Catraca', 'Antecipados') ? 'passageiros'
    : h(c, 'Série', 'Saldo Final') ? 'saldos_serie'
    : h(c, 'Total Vendas', 'Crédito Circulante') ? 'vendas_diario'
    : null;
}

// Um arquivo pode ter mais de uma tabela (ex.: Saldos). Devolve um segmento por cabeçalho encontrado.
export function detectar(linhas, titulo) {
  const segs = [];
  linhas.forEach((c, i) => {
    const tipo = tipoDaLinha(c);
    if (!tipo) return;
    let sub = null;
    if (tipo === 'excecao') {
      const t = titulo.toLowerCase();
      sub = /realizad/.test(t) ? 'nao_realizada' : /termin/.test(t) ? 'nao_terminada' : /inici/.test(t) ? 'nao_iniciada' : null;
    }
    segs.push({ tipo, sub, cab: c, inicio: i + 1, fim: linhas.length });
  });
  segs.forEach((s, k) => { if (segs[k + 1]) s.fim = segs[k + 1].inicio - 1; });
  return segs;
}

const hashLinha = (partes) => createHash('sha1').update(partes.join('\u0001')).digest('hex').slice(0, 20);

// Converte as linhas em documentos { colecao, _id, ...campos }. `cripto` cifra os campos pessoais.
export function converter(linhas, det, cripto) {
  const out = [];
  const vistos = new Map(); // linhas idênticas dentro do mesmo arquivo recebem sufixo #n
  const idUnico = (base) => {
    const n = (vistos.get(base) ?? 0) + 1;
    vistos.set(base, n);
    return n === 1 ? base : `${base}#${n}`;
  };
  const idx = Object.fromEntries(det.cab.map((n, i) => [n, i]));
  const ehTotal = (c) => c.some((x) => /^total|^média|^soma/i.test(x));

  for (const c of linhas.slice(det.inicio, det.fim)) {
    if (ehTotal(c)) continue; // totais são recalculáveis; não armazenamos
    const g = (n) => c[idx[n]];
    const data = dataBR(g('Data'));

    switch (det.tipo) {
      case 'resumo_diario': {
        if (!data) break;
        out.push({ colecao: 'resumo_diario', _id: dia(data), data, diaSemana: g('diaSem'), nrVeiculos: num(g('nrVeiculos')),
          nrMaxVeicFx: num(g('nrMaxVeicFx')), nrViagensProgr: num(g('nrViagensProgr')), nrViagensRealiz: num(g('nrViagensRealiz')),
          difViagens: num(g('Dif Viagens')), kmProd: num(g('kmProd')), kmImprod: num(g('kmImprod')), kmTotal: num(g('kmTotal')) });
        break;
      }
      case 'cumprimento_turno': {
        if (!data) break;
        out.push({ colecao: 'cumprimento_turno', _id: dia(data), data, manhaProg: num(g('manha_p')), manhaReal: num(g('manha_r')),
          tardeProg: num(g('tarde_p')), tardeReal: num(g('tarde_r')), noiteProg: num(g('noite_p')), noiteReal: num(g('noite_r')),
          programadas: num(g('programadas')), realizadas: num(g('realizadas')) });
        break;
      }
      case 'linhas_diario': {
        if (!data) break;
        out.push({ colecao: 'linhas_diario', _id: `${dia(data)}|${g('Linha')}`, data, linha: g('Linha'), kmTotal: num(g('kmTotal')), nrViagens: num(g('nrViagens')) });
        break;
      }
      case 'resumo_faixa': {
        if (!data) break;
        out.push({ colecao: 'resumo_faixa', _id: `${dia(data)}|${g('Fx_Hor')}`, data, faixa: g('Fx_Hor'), nrVeiculos: num(g('Nr_Veiculos')), nrViagens: num(g('Nr_Viagens')) });
        break;
      }
      case 'partidas_faixa': {
        if (!data) break;
        out.push({ colecao: 'partidas_faixa', _id: idUnico(`${dia(data)}|${g('Linha')}|${g('Fx_Hor')}`), data, linha: g('Linha'), faixa: g('Fx_Hor'),
          nrVeiculos: num(g('Nr_Veiculos')), nrViagens: num(g('Nr_Viagens')), partidas: g('Partidas') });
        break;
      }
      case 'viagens': {
        if (!data) break;
        out.push({ colecao: 'viagens', _id: idUnico(hashLinha(c)), data, linha: g('Linha'), prefixo: g('Prefixo'), atividade: g('Atividade'),
          sentido: g('Sentido'), faixa: g('Fx_Hor'), inicioRealizado: dataHora(g('inicioRealizado')), fimRealizado: dataHora(g('fimRealizado')),
          kmProd: num(g('kmProd')), kmImprod: num(g('kmImprod')), kmTotal: num(g('kmTotal')) });
        break;
      }
      case 'excecao': {
        if (!data) break;
        const mot = g('Motorista');
        out.push({ colecao: 'viagens_excecoes', _id: idUnico(`${det.sub}|${hashLinha(c)}`), tipo: det.sub, data, linha: g('Linha'), atendimento: g('Atendimento'),
          prefixo: g('Prefixo'), atividade: g('Atividade'),
          motoristaCif: cripto.cifrar(mot), motoristaIdx: cripto.indice(mot), // PESSOAL: nunca em claro
          sentido: g('Sentido'), tabela: g('Tabela'), statusSaida: g('statusSaida') || null, statusChegada: g('statusChegada') || null,
          inicioProgramado: dataHora(g('inicioProgramado')), inicioRealizado: dataHora(g('inicioRealizado')),
          fimProgramado: dataHora(g('fimProgramado')), fimRealizado: dataHora(g('fimRealizado')), kmProd: num(g('kmProd')) });
        break;
      }
      case 'passageiros': {
        const d = /^(\d{4})-(\d{2})$/.exec(g('Mês') ?? ''); const dd = /^\d{1,2}$/.test(g('Dia') ?? '') ? g('Dia').padStart(2, '0') : null;
        if (!d || !dd) break;
        const data = new Date(Date.UTC(+d[1], +d[2] - 1, +dd));
        out.push({ colecao: 'passageiros_diario', _id: dia(data), data, catraca: num(g('Catraca')), antecipados: num(g('Antecipados')),
          naoPagantes: num(g('Não Pagantes')), total: num(g('Total Passageiros')) });
        break;
      }
      case 'saldos_serie':
      case 'vendas_diario': {
        const d = /^(\d{4})-(\d{2})$/.exec(g('Mês') ?? ''); const dd = /^\d{1,2}$/.test(g('Dia') ?? '') ? g('Dia').padStart(2, '0') : null;
        if (!d || !dd) break;
        const data = new Date(Date.UTC(+d[1], +d[2] - 1, +dd));
        if (det.tipo === 'saldos_serie')
          out.push({ colecao: 'saldos_diario', _id: `${dia(data)}|${g('Série')}`, data, serie: g('Série'), creditosTransferidos: num(c[3]), saldoFinal: num(g('Saldo Final')) });
        else
          out.push({ colecao: 'vendas_diario', _id: dia(data), data, totalVendas: num(g('Total Vendas')), totalUtilizacao: num(g('Total Utilização')), creditoCirculante: num(g('Crédito Circulante')) });
        break;
      }
    }
  }
  return out;
}
