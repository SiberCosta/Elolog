/* Elolog — Pedido de cancelamento pela ELOLog (decisão do Siber 17/12/2026 00:12).
   Na ficha da operação, por baixo do próximo passo:
   · Administrador da ELOLog: «Pedir cancelamento» (motivo); com pedido aberto, «Retirar pedido» e, passadas 48 horas sem o
     prestador cancelar, «Cancelar com devolução total».
   · Prestador: aviso com o motivo e o prazo; conclui em «Cancelar encomenda» (pode reter parte, como sempre).
   Servidor: pedido_cancelamento (leitura), pedir_cancelamento, retirar_pedido_cancelamento, concluir_cancelamento_plataforma. */
(function(){"use strict";
const P=()=>window.elologProducao;
const esc=v=>String(v??"").replace(/[&<>"]/g,c=>({"&":"&amp;","<":"&lt;",">":"&gt;",'"':"&quot;"})[c]);
const aviso=(t,k)=>window.showPlatformNotice?.(t,k||"info");
const quando=d=>d?new Date(d).toLocaleString("pt-PT",{day:"2-digit",month:"2-digit",year:"numeric",hour:"2-digit",minute:"2-digit",timeZone:"Europe/Lisbon"}):"—";
const rpc=async(n,a)=>{const c=await window.ELOLogServidor.cliente(),{data,error}=await c.rpc(n,a);if(error)throw error;return data};
const B=(k,t,p)=>`<button type="button" class="${p?"btn-primary":"btn-secondary"}" data-cp="${k}">${t}</button>`;
let atual=null;
const din=v=>{const m=String(atual?.financeiro?.moeda||atual?.encomenda?.moeda||"EUR").toUpperCase();try{return Number(v).toLocaleString("pt-PT",{style:"currency",currency:m})}catch(_){return Number(v).toFixed(2)+" "+m}};

async function montar(alvo,f){if(!alvo||!f||f.demo||!f.encomenda?.id||!window.ELOLogServidor?.cliente)return;atual=f;
  const caixa=document.createElement("div");caixa.className="fo-cp";alvo.appendChild(caixa);let d;
  try{d=await rpc("pedido_cancelamento",{p_encomenda:f.encomenda.id})}catch(_){return}   /* servidor sem a função: não mostra nada */
  if(atual!==f||!caixa.isConnected)return;const adm=f.papel==="administracao";let h="";
  if(d?.aberto){h=`<p class="fo-nota"><b>A ELOLog pediu o cancelamento</b> em ${esc(quando(d.criado_em))}. Motivo: ${esc(d.motivo)}.
      ${adm?(d.cancelavel===false?"A encomenda avançou para uma etapa que já não se pode cancelar: retire o pedido.":d.pode_concluir?"O prazo do prestador terminou: pode cancelar com devolução total.":`O prestador tem até ${esc(quando(d.prazo))} para cancelar.`)
           :`Cancele em «Cancelar encomenda» até ${esc(quando(d.prazo))}. Depois disso, a ELOLog pode cancelar com devolução total.`}</p>`;
    const b=[];if(d.pode_retirar)b.push(B("retirar","Retirar pedido"));if(d.pode_concluir)b.push(B("concluir","Cancelar com devolução total",1));
    if(b.length)h+=`<div class="fo-acoes">${b.join("")}</div>`}
  else if(d?.pode_pedir)h=`<div class="fo-acoes fo-secundarias">${B("pedir","Pedir cancelamento")}</div>`;
  caixa.innerHTML=h}

function janela(titulo,intro,txt,campo,fazer){const j=P().janela({eyebrow:"ENCOMENDA "+(atual?.encomenda?.codigo||""),titulo});
  j.mostrar(`<p class="ed-intro">${intro}</p>${campo?`<div class="pc-campo"><label for="cpMotivo">Motivo *</label><textarea id="cpMotivo" rows="2" maxlength="500"></textarea></div>`:""}
    <p class="campo-erro" id="cpErro" role="alert"></p>`,
    [{texto:"Voltar",acao:()=>j.fechar()},{texto:txt,principal:true,acao:async()=>{const er=document.getElementById("cpErro"),m=(document.getElementById("cpMotivo")?.value||"").trim();er.textContent="";
      if(campo&&m.length<5){er.textContent="Indique o motivo (pelo menos 5 caracteres).";return}
      try{const msg=await fazer(m);j.fechar();aviso(msg,"success");window.elologFicha?.recarregar?.()}catch(z){const t=z?.message||String(z);er.textContent=/numerário de terreno/.test(t)&&atual?.papel==="administracao"?t+" Contacte o prestador para o resolver antes de cancelar.":t}}}])}

document.addEventListener("click",ev=>{const b=ev.target.closest?.("[data-cp]");if(!b||!atual)return;ev.preventDefault();ev.stopPropagation();const id=atual.encomenda.id,k=b.dataset.cp;
  if(k==="pedir")janela("Pedir cancelamento","O prestador é avisado e cancela a encomenda (pode reter parte do que o cliente pagou, com motivo). Se não o fizer em 48 horas, a ELOLog pode cancelar com devolução total. O prestador e o cliente veem o motivo.",
    "Pedir cancelamento",1,async m=>{await rpc("pedir_cancelamento",{p_encomenda:id,p_motivo:m});return"Pedido de cancelamento enviado ao prestador."});
  if(k==="retirar")janela("Retirar pedido de cancelamento","A encomenda continua normalmente e o prestador é avisado.","Retirar pedido",1,
    async m=>{await rpc("retirar_pedido_cancelamento",{p_encomenda:id,p_motivo:m});return"Pedido de cancelamento retirado."});
  if(k==="concluir")janela("Cancelar com devolução total","A encomenda fica cancelada e tudo o que o cliente pagou fica como reembolso pendente, para o financeiro do prestador devolver. O motivo é o do pedido.",
    "Cancelar encomenda",0,async()=>{const r=await rpc("concluir_cancelamento_plataforma",{p_encomenda:id});
      return Number(r?.a_devolver)>0?`Encomenda cancelada. Ficou ${din(r.a_devolver)} como reembolso pendente.`:"Encomenda cancelada."})},true);

window.elologCancelamentoPedido={montar};
})();
