/* Elolog — reconciliação de pagamentos (AUD-082, auditoria 17/12).
   Financeiro › Reconciliação: o administrador da empresa ou o financeiro escolhe o mês, vê o resumo por moeda
   (recebido, reembolsado, conferidos, comissão da ELOLog devida/faturada/paga) e confere cada movimento com a linha
   do extrato do banco ou da ifthenpay (referência e data). O servidor (reconciliar_pagamento) valida tudo, regista
   em auditoria e não deixa conferir duas vezes. Só com sessão real; no modo de demonstração mostra um aviso. */
(function(){"use strict";
const P=()=>window.elologProducao;
const erro=e=>String(e?.message||e||"Erro inesperado.").replace(/^.*?ERROR:\s*/,"");
const valor=(v,m)=>window.elologMoeda?.fmt?window.elologMoeda.fmt(v,m||"EUR"):Number(v||0).toLocaleString("pt-PT",{style:"currency",currency:m||"EUR"});
const hojeISO=()=>new Intl.DateTimeFormat("en-CA",{timeZone:"Europe/Lisbon"}).format(new Date());
const dataPT=d=>d?new Date(d).toLocaleDateString("pt-PT"):"—";
const mesAtual=()=>new Intl.DateTimeFormat("en-CA",{timeZone:"Europe/Lisbon",year:"numeric",month:"2-digit"}).format(new Date()).slice(0,7);
/* meses civis de Lisboa, como reconciliacao_mensal no servidor (não a hora do computador) */
const desvioLx=t=>{const p=Object.fromEntries(new Intl.DateTimeFormat("en-GB",{timeZone:"Europe/Lisbon",hourCycle:"h23",year:"numeric",month:"2-digit",day:"2-digit",hour:"2-digit",minute:"2-digit"}).formatToParts(t).map(x=>[x.type,x.value]));return Date.UTC(+p.year,p.month-1,+p.day,+p.hour,+p.minute)-t};
const inicioMesLx=(a,m)=>{const g=Date.UTC(a,m,1);return new Date(g-desvioLx(g)).toISOString()};
const limites=mes=>{const[a,m]=mes.split("-").map(Number);return{ini:inicioMesLx(a,m-1),fim:inicioMesLx(a,m),dia1:`${mes}-01`}};

async function carregar(mes){const c=await P().sb(),{ini,fim,dia1}=limites(mes);
  const[r,l]=await Promise.all([c.rpc("reconciliacao_mensal",{p_mes:dia1}),
    c.from("pagamentos").select("id,codigo,tipo,valor,moeda,metodo,referencia,pago_em,reconciliado,extrato_referencia,extrato_data,encomendas(codigo)")
      .eq("estado","pago").or(`and(pago_em.gte.${ini},pago_em.lt.${fim}),and(pago_em.is.null,created_at.gte.${ini},created_at.lt.${fim})`).order("pago_em",{ascending:true}).limit(500)]);
  if(r.error)throw r.error;if(l.error)throw l.error;return{resumo:r.data||{},linhas:l.data||[]}}

function htmlResumo(resumo){const esc=P().esc,ms=resumo.moedas||[];
  if(!ms.length)return`<p class="pm-nota">Sem movimentos pagos nem comissões neste mês.</p>`;
  return`<div class="pm-tabela-wrap"><table class="pm-tabela"><thead><tr><th>Moeda</th><th>Recebido</th><th>Reembolsado</th><th>Líquido</th><th>Conferidos</th><th>Por conferir</th><th>Comissão ELOLog</th><th>Faturada</th><th>Paga</th></tr></thead><tbody>${
    ms.map(m=>`<tr><td>${esc(m.moeda)}</td><td>${valor(m.recebido,m.moeda)}</td><td>${valor(m.reembolsado,m.moeda)}</td><td><b>${valor(m.liquido,m.moeda)}</b></td>
      <td>${Number(m.reconciliados||0)} / ${Number(m.movimentos||0)}</td><td>${valor(m.valor_por_reconciliar,m.moeda)}</td>
      <td>${valor(m.comissao_devida,m.moeda)}</td><td>${valor(m.comissao_faturada,m.moeda)}</td><td>${valor(m.comissao_paga,m.moeda)}</td></tr>`).join("")}</tbody></table></div>`}

function htmlLinhas(linhas){const esc=P().esc;
  if(!linhas.length)return`<p class="pm-nota">Não há pagamentos nem reembolsos concluídos neste mês.</p>`;
  return`${linhas.length>=500?`<div class="pm-alerta">Mostram-se só os primeiros 500 movimentos do mês; o resumo acima conta todos.</div>`:""}<div class="pm-tabela-wrap"><table class="pm-tabela"><thead><tr><th>Data</th><th>Movimento</th><th>Encomenda</th><th>Valor</th><th>Método / referência</th><th>Extrato</th></tr></thead><tbody>${
    linhas.map(x=>{const sinal=x.tipo==="reembolso"?"−":"";
      return`<tr><td>${dataPT(x.pago_em)}</td><td>${esc(x.codigo)}${x.tipo==="reembolso"?" <small>(reembolso)</small>":""}</td><td>${esc(x.encomendas?.codigo||"—")}</td>
        <td>${sinal}${valor(x.valor,x.moeda)}</td><td>${esc(x.metodo||"—")}${x.referencia?`<br><small>${esc(x.referencia)}</small>`:""}</td>
        <td>${x.reconciliado?`✓ ${esc(x.extrato_referencia)}<br><small>${dataPT(x.extrato_data)}</small>`:`<button type="button" class="btn-secondary pm-conferir" data-id="${esc(x.id)}">Conferir</button>`}</td></tr>`}).join("")}</tbody></table></div>`}

async function abrir(){const p=P();
  if(!p?.online?.()){(typeof showPlatformNotice==="function"?showPlatformNotice:alert)("A reconciliação só está disponível com a sessão real da empresa.","info");return}
  const j=p.janela({eyebrow:"FINANCEIRO",titulo:"Reconciliação de pagamentos"});let mes=mesAtual(),dados=null;
  const lista=async(msg)=>{j.mostrar(`<p class="pm-nota">A carregar…</p>`,[{texto:"Fechar",acao:j.fechar}]);
    try{dados=await carregar(mes)}catch(e){return j.mostrar(`<div class="pm-alerta">${p.esc(erro(e))}</div>`,[{texto:"Fechar",acao:j.fechar}])}
    j.mostrar(`${msg?`<div class="pm-nota pm-ok">${p.esc(msg)}</div>`:""}
      <p class="pm-nota">Confira cada pagamento e reembolso com a linha do extrato do banco ou da ifthenpay. Um movimento conferido fica registado na auditoria e não volta a ser alterado.</p>
      <div class="pm-grelha"><label>Mês<input id="pmRecMes" type="month" value="${p.esc(mes)}" max="${p.esc(mesAtual())}"></label></div>
      <h4>Resumo do mês</h4>${htmlResumo(dados.resumo)}<h4>Movimentos</h4>${htmlLinhas(dados.linhas)}`,
      [{texto:"Fechar",acao:j.fechar},{texto:"Mostrar mês",principal:true,acao:async()=>{const v=document.getElementById("pmRecMes")?.value;if(/^\d{4}-\d{2}$/.test(v||""))mes=v;await lista()}}]);
    j.corpo.querySelectorAll(".pm-conferir").forEach(b=>b.addEventListener("click",()=>conferir(b.dataset.id)))};
  const conferir=(id)=>{const x=(dados?.linhas||[]).find(l=>l.id===id);if(!x)return;
    j.mostrar(`<p class="pm-nota">${p.esc(x.codigo)} · ${x.tipo==="reembolso"?"reembolso de ":""}${valor(x.valor,x.moeda)} · pago em ${dataPT(x.pago_em)}</p>
      <div class="pm-grelha"><label>Referência no extrato<input id="pmRecRef" maxlength="120" required placeholder="Ex.: TRF 000123 / ID ifthenpay"></label>
      <label>Data no extrato<input id="pmRecData" type="date" required value="${hojeISO()}" max="${hojeISO()}"></label></div>`,
      [{texto:"Voltar",acao:()=>lista()},{texto:"Confirmar conferência",principal:true,acao:async()=>{
        const ref=document.getElementById("pmRecRef").value.trim(),data=document.getElementById("pmRecData").value;
        if(ref.length<3)return p.aviso("Indique a referência do extrato (pelo menos 3 caracteres).","warning");
        if(!data)return p.aviso("Indique a data do extrato.","warning");
        try{const c=await p.sb();const{error}=await c.rpc("reconciliar_pagamento",{p_pagamento:x.id,p_referencia:ref,p_data:data});if(error)throw error}
        catch(e){return p.aviso(erro(e),"error")}
        await lista(`${x.codigo} conferido com o extrato.`)}}])};
  await lista()}

window.elologReconciliacao={abrir,limites};
})();
