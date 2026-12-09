/* Elolog — administração: «Funcionários e acessos» e «Segurança e auditoria» com dados do servidor.
   Com sessão real de administrador, as duas páginas deixam de ler o que está guardado neste navegador e passam a ler as tabelas
   funcionarios, empresas e auditoria (permissão de leitura «admin_plataforma_le»). Só leitura: bloquear funcionário e repor
   palavra-passe de um prestador continuam a ser feitos pelo administrador do prestador, por isso os botões locais não aparecem. */
(function(){"use strict";
const P=()=>window.elologProducao,esc=s=>String(s??"").replace(/[&<>"']/g,c=>({"&":"&amp;","<":"&lt;",">":"&gt;",'"':"&quot;","'":"&#39;"})[c]);
const ativo=()=>typeof currentUser!=="undefined"&&currentUser?.role==="admin"&&currentUser?.authenticatedBy==="servidor"&&!!P()?.online?.();
const PAPEL={admin_empresa:"Administrador",operador:"Operador",operador_terreno:"Operador de terreno",armazem:"Armazém",financeiro:"Financeiro"};
const ACAO={bloqueio_seguranca:["Bloqueio de segurança",0],abrir_sessao_funcionario:["Sessão de funcionário aberta",1],abrir_sessao_empresa:["Sessão de empresa aberta",1],
  codigo_reserva_usado:["Código de reserva usado",1],codigo_reserva_errado:["Código de reserva errado",0],codigo_email_enviado:["Código enviado por email",1],codigo_email_usado:["Código de email usado",1],
  dispositivo_reconhecido:["Dispositivo reconhecido",1],dispositivo_lembrado:["Dispositivo lembrado",1],atualizar_funcionario:["Funcionário atualizado",1],transicao_encomenda:["Estado da encomenda alterado",1],tarifa_aprovar:["Tarifa aprovada",1]};
const rotuloAcao=a=>ACAO[a]?.[0]||String(a||"").replace(/_/g," ");
const SESSAO=["abrir_sessao_funcionario","abrir_sessao_empresa"],FALHA=["bloqueio_seguranca","codigo_reserva_errado"];
let d=null,lidoEm=0,aLer=null;

async function ler(forcar){if(!ativo())return null;if(!forcar&&d&&Date.now()-lidoEm<60000)return d;if(aLer)return aLer;
  aLer=(async()=>{try{const sb=await P().sb(),desde=new Date(Date.now()-30*864e5).toISOString();
    const cnt=q=>q.then(r=>{if(r.error)throw r.error;return r.count||0});
    const[emp,fun,aud,ses,blo,tot]=await Promise.all([sb.from("empresas").select("id,nome,nome_comercial,nif,email,telefone"),
      sb.from("funcionarios").select("id,empresa_id,nome,email,papel,ativo"),
      sb.from("auditoria").select("id,empresa_id,user_id,papel,acao,entidade,created_at").order("id",{ascending:false}).limit(200),
      cnt(sb.from("auditoria").select("id",{count:"exact",head:true}).in("acao",SESSAO).gte("created_at",desde)),
      cnt(sb.from("auditoria").select("id",{count:"exact",head:true}).eq("acao","bloqueio_seguranca").gte("created_at",desde)),
      cnt(sb.from("auditoria").select("id",{count:"exact",head:true}))]);
    const erro=[emp,fun,aud].find(r=>r.error);if(erro)throw erro.error;
    d={empresas:emp.data||[],funcionarios:fun.data||[],auditoria:aud.data||[],sessoes30:ses,bloqueios30:blo,total:tot};lidoEm=Date.now();return d}
  catch(e){console.warn("Administração: acessos do servidor indisponíveis",e?.message||e);return d}finally{aLer=null}})();return aLer}

const nomeEmpresa=id=>{const e=d?.empresas.find(x=>x.id===id);return e?(e.nome_comercial||e.nome):""};
const nomeUser=id=>d?.funcionarios.find(f=>f.id===id)?.nome||"";
const logins=()=>(d?.auditoria||[]).filter(a=>SESSAO.includes(a.acao)||FALHA.includes(a.acao)).map(a=>({name:nomeUser(a.user_id)||rotuloAcao(a.acao),company:nomeEmpresa(a.empresa_id),
  dateTime:a.created_at,result:FALHA.includes(a.acao)?"Falha":"Sucesso"}));

/* «Funcionários e acessos»: empresas e funcionários do servidor, sem botões que só mexiam no navegador */
function ligarAcessos(){const f=window.renderAdminAccessByProvider;if(typeof f!=="function"||f.__srv)return;
  const novo=function(box,profiles,employees,norm){if(!ativo()||!d)return f.apply(this,arguments);
    const perfis=d.empresas.map(e=>({id:e.id,name:e.nome_comercial||e.nome,nif:e.nif,email:e.email,phone:e.telefone,status:"Ativo"}));
    const pessoas=d.funcionarios.map(x=>({id:x.id,providerId:x.empresa_id,company:nomeEmpresa(x.empresa_id),name:x.nome,email:x.email,role:PAPEL[x.papel]||x.papel,active:x.ativo!==false}));
    const orig=window.getProviderLoginHistory;window.getProviderLoginHistory=logins;
    try{f.call(this,box,perfis,pessoas,norm)}finally{window.getProviderLoginHistory=orig}
    box.querySelectorAll(".admin-action-menu").forEach(m=>m.remove());
    box.insertAdjacentHTML("afterbegin",'<p class="campo-ajuda">Dados do servidor, só de leitura. A gestão diária das contas pertence ao administrador de cada prestador.</p>')};
  novo.__srv=1;window.renderAdminAccessByProvider=novo}

/* «Segurança e auditoria»: eventos reais da tabela auditoria */
function desenharSeguranca(){const box=document.getElementById("adminSecurityList");if(!box||!ativo()||!d)return;
  const linhas=d.auditoria.slice(0,50).map(a=>{const falha=FALHA.includes(a.acao),quem=nomeUser(a.user_id)||(a.papel?PAPEL[a.papel]||a.papel:"Sistema"),emp=nomeEmpresa(a.empresa_id);
    return`<div class="admin-record-row"><div><strong>${esc(rotuloAcao(a.acao))}</strong><small>${new Date(a.created_at).toLocaleString("pt-PT")}, ${esc([quem,emp].filter(Boolean).join(", "))}</small></div><span class="login-result ${falha?"failed":"success"}">${falha?"Falha":"Registado"}</span></div>`}).join("");
  box.innerHTML=`<div class="admin-module-grid"><div><small>Sessões abertas (30 dias)</small><strong>${d.sessoes30}</strong></div><div><small>Bloqueios de segurança (30 dias)</small><strong>${d.bloqueios30}</strong></div><div><small>Eventos registados</small><strong>${d.total}</strong></div></div>
    <div class="admin-record-row"><div><strong>Registo de auditoria</strong><small>Últimos ${Math.min(50,d.auditoria.length)} eventos do servidor. O registo não pode ser apagado.</small></div><span>Servidor</span><button type="button" class="btn-secondary" data-aud-csv>Exportar CSV</button></div>`
    +(linhas||'<div class="provider-order-empty">Sem eventos de auditoria.</div>')}
function csv(){if(!d)return;const c=v=>'"'+String(v??"").replace(/"/g,'""')+'"',l=[["data","acao","empresa","utilizador"].join(",")].concat(d.auditoria.map(a=>[a.created_at,a.acao,nomeEmpresa(a.empresa_id),nomeUser(a.user_id)].map(c).join(",")));
  const a=document.createElement("a");a.href=URL.createObjectURL(new Blob(["﻿"+l.join("\n")],{type:"text/csv"}));a.download="auditoria-elolog.csv";a.click();setTimeout(()=>URL.revokeObjectURL(a.href),1e3)}
document.addEventListener("click",e=>{if(e.target.closest("[data-aud-csv]"))csv()});

async function atualizar(forcar){if(!ativo())return;await ler(forcar);ligarAcessos();
  const pag=document.querySelector(".page.active")?.id;if(/^admin(Access|Security)$/.test(pag||"")&&typeof renderAdminPlatformPages==="function")try{renderAdminPlatformPages()}catch(_){}}
function ligar(){ligarAcessos();const r=window.renderAdminPlatformPages;if(typeof r==="function"&&!r.__acc){const n=function(){const x=r.apply(this,arguments);if(ativo()&&d)desenharSeguranca();return x};n.__acc=1;window.renderAdminPlatformPages=n}
  const sp=window.showAdminPage;if(typeof sp==="function"&&!sp.__acc){const n=function(pg){const x=sp.apply(this,arguments);if(/^admin(Access|Security)$/.test(pg||""))atualizar(true);return x};n.__acc=1;window.showAdminPage=n}}
ligar();window.addEventListener("load",()=>{ligar();setTimeout(()=>atualizar(true),2500)});
window.elologAdminAcessos={ler,atualizar};
})();
