/* Elolog — percurso na vista do cliente (v202, interface v19, fase 2).
   Em «Encomendas» → «Ver estado do pedido», o Fluxo Vivo mantém a frase, a saúde e o botão de ação; as quatro fases dão lugar
   à linha de percurso EloUI (nove estações do estado real da encomenda) com o carril de pagamento, os bloqueios por etapa e o
   calendário, lidos de pagamento_resumo (só serve contas de cliente: procura a encomenda por cliente_id = auth.uid()).
   Só para encomendas vindas do servidor com estado conhecido; canceladas e o modo de demonstração ficam como estavam.
   v203: pedidos de preço em aberto (simulação enviada/respondida) mostram os três passos antes da encomenda. */
(function(){"use strict";
const UI=()=>window.EloUI,F=()=>window.elologFluxo;
const cache={},pedidos={},VALIDADE=60e3;
const ativo=()=>{try{return currentUser?.role==="cliente"&&currentUser?.authenticatedBy!=="local-demo"&&!!window.ELOLogServidor?.ativo?.()}catch(_){return false}};
const usa=o=>!!(o&&o.servidor&&UI()?.percurso&&UI().ESTACOES.includes(o.estadoServidor));
const cod=o=>String(o?.id||"");

function bloco(o){const u=UI(),c=cache[cod(o)],p=c&&c.dados?u.lerPagamento(c.dados):null;
  return u.percurso({estado:o.estadoServidor,suspensa:!!o.suspended,pagamento:p})+(p?u.bloqueiosEtapa(p,{semBarra:true})+u.calendarioPrestacoes(p)+(window.elologPlano?.botaoCliente(cod(o),p,o.estadoServidor)||""):"")}

async function carregar(codigo){if(pedidos[codigo]||!ativo())return;const c=cache[codigo];if(c&&Date.now()-c.em<VALIDADE)return;
  pedidos[codigo]=true;try{const s=await window.ELOLogServidor.cliente(),{data,error}=await s.rpc("pagamento_resumo",{p_encomenda:codigo});
    cache[codigo]={em:Date.now(),dados:error?null:data};
    const o=(typeof operations!=="undefined"?operations:[]).find(x=>cod(x)===codigo);
    if(o&&usa(o))document.querySelectorAll(`[data-cp="${CSS.escape(codigo)}"]`).forEach(el=>{el.innerHTML=bloco(o)})}
  catch(_){cache[codigo]={em:Date.now(),dados:null}}finally{delete pedidos[codigo]}}

/* v203: pedido de preço (simulação enviada ou respondida) = três passos antes de haver encomenda, no mesmo desenho do percurso.
   Frase neutra para «enviada»: recusar_proposta pode voltar a pôr «enviada» com outra proposta ainda em aberto. */
const PEDIDO={sim_enviada:0,sim_respondida:1},PASSOS=["Pedido enviado","Propostas","Encomenda criada"];
const FRASE=["O seu pedido foi enviado. As propostas aparecem aqui assim que chegarem.","Já há propostas. Compare-as e escolha a que lhe serve."];
function pedido(i){const e=UI().esc,li=PASSOS.map((k,n)=>`<li class="${n<i?"feito":n===i?"atual":""}"${n===i?' aria-current="step"':""}><span class="eu-ponto" aria-hidden="true">${n<i?"✓":n+1}</span><span class="eu-nome">${e(k)}</span></li>`).join("");
  return`<div class="eu-percurso eu-pedido"><p class="eu-resumo">${e(`Pedido de preço, passo ${i+1} de ${PASSOS.length}, ${PASSOS[i]}`)}</p><ol class="eu-estacoes" aria-label="Passos do pedido de preço">${li}</ol></div>`}
const FASES=/<ol class="fv-fases">[\s\S]*?<\/ol>/;
function trocar(base,html){return FASES.test(base)?base.replace(FASES,()=>html):base+html}

function render(o){const f=F(),base=f?f.render(o,"cliente"):"";
  if(o&&o.servidor&&UI()?.esc&&o.estadoServidor in PEDIDO){const i=PEDIDO[o.estadoServidor];
    return trocar(base.replace(/<p class="fv-frase">[\s\S]*?<\/p>/,()=>`<p class="fv-frase">${UI().esc(FRASE[i])}</p>`),`<div class="cp-percurso">${pedido(i)}</div>`)}
  if(!usa(o))return base;
  const html=`<div class="cp-percurso" data-cp="${UI().esc(cod(o))}">${bloco(o)}</div>`;
  if(ativo())setTimeout(()=>carregar(cod(o)),0);
  return trocar(base,html)}

window.elologPercursoCliente={render,carregar,_cache:cache};
document.addEventListener("DOMContentLoaded",()=>{
  Object.defineProperty(window,"renderClientOrderProgress",{configurable:true,get:()=>render,set:()=>{}})});
})();
