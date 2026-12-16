/* Elolog — extrato e resumo mensal de comissões (v204, interface v19 fase 4, contrato CT-COM-1 do Arquiteto).
   Prestador (admin_empresa/financeiro): minhas_comissoes_lancamentos(p_mes) → débitos e estornos do mês, com a fatura mensal.
   Plataforma: comissoes_resumo_mensal(p_mes) → uma linha por prestador e moeda; abrir uma linha chama minhas_comissoes_lancamentos(p_mes, p_empresa_id).
   Regras: o mês é civil (Europe/Lisbon); EUR e STN nunca se somam (totais por moeda); comissão só a 100% pago e só para encomendas aceites depois de ativar (C3–C5).
   Sem regra ativa: «Comissão ainda não ativada». Se o servidor ainda não tiver as funções, diz isso mesmo; nada é inventado fora do modo de demonstração. */
(function(){"use strict";
const UI=()=>window.EloUI,V=()=>window.elologTarifariosVistas,T=()=>window.elologTarifarios;
const e=s=>UI().esc(s),eur=(v,m)=>UI().dinheiro(v,m||"EUR"),dia=d=>d?UI().data(d):"—";
const FAT={por_emitir:["Por emitir","neutro"],emitida:["Emitida","aviso"],paga:["Paga","ok"],anulada:["Anulada","neutro"]};
const est={prestador:{mes:null,dados:null,erro:null,ativa:false},admin:{mes:null,dados:null,erro:null,ativa:false,aberta:null,detalhe:null}};
const mesAtual=()=>{const p=new Intl.DateTimeFormat("en-CA",{timeZone:"Europe/Lisbon",year:"numeric",month:"2-digit"}).format(new Date());return p.slice(0,7)+"-01"};
const mover=(m,n)=>{const[a,b]=m.split("-").map(Number),d=new Date(Date.UTC(a,b-1+n,1));return d.toISOString().slice(0,10)};
const nomeMes=m=>new Date(m+"T12:00:00Z").toLocaleDateString("pt-PT",{month:"long",year:"numeric",timeZone:"UTC"});
const online=()=>!!T()?.API?.online?.();
const semFuncao=err=>/PGRST202|42883|could not find the function|does not exist/i.test(String(err?.code||"")+" "+String(err?.message||""));

/* dados de exemplo (só no modo de demonstração), na forma exata do contrato */
const DEMO={linhas:m=>({mes:m,empresa_id:"demo",totais:[{moeda:"EUR",total:58.4},{moeda:"STN",total:1840}],linhas:[
    {lancamento_id:"l1",encomenda_codigo:"ELO-DEMO-0101",tipo:"debito",aceite_em:m,pago_total_em:mover(m,0).slice(0,8)+"12",lancado_em:mover(m,0).slice(0,8)+"12",base:480,percentagem:8,valor:38.4,moeda:"EUR",fatura_id:null,fatura_numero:null,fatura_estado:null},
    {lancamento_id:"l2",encomenda_codigo:"ELO-DEMO-0102",tipo:"debito",aceite_em:m,pago_total_em:mover(m,0).slice(0,8)+"18",lancado_em:mover(m,0).slice(0,8)+"18",base:312.5,percentagem:8,valor:25,moeda:"EUR",fatura_id:null,fatura_numero:null,fatura_estado:null},
    {lancamento_id:"l3",encomenda_codigo:"ELO-DEMO-0101",tipo:"estorno",estorna_id:"l1",aceite_em:m,pago_total_em:null,lancado_em:mover(m,0).slice(0,8)+"20",base:62.5,percentagem:8,valor:-5,moeda:"EUR",fatura_id:null,fatura_numero:null,fatura_estado:null},
    {lancamento_id:"l4",encomenda_codigo:"ELO-DEMO-0103",tipo:"debito",aceite_em:m,pago_total_em:mover(m,0).slice(0,8)+"21",lancado_em:mover(m,0).slice(0,8)+"21",base:23000,percentagem:8,valor:1840,moeda:"STN",fatura_id:null,fatura_numero:null,fatura_estado:null}]}),
  resumo:m=>({mes:m,totais:[{moeda:"EUR",total:58.4},{moeda:"STN",total:1840}],linhas:[
    {empresa_id:"demo",empresa_nome:"Transportes Exemplo, Lda.",moeda:"EUR",n_encomendas:2,debitos:63.4,estornos:-5,total:58.4,fatura_id:null,fatura_numero:null,fatura_estado:"por_emitir"},
    {empresa_id:"demo",empresa_nome:"Transportes Exemplo, Lda.",moeda:"STN",n_encomendas:1,debitos:1840,estornos:0,total:1840,fatura_id:null,fatura_numero:null,fatura_estado:"por_emitir"}]})};

async function rpc(nome,args){if(!online())return nome==="comissoes_resumo_mensal"?DEMO.resumo(args.p_mes):DEMO.linhas(args.p_mes);
  const c=await window.ELOLogServidor.cliente(),{data,error}=await c.rpc(nome,args);if(error)throw error;return data}

async function carregar(papel){const s=est[papel];s.mes=s.mes||mesAtual();s.dados=null;s.erro=null;desenhar(papel);
  try{s.dados=papel==="admin"?await rpc("comissoes_resumo_mensal",{p_mes:s.mes}):await rpc("minhas_comissoes_lancamentos",{p_mes:s.mes})}
  catch(err){s.erro=semFuncao(err)?"indisponivel":(err?.message||"Erro desconhecido")}desenhar(papel)}

async function abrirPrestador(id,moeda){const s=est.admin;if(s.aberta===id+moeda){s.aberta=null;return desenhar("admin")}s.aberta=id+moeda;s.detalhe=null;desenhar("admin");
  try{s.detalhe=await rpc("minhas_comissoes_lancamentos",{p_mes:s.mes,p_empresa_id:id})}catch(err){s.detalhe={erro:err?.message||"Erro"}}desenhar("admin")}

const totais=t=>(t||[]).length?V().kpis(t.map(x=>[`Total do mês (${x.moeda})`,eur(x.total,x.moeda)])):"";
const fatura=(est_,num)=>{if(!est_)return'<span class="tf-estado neutro">Na próxima fatura</span>';const[t,c]=FAT[est_]||[est_,"neutro"];return`<span class="tf-estado ${c}">${e(t)}${num?" "+e(num):""}</span>`};
function linhasExtrato(d,moeda){const l=(d?.linhas||[]).filter(x=>!moeda||x.moeda===moeda);
  return l.length?V().tabela(l.map(x=>`<div class="tf-linha" role="row"><div><strong>${e(x.encomenda_codigo||"—")}</strong><small>${rotulo(x)} em ${dia(x.tipo==="estorno"||(x.origem&&x.origem!=="pagamento")?x.lancado_em:x.pago_total_em||x.lancado_em)}</small></div>
    <div><small>Base ${e(eur(x.base,x.moeda))}${x.percentagem!=null?` × ${e(x.percentagem)} %`:""}</small></div><div><strong class="${x.valor<0?"cx-estorno":""}">${e(eur(x.valor,x.moeda))}</strong></div><div class="tf-acoes">${fatura(x.fatura_estado,x.fatura_numero)}</div></div>`).join(""))
    :V().vazio("Sem lançamentos neste mês","A comissão é lançada quando uma encomenda aceite depois da ativação fica 100% paga.","wallet")}

function navegar(papel){const s=est[papel],fut=s.mes>=mesAtual();
  return`<div class="cx-mes" role="group" aria-label="Mês do extrato"><button type="button" class="btn-secondary" data-cx-mes="-1" data-cx-papel="${papel}" aria-label="Mês anterior">‹</button><strong>${e(nomeMes(s.mes))}</strong><button type="button" class="btn-secondary" data-cx-mes="1" data-cx-papel="${papel}" aria-label="Mês seguinte"${fut?" disabled":""}>›</button></div>`}

function corpo(papel){const s=est[papel];
  /* INT-31/AUD-035: desligar a regra não trava a comissão congelada das encomendas já aceites; os lançamentos e faturas já devidos continuam a ver-se. «Não ativada» só sem regra ativa E sem lançamentos. */
  const semLinhas=!s.dados||!(s.dados.linhas||[]).length;
  if(!s.ativa&&online()&&(s.erro==="indisponivel"||(!s.erro&&s.dados&&semLinhas)))return V().vazio("Comissão ainda não ativada",papel==="admin"?"Quando ativar uma regra de comissão, as encomendas aceites a partir desse momento passam a ter comissão, lançada aqui quando ficam 100% pagas.":"A Elolog ainda não cobra comissão à sua empresa. Quando a ativar, as encomendas aceites a partir daí aparecem aqui quando ficarem 100% pagas.","wallet");
  if(s.erro==="indisponivel")return V().vazio("Extrato ainda não disponível","O servidor ainda não tem o registo de comissões. Esta secção liga-se sozinha quando estiver pronto.","clock");
  if(s.erro)return`<p class="tf-nota">Não conseguimos ler as comissões: ${e(s.erro)}</p>`;if(!s.dados)return'<p class="tf-nota">A carregar…</p>';
  if(papel==="prestador")return totais(s.dados.totais)+linhasExtrato(s.dados);
  const l=s.dados.linhas||[];if(!l.length)return V().vazio("Sem lançamentos neste mês","Nenhuma encomenda com comissão ficou 100% paga neste mês.","wallet");
  return totais(s.dados.totais)+V().tabela(l.map(x=>{const k=x.empresa_id+x.moeda,ab=s.aberta===k;
    return`<div class="tf-linha" role="row"><div><strong>${e(x.empresa_nome||"—")}</strong><small>${e(x.n_encomendas)} ${x.n_encomendas===1?"encomenda":"encomendas"}${Number(x.estornos)?`, estornos ${e(eur(x.estornos,x.moeda))}`:""}</small></div>
      <div><small>${e(x.moeda)}</small></div><div><strong>${e(eur(x.total,x.moeda))}</strong></div><div class="tf-acoes">${fatura(x.fatura_estado,x.fatura_numero)}${window.elologComissoesFatura?.botao(x,s.mes)||""}<button type="button" class="btn-secondary" data-cx-abrir="${e(x.empresa_id)}" data-cx-moeda="${e(x.moeda)}" aria-expanded="${ab}">${ab?"Fechar":"Ver lançamentos"}</button></div></div>
      ${ab?`<div class="cx-detalhe">${!s.detalhe?'<p class="tf-nota">A carregar…</p>':s.detalhe.erro?`<p class="tf-nota">${e(s.detalhe.erro)}</p>`:linhasExtrato(s.detalhe,x.moeda)}</div>`:""}`}).join(""))}

function desenhar(papel){const box=document.getElementById("cxComissoes-"+papel);if(!box)return;box.innerHTML=`<h4 class="tf-sub">${papel==="admin"?"Comissões por prestador":"Extrato de comissões"}</h4>${navegar(papel)}${!online()?'<p class="tf-nota">Demonstração: lançamentos de exemplo.</p>':""}${corpo(papel)}`}

/* chamado pelos separadores «Comissões»: devolve o lugar e carrega em segundo plano. ativa = há pelo menos uma regra ativa */
function secao(papel,ativa){est[papel].ativa=!!ativa;setTimeout(()=>carregar(papel),0);return`<section class="cx-comissoes" id="cxComissoes-${papel}" aria-live="polite"></section>`}

document.addEventListener("click",ev=>{const b=ev.target.closest?.("[data-cx-mes],[data-cx-abrir]");if(!b||!b.closest(".cx-comissoes"))return;
  if(b.dataset.cxMes){const p=b.dataset.cxPapel,s=est[p];s.mes=mover(s.mes||mesAtual(),Number(b.dataset.cxMes));s.aberta=null;return carregar(p)}
  abrirPrestador(b.dataset.cxAbrir,b.dataset.cxMoeda)});
/* v260: origem do lançamento (CT-COM-2/3): pagamento, reembolso, preco, comissao; cancelamento (C4, 16/12). Sem origem (servidor antigo): como antes. */
function rotulo(x){const o=x.origem;if(o==="preco")return x.valor<0?"Ajuste de preço (estorno)":"Ajuste de preço";if(o==="comissao")return x.valor<0?"Comissão reduzida pela ELOLog":"Comissão aumentada pela ELOLog";
  if(o==="reembolso")return"Estorno por reembolso";if(o==="cancelamento")return x.valor<0?"Acerto do cancelamento (estorno)":"Cancelamento: 3 % do valor retido";return x.tipo==="estorno"?"Estorno":"Paga a 100%"}
window.elologComissoes={secao,carregar,_est:est,_mesAtual:mesAtual,_DEMO:DEMO};
})();
