// Testes das funções puras de navios-ais e navios-mst (AUD-069): sem rede nem base de dados.
import { etaIso, juntar as juntarAis, subscricao, type Posicao } from '../navios-ais/ais.ts';
import { classificar, subscricaoRota } from '../navios-ais/rota.ts';
import { pedidos, converter, converterZona, juntar as juntarMst, ZONAS, PORTO } from '../navios-mst/mst.ts';

let falhas = 0;
const ok = (c: unknown, m: string) => { console.log((c ? '✔ ' : '✘ ') + m); if (!c) falhas++; };
const agora = new Date('2026-12-17T12:00:00Z');

// ============================================================ ais.ts
{
  ok(etaIso({ Month: 12, Day: 24, Hour: 8, Minute: 30 }, agora) === '2026-12-24T08:30:00.000Z', 'ETA: data futura no mesmo ano');
  ok(etaIso({ Month: 1, Day: 5 }, agora)?.startsWith('2027-01-05'), 'ETA: data já passada (> 30 dias) vai para o ano seguinte');
  ok(etaIso({ Month: 0, Day: 5 }, agora) === null && etaIso({ Month: 13, Day: 1 }, agora) === null && etaIso(undefined, agora) === null, 'ETA: mês 0/13 ou ausente → null');
  ok(etaIso({ Month: 12, Day: 20, Hour: 24, Minute: 60 }, agora) === '2026-12-20T00:00:00.000Z', 'ETA: hora 24 e minuto 60 (desconhecidos no AIS) → 00:00');

  const e = new Map<string, Posicao>();
  juntarAis(e, { MessageType: 'PositionReport', MetaData: { MMSI: 123456789, ShipName: 'NAVIO@@', time_utc: '2026-12-17 10:00:00.0 +0000 UTC' },
    Message: { PositionReport: { Latitude: 0.33, Longitude: 6.73, Sog: 11.5, Cog: 180 } } }, agora);
  const p = e.get('123456789');
  ok(p?.latitude === 0.33 && p?.longitude === 6.73 && p?.velocidade_nos === 11.5 && p?.nome === 'NAVIO', 'posição: guarda lat/lon/velocidade e limpa @ do nome');
  juntarAis(e, { MessageType: 'PositionReport', MetaData: { MMSI: 123456789 }, Message: { PositionReport: { Latitude: 95, Longitude: 6 } } }, agora);
  ok(e.get('123456789')?.latitude === 0.33, 'posição: latitude impossível (95) é ignorada');
  juntarAis(e, { MessageType: 'ShipStaticData', MetaData: { MMSI: 123456789 }, Message: { ShipStaticData: { Destination: 'SAO TOME', ImoNumber: 9123456, Eta: { Month: 12, Day: 24 } } } }, agora);
  ok(e.get('123456789')?.destino === 'SAO TOME' && e.get('123456789')?.imo === '9123456', 'dados de viagem: destino e IMO');
  juntarAis(e, { MessageType: 'PositionReport', MetaData: { MMSI: '12345' } }, agora);
  juntarAis(e, { MessageType: 'Outro', MetaData: { MMSI: 987654321 } }, agora);
  ok(e.size === 1, 'MMSI inválido ou tipo desconhecido não cria navio');
  ok(subscricao('k', Array.from({ length: 80 }, (_, i) => String(100000000 + i))).FiltersShipMMSI.length === 50, 'subscrição: no máximo 50 MMSI');
}

// ============================================================ rota.ts
{
  const msg = (dest: string, o: Record<string, unknown> = {}) => ({ MessageType: 'ShipStaticData', MetaData: { MMSI: 263000001, latitude: 10, ...o },
    Message: { ShipStaticData: { Destination: dest, Type: 70, Name: 'CARGA' } } });
  ok(classificar(msg('SAO TOME'), agora)?.sentido === 'PT-STP', 'rota: destino São Tomé → PT-STP');
  ok(classificar(msg('STTMS'), agora)?.sentido === 'PT-STP', 'rota: código STTMS → PT-STP');
  ok(classificar(msg('PTLIS LISBON'), agora)?.sentido === 'STP-PT', 'rota: Lisboa vindo do sul → STP-PT');
  ok(classificar(msg('LISBON', { latitude: 38 }), agora) === null, 'rota: Lisboa já a norte de 30° não conta');
  ok(classificar(msg('ROTTERDAM'), agora) === null, 'rota: outro destino → null');
  const pesca = msg('SAO TOME'); (pesca.Message.ShipStaticData as Record<string, unknown>).Type = 30;
  ok(classificar(pesca, agora) === null, 'rota: navio de pesca (tipo 30) ignorado');
  ok(classificar({ MessageType: 'PositionReport' }, agora) === null, 'rota: só ShipStaticData');
  ok(subscricaoRota('k').FilterMessageTypes[0] === 'ShipStaticData', 'rota: subscrição só pede dados de viagem');
}

// ============================================================ mst.ts
{
  const ps = pedidos();
  ok(ps.length === 3 && ps.every((x) => x.url.includes(`port_id=${PORTO}`)), 'MST: 3 pedidos com o porto de São Tomé');
  ok(converter('a_caminho', { status: 'error', data: [] }, agora).length === 0 && converter('a_caminho', null, agora).length === 0, 'MST: resposta de erro → lista vazia');
  const c = converter('a_caminho', { status: 'success', data: [{ mmsi: 263000002, vessel_name: 'X', imo: '9000001', eta_utc: '2026-12-20 06:00:00' }, { mmsi: 'abc' }] }, agora);
  ok(c.length === 1 && c[0].eta === '2026-12-20T06:00:00.000Z' && c[0].imo === '9000001' && c[0].sentido === 'PT-STP', 'MST: chegada prevista convertida, MMSI inválido ignorado');
  ok(converter('partiu', { data: [{ mmsi: 263000003, event: 'Arrival' }] }, agora).length === 0, 'MST: em «partiu» ignora chegadas');
  const lisboa = ZONAS.find((z) => z.nome === 'Lisboa')!, stp = ZONAS.find((z) => z.stp)!;
  ok(converterZona(lisboa, { data: [{ mmsi: 263000004, destination: 'SAO TOME', lat: 38.7, lng: -9.1 }, { mmsi: 263000005, destination: 'HAMBURG' }] }, agora).length === 1, 'zona PT: só navios com destino São Tomé');
  ok(converterZona(stp, { data: [{ mmsi: 263000006, destination: 'LISBON' }, { mmsi: 263000007, destination: 'STTMS' }] }, agora)[0]?.sentido === 'STP-PT', 'zona STP: só navios com outro destino (a partir)');
  const a = converter('partiu', { data: [{ mmsi: 263000008, time_utc: '2026-12-16 10:00:00', vessel_name: 'Y' }] }, agora);
  const b = converter('no_porto', { data: [{ mmsi: 263000008, arrived: '2026-12-17 08:00:00' }] }, agora);
  const j = juntarMst([a, b]);
  ok(j.length === 1 && j[0].estado === 'no_porto' && j[0].nome === 'Y', 'juntar: fica o estado mais atual e completa o nome');
}

console.log(falhas === 0 ? '\nTODOS OS TESTES DE NAVIOS PASSARAM' : `\n${falhas} FALHA(S)`);
process.exit(falhas === 0 ? 0 : 1);
