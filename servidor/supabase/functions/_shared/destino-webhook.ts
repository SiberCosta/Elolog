// Validação do destino dos webhooks (AUD-032), separada da função para poder ser testada sem rede.
// Regras: só https na porta 443, sem utilizador/senha, sem nomes nem IPs internos; o nome tem de resolver (DNS)
// só para endereços públicos; lista de anfitriões permitidos opcional (WEBHOOKS_DESTINOS_PERMITIDOS, separados por vírgula,
// «*.dominio.pt» aceita subdomínios). Falha fechada: sem resposta do DNS = não entrega.
// Risco residual (documentado): entre a verificação do DNS e a ligação o nome pode passar a apontar para outro endereço
// (DNS rebinding). A lista de anfitriões permitidos e o redirect:'manual' reduzem esse risco.

const NOMES_INTERNOS = /^(localhost|.*\.(local|internal|lan|localhost|home\.arpa))$/i;

/** IPv4 em 4 números, ou null se não for IPv4 escrito assim. */
function ipv4(t: string): number[] | null {
  const m = /^(\d{1,3})\.(\d{1,3})\.(\d{1,3})\.(\d{1,3})$/.exec(t);
  if (!m) return null;
  const n = m.slice(1).map(Number);
  return n.every((x) => x <= 255) ? n : null;
}

function ipv4Privado([a, b]: number[]): boolean {
  return a === 0 || a === 10 || a === 127 || a >= 224 ||            // «este» rede, privada, loopback, multicast/reservado
    (a === 169 && b === 254) || (a === 172 && b >= 16 && b <= 31) || (a === 192 && b === 168) ||
    (a === 100 && b >= 64 && b <= 127) ||                            // CGNAT
    (a === 192 && b === 0) || (a === 198 && (b === 18 || b === 19)); // IETF / testes de desempenho
}

/** Expande um IPv6 para 8 grupos de 16 bits (aceita «::» e IPv4 no fim), ou null. */
function ipv6(t: string): number[] | null {
  let s = t.replace(/^\[|\]$/g, '').toLowerCase();
  if (!s.includes(':') || s.includes('%')) return null;
  const v4 = /(\d{1,3}(?:\.\d{1,3}){3})$/.exec(s);
  if (v4) {
    const n = ipv4(v4[1]); if (!n) return null;
    s = s.slice(0, -v4[1].length) + ((n[0] << 8) | n[1]).toString(16) + ':' + ((n[2] << 8) | n[3]).toString(16);
  }
  const partes = s.split('::');
  if (partes.length > 2) return null;
  const esq = partes[0] ? partes[0].split(':') : [], dir = partes.length === 2 && partes[1] ? partes[1].split(':') : [];
  const falta = 8 - esq.length - dir.length;
  if ((partes.length === 1 && falta !== 0) || falta < 0) return null;
  const g = [...esq, ...Array(partes.length === 2 ? falta : 0).fill('0'), ...dir];
  if (g.length !== 8 || !g.every((x) => /^[0-9a-f]{1,4}$/.test(x))) return null;
  return g.map((x) => parseInt(x, 16));
}

function ipv6Privado(g: number[]): boolean {
  if (g.slice(0, 7).every((x) => x === 0) && g[7] <= 1) return true;                       // :: e ::1
  if (g.slice(0, 5).every((x) => x === 0) && (g[5] === 0xffff || g[5] === 0)) {            // IPv4 mapeado/compatível
    return ipv4Privado([g[6] >> 8, g[6] & 255, g[7] >> 8, g[7] & 255]);
  }
  if (g[0] === 0x64 && g[1] === 0xff9b) return ipv4Privado([g[6] >> 8, g[6] & 255, g[7] >> 8, g[7] & 255]); // NAT64
  return (g[0] & 0xfe00) === 0xfc00 ||  // ULA fc00::/7
    (g[0] & 0xffc0) === 0xfe80 ||       // link-local fe80::/10
    (g[0] & 0xffc0) === 0xfec0 ||       // site-local (obsoleto)
    (g[0] & 0xff00) === 0xff00 ||       // multicast
    (g[0] === 0x2001 && g[1] === 0x0db8) || (g[0] === 0x2002); // documentação e 6to4 (pode embrulhar IPv4 interno)
}

/** true se o endereço IP (texto) for interno, reservado ou inválido. */
export function ipInterno(ip: string): boolean {
  const v4 = ipv4(ip);
  if (v4) return ipv4Privado(v4);
  const v6 = ipv6(ip);
  return v6 ? ipv6Privado(v6) : true;
}

/** Lista de anfitriões permitidos: vazia = qualquer anfitrião público. */
export function lerPermitidos(texto: string | undefined): string[] {
  return (texto ?? '').split(',').map((x) => x.trim().toLowerCase()).filter(Boolean);
}

export function anfitriaoPermitido(host: string, permitidos: string[]): boolean {
  if (!permitidos.length) return true;
  const h = host.toLowerCase();
  return permitidos.some((p) => p.startsWith('*.') ? h.endsWith(p.slice(1)) && h.length > p.length - 1 : h === p);
}

/** Verificação só do texto do endereço (sem DNS). */
export function destinoValido(url: string, permitidos: string[] = []): boolean {
  try {
    const u = new URL(url);
    if (u.protocol !== 'https:' || (u.port !== '' && u.port !== '443') || u.username || u.password) return false;
    const h = u.hostname.replace(/\.$/, '');
    if (!h || NOMES_INTERNOS.test(h) || !anfitriaoPermitido(h, permitidos)) return false;
    if (ipv4(h) || h.startsWith('[')) return !ipInterno(h);   // IP literal: decide já
    if (/^[\d.]+$/.test(h) || /^0x/i.test(h)) return false;   // formas numéricas estranhas (ex.: 2130706433, 0x7f.1)
    return true;
  } catch { return false; }
}

export type Resolver = (host: string, tipo: 'A' | 'AAAA') => Promise<string[]>;

/** Verificação completa: texto + DNS. Todos os endereços devolvidos têm de ser públicos; sem nenhum = recusa. */
export async function destinoSeguro(url: string, resolver: Resolver, permitidos: string[] = []): Promise<{ ok: boolean; erro?: string }> {
  if (!destinoValido(url, permitidos)) return { ok: false, erro: 'endereço não permitido' };
  const h = new URL(url).hostname.replace(/\.$/, '');
  if (ipv4(h) || h.startsWith('[')) return { ok: true };
  const ips: string[] = [];
  for (const t of ['A', 'AAAA'] as const) {
    try { ips.push(...await resolver(h, t)); } catch { /* sem registos deste tipo */ }
  }
  if (!ips.length) return { ok: false, erro: 'o nome do destino não resolve' };
  if (ips.some(ipInterno)) return { ok: false, erro: 'o destino aponta para um endereço interno' };
  return { ok: true };
}
