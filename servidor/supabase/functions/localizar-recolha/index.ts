// Edge Function «localizar-recolha» (N-02, 18/12/2026): o servidor localiza a morada de recolha da simulação do cliente.
//   POST {simulacao: uuid}  (token do cliente)  → {ok, localizada, lat?, lon?, motivo?}
// A aplicação chama-a antes de enviar a simulação ao prestador. Sem morada localizada, o pedido com recolha chega ao prestador
// sem preço automático (migração 20261218700000). Segredos: SUPABASE_URL, SUPABASE_SERVICE_ROLE_KEY; opcional HERE_API_KEY
// (sem ela usa o Photon). Limite: 30 pedidos por 10 minutos por utilizador.
// Deploy: supabase functions deploy localizar-recolha --no-verify-jwt   (o token é validado no código)
import { createClient } from 'npm:@supabase/supabase-js@2.45.4';
import { limitar, seguro } from '../_shared/seguranca.ts';
import { clienteAtivo } from '../_shared/cliente-ativo.ts';
import { criarGeocodificador, localizar, type Simulacao } from './localizar.ts';

const env = (k: string) => Deno.env.get(k) ?? '';
const admin = createClient(env('SUPABASE_URL'), env('SUPABASE_SERVICE_ROLE_KEY'), { auth: { persistSession: false, autoRefreshToken: false } });

async function buscar(url: string): Promise<unknown> {
  const c = new AbortController(), t = setTimeout(() => c.abort(), 9000);
  try {
    const r = await fetch(url, { signal: c.signal, headers: { 'User-Agent': 'Elolog-localizar-recolha/1.0' } });
    if (!r.ok) { console.error('localizar-recolha: serviço de mapas respondeu', r.status); return null; }
    return await r.json();
  } catch { return null; } finally { clearTimeout(t); }
}
const geocodificar = criarGeocodificador({
  hereKey: env('HERE_API_KEY'),
  contarHere: async () => {
    const { data, error } = await admin.rpc('servico_here_contar', { p_tipo: 'morada', p_max: Number(env('HERE_LIMITE_MORADAS')) || 27000 });
    return !error && data === true;
  },
  buscar,
});

Deno.serve(seguro('localizar-recolha', (req: Request) => localizar(req, {
  async utilizador(jwt) { const { data, error } = await admin.auth.getUser(jwt); return error || !data.user ? null : data.user.id; },
  ativo: (uid) => clienteAtivo(admin, uid),
  limite: (uid) => limitar(admin, 'localizar:' + uid, 30, 10),
  async ler(id) {
    const { data, error } = await admin.from('simulacoes').select('id, cliente_id, estado, recolha_na_morada, morada_recolha').eq('id', id).maybeSingle();
    if (error) throw error;
    return (data as Simulacao | null) ?? null;
  },
  geocodificar,
  async gravar(id, uid, morada, p) {
    const { data, error } = await admin.rpc('servico_recolha_localizada', { p_simulacao: id, p_cliente: uid, p_morada: morada, p_lat: p.lat, p_lon: p.lon });
    if (error) throw error;
    return data === true;
  },
}), { admin, metodos: ['POST'], maxBytes: 1_000 }));
