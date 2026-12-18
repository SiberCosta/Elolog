/* Elolog — prestador: confirmar a recolha antes de aceitar um pedido (N-02, análise de 18/12/2026).
   O preço da recolha usa as coordenadas e os km que o navegador do cliente calculou. O servidor limita os km às coordenadas
   (private.km_recolha), mas as coordenadas também vêm do cliente: com uma localização falsa perto do armazém, a recolha sairia
   quase grátis. Antes de aceitar, o navegador do prestador procura de novo a morada de recolha e compara-a com as coordenadas
   do pedido. Se ficarem a mais de 5 km, se o pedido não tiver coordenadas ou se a morada não for encontrada, a confirmação
   mostra o aviso e sugere «Corrigir simulação». Não bloqueia: quem decide é o prestador. */
(function(){"use strict";
const LIMITE_KM=5;
const num=v=>{if(v==null||v==="")return null;const n=Number(v);return isFinite(n)?n:null};
const fmt=n=>n.toLocaleString("pt-PT",{maximumFractionDigits:1});
const distancia=(a,b)=>{const r=x=>x*Math.PI/180,dLa=r(b.lat-a.lat),dLo=r(b.lon-a.lon);
  const h=Math.sin(dLa/2)**2+Math.cos(r(a.lat))*Math.cos(r(b.lat))*Math.sin(dLo/2)**2;return 2*6371*Math.asin(Math.sqrt(h))};
/* devolve o texto do aviso, ou "" quando a localização confere com a morada (ou não há recolha) */
window.elologRecolhaAviso=async function(r,empresaId){if(!r||!r.recolha_na_morada)return"";
  const kms=num(r.recolha_kms&&empresaId?r.recolha_kms[empresaId]:null)??num(r.recolha_distancia_km);
  const base=`O preço inclui a recolha${kms!=null?` (${fmt(kms)} km)`:""}, calculada a partir da localização indicada pelo cliente.`;
  const lat=num(r.recolha_lat),lon=num(r.recolha_lon);
  if(lat==null||lon==null)return base+" O pedido não tem as coordenadas da morada: confirme a morada e a distância antes de aceitar. Se não baterem certo, use «Corrigir simulação».";
  let g=null;try{if(typeof obterCoordenadas==="function"&&r.morada_recolha)g=await Promise.race([obterCoordenadas(r.morada_recolha),new Promise(ok=>setTimeout(()=>ok(null),8000))])}catch(_){}
  if(!g||!isFinite(g.lat)||!isFinite(g.lon))return base+" Não conseguimos confirmar a morada no mapa: verifique-a antes de aceitar.";
  const d=distancia({lat,lon},g);
  return d>LIMITE_KM?base+` Atenção: a localização usada fica a ${fmt(d)} km da morada escrita («${String(r.morada_recolha).slice(0,120)}»). Confirme com o cliente ou use «Corrigir simulação» antes de aceitar.`:""};
})();
