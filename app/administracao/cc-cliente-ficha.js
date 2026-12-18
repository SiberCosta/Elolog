/* Elolog — ficha 360° do cliente (redesign enterprise, fase 4): elologClienteFicha.abrir(id, depois).
   Lê tudo numa só chamada, admin_cliente_ficha (migração 20261218300000, só administração da ELOLog com MFA), e mostra
   separadores: Resumo, Encomendas, Simulações, Pagamentos, Documentos, Apoio (ocorrências, tickets e pedidos) e Atividade.
   Ação: bloquear e desbloquear a conta com motivo, por admin_cliente_estado (migração 20261218400000; papéis admin e operador
   da ELOLog). O motivo fica no registo de auditoria. Com a conta bloqueada o servidor recusa todos os pedidos do cliente. */
(function(){"use strict";
const C=()=>window.elologCC,esc=v=>C().esc(v);
const EST={ativo:["Ativo","ok"],bloqueado:["Bloqueado","erro"],eliminado:["Eliminado","neutro"]};
const SIM={rascunho:"Rascunho",enviada:"Enviada",respondida:"Com proposta",convertida:"Convertida em encomenda",cancelada:"Cancelada"};
const PAG={pendente:["Pendente","aviso"],parcial:["Parcial","aviso"],pago:["Pago","ok"],reembolsado:["Reembolsado","neutro"],anulado:["Anulado","neutro"]};
const OC={aberta:["Aberta","aviso"],em_resolucao:["Em resolução","info"],resolvida:["Resolvida","ok"],encerrada:["Encerrada","neutro"]};
const ACAO={insert:"Criou",update:"Alterou",delete:"Apagou"};
const ENT={clientes:"conta",simulacoes:"simulação",propostas:"proposta",encomendas:"encomenda",pagamentos:"pagamento",documentos:"documento",ocorrencias:"ocorrência",tickets:"ticket",pedidos_cliente:"pedido"};
const quem=a=>a.pelo_cliente?"pelo próprio cliente":/sistema|service_role/.test(a.papel||"sistema")?"pelo sistema":"pela equipa ELOLog ou pelo prestador";
const ABAS=[["resumo","Resumo"],["encomendas","Encomendas"],["simulacoes","Simulações"],["pagamentos","Pagamentos"],["documentos","Documentos"],["apoio","Apoio"],["atividade","Atividade"]];
const l=(t,v)=>v!=null&&v!==""?`<div><dt>${esc(t)}</dt><dd>${v}</dd></div>`:"";
const vazio=t=>`<p class="cc-pr-vazio">${esc(t)}</p>`;
const item=(tit,meta,dir)=>`<li><div><strong>${tit}</strong>${meta?`<small class="cc-sub">${meta}</small>`:""}</div>${dir?`<div class="cc-pr-dir">${dir}</div>`:""}</li>`;
const lista=(arr,fn,txt)=>arr?.length?`<ul class="cc-pr-lista">${arr.map(fn).join("")}</ul>`:vazio(txt);
const num=(v,t)=>`<div class="cc-pr-num"><strong>${v??"—"}</strong><span>${esc(t)}</span></div>`;
const et=(m,k)=>m[k]?C().etiqueta(m[k][0],m[k][1]):C().etiqueta(k||"—","neutro");
const somas=a=>(a||[]).map(v=>C().dinheiro(v.total,v.moeda)).join(" · ")||"—";
let atual=null;

function resumo(f){const c=f.cliente,e=f.encomendas||{},cc=C();
  return`<div class="cc-pr-nums">${num(e.em_curso,"Encomendas em curso")}${num(e.total,"Encomendas no total")}${num(f.propostas?.pendentes,"Propostas por responder")}${num(f.pagamentos?.pendentes,"Pagamentos pendentes")}</div>
  <dl class="cc-dados">${l("Estado",et(EST,c.estado))}${l("Nome",esc(c.nome))}${l("NIF",esc(c.nif||"—"))}${l("Email",esc(c.email))}${l("Telefone",esc(c.telefone||"—"))}
  ${l("Morada",esc(c.morada||"—"))}${l("Cliente desde",esc(cc.dia(c.criado)))}${l("Primeira encomenda",e.primeira?esc(cc.dia(e.primeira)):"")}${l("Última encomenda",e.ultima?esc(cc.dia(e.ultima)):"")}
  ${l("Prestadores com que trabalhou",String(e.prestadores??0))}${l("Valor das encomendas (sem canceladas)",esc(somas(f.valores)))}${l("Total pago",esc(somas(f.pago)))}</dl>`}
function encomendas(f){const e=f.encomendas||{},cc=C();
  return`<div class="cc-pr-nums">${num(e.em_curso,"Em curso")}${num(e.entregues,"Levantadas")}${num(e.canceladas,"Canceladas")}${num(e.suspensas,"Suspensas")}</div>
  <h3 class="cc-sub-tit">Últimas encomendas</h3>${lista(f.ultimas,u=>item(esc(u.codigo),`${esc([u.origem,u.destino].filter(Boolean).join(" → "))} · ${esc(u.prestador||"Sem prestador")} · ${esc(cc.dia(u.criada))}`,
    `${esc(cc.dinheiro(u.valor,u.moeda))} ${cc.etiqueta(cc.ESTADO[u.estado]||u.estado,cc.TOM_ESTADO[u.estado]||"aviso")}${u.suspensa?" "+cc.etiqueta("Suspensa","erro"):""} <button type="button" class="btn-secondary" data-cli-enc="${esc(u.codigo)}">Ver</button>`),"Este cliente ainda não tem encomendas.")}`}
function simulacoes(f){const p=f.propostas||{},cc=C();
  return`<div class="cc-pr-nums">${num((f.simulacoes||[]).length,"Simulações recentes")}${num(p.total,"Propostas recebidas")}${num(p.aceites,"Propostas aceites")}${num(p.pendentes,"Por responder")}</div>
  ${lista(f.simulacoes,s=>item(esc(s.codigo||"Simulação"),`${esc([s.origem,s.destino].filter(Boolean).join(" → "))} · ${esc(s.tipo_carga||"")} · ${esc(cc.dia(s.criada))}`,
    `${s.estimado!=null?esc(cc.dinheiro(s.estimado,s.moeda))+" ":""}${cc.etiqueta(SIM[s.estado]||s.estado,s.estado==="convertida"?"ok":s.estado==="cancelada"?"neutro":"info")} ${esc(s.propostas)} proposta${s.propostas==1?"":"s"}${s.aceite?" · aceite":""}`),"Sem simulações.")}`}
function pagamentos(f){const p=f.pagamentos||{},cc=C();
  return`<div class="cc-pr-nums">${num(p.total,"Pagamentos")}${num(p.pagos,"Pagos")}${num(p.pendentes,"Pendentes")}${num(somas(f.pago),"Total pago")}</div>
  ${lista(f.ultimos_pagamentos,g=>item(esc(g.codigo||"Pagamento"),`${esc(g.encomenda||"")} · ${esc(g.tipo||"")} · ${esc(g.metodo||"")} · ${esc(cc.dia(g.pago_em||g.criado))}`,
    `${esc(cc.dinheiro(g.valor,g.moeda))} ${et(PAG,g.estado)}`),"Sem pagamentos registados.")}`}
function documentos(f){const cc=C();
  return lista(f.documentos,d=>item(esc(d.nome||d.categoria),`${esc(d.categoria||"")}${d.encomenda?" · "+esc(d.encomenda):""} · ${esc(cc.dia(d.criado))}`,
    `${cc.etiqueta(d.visibilidade==="cliente"?"Visível ao cliente":"Interno","neutro")} ${cc.etiqueta(d.verificado?"Verificado":"Por verificar",d.verificado?"ok":"aviso")}`),"Sem documentos.")}
function apoio(f){const cc=C();
  return`<h3 class="cc-sub-tit">Ocorrências nas encomendas</h3>${lista(f.ocorrencias,o=>item(esc(o.codigo),`${esc(o.encomenda||"")} · ${esc(o.tipo||"")} · ${esc(cc.dia(o.criada))}${o.do_cliente?" · aberta pelo cliente":""}`,et(OC,o.estado)),"Sem ocorrências.")}
  <h3 class="cc-sub-tit">Tickets de apoio</h3>${lista(f.tickets,t=>item(esc(t.assunto||t.codigo),`${esc(t.codigo||"")} · ${esc(cc.dia(t.criado))}${t.escalado?" · escalado":""}`,cc.etiqueta(t.estado||"—",t.resolvido?"ok":"aviso")),"Sem tickets.")}
  <h3 class="cc-sub-tit">Pedidos do cliente</h3>${lista(f.pedidos,p=>item(p.tipo==="eliminacao_conta"?"Eliminação de conta":"Alteração de dados",esc(cc.dia(p.criado))+(p.tratado?" · tratado a "+esc(cc.dia(p.tratado)):""),cc.etiqueta(p.estado,p.estado==="pendente"?"aviso":p.estado==="aprovado"?"ok":"neutro")),"Sem pedidos.")}
  ${(f.pedidos||[]).some(p=>p.estado==="pendente")?'<div class="cc-pr-botoes"><button type="button" class="btn-secondary" data-cli-pedidos>Tratar em «Pedidos e contas»</button></div>':""}`}
function atividade(f){const cc=C();
  return lista(f.atividade,a=>item(`${esc(ACAO[a.acao]||a.acao)} ${esc(ENT[a.entidade]||a.entidade)}`,`${esc(cc.hora(a.quando))} · ${esc(quem(a))}${a.motivo?" · "+esc(a.motivo):""}`,""),
    "Sem atividade registada.")+'<small class="cc-sub">Os detalhes de cada registo estão em Auditoria e segurança > «Registo de auditoria».</small>'}
const DESENHO={resumo,encomendas,simulacoes,pagamentos,documentos,apoio,atividade};

function mensagem(d,t,tom){const m=d.querySelector(".cc-pr-msg");if(m){m.className="cc-pr-msg ds-etiqueta "+(tom||"info");m.textContent=t;m.hidden=!t}}
function estado(d,bloquear){const c=atual.f.cliente,pe=d.querySelector(".cc-pr-decisao");mensagem(d,"");pe.hidden=false;
  pe.innerHTML=`<p>${bloquear?"Bloquear a conta? O servidor passa a recusar todos os pedidos do cliente (entrar, propostas, pagamentos); as encomendas em curso não mudam.":"Desbloquear a conta? O cliente volta a poder entrar e usar a plataforma."} O motivo fica no registo de auditoria.</p>
    <label for="ccCliMotivo">Motivo *</label><textarea id="ccCliMotivo" rows="3" maxlength="500"></textarea>
    <div class="cc-pr-botoes"><button type="button" class="btn-secondary" data-conf="nao">Cancelar</button><button type="button" class="btn-secondary${bloquear?" btn-danger":""}" data-conf="sim">${bloquear?"Bloquear":"Desbloquear"}</button></div>`;
  pe.querySelector("#ccCliMotivo").focus();
  pe.onclick=async ev=>{const b=ev.target.closest("[data-conf]");if(!b)return;if(b.dataset.conf==="nao"){pe.hidden=true;pe.innerHTML="";return}
    const m=pe.querySelector("#ccCliMotivo").value.trim();if(m.length<3){mensagem(d,"Escreva o motivo (pelo menos 3 caracteres).","erro");return}
    b.disabled=true;try{C().resposta(await (await C().sb()).rpc("admin_cliente_estado",{p_cliente:c.id,p_bloquear:bloquear,p_motivo:m}));
      await abrir(c.id,atual.depois,"resumo",bloquear?"Conta bloqueada.":"Conta desbloqueada.");atual.depois?.()}
    catch(err){b.disabled=false;mensagem(d,window.ELOLogServidor?.mensagem?.(err)||err.message,"erro")}}}

async function abrir(id,depois,aba,aviso){const cc=C();
  const d0=window.EloUI.ficha("Cliente",'<p class="cc-pr-vazio" role="status">A carregar a ficha…</p>',"",{larga:true});
  let f;try{f=cc.resposta(await (await cc.sb()).rpc("admin_cliente_ficha",{p_cliente:id})).data}
  catch(err){d0.querySelector(".cc-ficha-conteudo").innerHTML=`<div class="cc-vazio-pagina" role="alert"><strong>Não foi possível abrir a ficha.</strong><p>${esc(window.ELOLogServidor?.mensagem?.(err)||err.message)}</p></div>`;return}
  atual={f,depois};const sel=aba||"resumo",c=f.cliente;
  const tabs=`<div class="cc-pr-abas" role="tablist" aria-label="Secções da ficha">${ABAS.map(([k,t])=>`<button type="button" role="tab" id="ccCliT-${k}" aria-controls="ccCliP-${k}" aria-selected="${k===sel}" tabindex="${k===sel?0:-1}" data-aba="${k}">${esc(t)}</button>`).join("")}</div>`;
  const paineis=ABAS.map(([k])=>`<section role="tabpanel" id="ccCliP-${k}" aria-labelledby="ccCliT-${k}" tabindex="0"${k===sel?"":" hidden"}>${DESENHO[k](f)}</section>`).join("");
  const rodape=c.estado==="eliminado"?"":c.estado==="bloqueado"?'<button type="button" class="btn-secondary" data-cli-estado="ativo">Desbloquear</button>':'<button type="button" class="btn-secondary btn-danger" data-cli-estado="bloqueado">Bloquear conta</button>';
  const d=window.EloUI.ficha(c.nome,`<p class="cc-pr-msg" role="status" hidden></p><div class="cc-pr-decisao" hidden></div>${tabs}${paineis}`,rodape,{larga:true});
  if(aviso)mensagem(d,aviso,"ok");
  const ab=[...d.querySelectorAll("[data-aba]")],mudar=b=>{ab.forEach(x=>{const on=x===b;x.setAttribute("aria-selected",on);x.tabIndex=on?0:-1;d.querySelector("#ccCliP-"+x.dataset.aba).hidden=!on});b.focus()};
  d.querySelector(".cc-pr-abas").addEventListener("keydown",ev=>{const i=ab.indexOf(document.activeElement);if(i<0)return;
    const j={ArrowRight:i+1,ArrowLeft:i-1,Home:0,End:ab.length-1}[ev.key];if(j==null)return;ev.preventDefault();mudar(ab[(j+ab.length)%ab.length])});
  d.querySelector(".cc-ficha-corpo").addEventListener("click",ev=>{const b=ev.target.closest("button");if(!b)return;
    if(b.dataset.aba)mudar(b);else if(b.dataset.cliEstado)estado(d,b.dataset.cliEstado==="bloqueado");
    else if(b.dataset.cliEnc){d.close();window.elologFicha?.abrir?.(b.dataset.cliEnc)}
    else if(b.hasAttribute("data-cli-pedidos")){d.close();const m=document.querySelector("#adminGrpCli button[onclick*=adminClients]");if(typeof showAdminPage==="function")showAdminPage("adminClients",m)}})}

window.elologClienteFicha={abrir};
})();
