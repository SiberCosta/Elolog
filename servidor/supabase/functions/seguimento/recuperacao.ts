// Recuperação de simulações abandonadas (migração 20261219100000): emails da sequência 30 min, 24 h, 48 h, 4 dias e 7 dias.
// Só chegam aqui simulações com consentimento explícito, sem oposição, fora de utilização e dentro do limite por cliente
// (a base de dados decide em servico_recuperacao_pendentes). Regras de texto: uma ação por email, falar como uma pessoa da
// equipa, nunca inventar preços, descontos, prazos ou disponibilidade: só se mostram os valores que o servidor calculou agora
// pelas tarifas de cada transportadora, com a indicação de que podem mudar até confirmar.
import { base, texto, type Email } from './modelo.ts';

export interface Proposta { prestador_id: string; prestador: string; disponivel: boolean; preco: number | null; moeda: string | null; prazo_dias: number | null }
export interface PendenteRecuperacao {
  simulacao_id: string; email: string; nome: string; passo: number | null; token: string; codigo: string | null;
  origem: string | null; destino: string | null; abandonada_em: string | null;
  propostas_vistas: Proposta[] | null; vistas_em: string | null; propostas_agora: Proposta[] | null;
}

const euros = (v: number, m: string | null) => {
  try { return new Intl.NumberFormat('pt-PT', { style: 'currency', currency: (m || 'EUR').trim() || 'EUR' }).format(v); }
  catch { return `${Number(v).toFixed(2).replace('.', ',')} ${m || ''}`.trim(); }
};
const prazo = (d: number | null) => (d && d > 0 ? `, prazo ${d} ${d === 1 ? 'dia' : 'dias'}` : '');
const disponiveis = (l: Proposta[] | null) => (l ?? []).filter((p) => p && p.disponivel && typeof p.preco === 'number' && p.preco > 0);

/** Linha de uma proposta: preço calculado agora e, se mudou, o valor que a pessoa viu (nunca um preço inventado). */
function linha(p: Proposta, vistas: Proposta[]): string {
  const antes = vistas.find((v) => v.prestador_id === p.prestador_id && typeof v.preco === 'number');
  const mudou = antes && Math.abs(Number(antes.preco) - Number(p.preco)) > 0.005 ? ` (quando consultou era ${euros(Number(antes.preco), antes.moeda)})` : '';
  return `${p.prestador}: ${euros(Number(p.preco), p.moeda)}${prazo(p.prazo_dias)}${mudou}`;
}

