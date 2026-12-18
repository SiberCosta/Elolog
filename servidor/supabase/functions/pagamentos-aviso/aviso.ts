// Validação do aviso da ifthenpay (separada para ser testada sem Deno).
export const texto = (estado: number, corpo: string) => new Response(corpo, { status: estado, headers: { 'Content-Type': 'text/plain; charset=utf-8', 'Cache-Control': 'no-store' } });

// N-03 (18/12/2026): todas as recusas têm a mesma resposta (400 «recusado»), para não revelar se a encomenda existe ou se a chave
// está errada; o motivo fica só no registo da função. «limite» trava tentativas repetidas por endereço IP e por orderId (429).
export async function avisar(url: URL, confirmar: (o: string, k: string, v: number) => Promise<string>,
  limite?: (orderId: string) => Promise<boolean>): Promise<Response> {
  const q = url.searchParams;
  const orderId = (q.get('orderId') ?? q.get('orderid') ?? '').trim(), chave = q.get('key') ?? q.get('chave') ?? '';
  const valor = Number(String(q.get('amount') ?? q.get('valor') ?? '').replace(',', '.'));
  if (!/^[A-Z0-9]{3,15}$/i.test(orderId) || !chave || !Number.isFinite(valor) || valor <= 0) return texto(400, 'recusado');
  if (limite && !(await limite(orderId))) return texto(429, 'limite');
  const r = await confirmar(orderId, chave, valor);
  if (r === 'pago' || r === 'ja_pago') return texto(200, 'ok');
  console.warn('pagamentos-aviso: recusado', r);
  return texto(400, 'recusado');
}
