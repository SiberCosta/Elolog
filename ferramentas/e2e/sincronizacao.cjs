/* Elolog — teste da sincronização (motor comum/sincronizador.js + comum/sinc-encomendas.js), com um Supabase simulado no navegador.
   Cenários: ligação Realtime com filtro, sucesso (Optimistic UI), erro do servidor (rollback), falha de rede (fica pendente e repete),
   conflito (outra pessoa mudou a mesma encomenda), queda do Realtime (polling incremental) e regresso, pendente não sobrescrito, canal «zumbi».
   Uso: servir a raiz (python3 -m http.server 8772) e  BASE=http://127.0.0.1:8772 node ferramentas/e2e/sincronizacao.cjs
   (CHROME=/usr/bin/google-chrome para usar o Chrome do sistema). Nunca toca no servidor real. */
"use strict";
const { chromium } = require("playwright");
const BASE = (process.env.BASE || "http://127.0.0.1:8772").replace(/\/$/, "") + "/app/area-cliente.html";
const EMP={id:"DEMO-PRV-001",type:"prestador",name:"Transatlântico Demo, Lda.",tradeName:"Transatlântico Demo",nif:"509999990",status:"Ativo",validationStatus:"approved",plan:"Profissional"};
const U={email:"admin@transatlantico.demo",role:"prestador",name:"Marta Ferreira",providerFunction:"admin",providerCompany:EMP,authenticatedBy:"local-demo"};
const ok=[],falhas=[];const verif=(n,c,d)=>(c?ok:falhas).push(n+(c?"":" → "+JSON.stringify(d)));
(async()=>{const nav=await chromium.launch(process.env.CHROME?{executablePath:process.env.CHROME}:{});const ctx=await nav.newContext({viewport:{width:1280,height:900},serviceWorkers:"block"});const pg=await ctx.newPage();const erros=[];
pg.on("pageerror",e=>erros.push("JS: "+e.message));pg.on("console",m=>{if(/Sincroniza/.test(m.text()))erros.push("consola: "+m.text())});
await pg.goto(BASE+"?demo=1",{waitUntil:"load"});await pg.waitForTimeout(600);
await pg.evaluate(u=>{sessionStorage.setItem("elolog_demo","1");sessionStorage.setItem("th_user",JSON.stringify(u));localStorage.setItem("elolog_cookie_consent","1")},U);
await pg.goto(BASE+"?acesso=prestador",{waitUntil:"load"});await pg.waitForTimeout(1500);
await pg.evaluate(async()=>{currentUser.providerCompany.server=true;
  let t=Date.parse("2026-12-19T10:00:00Z");const agora=()=>new Date(t+=1000).toISOString();window.__agora=agora;
  const db=window.__db=[["ELO_DEMO-000005","expedicao"],["ELO_DEMO-000006","em_transito"],["ELO_DEMO-000007","destino"]].map(([c,e],i)=>({id:"u"+i,codigo:c,estado:e,suspensa:false,empresa_id:"E",cliente_nome:"Cliente X",origem:"Lisboa",destino:"São Tomé",preco_total:0,moeda:"EUR",created_at:"2026-12-16T00:00:00Z",updated_at:agora()}));
  window.__canais=[];window.__rpc={modo:"ok",atraso:300,erro:null};
  function q(tabela){const f=[];let lim=1e9;const b={select(){return b},eq(c,v){f.push(r=>String(r[c])===String(v));return b},gt(c,v){f.push(r=>r[c]>v);return b},in(c,v){f.push(r=>v.includes(r[c]));return b},
    order(){return b},limit(n){lim=n;return b},not(){return b},or(){return b},ilike(){return b},
    then(ok,ko){const rows=tabela==="encomendas"?db.filter(r=>f.every(x=>x(r))).slice(0,lim).map(r=>({...r})):[];return Promise.resolve({data:rows,error:null}).then(ok,ko)},
    maybeSingle(){const r=tabela==="encomendas"?db.find(r=>f.every(x=>x(r))):null;return Promise.resolve({data:r?{...r}:null,error:null})}};return b}
  const emitir=r=>window.__canais.filter(c=>c.vivo).forEach(c=>c.h.forEach(h=>{if(h.cfg.event==="UPDATE"||h.cfg.event==="*")h.fn({eventType:"UPDATE",new:{...r}})}));window.__emitir=emitir;
  const sb={from:q,channel(n,cfg){const c={n,cfg,h:[],vivo:true,on(t,cfg,fn){c.h.push({cfg,fn});return c},subscribe(cb){c.cb=cb;setTimeout(()=>cb("SUBSCRIBED"),20);return c}};window.__canais.push(c);return c},
    removeChannel:async c=>{c.vivo=false},
    rpc:async(nome,a)=>{await new Promise(r=>setTimeout(r,window.__rpc.atraso));const m=window.__rpc.modo;
      if(m==="rede"){window.__rpc.modo="ok";throw new TypeError("Failed to fetch")}
      if(m==="erro")return{data:null,error:{message:window.__rpc.erro,code:"P0001"}};
      if(nome==="avancar_encomenda"){const r=db.find(x=>x.id===a.p_encomenda);if(r.estado!==window.__rpc.de&&window.__rpc.de)return{data:null,error:{message:"Transição não permitida.",code:"P0001"}};r.estado=a.p_para;r.updated_at=agora();if(window.__rpc.emitir)emitir(r);return{data:{...r},error:null}}
      if(window.__chat&&nome.startsWith("chat_")){window.__chat.chamadas.push(nome);return{data:window.__chat.dados[nome]??null,error:null}}
      return{data:null,error:null}},realtime:{setAuth:async()=>{window.__setAuth=(window.__setAuth||0)+1}},auth:{getSession:async()=>({data:{session:null}}),getUser:async()=>({data:{user:window.__chat?{id:"U1"}:null}})}};
  window.ELOLogServidor=Object.assign(window.ELOLogServidor||{},{ativo:()=>true,cliente:async()=>sb});
  Object.assign(window.elologProducao,{online:()=>true,sb:async()=>sb,minhaEmpresa:async()=>({empresa_id:"E"})});
  window.__avisos=[];const sp=window.showPlatformNotice;window.showPlatformNotice=(t,k)=>{window.__avisos.push([k,t]);try{sp?.(t,k)}catch(_){}};
  await elologSincronizarEncomendas.sincronizar();await elologSinc.iniciar();await new Promise(r=>setTimeout(r,200))});
const est=()=>pg.evaluate(()=>({sinc:elologSinc.estado(),ops:Object.fromEntries(operations.filter(o=>o.servidor?.id).map(o=>[o.id,[o.estadoServidor,!!o.pendingMutation,o.conflito?.estado||null]])),canais:__canais.length}));
let e=await est();verif("liga ao Realtime (SUBSCRIBED) sem polling",e.sinc.canal==="SUBSCRIBED"&&!e.sinc.polling,e);
verif("filtro id=in.(…) das encomendas da empresa",/^id=in\.\(.*u0.*\)$/.test(e.sinc.fontes[0]?.filtro||""),e.sinc.fontes);
// 1) sucesso
let r=await pg.evaluate(async()=>{__rpc.modo="ok";__rpc.de="expedicao";const f={encomenda:{id:"u0",codigo:"ELO_DEMO-000005",estado:"expedicao"}};
  const p=elologFichaDados.avancar(f,"em_transito","",null,null);await new Promise(r=>setTimeout(r,80));const o=operations.find(o=>o.id==="ELO_DEMO-000005");
  showProviderPage("providerTransito");renderProviderExtendedPages("providerTransito");const badge=document.querySelector("#providerTransitoList")?.textContent.includes("A sincronizar");
  const antes=[o.status,o.pendingMutation,badge];await p;await new Promise(r=>setTimeout(r,120));return{antes,depois:[o.status,o.pendingMutation,__db[0].estado]}});
verif("sucesso: UI muda já, com pendingMutation e «A sincronizar…»",r.antes[0]==="Em trânsito"&&r.antes[1]===true&&r.antes[2]===true,r);
verif("sucesso: confirmado pelo servidor, pendingMutation=false",r.depois[0]==="Em trânsito"&&r.depois[1]===false&&r.depois[2]==="em_transito",r);
// 2) erro do servidor → rollback
r=await pg.evaluate(async()=>{__rpc.modo="erro";__rpc.erro="Não é possível avançar. Complete: processamento no destino concluído.";const f={encomenda:{id:"u2",codigo:"ELO_DEMO-000007",estado:"destino"}};
  let erro="";try{await elologFichaDados.avancar(f,"disponivel","",null,null)}catch(x){erro=x.message}const o=operations.find(o=>o.id==="ELO_DEMO-000007");__rpc.modo="ok";
  return{erro,status:o.status,pend:o.pendingMutation,aviso:__avisos.slice(-1)[0]}});
verif("erro: volta à etapa anterior e mostra a mensagem",r.status==="No destino"&&!r.pend&&/Complete/.test(r.erro)&&/voltou/.test(r.aviso?.[1]||""),r);
// 3) falha de rede → fica pendente, repete e confirma
r=await pg.evaluate(async()=>{__rpc.modo="rede";__rpc.de="em_transito";__rpc.atraso=50;const f={encomenda:{id:"u1",codigo:"ELO_DEMO-000006",estado:"em_transito"}};
  const res=await elologFichaDados.avancar(f,"destino","",null,null);const o=operations.find(o=>o.id==="ELO_DEMO-000006");const durante=[o.status,o.pendingMutation,!!res?.pendente];
  await new Promise(r=>setTimeout(r,2600));return{durante,depois:[o.status,o.pendingMutation,__db[1].estado]}});
verif("rede: alteração otimista fica visível e pendente",r.durante[0]==="No destino"&&r.durante[1]===true&&r.durante[2],r);
verif("rede: repete sozinho e confirma no servidor",r.depois[1]===false&&r.depois[2]==="destino",r);
// 4) conflito
r=await pg.evaluate(async()=>{__rpc.modo="ok";__rpc.atraso=800;__rpc.de="em_transito";const f={encomenda:{id:"u0",codigo:"ELO_DEMO-000005",estado:"em_transito"}};
  const p=elologFichaDados.avancar(f,"destino","",null,null).catch(x=>x.message);await new Promise(r=>setTimeout(r,100));
  const d=__db[0];d.estado="cancelada";d.updated_at=__agora();__emitir(d);await new Promise(r=>setTimeout(r,50));const o=operations.find(o=>o.id==="ELO_DEMO-000005");
  const durante=[o.status,o.pendingMutation,o.conflito?.estado,__avisos.slice(-1)[0]?.[1]];const fim=await p;await new Promise(r=>setTimeout(r,100));
  return{durante,fim,depois:[o.estadoServidor,o.pendingMutation]}});
verif("conflito: evento de outra pessoa não sobrescreve a alteração pendente",r.durante[0]==="No destino"&&r.durante[1]===true&&r.durante[2]==="cancelada"&&/outra pessoa/.test(r.durante[3]||""),r);
verif("conflito: servidor recusa e fica a etapa gravada pela outra pessoa",r.depois[0]==="cancelada"&&r.depois[1]===false,r);
// 5) queda do Realtime → polling incremental → volta
r=await pg.evaluate(async()=>{__rpc.atraso=50;const c=__canais.filter(x=>/^elolog-sinc/.test(x.n)).pop();c.cb("CHANNEL_ERROR");await new Promise(r=>setTimeout(r,50));const caiu=elologSinc.estado();
  const d=__db[2];d.estado="disponivel";d.updated_at=__agora();await new Promise(r=>setTimeout(r,5500));const o=operations.find(o=>o.id==="ELO_DEMO-000007");
  const pelaSondagem=o.estadoServidor;c.cb("SUBSCRIBED");await new Promise(r=>setTimeout(r,100));return{caiu,pelaSondagem,voltou:elologSinc.estado()}});
verif("queda: CHANNEL_ERROR liga o polling",r.caiu.canal==="CHANNEL_ERROR"&&r.caiu.polling,r.caiu);
verif("queda: polling incremental traz a mudança",r.pelaSondagem==="disponivel",r);
verif("volta: SUBSCRIBED desliga o polling",r.voltou.canal==="SUBSCRIBED"&&!r.voltou.polling,r.voltou);
// 6) polling não sobrescreve pendente
r=await pg.evaluate(async()=>{const o=operations.find(o=>o.id==="ELO_DEMO-000007");o.pendingMutation=true;o.pendingTo="entregue";o.pendingFrom="disponivel";o.estadoServidor="entregue";
  const d=__db[2];d.updated_at=__agora();elologSinc._teste.receber("encomendas",{...d});const s=o.estadoServidor;o.pendingMutation=false;return s});
verif("pendente: linha antiga do servidor não sobrescreve",r==="entregue",r);
// 7) canal zumbi
r=await pg.evaluate(async()=>{const antes=__canais.filter(x=>/^elolog-sinc/.test(x.n)).length;elologSinc._teste.envelhecer();await new Promise(r=>setTimeout(r,5600));return{antes,depois:__canais.filter(x=>/^elolog-sinc/.test(x.n)).length,estado:elologSinc.estado().canal}});
verif("zumbi: 90 s sem mensagens → volta a subscrever",r.depois>r.antes&&r.estado==="SUBSCRIBED",r);
// 8) fase 2: fontes do financeiro, proposta otimista, pagamento em tempo real
r=await pg.evaluate(async()=>{const fontes=elologSinc.estado().fontes.map(f=>f.nome);const p={id:"pr1"};const vistos=[];const des=()=>vistos.push(p.__pendente||"-");
  let lib;const espera=new Promise(r=>lib=r);const prom=elologSincFinanceiro.decidirProposta(p,true,async()=>{await espera;return{codigo:"ELO-X"}},des);
  await new Promise(r=>setTimeout(r,30));const durante=p.__pendente;lib();const res=await prom;const depois=elologSinc.pendente("propostas","pr1");
  const q={id:"pr2"};let erro="";try{await elologSincFinanceiro.decidirProposta(q,false,async()=>{throw Object.assign(new Error("Proposta já expirou."),{code:"P0001"})},()=>{})}catch(x){erro=x.message}
  let mud=null;const h=e=>{mud=e.detail};window.addEventListener("elolog:mudanca",h);__canais.filter(c=>/^elolog-sinc/.test(c.n)&&c.vivo).pop().h.filter(x=>x.cfg.table==="pagamentos"&&x.cfg.event==="INSERT").forEach(x=>x.fn({eventType:"INSERT",new:{id:"pg1",estado:"pago",updated_at:__agora()}}));
  await new Promise(r=>setTimeout(r,400));window.removeEventListener("elolog:mudanca",h);
  return{fontes,durante,res,depois,reverteu:q.__pendente===undefined,erro,mud}});
verif("fase 2: fontes simulações, propostas e pagamentos no mesmo canal",["encomendas","simulacoes","propostas","pagamentos"].every(n=>r.fontes.includes(n)),r.fontes);
verif("fase 2: aceitar proposta é otimista e confirma",r.durante==="aceite"&&r.res?.codigo==="ELO-X"&&!r.depois,r);
verif("fase 2: recusa com erro do servidor volta atrás",r.reverteu&&/expirou/.test(r.erro),r);
verif("fase 2: pagamento novo no servidor atualiza os ecrãs",Array.isArray(r.mud?.tabelas)&&r.mud.tabelas.includes("pagamentos"),r.mud);
// 9) fase 3: comunicação
r=await pg.evaluate(async()=>{const fontes=elologSinc.estado().fontes.map(f=>f.nome);
  let mud=null;const h=e=>{mud=e.detail};window.addEventListener("elolog:mudanca",h);
  __canais.filter(c=>/^elolog-sinc/.test(c.n)&&c.vivo).pop().h.filter(x=>x.cfg.table==="ticket_mensagens").forEach(x=>x.fn({eventType:"INSERT",new:{id:"m1",ticket_id:"t1",created_at:__agora()}}));
  await new Promise(r=>setTimeout(r,400));window.removeEventListener("elolog:mudanca",h);
  /* marcar como lida sem rede: fica por gravar e repete */
  const sb=await ELOLogServidor.cliente();const orig=sb.from;let chamadas=0,falhar=true;
  sb.from=t=>t!=="notificacoes"?orig(t):{update:()=>({in:async()=>{chamadas++;if(falhar)throw new TypeError("Failed to fetch");return{error:null}}})};
  await elologSincComunicacao.marcarLidas(["n1","n2"]);const pendentes=elologSincComunicacao.porGravar().length;falhar=false;
  await new Promise(r=>setTimeout(r,5300));const depois=elologSincComunicacao.porGravar().length;sb.from=orig;
  return{fontes,mud,pendentes,depois,chamadas}});
verif("fase 3: fontes notificações, apoio, notas e histórico",["notificacoes","tickets","ticket_mensagens","encomenda_historico"].every(n=>r.fontes.includes(n)),r.fontes);
verif("fase 3: mensagem nova de apoio atualiza os ecrãs",Array.isArray(r.mud?.tabelas)&&r.mud.tabelas.includes("ticket_mensagens"),r.mud);
verif("fase 3: lidas sem rede ficam por gravar e gravam quando a rede volta",r.pendentes===2&&r.depois===0&&r.chamadas===2,r);
// 10) fase 4: terreno, armazém, manifestos; canal genérico desligado
r=await pg.evaluate(async()=>{const fontes=elologSinc.estado().fontes.map(f=>f.nome);
  let mud=null;const h=e=>{mud=e.detail};window.addEventListener("elolog:mudanca",h);
  __canais.filter(c=>/^elolog-sinc/.test(c.n)&&c.vivo).pop().h.filter(x=>x.cfg.table==="trabalhos_terreno"&&x.cfg.event==="UPDATE").forEach(x=>x.fn({eventType:"UPDATE",new:{id:"tt1",estado:"concluida",updated_at:__agora()}}));
  await new Promise(r=>setTimeout(r,400));window.removeEventListener("elolog:mudanca",h);
  const generico=__canais.filter(c=>/^elolog-vivo/.test(c.n)&&c.vivo).length;
  return{fontes,mud,generico,chip:document.getElementById("dadosFrescos")?.textContent||""}});
verif("fase 4: fontes terreno, armazém, manifestos e encomendas diretas",["trabalhos_terreno","recibos_armazem","manifestos","encomendas_diretas"].every(n=>r.fontes.includes(n)),r.fontes);
verif("fase 4: serviço de terreno alterado atualiza os ecrãs",Array.isArray(r.mud?.tabelas)&&r.mud.tabelas.includes("trabalhos_terreno"),r.mud);
verif("fase 4: o canal genérico antigo não abre com o motor",r.generico===0,r);
// 11) chat interno: canal privado «chat:<id>», aviso relê a conversa aberta e o contador, relógios abrandam
r=await pg.evaluate(async()=>{__rpc.atraso=0;currentUser.authenticatedBy="servidor";
  window.__chat={chamadas:[],dados:{chat_contactos:[{user_id:"d1",nome:"Rui Armazém",papel:"armazem",organizacao:"Transatlântico Demo",por_ler:0}],chat_grupos:[],chat_conversa:[{id:"m1",de:"d1",texto:"Olá",created_at:new Date().toISOString()}],chat_por_ler:0}};
  await elologSincChat.ligar();await new Promise(r=>setTimeout(r,100));
  const c=__canais.filter(x=>/^chat:/.test(x.n)&&x.vivo).pop();
  const ligado=elologSincChat.ligado(),rt=elologChat.emTempoReal();
  await elologChat.abrir();document.querySelector('[data-ch="p:d1"]')?.click();await new Promise(r=>setTimeout(r,300));
  __chat.chamadas.length=0;__chat.dados.chat_conversa=[...__chat.dados.chat_conversa,{id:"m2",de:"d1",texto:"Chegou a carga",created_at:new Date().toISOString()}];__chat.dados.chat_por_ler=1;
  c?.h.filter(x=>x.cfg.event==="chat").forEach(x=>x.fn({payload:{conversa:"p:d1"}}));await new Promise(r=>setTimeout(r,500));
  const depois=[...__chat.chamadas],texto=document.querySelector(".ch-msgs")?.textContent||"";
  c?.cb("CHANNEL_ERROR");const caiu=elologChat.emTempoReal();
  elologSincChat.desligar();document.querySelector("#pmJanela [data-fechar], #pmJanela .pm-fechar")?.click();currentUser.authenticatedBy="local-demo";window.__chat=null;
  return{nome:c?.n,priv:c?.cfg?.config?.private,setAuth:window.__setAuth||0,ligado,rt,depois,texto,caiu}});
verif("chat: canal privado chat:<id> com o token da sessão",r.nome==="chat:U1"&&r.priv===true&&r.setAuth>0&&r.ligado&&r.rt,r);
verif("chat: aviso relê a conversa aberta e o contador (sem ler a tabela)",r.depois.includes("chat_conversa")&&r.depois.includes("chat_por_ler")&&/Chegou a carga/.test(r.texto),r);
verif("chat: canal em baixo volta às releituras rápidas",r.caiu===false,r);
console.log(ok.map(x=>"OK    "+x).join("\n"));console.log(falhas.map(x=>"FALHA "+x).join("\n"));console.log("erros:",erros);
console.log(`\n${ok.length} OK, ${falhas.length} falhas`);await nav.close();process.exit(falhas.length?1:0)})();