/** Escreve o email do passo da sequência. Devolve null para um passo desconhecido (não se envia nada). */
export function emailRecuperacao(site: string, d: PendenteRecuperacao, sair: string): Email | null {
  const id = encodeURIComponent(d.simulacao_id);
  const retomar = `${site}/app/area-cliente.html?retomar=${id}`;
  const ola = d.nome ? `Olá ${d.nome.trim().split(/\s+/)[0]},` : 'Olá,';
  const rota = d.origem && d.destino ? `de ${d.origem} para ${d.destino}` : 'que simulou';
  const cod = d.codigo ? ` ${d.codigo}` : '';
  const vistas = disponiveis(d.propostas_vistas), agora = disponiveis(d.propostas_agora);
  const nota = 'Preços calculados hoje pelas tarifas de cada transportadora. Só ficam garantidos quando confirmar o pedido.';
  let assunto: string, titulo: string, ps: string[], lista: string[] = [], fim = '', botao: { texto: string; url: string };

  switch (d.passo) {
    case 1:
      assunto = `A sua simulação${cod} ficou a meio`;
      titulo = 'Guardámos a sua simulação';
      ps = [ola, `A simulação${cod}, ${rota}, ficou guardada com tudo o que preencheu. Pode voltar às propostas e escolher quando quiser, sem preencher nada outra vez.`];
      botao = { texto: 'Retomar a simulação', url: retomar };
      break;
    case 2:
      assunto = `As propostas para a sua carga ${rota}`;
      titulo = 'As propostas continuam disponíveis';
      if (agora.length) {
        ps = [ola, `Estas são as propostas para a simulação${cod}, ${rota}:`];
        lista = agora.slice(0, 5).map((p) => linha(p, vistas));
        fim = nota;
      } else {
        ps = [ola, `A simulação${cod}, ${rota}, continua guardada. Abra-a para ver os preços atualizados de cada transportadora.`];
      }
      botao = { texto: 'Ver e comparar as propostas', url: retomar };
      break;
    case 3:
      assunto = 'Precisa de ajuda para escolher?';
      titulo = 'Podemos ajudar a decidir';
      ps = [ola, `Escolher a transportadora para a carga ${rota} nem sempre é simples. Se tiver dúvidas sobre preços, prazos, documentos ou recolha, a nossa equipa ajuda sem compromisso.`,
        'Peça ajuda e entramos em contacto consigo.'];
      botao = { texto: 'Pedir ajuda à equipa', url: `${retomar}&assistencia=1` };
      break;
    case 4: {
      const novas = agora.filter((p) => !vistas.some((v) => v.prestador_id === p.prestador_id));
      assunto = `Opções disponíveis para enviar para ${d.destino || 'o destino'}`;
      titulo = 'As opções disponíveis hoje';
      if (agora.length) {
        ps = [ola, novas.length ? `Há transportadoras disponíveis para a sua rota que não estavam na lista quando consultou:` : `Estas são as transportadoras disponíveis hoje para a carga ${rota}:`];
        lista = (novas.length ? novas : agora).slice(0, 5).map((p) => linha(p, vistas));
        fim = nota;
      } else {
        ps = [ola, `De momento não há transportadoras com preço automático para a carga ${rota}. Na simulação pode pedir uma cotação a uma transportadora.`];
      }
      botao = { texto: 'Ver as opções', url: retomar };
      break;
    }
    case 5:
      assunto = `Ainda quer enviar a carga para ${d.destino || 'o destino'}?`;
      titulo = 'Só para não ficar esquecida';
      ps = [ola, `A simulação${cod}, ${rota}, continua guardada. Se os planos mudaram, não precisa de fazer nada.`, 'Este é o último email que lhe enviamos sobre esta simulação.'];
      botao = { texto: 'Retomar a simulação', url: retomar };
      break;
    default:
      return null;
  }
  return { assunto, html: base(site, { titulo, paragrafos: ps, lista, fim, botao, sair }), texto: texto(titulo, ps, lista, fim, botao, sair) };
}

export type Envio = 'ok' | 'repetir' | 'parar';
export interface DepsRecuperacao {
  pendentes(limite: number): Promise<PendenteRecuperacao[]>;
  marcar(simulacao: string, passo: number, ok: boolean, assunto: string | null, erro: string | null): Promise<unknown>;
  enviar(para: string, e: Email, sair: string, etiqueta: string): Promise<Envio>;
}

/** Envia o lote. Cada resultado (enviado ou falhou) fica registado; a base de dados decide repetições e o fim da sequência. */
export async function processarRecuperacao(site: string, deps: DepsRecuperacao, lote: number) {
  const lista = await deps.pendentes(lote);
  let enviados = 0, falhas = 0, ignorados = 0;
  for (const p of lista) {
    if (!p.passo || !p.email) { ignorados++; continue; }   // nada por enviar: a reserva de 15 min expira sozinha
    const sair = `${site}/site/seguimento.html?t=${encodeURIComponent(p.token)}`;
    const email = emailRecuperacao(site, p, sair);
    if (!email) { ignorados++; continue; }
    const r = await deps.enviar(p.email, email, sair, `recuperacao-${p.passo}`);
    await deps.marcar(p.simulacao_id, p.passo, r === 'ok', email.assunto, r === 'ok' ? null : 'envio recusado');
    if (r === 'ok') enviados++; else falhas++;
    if (r === 'parar') break;   // chave recusada ou limite do fornecedor: o resto volta na próxima execução
  }
  return { pendentes: lista.length, enviados, falhas, ignorados };
}
