// @ts-check
/* Elolog — fase 3 da sincronização: notificações, apoio (pedidos e mensagens), notas de cliente e histórico das encomendas (v223).
   Usa o motor comum/sincronizador.js: chegam logo pelo Realtime e, com a ligação em baixo, pelo polling incremental
   (notificacoes.updated_at vem da migração 20261219100000; mensagens e histórico só recebem linhas novas: created_at).
   - Marcar notificações como lidas já era otimista (fica lida logo); agora, sem rede, a marcação fica e repete quando a ligação
     voltar, em vez de voltar a mostrar a notificação como nova.
   - Saem os relógios de 60 s das notificações e do apoio enquanto o motor está ativo; estas tabelas saem de tempo-real.js.
   - O chat interno da equipa fica como está: as mensagens leem-se por funções do servidor (sem leitura direta da tabela), por
     isso o Realtime não as pode entregar sem abrir essa leitura, o que é uma decisão de segurança à parte. */
(function(){"use strict";
/** @returns {any} */ const W=()=>/** @type {any} */(window);
/** @returns {any} */ function eu(){try{return W().currentUser||(typeof currentUser!=="undefined"?currentUser:null)}catch(_){return null}}
const papel=()=>{const u=eu();return u?.role==="prestador"&&u.providerCompany?.server===true?"prestador":u?.role==="cliente"&&u.authenticatedBy!=="local-demo"?"cliente":u?.role==="admin"?"admin":""};

/** @type {Set<string>} */ const tabelas=new Set();let espera=0;
/** @param {string} tabela */
function reler(tabela){tabelas.add(tabela);clearTimeout(espera);espera=setTimeout(()=>{const t=[...tabelas];tabelas.clear();const p=papel();
  if(t.includes("notificacoes")){try{W().elologNotificacoesServidor?.ler?.()}catch(_){}if(p==="admin")try{W().elologAdminServidor?.atualizar?.()}catch(_){}}
  if(t.includes("tickets")||t.includes("ticket_mensagens"))try{const a=W().elologApoio;a?.ler?.().then(()=>a.desenhar?.())}catch(_){}
  if(t.includes("encomenda_historico")){if(p==="cliente")try{W().elologAtualizarCliente?.()}catch(_){}
    if(document.querySelector("#foPainel"))try{W().elologFicha?.recarregar?.()}catch(_){}}
  window.dispatchEvent(new CustomEvent("elolog:mudanca",{detail:{tabelas:t,origem:"sincronizador"}}))},250)}

const S=W().elologSinc;
/** @param {string} tabela @param {string} campos @param {string} carimbo @param {("UPDATE"|"INSERT")[]} eventos @param {() => boolean} ativa */
const fonte=(tabela,campos,carimbo,eventos,ativa)=>S?.registar({nome:tabela,tabela,campos,carimbo,eventos,ativa,aplicar:()=>{reler(tabela);return true},nova:()=>reler(tabela)});
fonte("notificacoes","id,lida_em,updated_at","updated_at",["UPDATE","INSERT"],()=>!!papel());
fonte("tickets","id,estado,updated_at","updated_at",["UPDATE","INSERT"],()=>!!papel());
fonte("ticket_mensagens","id,ticket_id,created_at","created_at",["INSERT"],()=>!!papel());
fonte("cliente_notas","id,updated_at","updated_at",["UPDATE","INSERT"],()=>papel()==="admin");
fonte("encomenda_historico","id,encomenda_id,created_at","created_at",["INSERT"],()=>!!papel());

/* notificações marcadas como lidas sem rede: ficam lidas e a gravação repete-se (5 s, 15 s, 45 s e quando a ligação voltar) */
/** @type {Set<string>} */ const porGravar=new Set();let repetirEspera=0,tentativa=0;
async function gravarLidas(){if(!porGravar.size)return;const ids=[...porGravar];
  try{const sb=await W().ELOLogServidor.cliente();const{error}=await sb.from("notificacoes").update({lida_em:new Date().toISOString()}).in("id",ids);if(error)throw error;
    ids.forEach(i=>porGravar.delete(i));tentativa=0}
  catch(e){if(W().elologSinc?.eRede?.(e)){clearTimeout(repetirEspera);repetirEspera=setTimeout(gravarLidas,[5e3,15e3,45e3][Math.min(tentativa++,2)]);return}
    ids.forEach(i=>porGravar.delete(i));W().elologNotificacoesServidor?.ler?.()}}
window.addEventListener("online",()=>{tentativa=0;gravarLidas()});
W().elologSincComunicacao={reler,marcarLidas:(/** @type {string[]} */ids)=>{ids.forEach(i=>porGravar.add(i));return gravarLidas()},porGravar:()=>[...porGravar]};
})();
