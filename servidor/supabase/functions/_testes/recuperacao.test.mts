// Recuperação de simulações abandonadas: textos dos emails (sem preços inventados) e processamento do lote
// (falhas no envio, paragem do fornecedor, nada enviado sem passo). npx -y tsx@4 recuperacao.test.mts
import { emailRecuperacao, processarRecuperacao, type PendenteRecuperacao, type DepsRecuperacao } from '../seguimento/recuperacao.ts';

let falhas = 0;
const ok = (c: unknown, m: string) => { console.log((c ? '✔ ' : '✘ ') + m); if (!c) falhas++; };
const SITE = 'https://elolog.pt', SAIR = 'https://elolog.pt/site/seguimento.html?t=tok';
const P = (id: string, nome: string, preco: number | null, disponivel = true, prazo: number | null = null) =>
  ({ prestador_id: id, prestador: nome, disponivel, preco, moeda: 'EUR', prazo_dias: prazo });
const pend = (o: Partial<PendenteRecuperacao> = {}): PendenteRecuperacao => ({ simulacao_id: '95000000-0000-4000-8000-000000000001', email: 'a@b.pt',
  nome: 'Ana Lima', passo: 1, token: 'tok', codigo: 'ELO_SM-000009', origem: 'Lisboa', destino: 'São Tomé', abandonada_em: null,
  propostas_vistas: [P('p1', 'Atlântico Cargo', 500, true, 30)], vistas_em: null, propostas_agora: [], ...o });

// ============================================================ textos
{
  const e = emailRecuperacao(SITE, pend(), SAIR)!;
  ok(e.assunto.includes('ELO_SM-000009') && e.texto.includes('Olá Ana,'), 'passo 1: lembrete com o código e o primeiro nome');
  ok(e.html.includes('area-cliente.html?retomar=95000000-0000-4000-8000-000000000001'), 'passo 1: a ligação retoma a simulação guardada');
  ok(e.html.includes(SAIR) && e.texto.includes('Deixar de receber: ' + SAIR), 'todos os emails têm «Deixar de receber»');
  ok(!/€/.test(e.texto), 'passo 1: não fala de preços');

  const e2 = emailRecuperacao(SITE, pend({ passo: 2, propostas_agora: [P('p1', 'Atlântico Cargo', 520, true, 30), P('p2', 'Tejo', null, false)] }), SAIR)!;
  ok(e2.texto.includes('Atlântico Cargo: 520,00') && e2.texto.includes('quando consultou era 500,00'), 'passo 2: preço calculado agora e o que viu, quando mudou');
  ok(!e2.texto.includes('Tejo'), 'passo 2: transportadora sem preço automático não aparece com preço');
  ok(e2.texto.includes('Só ficam garantidos quando confirmar'), 'passo 2: avisa que o preço só fica garantido ao confirmar');
  const e2b = emailRecuperacao(SITE, pend({ passo: 2, propostas_agora: [] }), SAIR)!;
  ok(!/\d+,\d\d\s*€/.test(e2b.texto) && e2b.texto.includes('preços atualizados'), 'passo 2 sem preços do servidor: não mostra nenhum valor');

  const e3 = emailRecuperacao(SITE, pend({ passo: 3 }), SAIR)!;
  ok(e3.html.includes('retomar=95000000-0000-4000-8000-000000000001&amp;assistencia=1'), 'passo 3: botão pede assistência sobre esta simulação');

  const e4 = emailRecuperacao(SITE, pend({ passo: 4, propostas_agora: [P('p1', 'Atlântico Cargo', 500), P('p3', 'Ibero Log', 480, true, 25)] }), SAIR)!;
  ok(e4.texto.includes('Ibero Log: 480,00') && !e4.texto.includes('Atlântico Cargo: 500'), 'passo 4: mostra as alternativas que não viu');
  const e4b = emailRecuperacao(SITE, pend({ passo: 4, propostas_agora: [] }), SAIR)!;
  ok(e4b.texto.includes('não há transportadoras com preço automático') && !/\d+,\d\d\s*€/.test(e4b.texto), 'passo 4 sem alternativas: diz a verdade e não inventa');

  const e5 = emailRecuperacao(SITE, pend({ passo: 5 }), SAIR)!;
  ok(e5.texto.includes('último email'), 'passo 5: avisa que é o último');
  ok(emailRecuperacao(SITE, pend({ passo: 6 }), SAIR) === null && emailRecuperacao(SITE, pend({ passo: null }), SAIR) === null, 'passo desconhecido: nenhum email');
  const x = emailRecuperacao(SITE, pend({ nome: '<script>x</script>', origem: '<b>Lisboa</b>' }), SAIR)!;
  ok(!x.html.includes('<script>') && !x.html.includes('<b>Lisboa'), 'nome e rota escritos pelo cliente são escapados');
}

// ============================================================ processamento
{
  const marcas: unknown[][] = [], envios: string[] = [];
  const deps = (res: ('ok' | 'repetir' | 'parar')[], lista: PendenteRecuperacao[]): DepsRecuperacao => ({
    pendentes: async () => lista,
    marcar: async (...a) => { marcas.push(a); },
    enviar: async (para, _e, _s, et) => { envios.push(para + ':' + et); return res.shift() ?? 'ok'; },
  });
  let r = await processarRecuperacao(SITE, deps(['ok', 'repetir'], [pend({ email: 'a@x.pt' }), pend({ email: 'b@x.pt', passo: 2, simulacao_id: 's2' })]), 20);
  ok(r.enviados === 1 && r.falhas === 1, 'lote: um enviado e uma falha');
  ok(JSON.stringify(marcas[0]) === JSON.stringify(['95000000-0000-4000-8000-000000000001', 1, true, 'A sua simulação ELO_SM-000009 ficou a meio', null])
     && marcas[1][2] === false && marcas[1][4] === 'envio recusado', 'cada resultado fica registado com o passo (a base decide repetir ou parar)');
  marcas.length = 0; envios.length = 0;
  r = await processarRecuperacao(SITE, deps(['parar'], [pend({ email: 'a@x.pt' }), pend({ email: 'b@x.pt' })]), 20);
  ok(envios.length === 1 && marcas.length === 1, 'fornecedor recusou (chave ou limite): para o lote, o resto volta depois');
  marcas.length = 0; envios.length = 0;
  r = await processarRecuperacao(SITE, deps([], [pend({ passo: null }), pend({ email: '' })]), 20);
  ok(envios.length === 0 && marcas.length === 0 && r.ignorados === 2, 'sem passo ou sem email: nada é enviado nem marcado');
}

if (falhas) { console.error(`\n${falhas} falha(s)`); process.exit(1); }
console.log('\nrecuperacao: tudo OK');
