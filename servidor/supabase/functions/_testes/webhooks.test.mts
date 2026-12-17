import { destinoSeguro, destinoValido, ipInterno, lerPermitidos, anfitriaoPermitido, type Resolver } from '../_shared/destino-webhook.ts';

let falhas = 0;
const ok = (c: unknown, m: string) => { console.log((c ? '✔ ' : '✘ ') + m); if (!c) falhas++; };
const dns = (tabela: Record<string, string[]>): Resolver => async (h, t) => {
  const v = (tabela[`${h}/${t}`] ?? []);
  if (!v.length) throw new Error('NotFound');
  return v;
};

// ============================================================ endereços IP
for (const ip of ['127.0.0.1', '10.1.2.3', '172.16.0.1', '172.31.255.255', '192.168.1.1', '169.254.169.254', '100.64.0.1', '0.0.0.0', '224.0.0.1', '255.255.255.255',
  '::1', '::', 'fe80::1', 'fc00::1', 'fd12:3456::1', 'ff02::1', '::ffff:127.0.0.1', '::ffff:7f00:1', '::ffff:169.254.169.254', '64:ff9b::a00:1', 'lixo', '1.2.3']) {
  ok(ipInterno(ip), `IP interno/inválido recusado: ${ip}`);
}
for (const ip of ['8.8.8.8', '172.32.0.1', '100.128.0.1', '2606:4700::1111', '::ffff:8.8.8.8']) ok(!ipInterno(ip), `IP público aceite: ${ip}`);

// ============================================================ texto do endereço
ok(destinoValido('https://erp.cliente.pt/hook'), 'https público aceite');
ok(!destinoValido('http://erp.cliente.pt/hook'), 'http recusado');
ok(!destinoValido('https://erp.cliente.pt:8443/hook'), 'porta diferente de 443 recusada');
ok(!destinoValido('https://u:p@erp.cliente.pt/'), 'utilizador/senha no endereço recusados');
ok(!destinoValido('https://localhost/') && !destinoValido('https://db.internal/') && !destinoValido('https://nas.local/'), 'nomes internos recusados');
ok(!destinoValido('https://169.254.169.254/latest') && !destinoValido('https://[::1]/') && !destinoValido('https://[::ffff:127.0.0.1]/'), 'IP literal interno recusado (incl. IPv4 mapeado em IPv6)');
ok(!destinoValido('https://2130706433/') && !destinoValido('https://0x7f.1/'), 'formas numéricas de 127.0.0.1 recusadas');
ok(destinoValido('https://8.8.8.8/'), 'IP literal público aceite');

// ============================================================ lista de anfitriões permitidos
const P = lerPermitidos(' erp.cliente.pt , *.parceiro.com ,');
ok(P.length === 2, 'lista lida sem espaços nem vazios');
ok(anfitriaoPermitido('erp.cliente.pt', P) && anfitriaoPermitido('api.parceiro.com', P), 'anfitrião da lista aceite (exato e *.subdomínio)');
ok(!anfitriaoPermitido('parceiro.com.atacante.io', P) && !anfitriaoPermitido('xparceiro.com', P) && !anfitriaoPermitido('outro.pt', P), 'anfitrião fora da lista recusado (sem truques de sufixo)');
ok(anfitriaoPermitido('qualquer.pt', []), 'sem lista: qualquer anfitrião público');
ok(!destinoValido('https://outro.pt/', P), 'destino fora da lista recusado');

// ============================================================ DNS (resolução falsa, sem rede)
const r = dns({
  'bom.pt/A': ['93.184.216.34'], 'bom.pt/AAAA': ['2606:2800::1'],
  'mau.pt/A': ['169.254.169.254'],
  'misto.pt/A': ['93.184.216.34', '10.0.0.5'],
  'v6mau.pt/AAAA': ['fd00::1'],
  'mapeado.pt/AAAA': ['::ffff:127.0.0.1'],
});
ok((await destinoSeguro('https://bom.pt/x', r)).ok, 'DNS: nome que resolve só para IPs públicos é aceite');
ok(!(await destinoSeguro('https://mau.pt/x', r)).ok, 'DNS: nome público que aponta para 169.254.169.254 é recusado');
ok(!(await destinoSeguro('https://misto.pt/x', r)).ok, 'DNS: basta um endereço interno para recusar');
ok(!(await destinoSeguro('https://v6mau.pt/x', r)).ok && !(await destinoSeguro('https://mapeado.pt/x', r)).ok, 'DNS: AAAA interno (ULA, IPv4 mapeado) recusado');
const semDns = await destinoSeguro('https://inexistente.pt/x', r);
ok(!semDns.ok && /não resolve/.test(semDns.erro ?? ''), 'DNS: sem resposta = não entrega (falha fechada)');
const rebenta: Resolver = async () => { throw new Error('timeout'); };
ok(!(await destinoSeguro('https://bom.pt/x', rebenta)).ok, 'DNS: erro do resolvedor = não entrega');
ok(!(await destinoSeguro('https://bom.pt/x', r, ['outro.pt'])).ok, 'lista de permitidos aplica-se antes do DNS');
let chamado = false;
await destinoSeguro('http://bom.pt/x', async () => { chamado = true; return []; });
ok(!chamado, 'endereço recusado pelo texto nem chega a consultar o DNS');

console.log(falhas ? `\n${falhas} falha(s)` : '\nwebhooks: tudo ok');
if (falhas) process.exit(1);
