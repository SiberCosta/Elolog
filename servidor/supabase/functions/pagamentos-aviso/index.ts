// Edge Function «pagamentos-aviso»: endereço de aviso (callback) que a ifthenpay chama quando um pagamento é feito.
// Deploy: supabase functions deploy pagamentos-aviso --no-verify-jwt
// Endereço a dar à ifthenpay (um por empresa, com a chave anti-phishing dessa empresa):
//   https://<projeto>.supabase.co/functions/v1/pagamentos-aviso?key=[ANTI_PHISHING_KEY]&orderId=[ORDER_ID]&amount=[AMOUNT]&requestId=[REQUEST_ID]
// A chave é comparada no servidor com a guardada pela empresa; o valor tem de ser igual ao do pedido; repetir o aviso não paga duas vezes.
import { createClient } from 'npm:@supabase/supabase-js@2.45.4';
import { avisar, texto } from './aviso.ts';
import { limitar, seguro } from '../_shared/seguranca.ts';
import { ipDoPedido } from '../_shared/validar.ts';

const admin = createClient(Deno.env.get('SUPABASE_URL') ?? '', Deno.env.get('SUPABASE_SERVICE_ROLE_KEY') ?? '',
  { auth: { persistSession: false, autoRefreshToken: false } });
Deno.serve(seguro('pagamentos-aviso', async (req: Request) => {
  if (req.method !== 'GET' && req.method !== 'POST') return texto(405, 'metodo');
  try {
    // N-03: por IP, 300 avisos em 10 min (a ifthenpay chama de poucos endereços); por orderId, 10 por hora (um pagamento real
    // gera 1 a 3 avisos). Sem o serviço de limites, o aviso é recusado (modo fechado) e a ifthenpay volta a tentar.
    const ip = ipDoPedido(req.headers).slice(0, 60);
    return await avisar(new URL(req.url), async (o, k, v) => {
      const { data, error } = await admin.rpc('servico_confirmar_pedido', { p_order_id: o, p_chave: k, p_valor: v, p_origem: 'aviso' });
      if (error) throw error;
      return String(data);
    }, async (o) => (await limitar(admin, 'aviso-ip:' + ip, 300, 10)) && (await limitar(admin, 'aviso-pedido:' + o.toUpperCase(), 10, 60)));
  } catch (e) {
    console.error('pagamentos-aviso: erro', e instanceof Error ? e.message : e);
    return texto(500, 'erro');
  }
}, { admin }));
