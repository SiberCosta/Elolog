// @ts-check
/* Elolog — fase 4 da sincronização: terreno, armazém, manifestos e encomendas diretas (v224). Usa o motor comum/sincronizador.js.
   - trabalhos_terreno, recibos_armazem, manifestos e encomendas_diretas chegam pelo Realtime (as três últimas entram na publicação
     com a migração 20261219100000) e, com a ligação em baixo, pelo polling incremental (updated_at).
   - As ações do operador de terreno já funcionavam sem rede (guardadas no telemóvel e enviadas quando a ligação volta,
     comum/terreno-dados.js): ficam como estão.
   - Saem os relógios do terreno (60 s), dos manifestos (90 s) e da atualização geral de 60 s (dados-frescos.js) enquanto o motor
     está ativo; o canal genérico de tempo-real.js deixa de abrir (fica só como reserva sem o motor). O indicador do topo mostra
     «Em tempo real» quando o canal está ligado. */
(function(){"use strict";
/** @returns {any} */ const W=()=>/** @type {any} */(window);
/** @returns {any} */ function eu(){try{return W().currentUser||(typeof currentUser!=="undefined"?currentUser:null)}catch(_){return null}}
const papel=()=>{const u=eu();return u?.role==="prestador"&&u.providerCompany?.server===true?"prestador":u?.role==="cliente"&&u.authenticatedBy!=="local-demo"?"cliente":u?.role==="admin"?"admin":""};

/** @type {Set<string>} */ const tabelas=new Set();let espera=0;
/** @param {string} tabela */
function reler(tabela){tabelas.add(tabela);clearTimeout(espera);espera=setTimeout(()=>{const t=[...tabelas];tabelas.clear();
  if(t.includes("recibos_armazem")){if(document.querySelector("#foPainel"))try{W().elologFicha?.recarregar?.()}catch(_){}
    try{W().elologSincronizarEncomendas?.sincronizar?.()}catch(_){}try{W().elologRececao?.desenhar?.()}catch(_){}}
  /* terreno-servidor.js, manifestos-servidor.js, navegação e centro de comando ouvem este evento */
  window.dispatchEvent(new CustomEvent("elolog:mudanca",{detail:{tabelas:t,origem:"sincronizador"}}))},250)}

const S=W().elologSinc;
/** @param {string} tabela @param {string} campos @param {() => boolean} ativa @param {string} [chave] */
const fonte=(tabela,campos,ativa,chave)=>S?.registar({nome:tabela,tabela,campos,chave:chave||"id",carimbo:"updated_at",eventos:["UPDATE","INSERT"],ativa,aplicar:()=>{reler(tabela);return true},nova:()=>reler(tabela)});
const equipa=()=>papel()==="prestador"||papel()==="admin";
fonte("trabalhos_terreno","id,encomenda_id,estado,updated_at",()=>!!papel());
fonte("recibos_armazem","encomenda_id,confirmado,updated_at",equipa,"encomenda_id");
fonte("manifestos","id,estado,updated_at",equipa);
fonte("encomendas_diretas","id,estado,updated_at",equipa);
W().elologSincTerreno={reler};
})();
