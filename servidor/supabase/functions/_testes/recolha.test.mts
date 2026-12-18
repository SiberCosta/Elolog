// Testes da Edge Function «localizar-recolha» (N-02): o servidor localiza a morada de recolha; o cliente não manda coordenadas.
import { criarGeocodificador, localizar, type Deps, type Simulacao } from '../localizar-recolha/localizar.ts';

let falhas = 0;
const ok = (c: unknown, m: string) => { console.log((c ? '✔ ' : '✘ ') + m); if (!c) falhas++; };
const U = '11111111-1111-4111-8111-111111111111', S = '22222222-2222-4222-8222-222222222222';
const sim = (o: Partial<Simulacao> = {}): Simulacao => ({ id: S, cliente_id: U, estado: 'rascunho', recolha_na_morada: true, morada_recolha: 'Rua A 1, Lisboa', ...o });
const gravados: string[] = [];
const deps = (o: Partial<Deps> = {}): Deps => ({
  utilizador: async (j) => (j === 'bom' ? U : null), ativo: async () => true, limite: async () => true,
  ler: async () => sim(), geocodificar: async () => ({ lat: 38.72, lon: -9.14 }),
  gravar: async (id, uid, morada, p) => { gravados.push(`${id}|${uid}|${morada}|${p.lat},${p.lon}`); return true; }, ...o,
});
const pedido = (corpo: unknown, jwt = 'bom') => new Request('https://x', { method: 'POST', headers: { authorization: 'Bearer ' + jwt, 'content-type': 'application/json' }, body: JSON.stringify(corpo) });
const json = async (r: Response) => ({ s: r.status, j: await r.json() as Record<string, unknown> });

let r = await json(await localizar(pedido({ simulacao: S }), deps()));
ok(r.s === 200 && r.j.localizada === true && gravados[0] === `${S}|${U}|Rua A 1, Lisboa|38.72,-9.14`, 'localiza e grava com o texto exato da morada');
r = await json(await localizar(pedido({ simulacao: S, lat: 0, lon: 0 }), deps({ geocodificar: async () => ({ lat: 38.5, lon: -9.0 }) })));
ok(r.j.lat === 38.5, 'coordenadas enviadas pelo cliente são ignoradas');
ok((await localizar(pedido({ simulacao: S }, 'mau'), deps())).status === 401, 'sem sessão: 401');
ok((await localizar(pedido({ simulacao: S }), deps({ ativo: async () => false }))).status === 403, 'cliente bloqueado: 403');
ok((await localizar(pedido({ simulacao: S }), deps({ limite: async () => false }))).status === 429, 'acima do limite: 429');
ok((await localizar(pedido({ simulacao: 'x' }), deps())).status === 400, 'id inválido: 400');
ok((await localizar(pedido({ simulacao: S }), deps({ ler: async () => sim({ cliente_id: '33333333-3333-4333-8333-333333333333' }) }))).status === 404, 'simulação de outro cliente: 404');
r = await json(await localizar(pedido({ simulacao: S }), deps({ ler: async () => sim({ estado: 'enviada' }) })));
ok(r.j.localizada === false && r.j.motivo === 'sem_recolha', 'simulação já enviada: não mexe');
r = await json(await localizar(pedido({ simulacao: S }), deps({ geocodificar: async () => null })));
ok(r.j.localizada === false && r.j.motivo === 'nao_encontrada', 'morada não encontrada: localizada=false');
r = await json(await localizar(pedido({ simulacao: S }), deps({ geocodificar: async () => ({ lat: 200, lon: 0 }) })));
ok(r.j.localizada === false, 'coordenadas impossíveis: recusadas');
r = await json(await localizar(pedido({ simulacao: S }), deps({ gravar: async () => false })));
ok(r.j.localizada === false && r.j.motivo === 'mudou', 'morada mudou entretanto: localizada=false');
ok((await localizar(new Request('https://x', { method: 'GET' }), deps())).status === 405, 'GET recusado');

// geocodificador: HERE primeiro, Photon se o HERE falhar ou não estiver configurado
const urls: string[] = [];
const g = (hereKey: string, respostas: Record<string, unknown>, contar = true) => criarGeocodificador({ hereKey, contarHere: async () => contar,
  buscar: async (u) => { urls.push(u); return Object.entries(respostas).find(([k]) => u.includes(k))?.[1] ?? null; } });
let p = await g('k', { hereapi: { items: [{ position: { lat: 38.7, lng: -9.1 } }] } })('Rua X, 1000-001 Lisboa');
ok(p?.lat === 38.7 && urls.at(-1)!.includes('countryCode:PRT'), 'HERE com código postal português');
p = await g('', { photon: { features: [{ geometry: { coordinates: [-9.2, 38.6] } }] } })('Rua X');
ok(p?.lat === 38.6 && p?.lon === -9.2 && !urls.at(-1)!.includes('hereapi'), 'sem chave HERE: usa o Photon');
p = await g('k', { photon: { features: [{ geometry: { coordinates: [-9.3, 38.5] } }] } }, false)('Rua X');
ok(p?.lat === 38.5, 'teto do HERE atingido: usa o Photon');
p = await g('k', {})('Rua X');
ok(p === null, 'nenhum serviço encontra: null');

console.log(falhas ? `\n${falhas} FALHA(S)` : '\nTodos os testes de localizar-recolha passaram.');
if (falhas) (globalThis as { process?: { exit(c: number): void } }).process?.exit(1);
