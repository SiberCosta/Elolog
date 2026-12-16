/* Elolog — Registar a fatura mensal da comissão (D3 / AUD-014; decisão do Siber 16/12/2026 23:34: resumo mensal, fatura à mão).
   Em Tarifários › Comissões › «Comissões por prestador»: em cada linha de um mês já terminado ainda «Por emitir», o botão
   «Registar fatura» pede o número da fatura emitida no programa de faturação e chama registar_fatura_comissao (só administradores
   da ELOLog). O servidor junta os lançamentos sem fatura até ao fim desse mês, liga-os à fatura e avisa o prestador. */
(function(){"use strict";
const P=()=>window.elologProducao,U=()=>window.EloUI;
const esc=v=>String(v??"").replace(/[&<>"]/g,c=>({"&":"&amp;","<":"&lt;",">":"&gt;",'"':"&quot;"})[c]);
const aviso=(t,k)=>window.showPlatformNotice?.(t,k||"info");
const din=(v,m)=>U()?.dinheiro?U().dinheiro(v,m):Number(v||0).toFixed(2)+" "+(m||"");
const terminado=mes=>{const c=window.elologComissoes?._mesAtual?.();return !!mes&&!!c&&mes<c};

function botao(x,mes){if(!x||x.empresa_id==="demo"||(x.fatura_estado&&x.fatura_estado!=="por_emitir")||!(Number(x.total)>0)||!terminado(mes))return"";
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

document.addEventListener("click",ev=>{const b=ev.target.closest?.("[data-cf-empresa]");if(!b)return;ev.preventDefault();abrir(b.dataset)});
window.elologComissoesFatura={botao};
})();
