/* Elolog — «Novidades e avisos» do Site público como gestor de conteúdos (redesign enterprise, fase 5; migração 20261218500000).
   Lista com estado de cada publicação (rascunho, agendada, publicada, terminada, escondida), filtros e pesquisa; editor com
   imagem, fixar no topo, agendamento com hora e pré-visualização no site verdadeiro antes de publicar. As novas começam como
   rascunho e só aparecem depois de «Publicar». As regras ficam no servidor (RLS só administração, prestadores aprovados,
   imagem só do armazenamento site-publico, auditoria de cada alteração). Usado por site-publico.js (aba «novidades»). */
(function(){"use strict";
const $=id=>document.getElementById(id),S=()=>window.ELOLogServidor;
const esc=v=>String(v??"").replace(/[&<>"']/g,c=>({"&":"&amp;","<":"&lt;",">":"&gt;",'"':"&quot;","'":"&#39;"})[c]);
const aviso=(t,k)=>typeof showPlatformNotice==="function"?showPlatformNotice(t,k||"info"):alert(t);
const quando=v=>v?new Date(v).toLocaleString("pt-PT",{day:"2-digit",month:"2-digit",year:"numeric",hour:"2-digit",minute:"2-digit",timeZone:"Europe/Lisbon"}):"—";
/* Horas sempre de Lisboa (o site é português), seja qual for o fuso do aparelho; o servidor guarda timestamptz */
const lx=t=>Object.fromEntries(new Intl.DateTimeFormat("en-GB",{timeZone:"Europe/Lisbon",hourCycle:"h23",year:"numeric",month:"2-digit",day:"2-digit",hour:"2-digit",minute:"2-digit"}).formatToParts(t).map(x=>[x.type,x.value]));
const desvio=t=>{const p=lx(t);return Date.UTC(+p.year,p.month-1,+p.day,+p.hour,+p.minute)-Math.floor(t/6e4)*6e4};
const local=v=>{if(!v)return"";const d=new Date(v);if(isNaN(d))return"";const p=lx(d);return`${p.year}-${p.month}-${p.day}T${p.hour}:${p.minute}`};
const iso=v=>{if(!v)return null;const u=Date.parse(v+":00Z");if(isNaN(u))return null;let t=u-desvio(u);t=u-desvio(t);return new Date(t).toISOString()};
const COR={"":"Normal",azul:"Informação (azul)",verde:"Boa notícia (verde)",amarelo:"Atenção (amarelo)",vermelho:"Alerta (vermelho)"};
const FUNDOS=[["","Sem fundo"],["#13293D","Azul-escuro Elolog"],["#1F5F8B","Azul"],["#1F7A5C","Verde"],["#A3271C","Vermelho"],["#F2B705","Amarelo"],["#EEF3F7","Cinzento claro"],["#FFFFFF","Branco"]];
const TITULOS=[["","Automática"],["#13293D","Azul-escuro Elolog"],["#1F5F8B","Azul"],["#1F7A5C","Verde"],["#A3271C","Vermelho"],["#B85C00","Laranja"],["#FFFFFF","Branco"]];
const ONDE={site:"Site",plataforma:"Plataforma",ambos:"Site e plataforma"},PARA={todos:"Todos",clientes:"Clientes",prestadores:"Prestadores"};
const ESTADOS=[["","Todas"],["rascunho","Rascunhos"],["agendada","Agendadas"],["publicada","Publicadas"],["terminada","Terminadas"],["escondida","Escondidas"]];
const NOME={rascunho:"Rascunho",agendada:"Agendada",publicada:"Publicada",terminada:"Terminada",escondida:"Escondida"};
const IMG=/^https:\/\/wcggcpdiswbzrdpwgdpb\.supabase\.co\/storage\/v1\/object\/public\/site-publico\/publicacoes\/(?!.*\.\.)[A-Za-z0-9._-]+$/;  /* N-05: igual à regra da base de dados (20261218600000) */
let modo="lista",ed=null,filtro={estado:"",tipo:"",q:""},img=null,dados=null;
/* estado de cada publicação visto da hora atual (o servidor aplica a mesma regra em site_conteudo) */
function estado(x){const t=Date.now();if(x.estado==="rascunho")return"rascunho";if(!x.ativo)return"escondida";
  if(x.inicio&&new Date(x.inicio)>t)return"agendada";if(x.fim&&new Date(x.fim)<=t)return"terminada";return"publicada"}
const opcoes=(l,v)=>l.map(([k,t])=>`<option value="${esc(k)}" ${(v||"")===k?"selected":""}>${esc(t)}</option>`).join("");
const cor=(id,v,lista)=>{const pre=!v||lista.some(f=>f[0].toLowerCase()===v.toLowerCase());
  return`<span class="sp-fundo"><i class="sp-amostra" style="background:${esc(v||"transparent")}"></i><select id="${id}">${opcoes(lista,pre?(lista.find(f=>f[0].toLowerCase()===(v||"").toLowerCase())||[""])[0]:"")}<option value="outra" ${pre?"":"selected"}>Outra cor…</option></select><input type="color" aria-label="Escolher cor" value="${esc(pre||!v?"#13293d":v)}" ${pre?"hidden":""}></span>`};
const corVal=id=>{const w=$(id)?.closest(".sp-fundo");if(!w)return"";const s=w.querySelector("select").value;return s==="outra"?w.querySelector("input[type=color]").value:s};
const pubs=()=>(dados?.pubs||[]).filter(x=>x.tipo!=="destaque");

function lista(){const l=pubs(),conta=k=>k?l.filter(x=>estado(x)===k).length:l.length,q=filtro.q.toLowerCase();
  const vis=l.filter(x=>(!filtro.estado||estado(x)===filtro.estado)&&(!filtro.tipo||x.tipo===filtro.tipo)&&(!q||`${x.titulo} ${x.texto||""}`.toLowerCase().includes(q)));
  return`<div class="spp-topo"><div class="spp-chips" role="group" aria-label="Filtrar por estado">${ESTADOS.map(([k,t])=>`<button type="button" class="spp-chip${filtro.estado===k?" on":""}" data-spp-estado="${k}" aria-pressed="${filtro.estado===k}">${t} <b>${conta(k)}</b></button>`).join("")}</div>
    <button type="button" class="btn-secondary spp-nova" data-spp="nova">Nova publicação</button></div>
  <div class="spp-filtros"><label>Tipo<select id="sppTipoF">${opcoes([["","Todas"],["novidade","Novidades"],["aviso","Avisos"]],filtro.tipo)}</select></label>
    <label class="spp-q">Pesquisar<input id="sppQ" type="search" value="${esc(filtro.q)}" placeholder="Título ou texto" autocomplete="off"></label></div>
  ${vis.length?`<table class="spp-tab sem-cartoes" data-cartoes="nao"><thead><tr><th scope="col">Publicação</th><th scope="col">Estado</th><th scope="col">Mostrar de</th><th scope="col">Até</th><th scope="col"><span class="sr-only">Ações</span></th></tr></thead><tbody>
    ${vis.map(x=>{const e=estado(x);return`<tr><td data-r="Publicação"><strong>${esc(x.titulo)}</strong><small><span class="sp-pill">${x.tipo==="aviso"?"Aviso":"Novidade"}</span> <span class="sp-pill">${ONDE[x.publico||"site"]}</span>${x.fixado?' <span class="sp-pill spp-fix">Fixada no topo</span>':""}${x.imagem?' <span class="sp-pill">Com imagem</span>':""}</small></td>
      <td data-r="Estado"><span class="spp-estado spp-${e}">${NOME[e]}</span></td><td data-r="Mostrar de">${quando(x.inicio)}</td><td data-r="Até">${x.fim?quando(x.fim):"Sem fim"}</td>
      <td class="spp-acoes"><button type="button" class="btn-secondary" data-spp="editar" data-id="${x.id}">Editar</button><button type="button" class="btn-secondary" data-spp="previa" data-id="${x.id}">Pré-visualizar</button>
        ${x.estado==="rascunho"?`<button type="button" class="btn-secondary" data-spp="publicar" data-id="${x.id}">Publicar</button>`:`<button type="button" class="btn-secondary" data-spp="rascunho" data-id="${x.id}">Passar a rascunho</button><button type="button" class="btn-secondary" data-spp="ativo" data-id="${x.id}">${x.ativo?"Esconder":"Mostrar"}</button>`}
        <button type="button" class="btn-secondary ac-perigo" data-spp="apagar" data-id="${x.id}">Apagar</button></td></tr>`}).join("")}</tbody></table>`
   :`<div class="sp-vazio">${l.length?"Nenhuma publicação com estes filtros.":"Ainda não há novidades nem avisos. Comece por «Nova publicação»: fica em rascunho até a publicar."}</div>`}`}

function editor(){const x=ed?pubs().find(p=>p.id===ed)||{}:{},nova=!ed;img=x.imagem||null;
  return`<form id="sppForm" class="sp-form spp-form" novalidate><h4 class="sp-sub">${nova?"Nova publicação":"Editar publicação"} ${nova?"":`<span class="spp-estado spp-${estado(x)}">${NOME[estado(x)]}</span>`}</h4><div class="sp-grelha">
    <label>Tipo<select id="sppTipo">${opcoes([["novidade","Novidade (cartão no site)"],["aviso","Aviso (faixa no topo)"]],x.tipo||"novidade")}</select></label>
    <label>Prestador (opcional)<select id="sppEmp"><option value="">—</option>${(dados?.empresas||[]).map(e=>`<option value="${e.id}" ${x.empresa_id===e.id?"selected":""}>${esc(e.nome)}</option>`).join("")}</select></label>
    <label class="sp-largo">Título<input id="sppTitulo" maxlength="120" value="${esc(x.titulo||"")}" placeholder="Ex.: Nova rota para Cabo Verde"></label>
    <label class="sp-largo">Texto<textarea id="sppTexto" maxlength="600" rows="3" placeholder="O que muda para quem envia (curto).">${esc(x.texto||"")}</textarea></label>
    <div class="sp-largo spp-img" id="sppImgBox">${imagem()}</div>
    <label>Ligação «Saber mais» (opcional)<input id="sppLig" value="${esc(x.ligacao||"")}" placeholder="/site/simulador.html"></label>
    <label>Cor da etiqueta<select id="sppCor">${opcoes(Object.entries(COR),x.cor||"")}</select></label>
    <label>Fundo${cor("sppFundo",x.fundo,FUNDOS)}</label><label>Cor do título${cor("sppCorTit",x.cor_titulo,TITULOS)}</label>
    <label>Onde mostrar<select id="sppOnde">${opcoes(Object.entries(ONDE),x.publico||"site")}</select></label>
    <label>Para quem (plataforma)<select id="sppPara" ${(x.publico||"site")==="site"?"disabled":""}>${opcoes(Object.entries(PARA),x.para||"todos")}</select></label>
    <label>Mostrar a partir de (hora de Lisboa)<input id="sppIni" type="datetime-local" value="${local(x.inicio)}"><small>Vazio = logo que publicar.</small></label>
    <label>Até (hora de Lisboa)<input id="sppFim" type="datetime-local" value="${local(x.fim)}"><small>Vazio = sem fim.</small></label>
    <label class="sp-lig sp-largo"><input type="checkbox" id="sppFix" ${x.fixado?"checked":""}> Fixar no topo das novidades</label></div>
    <p class="spp-erro" id="sppErro" role="alert" hidden></p>
    <div class="sp-form-acoes"><button type="button" class="btn-secondary" data-spp="guardar">${nova?"Guardar rascunho":"Guardar"}</button>
      <button type="button" class="btn-secondary" data-spp="previa-form">Pré-visualizar no site</button>
      <button type="button" class="btn-secondary spp-publicar" data-spp="publicar-form">${x.estado==="publicado"?"Guardar e manter publicada":"Publicar"}</button>
      <button type="button" class="btn-secondary" data-spp="cancelar">Cancelar</button></div></form>`}
const imagem=()=>`<span class="spp-img-rot">Imagem do cartão (opcional, só novidades)</span>${img?`<img src="${esc(img)}" alt="Imagem atual da publicação"><button type="button" class="btn-secondary" data-spp="sem-imagem">Retirar imagem</button>`:""}
  <label class="btn-secondary spp-carregar">${img?"Trocar imagem":"Carregar imagem"}<input type="file" id="sppImg" accept="image/png,image/jpeg,image/webp" hidden></label><small>PNG, JPEG ou WebP até 1 MB. Fica no armazenamento público do site.</small>`;

/* lê e valida o formulário (o servidor volta a validar: comprimentos, cores, ligação, imagem, datas) */
function registo(estadoNovo){const v=id=>($(id)?.value||"").trim(),erro=t=>{const p=$("sppErro");p.textContent=t;p.hidden=false;return null};
  const titulo=v("sppTitulo"),lig=v("sppLig"),ini=v("sppIni"),fim=v("sppFim");$("sppErro").hidden=true;
  if(titulo.length<3){$("sppTitulo").focus();return erro("O título precisa de pelo menos 3 caracteres.")}
  if(lig&&!/^(https:\/\/(www\.)?elolog\.pt(\/|$)|\/([^\/\\]|$)|#|\.\.\/)/.test(lig)){$("sppLig").focus();return erro("A ligação tem de ser do site Elolog (ex.: /site/simulador.html).")}
  if(ini&&fim&&iso(fim)<=iso(ini)){$("sppFim").focus();return erro("«Até» tem de ser depois de «Mostrar a partir de».")}
  const onde=v("sppOnde")||"site",tipo=v("sppTipo");
  const r={tipo,titulo,texto:v("sppTexto")||null,empresa_id:v("sppEmp")||null,ligacao:lig||null,cor:v("sppCor")||null,fundo:corVal("sppFundo")||null,cor_titulo:corVal("sppCorTit")||null,
    publico:onde,para:onde==="site"?"todos":(v("sppPara")||"todos"),inicio:iso(ini),fim:iso(fim),fixado:!!$("sppFix")?.checked,imagem:tipo==="novidade"?img:null,updated_at:new Date().toISOString()};
  if(estadoNovo)r.estado=estadoNovo;else if(!ed)r.estado="rascunho";return r}
async function gravar(estadoNovo){const r=registo(estadoNovo);if(!r)return null;const sb=await S().cliente();
  const q=ed?sb.from("site_publicacoes").update(r).eq("id",ed).select("id").single():sb.from("site_publicacoes").insert(r).select("id").single();
  const{data,error}=await q;if(error)throw error;ed=data.id;return data.id}
async function previa(id,janela){const sb=await S().cliente(),{data,error}=await sb.rpc("site_conteudo_previa",{p_id:id});if(error){janela?.close();throw error}
  try{localStorage.setItem("elolog_previa",JSON.stringify({id,ate:Date.now()+15*60000,c:data}))}catch(_){janela?.close();throw new Error("O navegador não deixou guardar a pré-visualização.")}
  const url=new URL("../site/inicio.html?previa="+encodeURIComponent(id),location.href).href;if(janela)janela.location.href=url;else window.open(url,"_blank")}
async function carregarImagem(f){if(!/^image\/(png|jpeg|webp)$/.test(f.type))throw new Error("Use uma imagem PNG, JPEG ou WebP.");if(f.size>1048576)throw new Error("A imagem tem mais de 1 MB. Reduza-a e tente de novo.");
  const sb=await S().cliente(),ext={"image/png":"png","image/jpeg":"jpg","image/webp":"webp"}[f.type],caminho=`publicacoes/${Date.now()}-${Math.random().toString(36).slice(2,8)}.${ext}`;
  const up=await sb.storage.from("site-publico").upload(caminho,f,{contentType:f.type,upsert:false});if(up.error)throw up.error;
  const url=sb.storage.from("site-publico").getPublicUrl(caminho).data.publicUrl;if(!IMG.test(url))throw new Error("Endereço da imagem inesperado.");img=url;$("sppImgBox").innerHTML=imagem()}
const msg=e=>S()?.mensagem?.(e)||e.message;
const recarregar=()=>window.elologSitePublico?.recarregar?.();
async function tentar(fn,ok,lista=true){try{if(await fn()===false)return;/* formulário por corrigir: o erro já está à vista */if(ok)aviso(ok,"success");if(lista){modo="lista";ed=null}await recarregar()}catch(e){aviso(msg(e),"error")}}
const muda=(id,c)=>async()=>{const{error}=await(await S().cliente()).from("site_publicacoes").update({...c,updated_at:new Date().toISOString()}).eq("id",id);if(error)throw error};

document.addEventListener("click",e=>{const b=e.target.closest("[data-spp],[data-spp-estado]");if(!b||!b.closest("#adminSiteContent"))return;
  if(b.dataset.sppEstado!==undefined){filtro.estado=b.dataset.sppEstado;return window.elologSitePub.redesenhar()}
  const a=b.dataset.spp,id=b.dataset.id,x=pubs().find(p=>p.id===id);
  if(a==="nova"||a==="editar"){modo="editar";ed=a==="editar"?id:null;window.elologSitePub.redesenhar();$("sppTitulo")?.focus();return}
  if(a==="cancelar"){modo="lista";ed=null;return window.elologSitePub.redesenhar()}
  if(a==="publicar")return tentar(muda(id,{estado:"publicado"}),x?.inicio&&new Date(x.inicio)>Date.now()?"Publicação agendada.":"Publicado.");
  if(a==="rascunho")return tentar(muda(id,{estado:"rascunho"}),"Passou a rascunho: já não aparece.");
  if(a==="ativo")return tentar(muda(id,{ativo:!x?.ativo}),x?.ativo?"Publicação escondida.":"Publicação visível outra vez.");
  if(a==="apagar"){if(confirm(`Apagar «${x?.titulo||"esta publicação"}»? Não se pode desfazer (fica registado na auditoria).`))tentar(async()=>{const{error}=await(await S().cliente()).from("site_publicacoes").delete().eq("id",id);if(error)throw error},"Publicação apagada.");return}
  if(a==="previa"){const w=window.open("","_blank");return previa(id,w).catch(er=>aviso(msg(er),"error"))}
  if(a==="sem-imagem"){img=null;$("sppImgBox").innerHTML=imagem();return}
  if(a==="guardar")return tentar(async()=>{if(!(await gravar(null)))return false},ed?"Alterações guardadas.":"Rascunho guardado.");
  if(a==="publicar-form")return tentar(async()=>{if(!(await gravar("publicado")))return false},$("sppIni")?.value&&new Date(iso($("sppIni").value))>Date.now()?"Publicação agendada.":"Publicado.");
  if(a==="previa-form"){const w=window.open("","_blank");(async()=>{try{const nid=await gravar(null);if(!nid){w?.close();return}await previa(nid,w);modo="editar";await recarregar()}catch(er){w?.close();aviso(msg(er),"error")}})()}});
document.addEventListener("change",e=>{const t=e.target;if(!t.closest?.("#adminSiteContent"))return;
  if(t.id==="sppTipoF"){filtro.tipo=t.value;return window.elologSitePub.redesenhar()}
  if(t.id==="sppOnde"){$("sppPara").disabled=t.value==="site";return}
  if(t.id==="sppImg"&&t.files?.[0])carregarImagem(t.files[0]).catch(er=>aviso(msg(er),"error"))});
document.addEventListener("input",e=>{if(e.target.id!=="sppQ")return;filtro.q=e.target.value;clearTimeout(window.__sppQ);window.__sppQ=setTimeout(()=>{window.elologSitePub.redesenhar();const i=$("sppQ");if(i){i.focus();i.setSelectionRange(i.value.length,i.value.length)}},300)});

window.elologSitePub={vista(d){dados=d;return modo==="editar"?editor():lista()},redesenhar(){const c=document.querySelector("#adminSiteContent .sp-corpo");if(c&&dados)c.innerHTML=this.vista(dados)},estado};
})();
