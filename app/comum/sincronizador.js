// @ts-check
/* Elolog — motor de sincronização (v221). Pedido da ana, 19/12: Optimistic UI + Supabase Realtime + polling de reserva,
   para a plataforma toda (fase 1: encomendas; fases seguintes: financeiro, comunicação, terreno e armazém).
   Um só canal Realtime por sessão, com um postgres_changes por fonte registada. Uma só máquina de estados da ligação:
   - SUBSCRIBED → uma última sincronização e o polling para;
   - CHANNEL_ERROR, TIMED_OUT, CLOSED → polling já, e nova tentativa de ligar ao fim de 15 s;
   - SUBSCRIBED sem nenhuma mensagem durante 90 s → volta a subscrever (canal «zumbi») e lê o que mudou.
   Polling incremental (carimbo > lastSync de cada fonte), 3 s → até 60 s; 120 s com o separador em segundo plano.
   Alterações otimistas (mutar): a UI muda já, a chave fica pendente («A sincronizar…»), confirma-se pela resposta do servidor
   ou pelo evento; erro do servidor → volta atrás com a mensagem; falha de rede → repete (2, 5, 10, 20, 40 s) e, antes de
   repetir, verifica no servidor se a primeira chamada já chegou. Linhas que chegam para uma chave pendente nunca a sobrescrevem:
   ou confirmam, ou são eco do estado anterior (ignoradas), ou são conflito (avisa e não aplica).
   As regras de acesso continuam no servidor (RLS e funções). Sem sessão no servidor (demonstração) não faz nada. */
