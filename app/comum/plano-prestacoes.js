/* Elolog — Escolher o plano de prestações de uma encomenda (AUD-013; decisões do Siber 16/12 23:09 e 23:13).
   Cliente: em «Ver estado do pedido», por baixo do calendário. Equipa: ficha da operação, separador Financeiro.
   Opções = planos do prestador (opcoes_prestacoes); escolha = escolher_plano_prestacoes. Quem escolhe: o cliente ou a equipa
   (admin_empresa, operador, financeiro); antes do 1.º pagamento qualquer um muda, com aviso à outra parte; depois só o administrador
   da empresa ou o financeiro, com motivo. As regras ficam no servidor; o calendário só informa (não desbloqueia etapas). */
(function(){"use strict";
const P=()=>window.elologProducao,U=()=>window.EloUI;
const esc=v=>String(v??"").replace(/[&<>"]/g,c=>({"&":"&amp;","<":"&lt;",">":"&gt;",'"':"&quot;"})[c]);
const aviso=(t,k)=>window.showPlatformNotice?.(t,k||"info");
const din=(v,m)=>U()?.dinheiro?U().dinheiro(v,m):Number(v||0).toFixed(2)+" "+(m||"");
const dia=v=>{if(!v)return"";const d=new Date(String(v).slice(0,10)+"T12:00:00");return isNaN(d)?String(v):d.toLocaleDateString("pt-PT")};
const EQUIPA=["admin_empresa","operador","financeiro"],AJUSTA=["admin_empresa","financeiro"];
const pagou=f=>(f?.pagamentos||[]).some(p=>p.estado==="pago"&&p.tipo!=="reembolso");
const temPlano=f=>Array.isArray(f?.financeiro?.calendario)&&f.financeiro.calendario.length>0;

/* Ficha (equipa). */
function botao(f){if(!f||f.demo||f.encomenda?.estado==="cancelada"||!EQUIPA.includes(f.papel))return"";
  const fechado=pagou(f)&&temPlano(f),pode=!fechado||AJUSTA.includes(f.papel);
  if(!pode)return`<p class="fo-nota">Plano de prestações: depois do 1.º pagamento, só o administrador da empresa ou o financeiro o podem mudar.</p>`;
  return`<div class="pa-bloco"><div class="fo-acoes"><button type="button" class="btn-secondary" data-plano-prestacoes>${temPlano(f)?"Mudar plano de prestações":"Escolher plano de prestações"}</button></div>
    <p class="fo-nota">${fechado?"Já há pagamentos: a mudança exige motivo e o cliente é avisado.":"O cliente também pode escolher. Quem não escolheu é avisado."}</p></div>`}

/* Vista do cliente (p = EloUI.lerPagamento(pagamento_resumo)). */
function botaoCliente(codigo,p,estado){if(!p||estado==="cancelada"||!(p.falta>0))return"";const cal=p.calendario||[];if(cal.length&&p.pago>0)return"";
  const lembrete=cal.length?"":`<p class="fo-nota">Ainda não escolheu se quer pagar em prestações. Se escolher, as datas das prestações contam a partir do dia da escolha. O pagamento total é sempre preciso antes da Expedição.</p>`;
  return`${lembrete}<div class="fo-acoes"><button type="button" class="btn-secondary" data-plano-cliente="${esc(codigo)}">${cal.length?"Mudar plano de prestações":"Pagar em prestações"}</button></div>`}

/* minimo = mínimo de cada pagamento (25 % / 10 €): se a 1.ª prestação ficar abaixo, o 1.º pagamento tem de ser maior. */
function opcao(o,m,atual,minimo){const l=o.prestacoes||[],baixo=minimo>0&&l[0]&&Number(l[0].valor)<minimo-0.005;
  return`<label class="pp-opcao"><input type="radio" name="ppN" value="${esc(o.n)}" ${o.n===atual?"checked":""}><span><b>${esc(o.n)} prestações</b>
    <small>${l.map(x=>`${esc(x.numero)}.ª ${esc(din(x.valor,m))} até ${esc(dia(x.vencimento))}`).join(" · ")}</small>
    ${baixo?`<small class="pa-erro">O pagamento mínimo é ${esc(din(minimo,m))}: o 1.º pagamento tem de ser pelo menos esse valor.</small>`:""}</span></label>`}

async function abrir(ref,papel,depois){if(!P()?.janela||!ref)return;let o;
  try{const c=await P().sb(),r=await c.rpc("opcoes_prestacoes",{p_encomenda:String(ref)});if(r.error)throw r.error;o=r.data||{}}
  catch(z){aviso(mensagem(z),"error");return}
  if(!o.pode_mudar){aviso("Depois do 1.º pagamento, só o administrador da empresa ou o financeiro podem mudar o plano.","info");return}
  const m=o.moeda||"EUR",cliente=papel==="cliente",motivo=!cliente&&o.escolhido!=null;
  const j=P().janela({eyebrow:"Encomenda",titulo:"Plano de prestações"});
  j.mostrar(`<p class="ed-intro">Total ${esc(din(o.total,m))}. Escolha em quantas prestações ${cliente?"quer pagar":"o cliente paga"}. As datas são as do prestador${o.origem==="geral"?" (condição geral da ELOLog)":""}${o.escolhido==null?" e contam a partir de hoje, o dia da escolha":", a contar do dia em que o plano foi escolhido pela 1.ª vez"}.
      O calendário só informa: o pagamento total continua a ser preciso antes da Expedição.</p>
    <fieldset class="pp-opcoes"><legend class="sr-only">Planos disponíveis</legend>${(o.opcoes||[]).map(x=>opcao(x,m,o.escolhido,Number(o.minimo)||0)).join("")}</fieldset>
    ${motivo?`<div class="pc-campo ed-largo"><label for="ppMotivo">Motivo <small>(obrigatório se já houver pagamentos)</small></label><textarea id="ppMotivo" rows="2" maxlength="300"></textarea></div>`:""}
    <p class="campo-erro" id="ppErro" role="alert"></p>`,
    [{texto:"Voltar",acao:()=>j.fechar()},{texto:"Guardar plano",principal:true,acao:async()=>{const er=document.getElementById("ppErro");er.textContent="";
      const n=Number(document.querySelector('input[name="ppN"]:checked')?.value);if(!n){er.textContent="Escolha um plano.";return}
      try{const c=await P().sb(),r=await c.rpc("escolher_plano_prestacoes",{p_encomenda:String(ref),p_n:n,p_motivo:(document.getElementById("ppMotivo")?.value||"").trim()||null});
        if(r.error)throw r.error;j.fechar();aviso(`Plano guardado: ${n} prestações.`,"success");await depois?.()}
      catch(z){er.textContent=mensagem(z)}}}])}

function mensagem(z){const c=z?.code;if(c==="PGRST202"||c==="42883")return"Os planos de prestações ainda não estão disponíveis no servidor.";return z?.message||String(z)}

document.addEventListener("click",ev=>{const b=ev.target.closest?.("[data-plano-prestacoes],[data-plano-cliente]");if(!b)return;ev.preventDefault();
  if(b.dataset.planoCliente!==undefined){const k=b.dataset.planoCliente,pc=window.elologPercursoCliente;
    return abrir(k,"cliente",async()=>{if(pc?._cache)delete pc._cache[k];await pc?.carregar?.(k)})}
  const f=window.elologFicha?.dados?.();if(f)abrir(f.encomenda.id,f.papel,()=>window.elologFicha?.recarregar?.())});
window.elologPlano={botao,botaoCliente,abrir,validarPapel:p=>EQUIPA.includes(p)};
})();
