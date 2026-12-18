/* Elolog — ficha 360° do prestador (redesign enterprise, fase 3): elologPrestadorFicha.abrir(id, depois).
   Lê tudo numa só chamada, admin_prestador_ficha (migração 20261218200000, só administração da ELOLog com MFA), e mostra
   separadores: Resumo, Documentos, Armazéns, Serviços, Encomendas, Desempenho e Site.
   Ações (todas validadas no servidor e registadas na auditoria):
   - aprovar, recusar, suspender e reativar pela função decidir_empresa que já existia (motivo obrigatório para recusar e suspender);
   - destacar, retirar, ordenar, ocultar e texto de destaque no site por site_prestador_apresentacao (só o papel admin;
     o servidor recusa prestadores sem aprovação e subscrição ativa). */
(function(){"use strict";
const C=()=>window.elologCC,esc=v=>C().esc(v);
const EST={pendente:["Por aprovar","aviso"],aprovada:["Aprovado","ok"],suspensa:["Suspenso","erro"],rejeitada:["Recusado","neutro"]};
const PAPEL={admin_empresa:"Administração",operador:"Operador",armazem:"Armazém",operador_terreno:"Terreno",financeiro:"Financeiro"};
const ABAS=[["resumo","Resumo"],["documentos","Documentos"],["armazens","Armazéns"],["servicos","Serviços"],["encomendas","Encomendas"],["desempenho","Desempenho"],["site","Site"]];
const l=(t,v)=>v!=null&&v!==""?`<div><dt>${esc(t)}</dt><dd>${v}</dd></div>`:"";
const vazio=t=>`<p class="cc-pr-vazio">${esc(t)}</p>`;
const item=(tit,meta,dir)=>`<li><div><strong>${tit}</strong>${meta?`<small class="cc-sub">${meta}</small>`:""}</div>${dir?`<div class="cc-pr-dir">${dir}</div>`:""}</li>`;
const lista=(arr,fn,txt)=>arr?.length?`<ul class="cc-pr-lista">${arr.map(fn).join("")}</ul>`:vazio(txt);
const num=(v,t)=>`<div class="cc-pr-num"><strong>${v??"—"}</strong><span>${esc(t)}</span></div>`;
let atual=null;

function resumo(f){const e=f.empresa,s=f.subscricao,c=f.classificacao,q=f.equipa||{},cc=C();
  const papeis=Object.entries(q.papeis||{}).map(([k,n])=>`${esc(PAPEL[k]||k)}: ${n}`).join(" · ");
  return`<div class="cc-pr-nums">${num(f.encomendas?.em_curso,"Encomendas em curso")}${num(f.encomendas?.total,"Encomendas no total")}${num(f.desempenho?.ocorrencias?.abertas,"Ocorrências abertas")}${num(f.desempenho?.avaliacoes?.media??"—","Avaliação média")}</div>
  <dl class="cc-dados">${l("Estado",cc.etiqueta(...(EST[e.estado]||[e.estado,"neutro"])))}${l("Nome legal",esc(e.nome))}${l("Nome comercial",esc(e.nome_comercial||""))}
  ${l("NIF",esc(e.nif))}${l("Email",esc(e.email))}${l("Telefone",esc(e.telefone||""))}${l("Morada",esc([e.morada,e.codigo_postal,e.cidade,e.pais].filter(Boolean).join(", ")))}
  ${l("Referência",esc(e.referencia||""))}${l("Registo",esc(cc.dia(e.criada)))}${l("Aprovado em",e.aprovada_em?esc(cc.dia(e.aprovada_em)):"")}
  ${l("Subscrição",s?`${esc(s.plano||"Plano")} · ${cc.etiqueta(s.estado,s.estado==="ativa"?"ok":"aviso")} · ${esc(cc.dinheiro(s.valor))} ${esc(s.periodicidade||"")}${s.pago_em?` · paga a ${esc(cc.dia(s.pago_em))}`:""}`:"Sem subscrição")}
  ${l("Classificação",c?esc(c.nivel||"—")+(c.logo?" · com logótipo":""):"Sem classificação")}${l("Nota interna",c?.nota_interna?esc(c.nota_interna):"")}
  ${l("Equipa",`${q.ativos??0} ativos de ${q.total??0}${papeis?`<small class="cc-sub">${papeis}</small>`:""}`)}${l("Avisos de conformidade (90 dias)",String(f.avisos_conformidade??0))}</dl>`}

function documentos(f){const cc=C(),hoje=new Date().toISOString().slice(0,10);
  return lista(f.documentos,d=>item(esc(d.nome||d.categoria),`${esc(d.categoria||"")} · versão ${esc(d.versao||1)} · enviado a ${esc(cc.dia(d.criado))}`,
    `${d.valido_ate?cc.etiqueta("Válido até "+cc.dia(d.valido_ate),d.valido_ate<hoje?"erro":"neutro"):""} ${cc.etiqueta(d.verificado?"Verificado":"Por verificar",d.verificado?"ok":"aviso")}`),
    "Este prestador ainda não enviou documentos da empresa.")}
function armazens(f){return lista(f.armazens,a=>item(esc(a.nome),esc(a.morada||"Sem morada"),C().etiqueta(a.ativo?"Ativo":"Inativo",a.ativo?"ok":"neutro")),"Sem armazéns registados.")}
function servicos(f){const s=f.servicos||{},cc=C(),EST_T={aprovada:"ok",pendente:"aviso",rascunho:"neutro",rejeitada:"erro",suspensa:"erro",inativa:"neutro",alteracoes_pedidas:"aviso"};
  return`<div class="cc-pr-nums">${num((s.tarifas||[]).filter(t=>t.estado==="aprovada").length,"Tarifas de carga aprovadas")}${num(s.viaturas_aprovadas,"Tarifas de viaturas aprovadas")}${num(s.veiculos_aprovados,"Veículos próprios aprovados")}${num(s.saidas_futuras,"Saídas marítimas futuras")}</div>
  <h3 class="cc-sub-tit">Tarifas de carga</h3>${lista(s.tarifas,t=>item(esc(t.nome),`${esc([t.origem,t.destino].filter(Boolean).join(" → ")||"Sem rota")} · ${esc(t.aplicacao||"")} ${esc(t.transporte||"")} · ${esc(t.metodo||"")}`,
    `${esc(cc.dinheiro(t.valor,t.moeda))} ${cc.etiqueta(t.estado||"—",EST_T[t.estado]||"neutro")}`),"Sem tarifas de carga.")}`}
function encomendas(f){const e=f.encomendas||{},cc=C();
  return`<div class="cc-pr-nums">${num(e.em_curso,"Em curso")}${num(e.entregues,"Levantadas")}${num(e.canceladas,"Canceladas")}${num(e.suspensas,"Suspensas")}</div>
  ${(f.valores||[]).length?`<p class="cc-texto">Valor das encomendas (sem canceladas): ${f.valores.map(v=>esc(cc.dinheiro(v.total,v.moeda))).join(" · ")}</p>`:""}
  <h3 class="cc-sub-tit">Últimas encomendas</h3>${lista(f.ultimas,u=>item(esc(u.codigo),`${esc([u.origem,u.destino].filter(Boolean).join(" → "))} · ${esc(u.cliente||"Sem cliente")} · ${esc(cc.dia(u.criada))}`,
    `${esc(cc.dinheiro(u.valor,u.moeda))} ${cc.etiqueta(cc.ESTADO[u.estado]||u.estado,cc.TOM_ESTADO[u.estado]||"aviso")} <button type="button" class="btn-secondary" data-pr-enc="${esc(u.codigo)}">Ver</button>`),"Sem encomendas.")}`}
function desempenho(f){const a=f.desempenho?.avaliacoes||{},o=f.desempenho?.ocorrencias||{};
  return`<h3 class="cc-sub-tit">Avaliações publicadas pelos clientes</h3>${a.total?`<div class="cc-pr-nums">${num(a.media,"Média geral (1 a 5)")}${num(a.pontualidade,"Pontualidade")}${num(a.comunicacao,"Comunicação")}${num(a.cuidado,"Cuidado")}</div><p class="cc-texto">${a.total} avaliações.</p>`:vazio("Ainda sem avaliações publicadas.")}
  <h3 class="cc-sub-tit">Ocorrências</h3><div class="cc-pr-nums">${num(o.total,"No total")}${num(o.abertas,"Por resolver")}${num(o.graves,"Graves ou críticas")}${num(o.encomendas_afetadas,"Encomendas afetadas")}</div>`}
function site(f){const s=f.site||{},cc=C(),d=s.disponivel;
  const estado=!s.mostrar?"A secção de prestadores está desligada no site.":s.oculto?"Oculto: não aparece no site.":s.posicao?`Em destaque, posição ${s.posicao} de ${s.destacados}.`:s.automatico?"Aparece na lista automática do site (sem destaque).":"Não aparece: o site só mostra os destacados.";
  return`${d?"":`<p class="cc-aviso" role="note">Só prestadores aprovados e com subscrição ativa aparecem no site. O servidor recusa destacá-lo até lá.</p>`}
  <dl class="cc-dados">${l("Disponível para o site",d?"Sim":"Não")}${l("Situação",esc(estado))}</dl>
  <div class="cc-pr-botoes" role="group" aria-label="Apresentação no site">
    ${s.posicao?'<button type="button" class="btn-secondary" data-site="retirar">Retirar dos destaques</button>':`<button type="button" class="btn-secondary" data-site="destacar"${d?"":" disabled"}>Destacar no site</button>`}
    ${s.posicao?`<button type="button" class="btn-secondary" data-site="subir"${s.posicao>1?"":" disabled"}>Subir</button><button type="button" class="btn-secondary" data-site="descer"${s.posicao<s.destacados?"":" disabled"}>Descer</button>`:""}
    ${s.oculto?`<button type="button" class="btn-secondary" data-site="mostrar"${d?"":" disabled"}>Voltar a mostrar</button>`:'<button type="button" class="btn-secondary" data-site="ocultar">Ocultar do site</button>'}</div>
  <label class="cc-pr-campo" for="ccPrTexto">Texto de destaque no site (até 600 caracteres; vazio retira o texto)</label>
  <textarea id="ccPrTexto" maxlength="600" rows="4"${d||s.texto?"":" disabled"}>${esc(s.texto||"")}</textarea>
  <div class="cc-pr-botoes"><button type="button" class="btn-secondary" data-site="texto"${d||s.texto?"":" disabled"}>Guardar texto</button></div>
  <small class="cc-sub">Só o papel «admin» da equipa ELOLog pode mudar a apresentação. Cada mudança fica no registo de auditoria.</small>`}
const DESENHO={resumo,documentos,armazens,servicos,encomendas,desempenho,site};

function rodape(e){if(e.estado==="pendente")return'<button type="button" class="btn-secondary" data-dec="recusar">Recusar pedido</button><button type="button" class="btn-secondary" data-dec="aprovar">Aprovar</button>';
  if(e.estado==="aprovada")return'<button type="button" class="btn-secondary btn-danger" data-dec="suspender">Suspender</button>';
  return'<button type="button" class="btn-secondary" data-dec="reativar">Reativar</button>'}

function mensagem(d,t,tom){const m=d.querySelector(".cc-pr-msg");if(m){m.className="cc-pr-msg ds-etiqueta "+(tom||"info");m.textContent=t;m.hidden=!t}}
function decidir(d,acao){const f=atual.f,e=f.empresa,motivo=acao==="recusar"||acao==="suspender",pe=d.querySelector(".cc-pr-decisao");
  const T={aprovar:"Aprovar o prestador? A empresa passa a poder trabalhar e a subscrição fica ativa. O servidor recusa se o pagamento ainda não estiver confirmado.",
    reativar:"Reativar o prestador? Volta a poder trabalhar e a aparecer no site.",recusar:"Recusar o pedido de registo. O motivo fica na auditoria e é enviado à empresa.",
    suspender:"Suspender o prestador. Deixa de receber pedidos e sai do site; as encomendas em curso não mudam. O motivo fica na auditoria e é enviado à empresa."};
  mensagem(d,"");pe.hidden=false;pe.innerHTML=`<p>${esc(T[acao])}</p>${motivo?'<label for="ccPrMotivo">Motivo *</label><textarea id="ccPrMotivo" rows="3" minlength="3" maxlength="500" required></textarea>':""}
    <div class="cc-pr-botoes"><button type="button" class="btn-secondary" data-conf="nao">Cancelar</button><button type="button" class="btn-secondary${acao==="suspender"||acao==="recusar"?" btn-danger":""}" data-conf="sim">Confirmar</button></div>`;
  pe.querySelector(motivo?"#ccPrMotivo":"[data-conf=sim]").focus();
  pe.onclick=async ev=>{const b=ev.target.closest("[data-conf]");if(!b)return;if(b.dataset.conf==="nao"){pe.hidden=true;pe.innerHTML="";return}
    const m=motivo?pe.querySelector("#ccPrMotivo").value.trim():null;if(motivo&&(!m||m.length<3)){mensagem(d,"Escreva o motivo (pelo menos 3 caracteres).","erro");return}
    b.disabled=true;try{await window.ELOLogServidor.decidirEmpresa(e.id,acao==="aprovar"||acao==="reativar",m);
      try{window.__ELOLOG_INTERNO?.["servidor@administracao"]?.atualizarAdmin?.(true)}catch(_){}
      await abrir(e.id,atual.depois,"resumo",{aprovar:"Prestador aprovado.",reativar:"Prestador reativado.",recusar:"Pedido recusado.",suspender:"Prestador suspenso."}[acao]);atual.depois?.()}
    catch(err){b.disabled=false;mensagem(d,window.ELOLogServidor?.mensagem?.(err)||err.message,"erro")}}}

async function acaoSite(d,acao){const id=atual.f.empresa.id,c=await C().sb();
  const valor=acao==="texto"?d.querySelector("#ccPrTexto").value:null;
  try{C().resposta(await c.rpc("site_prestador_apresentacao",{p_empresa:id,p_acao:acao,p_valor:valor}));
    await abrir(id,atual.depois,"site",{destacar:"Prestador destacado no site.",retirar:"Retirado dos destaques.",subir:"Subiu nos destaques.",descer:"Desceu nos destaques.",ocultar:"Oculto do site.",mostrar:"Volta a aparecer no site.",texto:"Texto de destaque guardado."}[acao])}
  catch(err){mensagem(d,window.ELOLogServidor?.mensagem?.(err)||err.message,"erro")}}

async function abrir(id,depois,aba,aviso){const cc=C();
  const d0=window.EloUI.ficha("Prestador",'<p class="cc-pr-vazio" role="status">A carregar a ficha…</p>',"",{larga:true});
  let f;try{f=cc.resposta(await (await cc.sb()).rpc("admin_prestador_ficha",{p_empresa:id})).data}
  catch(err){d0.querySelector(".cc-ficha-conteudo").innerHTML=`<div class="cc-vazio-pagina" role="alert"><strong>Não foi possível abrir a ficha.</strong><p>${esc(window.ELOLogServidor?.mensagem?.(err)||err.message)}</p></div>`;return}
  atual={f,depois};const sel=aba||"resumo",e=f.empresa;
  const tabs=`<div class="cc-pr-abas" role="tablist" aria-label="Secções da ficha">${ABAS.map(([k,t])=>`<button type="button" role="tab" id="ccPrT-${k}" aria-controls="ccPrP-${k}" aria-selected="${k===sel}" tabindex="${k===sel?0:-1}" data-aba="${k}">${esc(t)}</button>`).join("")}</div>`;
  const paineis=ABAS.map(([k])=>`<section role="tabpanel" id="ccPrP-${k}" aria-labelledby="ccPrT-${k}" tabindex="0"${k===sel?"":" hidden"}>${DESENHO[k](f)}</section>`).join("");
  const d=window.EloUI.ficha(e.nome_comercial||e.nome,`<p class="cc-pr-msg" role="status" hidden></p><div class="cc-pr-decisao" hidden></div>${tabs}${paineis}`,rodape(e),{larga:true});
  if(aviso)mensagem(d,aviso,"ok");
  const ab=[...d.querySelectorAll("[data-aba]")],mudar=b=>{ab.forEach(x=>{const on=x===b;x.setAttribute("aria-selected",on);x.tabIndex=on?0:-1;d.querySelector("#ccPrP-"+x.dataset.aba).hidden=!on});b.focus()};
  d.querySelector(".cc-pr-abas").addEventListener("keydown",ev=>{const i=ab.indexOf(document.activeElement);if(i<0)return;
    const j={ArrowRight:i+1,ArrowLeft:i-1,Home:0,End:ab.length-1}[ev.key];if(j==null)return;ev.preventDefault();mudar(ab[(j+ab.length)%ab.length])});
  d.querySelector(".cc-ficha-corpo").addEventListener("click",ev=>{const b=ev.target.closest("button");if(!b)return;
    if(b.dataset.aba)mudar(b);else if(b.dataset.dec)decidir(d,b.dataset.dec);else if(b.dataset.site){b.disabled=true;acaoSite(d,b.dataset.site)}
    else if(b.dataset.prEnc){d.close();window.elologFicha?.abrir?.(b.dataset.prEnc)}})}

window.elologPrestadorFicha={abrir};
})();