(function(){"use strict";

/** @typedef {Record<string,any>} Linha */
/** @typedef {"SUBSCRIBED"|"CHANNEL_ERROR"|"TIMED_OUT"|"CLOSED"|"A_LIGAR"|"DESLIGADO"} EstadoCanal */
/** @typedef {"tempo-real"|"polling"|"resposta"|"verificar"} Origem */
/**
 * @typedef {Object} Fonte
 * @property {string} nome              identificador único da fonte
 * @property {string} tabela            tabela em public
 * @property {string} campos            colunas lidas no polling e na verificação
 * @property {string} [chave]           coluna da chave (id)
 * @property {string} [carimbo]         coluna para o polling incremental (updated_at ou created_at)
 * @property {("UPDATE"|"INSERT"|"DELETE"|"*")[]} [eventos]  eventos Realtime (por omissão UPDATE e INSERT)
 * @property {() => boolean} ativa      a fonte vale para quem está na sessão
 * @property {() => string[]} [ids]     chaves visíveis (filtro id=in.(…) nos UPDATE; vazio = sem filtro, o RLS decide)
 * @property {() => Promise<any>} [preparar]  lê o contexto do polling (ex.: a empresa), antes de montar a consulta
 * @property {(q:any, ctx:any) => any} [consulta]  filtros extra do polling, síncrono (o construtor do Supabase é «thenable»: não pode ser aguardado)
 * @property {(l:Linha, origem:Origem, evento:string) => boolean|void} aplicar  aplica uma linha do servidor (true = mudou)
 * @property {(l:Linha) => void} [nova] linha que este aparelho ainda não conhece (INSERT ou polling)
 */
/**
 * @typedef {Object} Mutacao
 * @property {string} fonte
 * @property {string} id
 * @property {() => void} otimista               muda o ecrã já
 * @property {() => Promise<Linha|null|undefined>} enviar  grava no servidor (função ou update)
 * @property {(l:Linha) => boolean} confirma     a linha do servidor já traz a alteração
 * @property {(l:Linha) => boolean} [anterior]   a linha ainda está como antes (eco, não é conflito)
 * @property {(l:Linha|null, motivo:string) => void} reverter  volta atrás (l = última linha do servidor, se houver)
 * @property {(l:Linha) => void} [conflito]      outra pessoa mudou para outro valor
 * @property {string} [rotulo]                   ex.: «encomenda ELO-…», para os avisos
 */

const SILENCIO_MS=90e3,POLL_MIN=3e3,POLL_MAX=60e3,POLL_FUNDO=120e3,MAX_FILTRO=100,REPETIR=[2e3,5e3,10e3,20e3,40e3],RELIGAR_MS=15e3;
/** @returns {any} */ const W=()=>/** @type {any} */(window);
const S=()=>W().ELOLogServidor;
/** @returns {any} */ function eu(){try{return W().currentUser||(typeof currentUser!=="undefined"?currentUser:null)}catch(_){return null}}
function comSessao(){const u=eu();try{return!!(u&&S()?.ativo?.()&&(u.role==="cliente"&&u.authenticatedBy!=="local-demo"||u.providerCompany?.server===true||u.role==="admin"))}catch(_){return false}}
/** @param {string} t @param {string} [k] */ const aviso=(t,k)=>W().showPlatformNotice?.(t,k||"info");
const espera=/** @param {number} ms */ms=>new Promise(r=>setTimeout(r,ms));
/** @param {any} e */ function eRede(e){const m=String(e?.message||e||"");return(typeof navigator!=="undefined"&&navigator.onLine===false)||/Failed to fetch|NetworkError|Load failed|Sem ligação ao servidor|network|timeout|AbortError/i.test(m)}
/** @param {any} e */ const msg=e=>S()?.mensagem?.(e)||String(e?.message||e||"Erro inesperado no servidor.");

/** @type {Map<string,Fonte>} */ const fontes=new Map();
/** @type {Map<string,string>} */ const lastSync=new Map();
/** @type {Map<string,Mutacao & {pendente:true, conflitoVisto?:string}>} */ const pendentes=new Map();
const chaveP=/** @param {string} f @param {string} id */(f,id)=>f+":"+id;
/** @param {string} f @param {string} [t] */ function marcar(f,t){if(t&&(!lastSync.get(f)||t>/** @type {string} */(lastSync.get(f))))lastSync.set(f,t)}

/* ---------- aplicar linhas do servidor (com proteção das pendentes) ---------- */
/** @param {Fonte} f @param {Linha} l @param {Origem} origem @param {string} [evento] */
function receber(f,l,origem,evento){if(!l)return false;const k=f.chave||"id",id=String(l[k]??"");marcar(f.nome,l[f.carimbo||"updated_at"]);
  const p=id?pendentes.get(chaveP(f.nome,id)):undefined;
  if(p){if(p.confirma(l)){pendentes.delete(chaveP(f.nome,id));try{f.aplicar(l,origem,evento||"UPDATE")}catch(e){console.warn("Sincronização:",e)}avisarMudanca();return true}
    if(p.anterior?.(l))return false;/* eco do estado anterior: nada a fazer */
    const assin=JSON.stringify(l);if(p.conflitoVisto!==assin){p.conflitoVisto=assin;try{p.conflito?.(l)}catch(_){}
      aviso(`${p.rotulo?p.rotulo[0].toUpperCase()+p.rotulo.slice(1):"O registo"} foi alterado por outra pessoa enquanto a sua alteração estava a sincronizar. A sua alteração não foi aplicada por cima: confirme o estado atual.`,"warning")}
    return false}
  let mudou=false;try{mudou=f.aplicar(l,origem,evento||"UPDATE")!==false}catch(e){console.warn("Sincronização:",e)}if(mudou)avisarMudanca();return mudou}
let avisoEspera=0;function avisarMudanca(){clearTimeout(avisoEspera);avisoEspera=setTimeout(()=>window.dispatchEvent(new CustomEvent("elolog:sinc-mudou")),60)}

/* ---------- alterações otimistas ---------- */
/** @param {Mutacao} m @returns {Promise<Linha|null|undefined>} */
async function mutar(m){const f=fontes.get(m.fonte);const k=chaveP(m.fonte,m.id);
  if(!f||!comSessao())return m.enviar();
  pendentes.set(k,{...m,pendente:true});m.otimista();avisarMudanca();
  const fim=/** @param {Linha|null|undefined} l */l=>{if(l&&pendentes.has(k))receber(f,l,"resposta");if(pendentes.has(k)){pendentes.delete(k);avisarMudanca()}return l};
  try{return fim(await m.enviar())}
  catch(e){if(!eRede(e)){pendentes.delete(k);m.reverter(null,msg(e));avisarMudanca();throw e}
    aviso(`Sem ligação ao servidor. ${m.rotulo?"A alteração de "+m.rotulo:"A alteração"} fica a sincronizar e é enviada quando a ligação voltar.`,"warning");
    repetir(f,m,k);return null}}
/** @param {Fonte} f @param {Mutacao} m @param {string} k */
async function repetir(f,m,k){for(const ms of REPETIR){await espera(ms);if(!pendentes.has(k))return;
    try{const l=await lerUma(f,m.id);/* a primeira chamada pode ter chegado ao servidor sem resposta */
      if(l){if(m.confirma(l)){receber(f,l,"verificar");aviso(`${m.rotulo?m.rotulo[0].toUpperCase()+m.rotulo.slice(1):"Alteração"} sincronizada.`,"success");return}
        if(m.anterior&&!m.anterior(l)){pendentes.delete(k);m.reverter(l,"Outra pessoa alterou o registo entretanto.");avisarMudanca();return}}}
    catch(e){if(eRede(e))continue}
    try{const l=await m.enviar();if(pendentes.has(k)){if(l)receber(f,l,"resposta");pendentes.delete(k);avisarMudanca()}aviso(`${m.rotulo?m.rotulo[0].toUpperCase()+m.rotulo.slice(1):"Alteração"} sincronizada.`,"success");return}
    catch(e){if(!eRede(e)){pendentes.delete(k);m.reverter(null,msg(e));avisarMudanca();return}}}
  if(pendentes.delete(k)){m.reverter(null,"Não foi possível gravar no servidor depois de várias tentativas. Verifique a ligação e tente de novo.");avisarMudanca()}}
/** @param {Fonte} f @param {string} id @returns {Promise<Linha|null>} */
async function lerUma(f,id){const sb=await S().cliente();const{data,error}=await sb.from(f.tabela).select(f.campos).eq(f.chave||"id",id).maybeSingle();if(error)throw error;return data||null}
/** @param {string} fonte @param {string} id */ const pendente=(fonte,id)=>pendentes.has(chaveP(fonte,String(id)));

/* ---------- canal Realtime ---------- */
/** @type {any} */ let canal=null;
/** @type {EstadoCanal} */ let estado="DESLIGADO";
let ultimaMsg=0,geracao=0,assinFiltros="",pollEspera=0,intervalo=POLL_MIN,aSondar=false,vigia=0,religar=0;
const ativas=()=>[...fontes.values()].filter(f=>{try{return f.ativa()}catch(_){return false}});
/** @param {Fonte} f */ function filtroDe(f){const ids=f.ids?.()||[];return ids.length&&ids.length<=MAX_FILTRO?`${f.chave||"id"}=in.(${ids.join(",")})`:""}
const assinatura=()=>ativas().map(f=>f.nome+"|"+filtroDe(f)).join(";");

async function subscrever(){if(!comSessao()||!ativas().length)return parar();
  const sb=await S().cliente().catch(/** @returns {any} */()=>null);if(!sb?.channel){mudar("CHANNEL_ERROR");return}
  const g=++geracao;await removerCanal(sb);if(g!==geracao)return;/* outra subscrição começou entretanto */assinFiltros=assinatura();mudar("A_LIGAR");
  let c=sb.channel("elolog-sinc-"+Math.random().toString(36).slice(2,8));
  for(const f of ativas())for(const ev of(f.eventos||["UPDATE","INSERT"])){const cfg=/** @type {any} */({event:ev,schema:"public",table:f.tabela});const fl=ev==="UPDATE"?filtroDe(f):"";if(fl)cfg.filter=fl;
    c=c.on("postgres_changes",cfg,/** @param {any} p */p=>{if(g!==geracao)return;ultimaMsg=Date.now();const l=p?.new&&Object.keys(p.new).length?p.new:p?.old;if(!l)return;
      const conhecida=p.eventType!=="INSERT"||!f.nova;if(conhecida)receber(f,l,"tempo-real",p.eventType);else{marcar(f.nome,l[f.carimbo||"updated_at"]);try{f.nova?.(l)}catch(_){}}})}
  canal=c;c.subscribe(/** @param {string} s */s=>{if(g===geracao)mudar(/** @type {EstadoCanal} */(s))})}
/** @param {any} sb */ async function removerCanal(sb){const c=canal;canal=null;if(c)try{await sb.removeChannel(c)}catch(_){}}
/** @param {EstadoCanal} s */
function mudar(s){const antes=estado;estado=s;
  if(s==="SUBSCRIBED"){ultimaMsg=Date.now();pararPolling();clearTimeout(religar);if(antes!=="SUBSCRIBED")sondar("ligou")}
  else if(s!=="A_LIGAR"&&s!=="DESLIGADO"){if(antes==="SUBSCRIBED"||antes==="A_LIGAR"||!pollEspera){intervalo=POLL_MIN;agendar(0)}
    clearTimeout(religar);religar=setTimeout(()=>{if(comSessao()&&estado!=="SUBSCRIBED")subscrever()},RELIGAR_MS)}
  if(antes!==s)window.dispatchEvent(new CustomEvent("elolog:sinc-ligacao",{detail:{estado:s}}))}

/* ---------- polling incremental ---------- */
/** @param {string} motivo @returns {Promise<boolean>} */
async function sondar(motivo){if(aSondar||!comSessao())return false;aSondar=true;let mudou=false;
  try{const sb=await S().cliente();
    for(const f of ativas()){try{const c=f.carimbo||"updated_at";const ctx=f.preparar?await f.preparar():null;let q=sb.from(f.tabela).select(f.campos);if(f.consulta)q=f.consulta(q,ctx);
        const desde=lastSync.get(f.nome);
        /* primeira vez: os ecrãs já leram tudo ao entrar; só se marca o ponto de partida (o registo mais recente) */
        if(!desde){const{data:u,error:eu}=await q.order(c,{ascending:false}).limit(1);if(eu)throw eu;marcar(f.nome,u?.[0]?.[c]||new Date().toISOString());continue}
        q=q.gt(c,desde);
        const{data,error}=await q.order(c,{ascending:true}).limit(200);if(error)throw error;
        for(const l of/** @type {Linha[]} */(data||[])){if(receber(f,l,"polling"))mudou=true}}
      catch(e){if(eRede(e))throw e;console.warn(`Sincronização (${f.nome}, ${motivo}):`,/** @type {any} */(e)?.message||e)}}
    if(estado==="SUBSCRIBED"&&assinatura()!==assinFiltros)subscrever()}
  catch(e){console.warn("Sincronização indisponível ("+motivo+").",/** @type {any} */(e)?.message||e)}
  finally{aSondar=false}return mudou}
/** @param {number} ms */
function agendar(ms){clearTimeout(pollEspera);pollEspera=setTimeout(async()=>{pollEspera=0;if(estado==="SUBSCRIBED"||!comSessao())return;
    const mudou=await sondar("polling");intervalo=mudou?POLL_MIN:Math.min(POLL_MAX,Math.round(intervalo*1.6));
    agendar(document.visibilityState==="hidden"?Math.max(intervalo,POLL_FUNDO):intervalo)},ms)}
function pararPolling(){clearTimeout(pollEspera);pollEspera=0;intervalo=POLL_MIN}

/* ---------- arranque, vigia e paragem ---------- */
function vigiar(){clearInterval(vigia);vigia=setInterval(()=>{if(!comSessao()){if(estado!=="DESLIGADO")parar();return}
  if(estado==="DESLIGADO"){iniciar();return}
  if(estado==="SUBSCRIBED"&&Date.now()-ultimaMsg>SILENCIO_MS){ultimaMsg=Date.now();sondar("silêncio");subscrever();return}
  if(estado==="SUBSCRIBED"&&assinatura()!==assinFiltros)subscrever()},5e3)}
async function iniciar(){if(!comSessao()||!ativas().length)return;vigiar();await subscrever()}
function parar(){geracao++;pararPolling();clearTimeout(religar);const antes=estado;estado="DESLIGADO";S()?.cliente?.().then(removerCanal).catch(()=>{});
  if(antes!=="DESLIGADO")window.dispatchEvent(new CustomEvent("elolog:sinc-ligacao",{detail:{estado:"DESLIGADO"}}))}
/** @param {Fonte} f */
function registar(f){fontes.set(f.nome,f);if(estado==="SUBSCRIBED")subscrever()}

document.addEventListener("visibilitychange",()=>{if(document.visibilityState==="visible"&&estado!=="SUBSCRIBED"&&comSessao()){intervalo=POLL_MIN;agendar(0)}});
window.addEventListener("online",()=>{if(!comSessao())return;intervalo=POLL_MIN;agendar(0);if(estado!=="SUBSCRIBED")subscrever()});
const inicio=W().startApp;if(typeof inicio==="function")W().startApp=async function(){const r=await inicio.apply(this,arguments);setTimeout(iniciar,500);return r};
const sair=W().logout;if(typeof sair==="function")W().logout=function(){parar();return sair.apply(this,arguments)};
vigiar();

W().elologSinc={registar,mutar,pendente,sondar,iniciar,parar,eRede,
  ativo:()=>comSessao()&&estado!=="DESLIGADO",ligado:()=>estado==="SUBSCRIBED",
  estado:()=>({canal:estado,polling:!!pollEspera,intervalo,fontes:ativas().map(f=>({nome:f.nome,filtro:filtroDe(f),lastSync:lastSync.get(f.nome)||""})),pendentes:[...pendentes.keys()]}),
  _teste:{mudar,envelhecer:()=>{ultimaMsg=0},receber:/** @param {string} n @param {Linha} l */(n,l)=>{const f=fontes.get(n);return f?receber(f,l,"tempo-real"):false}}};
})();
