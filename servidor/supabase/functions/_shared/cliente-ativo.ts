// Cliente bloqueado ou eliminado (Conselho, PR 141, E1). As Edge Functions que recebem o token do cliente e depois usam a
// service_role não passam pelo pré-pedido do PostgREST (public.verificar_pedido), por isso verificam aqui.
// Falha em modo FECHADO: se não for possível ler o estado, trata como bloqueado.
type Leitor = {
  from: (t: string) => { select: (c: string) => { eq: (k: string, v: string) => { maybeSingle: () => PromiseLike<{ data: { estado?: string } | null; error: unknown }> } } };
};

/** true para quem não é cliente e para clientes com estado «ativo». */
export async function clienteAtivo(admin: Leitor, uid: string): Promise<boolean> {
  try {
    const { data, error } = await admin.from('clientes').select('estado').eq('id', uid).maybeSingle();
    if (error) return false;
    return !data || data.estado === 'ativo';
  } catch {
    return false;
  }
}
