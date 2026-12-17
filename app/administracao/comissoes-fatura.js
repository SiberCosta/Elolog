/* Elolog — Registar a fatura mensal da comissão (D3 / AUD-014; decisão do Siber 16/12/2026 23:34: resumo mensal, fatura à mão).
   Em Tarifários › Comissões › «Comissões por prestador»: em cada linha de um mês já terminado ainda «Por emitir», o botão
   «Registar fatura» pede o número da fatura emitida no programa de faturação e chama registar_fatura_comissao (só administradores
   da ELOLog). O servidor junta os lançamentos sem fatura até ao fim desse mês, liga-os à fatura e avisa o prestador.
   «Anular fatura» (linhas com fatura emitida) chama anular_fatura_comissao com motivo: a comissão volta a «Por emitir».
   «Marcar como paga» (linhas com fatura emitida) chama marcar_fatura_comissao_paga com a data e a referência do pagamento. */
(function(){"use strict";
const P=()=>window.elologProducao,U=()=>window.EloUI;
const esc=v=>String(v??"").replace(/[&<>"]/g,c=>({"&":"&amp;","<":"&lt;",">":"&gt;",'"':"&quot;"})[c]);
const aviso=(t,k)=>window.showPlatformNotice?.(t,k||"info");
const din=(v,m)=>U()?.dinheiro?U().dinheiro(v,m):Number(v||0).toFixed(2)+" "+(m||"");
const terminado=mes=>{const c=window.elologComissoes?._mesAtual?.();return !!mes&&!!c&&mes<c};

function botao(x,mes){if(x&&x.empresa_id!=="demo"&&x.fatura_estado==="emitida"&&x.fatura_id)
    return`<button type="button" class="btn-secondary" data-cf-paga="${esc(x.fatura_id)}" data-cf-numero="${esc(x.fatura_numero||"")}" data-cf-nome="${esc(x.empresa_nome||"")}"
      data-cf-total="${esc(x.total)}" data-cf-moeda="${esc(x.moeda)}">Marcar como paga</button> <button type="button" class="btn-secondary" data-cf-anular="${esc(x.fatura_id)}" data-cf-numero="${esc(x.fatura_numero||"")}" data-cf-nome="${esc(x.empresa_nome||"")}">Anular fatura</button>`;
  if(!x||x.empresa_id==="demo"||(x.fatura_estado&&x.fatura_estado!=="por_emitir")||!(Number(x.total)>0)||!terminado(mes))return"";
  return`<button type="button" class="btn-secondary" data-cf-empresa="${esc(x.empresa_id)}" data-cf-moeda="${esc(x.moeda)}" data-cf-mes="${esc(mes)}"
    data-cf-nome="${esc(x.empresa_nome||"")}" data-cf-total="${esc(x.total)}">Registar fatura</button>`}

function abrir(d){if(!P()?.janela)return;const mesTxt=new Date(d.cfMes+"T12:00:00Z").toLocaleDateString("pt-PT",{month:"long",year:"numeric",timeZone:"UTC"});
  const j=P().janela({eyebrow:"Comissão de "+mesTxt,titulo:"Registar fatura"});
  j.mostrar(`<p class="ed-intro"><b>${esc(d.cfNome)}</b>: ${esc(din(d.cfTotal,d.cfMoeda))} de comissão em ${esc(mesTxt)}.
      Emita a fatura no programa de faturação e indique aqui o número. Os lançamentos ainda sem fatura de meses anteriores entram também.</p>
    <p class="ed-intro">O valor é a comissão sem IVA: o IVA é calculado no programa de faturação.</p>
    <div class="pc-campo"><label for="cfNumero">Número da fatura *</label><input id="cfNumero" maxlength="60" placeholder="Ex.: FT 2026/123"></div>
    <p class="campo-erro" id="cfErro" role="alert"></p>`,
    [{texto:"Voltar",acao:()=>j.fechar()},{texto:"Registar",principal:true,acao:async()=>{const er=document.getElementById("cfErro"),num=(document.getElementById("cfNumero")?.value||"").trim();er.textContent="";
      if(num.length<3){er.textContent="Indique o número da fatura.";return}
      try{const c=await window.ELOLogServidor.cliente(),{data,error}=await c.rpc("registar_fatura_comissao",{p_empresa:d.cfEmpresa,p_mes:d.cfMes,p_moeda:d.cfMoeda,p_numero:num});
        if(error)throw error;j.fechar();aviso(`Fatura ${num} registada: ${din(data?.valor,data?.moeda)} (${data?.lancamentos} lançamentos). O prestador foi avisado.`,"success");
        window.elologComissoes?.carregar?.("admin")}
      catch(z){er.textContent=/PGRST202|42883/.test(String(z?.code))?"O registo de faturas ainda não está disponível no servidor.":z?.message||String(z)}}}])}

/* Anular (recomendação 4 do Conselho): a fatura anula-se primeiro no programa de faturação; aqui volta a «Por emitir». */
function anular(d){if(!P()?.janela)return;const j=P().janela({eyebrow:"Fatura "+d.cfNumero,titulo:"Anular fatura"});
  j.mostrar(`<p class="ed-intro"><b>${esc(d.cfNome)}</b>: a fatura <b>${esc(d.cfNumero)}</b> passa a anulada e a comissão volta a «Por emitir», para registar uma fatura nova com outro número.
      Anule-a também no programa de faturação (nota de crédito). O prestador é avisado.</p>
    <div class="pc-campo"><label for="cfMotivo">Motivo *</label><input id="cfMotivo" maxlength="300" placeholder="Ex.: valor errado na fatura"></div>
    <p class="campo-erro" id="cfErroA" role="alert"></p>`,
    [{texto:"Voltar",acao:()=>j.fechar()},{texto:"Anular fatura",principal:true,acao:async()=>{const er=document.getElementById("cfErroA"),mot=(document.getElementById("cfMotivo")?.value||"").trim();er.textContent="";
      if(mot.length<5){er.textContent="Indique o motivo (pelo menos 5 caracteres).";return}
      try{const c=await window.ELOLogServidor.cliente(),{error}=await c.rpc("anular_fatura_comissao",{p_fatura:d.cfAnular,p_motivo:mot});
        if(error)throw error;j.fechar();aviso(`Fatura ${d.cfNumero} anulada. A comissão voltou a «Por emitir».`,"success");window.elologComissoes?.carregar?.("admin")}
      catch(z){er.textContent=/PGRST202|42883/.test(String(z?.code))?"A anulação de faturas ainda não está disponível no servidor.":z?.message||String(z)}}}])}

/* Pagamento recebido: data (hoje por omissão, nunca futura) e referência (ex.: transferência). */
function paga(d){if(!P()?.janela)return;const j=P().janela({eyebrow:"Fatura "+d.cfNumero,titulo:"Marcar como paga"});
  const hoje=new Date().toLocaleDateString("sv-SE",{timeZone:"Europe/Lisbon"});
  j.mostrar(`<p class="ed-intro"><b>${esc(d.cfNome)}</b> pagou a fatura <b>${esc(d.cfNumero)}</b>. Indique quando recebeu o pagamento e a referência. O prestador é avisado.</p>
    <div class="pc-campo"><label for="cfData">Data do pagamento *</label><input id="cfData" type="date" max="${hoje}" value="${hoje}"></div>
    <div class="pc-campo"><label for="cfRef">Referência do pagamento *</label><input id="cfRef" maxlength="120" placeholder="Ex.: transferência de 05/01"></div>
    <p class="campo-erro" id="cfErroP" role="alert"></p>`,
    [{texto:"Voltar",acao:()=>j.fechar()},{texto:"Marcar como paga",principal:true,acao:async()=>{const er=document.getElementById("cfErroP"),dt=document.getElementById("cfData")?.value||"",ref=(document.getElementById("cfRef")?.value||"").trim();er.textContent="";
      if(!dt){er.textContent="Indique a data do pagamento.";return}
      if(ref.length<3){er.textContent="Indique a referência do pagamento.";return}
      try{const c=await window.ELOLogServidor.cliente(),{error}=await c.rpc("marcar_fatura_comissao_paga",{p_fatura:d.cfPaga,p_data:dt,p_referencia:ref});
        if(error)throw error;j.fechar();aviso(`Fatura ${d.cfNumero} marcada como paga. O prestador foi avisado.`,"success");window.elologComissoes?.carregar?.("admin")}
      catch(z){er.textContent=/PGRST202|42883/.test(String(z?.code))?"Esta opção ainda não está disponível no servidor.":z?.message||String(z)}}}])}

document.addEventListener("click",ev=>{const g=ev.target.closest?.("[data-cf-paga]");if(g){ev.preventDefault();return paga(g.dataset)}
  const a=ev.target.closest?.("[data-cf-anular]");if(a){ev.preventDefault();return anular(a.dataset)}
  const b=ev.target.closest?.("[data-cf-empresa]");if(!b)return;ev.preventDefault();abrir(b.dataset)});
window.elologComissoesFatura={botao};
})();
