/* Elolog — percurso na vista do cliente (v202, interface v19, fase 2).
   Em «Encomendas» → «Ver estado do pedido», o Fluxo Vivo mantém a frase, a saúde e o botão de ação; as quatro fases dão lugar
   à linha de percurso EloUI (nove estações do estado real da encomenda) com o carril de pagamento, os bloqueios por etapa e o
   calendário, lidos de pagamento_resumo (só serve contas de cliente: procura a encomenda por cliente_id = auth.uid()).
   Só para encomendas vindas do servidor com estado conhecido; simulações, canceladas e o modo de demonstração ficam como estavam. */
(function(){"use strict";
const UI=()=>window.EloUI,F=()=>window.elologFluxo;
const cache={},pedidos={},VALIDADE=60e3;
const ativo=()=>{try{return currentUser?.role==="cliente"&&currentUser?.authenticatedBy!=="local-demo"&&!!window.ELOLogServidor?.ativo?.()}catch(_){return false}};
const usa=o=>!!(o&&o.servidor&&UI()?.percurso&&UI().ESTACOES.includes(o.estadoServidor));
const cod=o=>String(o?.id||"");

function bloco(o){const u=UI(),c=cache[cod(o)],p=c&&c.dados?u.lerPagamento(c.dados):null;
  return u.percurso({estado:o.estadoServidor,suspensa:!!o.suspended,pagamento:p})+(p?u.bloqueiosEtapa(p,{semBarra:true})+u.calendarioPrestacoes(p):"")}

async function carregar(codigo){if(pedidos[codigo]||!ativo())return;const c=cache[codigo];if(c&&Date.now()-c.em<VALIDADE)return;
  pedidos[codigo]=true;try{const s=await window.ELOLogServidor.cliente(),{data,error}=await s.rpc("pagamento_resumo",{p_encomenda:codigo});
    cache[codigo]={em:Date.now(),dados:error?null:data};
    const o=(typeof operations!=="undefined"?operations:[]).find(x=>cod(x)===codigo);
    if(o&&usa(o))document.querySelectorAll(`[data-cp="${CSS.escape(codigo)}"]`).forEach(el=>{el.innerHTML=bloco(o)})}
  catch(_){cache[codigo]={em:Date.now(),dados:null}}finally{delete pedidos[codigo]}}

function render(o){const f=F(),base=f?f.render(o,"cliente"):"";if(!usa(o))return base;
  const html=`<div class="cp-percurso" data-cp="${UI().esc(cod(o))}">${bloco(o)}</div>`;
  if(ativo())setTimeout(()=>carregar(cod(o)),0);
  return /<ol class="fv-fases">[\s\S]*?<\/ol>/.test(base)?base.replace(/<ol class="fv-fases">[\s\S]*?<\/ol>/,()=>html):base+html}

window.elologPercursoCliente={render,carregar,_cache:cache};
document.addEventListener("DOMContentLoaded",()=>{
  Object.defineProperty(window,"renderClientOrderProgress",{configurable:true,get:()=>render,set:()=>{}})});
})();
