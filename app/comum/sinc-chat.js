// @ts-check
/* Elolog — chat interno da equipa em tempo real (v225).
   As mensagens continuam fechadas no servidor (só se leem por chat_conversa/chat_grupo_conversa). A migração 20261219110000
   manda, a cada mensagem nova, um aviso Realtime para o canal privado «chat:<id>» de quem participa. O aviso só diz qual
   conversa mudou; este módulo ouve o canal do próprio utilizador e pede ao chat que releia essa conversa e o contador.
   Com o canal ligado, o chat abranda a sua releitura (4 s → 30 s); se o canal cair, volta logo aos 4 s e tenta religar
   (15 s, depois a cada minuto). Sem sessão de servidor (modo demonstração) não faz nada. */
(function(){"use strict";
/** @returns {any} */ const W=()=>/** @type {any} */(window);
/** @returns {any} */ function eu(){try{return W().currentUser||(typeof currentUser!=="undefined"?currentUser:null)}catch(_){return null}}
const comSessao=()=>{const u=eu();return["admin","prestador"].includes(u?.role)&&u.authenticatedBy!=="local-demo"&&!!W().elologProducao?.online?.()};

/** @type {any} */ let canal=null;let ligado=false,geracao=0,religar=0,tentativas=0;
function avisarChat(){try{W().elologChat?.tempoReal?.(ligado)}catch(_){}}
/** @param {boolean} v */ function marcarLigado(v){if(ligado===v)return;ligado=v;avisarChat()}

/** @param {any} sb */ async function removerCanal(sb){const c=canal;canal=null;if(c)try{await sb.removeChannel(c)}catch(_){}}

async function ligar(){clearTimeout(religar);if(!comSessao())return desligar();
  const g=++geracao;let sb=null;try{sb=await W().ELOLogServidor.cliente()}catch(_){}
  if(!sb?.channel||g!==geracao)return;
  const{data}=await sb.auth.getUser().catch(/** @returns {any} */()=>({data:null}));const id=data?.user?.id;if(!id||g!==geracao)return;
  await removerCanal(sb);if(g!==geracao)return;
  try{await sb.realtime?.setAuth?.()}catch(_){}/* o canal privado precisa do token da sessão */
  const c=sb.channel("chat:"+id,{config:{private:true}});canal=c;
  c.on("broadcast",{event:"chat"},/** @param {any} m */m=>{if(g!==geracao)return;const conversa=m?.payload?.conversa;
    try{W().elologChat?.aviso?.(typeof conversa==="string"?conversa:"")}catch(_){}});
  c.subscribe(/** @param {string} s */s=>{if(g!==geracao)return;
    if(s==="SUBSCRIBED"){tentativas=0;marcarLigado(true);try{W().elologChat?.aviso?.("")}catch(_){}/* apanha o que chegou enquanto ligava */return}
    if(s==="CHANNEL_ERROR"||s==="TIMED_OUT"||s==="CLOSED"){marcarLigado(false);clearTimeout(religar);religar=setTimeout(ligar,tentativas++?6e4:15e3)}})}

function desligar(){geracao++;clearTimeout(religar);marcarLigado(false);W().ELOLogServidor?.cliente?.().then(removerCanal).catch(()=>{})}

const inicio=W().startApp;if(typeof inicio==="function")W().startApp=async function(){const r=await inicio.apply(this,arguments);setTimeout(ligar,800);return r};
const sair=W().logout;if(typeof sair==="function")W().logout=function(){desligar();return sair.apply(this,arguments)};
window.addEventListener("online",()=>{if(!ligado)ligar()});
document.addEventListener("visibilitychange",()=>{if(document.visibilityState==="visible"&&!ligado&&comSessao())ligar()});

W().elologSincChat={ligar,desligar,ligado:()=>ligado};
})();
