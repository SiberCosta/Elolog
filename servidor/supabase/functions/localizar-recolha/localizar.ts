// Lógica da Edge Function «localizar-recolha» (N-02, 18/12/2026), separada para ser testada sem Deno nem rede.
// O servidor localiza a morada de recolha de uma simulação do próprio cliente e grava as coordenadas (servico_recolha_localizada).
// São estas coordenadas, e não as do navegador, que entram no preço da recolha (migração 20261218700000).
import { erro, lerJson, preflight, resposta } from '../_shared/http.ts';

export type Ponto = { lat: number; lon: number };
export type Simulacao = { id: string; cliente_id: string; estado: string; recolha_na_morada: boolean; morada_recolha: string | null };
export interface Deps {
  utilizador(jwt: string): Promise<string | null>;
  ativo(uid: string): Promise<boolean>;
  limite(uid: string): Promise<boolean>;
  ler(id: string): Promise<Simulacao | null>;
  geocodificar(morada: string): Promise<Ponto | null>;
  gravar(id: string, uid: string, morada: string, p: Ponto): Promise<boolean>;
}
const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
export const pontoValido = (p: Ponto | null): p is Ponto => !!p && Number.isFinite(p.lat) && Number.isFinite(p.lon) && Math.abs(p.lat) <= 90 && Math.abs(p.lon) <= 180;

export async function localizar(req: Request, d: Deps): Promise<Response> {
  if (req.method === 'OPTIONS') return preflight();
  if (req.method !== 'POST') return erro(405, 'metodo', 'Método não permitido.');
  const jwt = (req.headers.get('authorization') ?? '').replace(/^Bearer\s+/i, '');
  const uid = jwt ? await d.utilizador(jwt) : null;
  if (!uid) return erro(401, 'sessao', 'Sessão inválida. Entre de novo.');
  if (!(await d.ativo(uid))) return erro(403, 'bloqueada', 'A sua conta está bloqueada. Contacte a ELOLog.');
  if (!(await d.limite(uid))) return erro(429, 'limite', 'Demasiados pedidos seguidos. Aguarde alguns minutos.');
  const corpo = await lerJson(req, 1_000);
  if (!corpo.ok) return corpo.resp;
  const id = (corpo.valor as { simulacao?: unknown })?.simulacao;
  if (typeof id !== 'string' || !UUID.test(id)) return erro(400, 'pedido', 'Pedido inválido.');
  const s = await d.ler(id);
  if (!s || s.cliente_id !== uid) return erro(404, 'simulacao', 'Simulação não encontrada.');
  if (s.estado !== 'rascunho' || !s.recolha_na_morada) return resposta(200, { ok: true, localizada: false, motivo: 'sem_recolha' });
  const morada = String(s.morada_recolha ?? '').trim();
  if (morada.length < 3) return resposta(200, { ok: true, localizada: false, motivo: 'sem_morada' });
  const p = await d.geocodificar(morada.replace(/\s+/g, ' ').slice(0, 300));
  if (!pontoValido(p)) return resposta(200, { ok: true, localizada: false, motivo: 'nao_encontrada' });
  // grava com o texto EXATO da morada da simulação: se o cliente a mudar depois, as coordenadas deixam de valer
  const gravou = await d.gravar(s.id, uid, String(s.morada_recolha), p);
  return resposta(200, gravou ? { ok: true, localizada: true, lat: p.lat, lon: p.lon } : { ok: true, localizada: false, motivo: 'mudou' });
}

// Localização: HERE primeiro (com o teto mensal partilhado com «mapas-here»), depois Photon (gratuito). Falha = null.
export function criarGeocodificador(o: { hereKey: string; contarHere: () => Promise<boolean>; buscar: (url: string) => Promise<unknown> }) {
  return async (q: string): Promise<Ponto | null> => {
    const pt = /\b\d{4}-\d{3}\b/.test(q) && !/s[aã]o tom[eé]|angola|brasil|cabo verde|mo[cç]ambique|espanha|fran[cç]a/i.test(q);
    if (o.hereKey && (await o.contarHere())) {
      const j = await o.buscar(`https://geocode.search.hereapi.com/v1/geocode?lang=pt-PT&limit=1&q=${encodeURIComponent(q)}${pt ? '&in=countryCode:PRT' : ''}&apiKey=${encodeURIComponent(o.hereKey)}`) as
        { items?: { position?: { lat: number; lng: number } }[] } | null;
      const h = j?.items?.[0]?.position;
      if (h) { const p = { lat: Number(h.lat), lon: Number(h.lng) }; if (pontoValido(p)) return p; }
    }
    const f = await o.buscar(`https://photon.komoot.io/api/?limit=1&lang=default&q=${encodeURIComponent(q)}`) as
      { features?: { geometry?: { coordinates?: number[] } }[] } | null;
    const c = f?.features?.[0]?.geometry?.coordinates;
    if (Array.isArray(c) && c.length >= 2) { const p = { lat: Number(c[1]), lon: Number(c[0]) }; if (pontoValido(p)) return p; }
    return null;
  };
}
