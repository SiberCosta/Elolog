/* Elolog — conteúdo do site gerido pela administração (v169, migração 00202; faixa a correr v170, 00203; cores e calendário v171, 00204; fundo e classificações v172, 00205).
   Lê site_conteudo (função pública: só dados que podem ser públicos) e mostra, se houver: aviso no topo, «Próximas saídas»,
   «Prestadores verificados» e «Novidades». Secção sem conteúdo não aparece. Sem servidor, nada muda na página. */
(function(){"use strict";
const esc=v=>String(v??"").replace(/[&<>"']/g,c=>({"&":"&amp;","<":"&lt;",">":"&gt;",'"':"&quot;","'":"&#39;"})[c]);
const data=v=>{const d=new Date(String(v||"").length===10?v+"T12:00":v);return isNaN(d)?null:d};
const curta=v=>{const d=data(v);return d?d.toLocaleDateString("pt-PT",{day:"numeric",month:"short"}).replace(".",""):""};
const longa=v=>{const d=data(v);return d?d.toLocaleDateString("pt-PT",{day:"numeric",month:"long",year:"numeric"}):""};
const ESTADO={aberta:"Aberta a carga",lotada:"Lotada",atrasada:"Atrasada",planeada:"Prevista"};
const iniciais=n=>String(n||"?").split(/\s+/).filter(w=>w.length>2||/^[A-Z]/.test(w)).slice(0,2).map(w=>w[0]).join("").toUpperCase()||"E";
const claro=hex=>{const m=/^#?([0-9a-f]{6})$/i.exec(hex||"");if(!m)return true;const n=parseInt(m[1],16);return(.299*(n>>16)+.587*(n>>8&255)+.114*(n&255))>160};
const fundo=f=>/^#[0-9a-f]{6}$/i.test(f||"")?` style="--sc-fundo:${f};--sc-texto:${claro(f)?"#13293D":"#fff"}"`:"";
const NIVEL={recomendado:"Recomendado Elolog",ouro:"Ouro",prata:"Prata",bronze:"Bronze"};
const seguro=l=>/^(https:\/\/(www\.)?elolog\.pt(\/|$)|\/([^\/\\]|$)|#|\.\.\/)/.test(String(l||""));
async function pedir(){const c=window.ELOLOG_SERVIDOR||{},url=String(c.supabaseUrl||"").replace(/\/$/,""),k=c.supabaseAnonKey||"";
  if(!/^https:\/\//.test(url)||k.length<20)return null;
  const r=await fetch(url+"/rest/v1/rpc/site_conteudo",{method:"POST",headers:{"Content-Type":"application/json",apikey:k,Authorization:"Bearer "+k},body:"{}"});
  if(!r.ok)throw new Error("servidor");return r.json()}
const secao=(id,eyebrow,titulo,corpo,extra="")=>`<section id="${id}" class="sc-secao"><div class="section-shell"><header class="sc-cab"><span class="sc-eyebrow">${eyebrow}</span><h2>${titulo}</h2>${extra}</header>${corpo}</div></section>`;
function saidas(l){if(!l?.length)return"";
  return secao("saidas","Calendário","Próximas saídas",`<div class="sc-saidas">${l.map(s=>`<article class="sc-saida"><div class="sc-data"><b>${esc(curta(s.partida))}</b><small>partida</small></div>
    <div class="sc-saida-corpo"><strong>${esc(s.origem)} → ${esc(s.destino)}</strong><span>${esc([s.navio,s.viagem,s.prestador].filter(Boolean).join(" · "))}</span>
    <small>${s.fecho_carga?`Fecho de carga a ${esc(longa(s.fecho_carga))}`:""}${s.chegada?`${s.fecho_carga?" · ":""}Chegada prevista a ${esc(longa(s.chegada))}`:""}</small>
    <div class="sc-tags">${s.estado&&ESTADO[s.estado]?`<i class="sc-tag ${s.estado}">${ESTADO[s.estado]}</i>`:""}${s.grupagem?'<i class="sc-tag">Grupagem</i>':""}${s.viaturas?'<i class="sc-tag">Aceita viaturas</i>':""}</div></div></article>`).join("")}</div>
    <p class="sc-pe"><a class="sc-botao" href="simulador.html">Simular envio nesta rota</a></p>`,'<p>Datas publicadas pelos prestadores verificados. Podem mudar: a data certa fica na sua encomenda.</p>')}
function prestadores(l){if(!l?.length)return"";
  return secao("prestadores-verificados","Rede Elolog","Prestadores verificados",`<div class="sc-prest">${l.map(p=>`<article class="sc-cartao"><span class="sc-avatar${p.logo&&IMG.test(p.logo)?" com-logo":""}" aria-hidden="true">${p.logo&&IMG.test(p.logo)?`<img src="${esc(p.logo)}" alt="">`:esc(iniciais(p.nome))}</span>
    <div>${p.nivel&&NIVEL[p.nivel]?`<span class="sc-nivel ${esc(p.nivel)}">${NIVEL[p.nivel]}</span>`:""}<strong>${esc(p.nome)}</strong>${p.avaliacoes>0?`<span class="sc-aval" aria-label="${p.media} de 5, ${p.avaliacoes} avaliações"><i>${"★".repeat(Math.floor(p.media+.25))}${"☆".repeat(5-Math.floor(p.media+.25))}</i> ${Number(p.media).toLocaleString("pt-PT",{minimumFractionDigits:1})} · ${p.avaliacoes} ${p.avaliacoes===1?"avaliação":"avaliações"}</span>`:""}<small>${esc([p.cidade,p.pais].filter(Boolean).join(", "))}</small>${p.texto?`<p>${esc(p.texto)}</p>`:""}
    ${p.saidas>0?`<span class="sc-tag">${p.saidas} ${p.saidas===1?"saída prevista":"saídas previstas"}</span>`:""}</div></article>`).join("")}</div>`,'<p>Empresas aprovadas pela Elolog, com documentos verificados. Peça preço a todas de uma vez no simulador.</p>')}
/* v173: novidades em cartões — quem publica, há quanto tempo, título na cor escolhida.
   v198 (Siber, 18/12): cada novidade num cartão escuro (verde por omissão, ou o fundo escolhido), com selo de verificado,
   etiqueta no canto, linha a separar o título, assinatura e botão «Saber mais». O selo só aparece na Equipa Elolog e nos
   prestadores aprovados (os que site_conteudo devolve em «prestadores»). */
const ha=v=>{const d=data(v);if(!d)return"";const dias=Math.floor((Date.now()-d)/864e5);return dias<=0?"Hoje":dias===1?"Ontem":dias<7?`Há ${dias} dias`:dias<14?"Há uma semana":dias<60?`Há ${Math.floor(dias/7)} semanas`:curta(v)};
const svg=(d,w=22)=>`<svg viewBox="0 0 24 24" width="${w}" height="${w}" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">${d}</svg>`;
const ICONE={saida:svg('<path d="M3 17l2 3h14l2-3"/><path d="M5 17V11h14v6M12 4v7M8 11V7h8v4"/>'),
  prestador:svg('<circle cx="9" cy="8" r="3.5"/><path d="M2.5 20c.8-3.6 3.4-5.5 6.5-5.5s5.7 1.9 6.5 5.5M17 8v6M14 11h6"/>'),
  novidade:svg('<path d="M14.7 6.3a4 4 0 0 0-5.4 5.2L3 17.8V21h3.2l6.3-6.3a4 4 0 0 0 5.2-5.4l-2.5 2.5-2.3-.7-.7-2.3z"/>')+svg('<path d="M4 20L20 4M7 17l2 2M10 14l2 2M13 11l2 2M16 8l2 2M18 15l.6 1.4L20 17l-1.4.6L18 19l-.6-1.4L16 17l1.4-.6z"/>')};
const SELO='<svg class="sc-nov-selo" viewBox="0 0 24 24" width="20" height="20" role="img" aria-label="Verificado pela Elolog"><path fill="currentColor" d="M12 1.5l2.6 1.9 3.2-.1 1 3 2.6 1.9-1 3 1 3-2.6 1.9-1 3-3.2-.1L12 22.5l-2.6-1.9-3.2.1-1-3L2.6 15.8l1-3-1-3 2.6-1.9 1-3 3.2.1z"/><path d="M8 12.3l2.6 2.6L16.2 9.4" fill="none" stroke="#fff" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"/></svg>';
const RELOGIO=svg('<circle cx="12" cy="12" r="9"/><path d="M12 7v5l3 2"/>',15);
const ETIQUETA={saida:"Nova saída",prestador:"Novo parceiro",novidade:"Novidade"};
/* N-05: só imagens do armazenamento «site-publico» do projeto da ELOLog, sem «..» (como a regra da base de dados, 20261218600000) */
const IMG=/^https:\/\/wcggcpdiswbzrdpwgdpb\.supabase\.co\/storage\/v1\/object\/public\/site-publico\/(?!.*\.\.)/;
/* fase 5: o selo compara pelo id do prestador (o servidor só devolve empresa_id de prestadores aprovados); o nome fica de recurso */
function feed(l,prest){if(!l?.length)return"";const pr=f=>(prest||[]).find(p=>f.empresa_id?p.id===f.empresa_id:p.nome===f.prestador);
  return secao("novidades","Novidades","O que se passa na Elolog",`<div class="sc-novs">${l.map(f=>{const t=ETIQUETA[f.tipo]?f.tipo:"novidade",p=f.prestador&&pr(f),lg=p?.logo&&IMG.test(p.logo)?p.logo:"";
    const quem=f.prestador||"Equipa Elolog",verificado=!f.prestador||!!f.empresa_id||!!p;
    const avatar=lg?`<img src="${esc(lg)}" alt="">`:`<b>${esc(f.prestador?iniciais(f.prestador):"E")}</b>`;
    const mais=f.ligacao&&seguro(f.ligacao)?[f.ligacao,"Saber mais"]:t==="saida"?["simulador.html","Pedir preço"]:t==="prestador"?["#prestadores-verificados","Conhecer"]:null;
    return`<article class="sc-nov sc-nov-${t}${f.cor?" sc-c-"+esc(f.cor):""}${f.fundo?" sc-com-fundo":""}${f.previa?" sc-nov-previa":""}"${fundo(f.fundo)}${f.id?` data-pub="${esc(f.id)}"`:""}>
      ${f.imagem&&IMG.test(f.imagem)?`<img class="sc-nov-img" src="${esc(f.imagem)}" alt="" loading="lazy">`:""}
      <header><span class="sc-nov-avatar${lg?" com-logo":""}" aria-hidden="true">${avatar}</span><span class="sc-nov-quem"><strong>${esc(quem)}${verificado?SELO:""}</strong><time datetime="${esc(String(f.data||""))}">${RELOGIO}${esc(ha(f.data))}</time></span>
      <span class="sc-nov-etiqueta"><i aria-hidden="true"></i>${ETIQUETA[t]}</span></header>
      <h3${/^#[0-9a-f]{6}$/i.test(f.cor_titulo||"")?` style="color:${f.cor_titulo}"`:""}>${esc(f.titulo)}</h3>${f.texto?`<p>${esc(f.texto)}</p>`:""}<small class="sc-nov-assina">— ${esc(quem)}</small>
      <footer>${mais?`<a class="sc-nov-mais" href="${esc(mais[0])}">${mais[1]} <span aria-hidden="true">→</span></a>`:"<span></span>"}<span class="sc-nov-ic">${ICONE[t]}</span></footer></article>`}).join("")}</div>`,
    '<p>Novas rotas, barcos a sair e parceiros que se juntam à rede, contados por quem trabalha com eles.</p>')}
function avisos(l){if(!l?.length)return"";
  return`<div class="sc-aviso sc-c-${esc(l[0].cor||"amarelo")}${l[0].fundo?" sc-com-fundo":""}"${fundo(l[0].fundo)} role="${l[0].cor==="vermelho"?"alert":"status"}"><button type="button" class="sc-fechar" aria-label="Fechar aviso">×</button>${l.map(a=>`<p><strong${/^#[0-9a-f]{6}$/i.test(a.cor_titulo||"")?` style="color:${a.cor_titulo}"`:""}>${esc(a.titulo)}</strong>${a.texto?` ${esc(a.texto)}`:""}${a.ligacao&&seguro(a.ligacao)?` <a href="${esc(a.ligacao)}">Saber mais</a>`:""}</p>`).join("")}</div>`}
function faixa(c){if(c.faixa===false)return"";const it=[];
  (c.avisos||[]).forEach(a=>it.push([a.cor==="vermelho"?"Alerta":"Aviso",a.titulo+(a.texto?" — "+a.texto:""),a.ligacao,a.cor||"amarelo",a.fundo]));
  (c.saidas||[]).forEach(x=>it.push(["Saída",`${x.origem} → ${x.destino} · parte a ${longa(x.partida)}${x.fecho_carga?` · fecho de carga a ${curta(x.fecho_carga)}`:""}${x.prestador?` · ${x.prestador}`:""}`,"#saidas"]));
  (c.feed||[]).filter(f=>f.tipo!=="saida").forEach(f=>it.push(["Novidade",f.titulo,f.ligacao||"#novidades",f.cor,f.fundo]));
  if(!it.length)return"";const li=it.map(([e,t,l,cor,fd])=>`<li class="${cor?"sc-c-"+esc(cor):""}${fd?" sc-com-fundo":""}"${fundo(fd)}><i>${esc(e)}</i>${l&&seguro(l)?`<a href="${esc(l)}">${esc(t)}</a>`:`<span>${esc(t)}</span>`}</li>`).join("");
  const alerta=(c.avisos||[]).some(a=>a.cor==="vermelho");
  return`<div class="sc-faixa${alerta?" alerta":""}" role="region" aria-label="Informação Elolog"><div class="sc-faixa-trilho" style="--sc-dur:${Math.max(20,it.length*9)}s"><ul>${li}</ul><ul aria-hidden="true">${li.replace(/<a /g,'<a tabindex="-1" ')}</ul></div></div>`}
function colocarFaixa(fx){document.body.insertAdjacentHTML("afterbegin",fx);const f=document.querySelector(".sc-faixa"),nav=document.querySelector(".navbar");
  const acerta=()=>{const h=f.offsetHeight;f.classList.add("fixa");if(nav)nav.style.top=h+"px";document.body.style.paddingTop=h+"px"};
  /* v183: com poucos avisos a faixa ficava mais curta que o ecrã; repete os avisos até cobrir a largura toda e mantém a velocidade */
  const tr=f.querySelector(".sc-faixa-trilho"),[u1,u2]=tr.querySelectorAll("ul"),base=u1.innerHTML,copia=base.replace(/<li /g,'<li aria-hidden="true" ').replace(/<a /g,'<a tabindex="-1" ');
  const encher=()=>{u1.innerHTML=base;let n=0;while(u1.scrollWidth<innerWidth+40&&n++<30)u1.insertAdjacentHTML("beforeend",copia);
    u2.innerHTML=u1.innerHTML.replace(/<a (?!tabindex)/g,'<a tabindex="-1" ');tr.style.setProperty("--sc-dur",Math.max(15,Math.round(u1.scrollWidth/70))+"s")};
  encher();acerta();let t;addEventListener("resize",()=>{clearTimeout(t);t=setTimeout(()=>{encher();acerta()},150)},{passive:true})}
/* v171: calendário de saídas (liga-se em Site público → Saídas e calendário). Mês a mês; os dias com partida ficam marcados e mostram as saídas desse dia. */
const ymd=d=>`${d.getFullYear()}-${String(d.getMonth()+1).padStart(2,"0")}-${String(d.getDate()).padStart(2,"0")}`;
function calendario(c){const l=c.calendario||[];if(!c.calendario_ativo||!l.length)return"";
  return secao("calendario","Calendário","Calendário de saídas",'<div class="sc-cal" data-mes="0"></div><div class="sc-cal-dia" aria-live="polite"></div>','<p>Toque num dia marcado para ver as saídas. Datas indicadas pelos prestadores; a data certa fica na sua encomenda.</p>')}
function desenharCal(box,l,mes){const hoje=new Date(),base=new Date(hoje.getFullYear(),hoje.getMonth()+mes,1),porDia={};l.forEach(x=>(porDia[String(x.partida).slice(0,10)]??=[]).push(x));
  const ult=l.length?new Date(String(l[l.length-1].partida).slice(0,10)+"T12:00"):hoje,maxMes=(ult.getFullYear()-hoje.getFullYear())*12+ult.getMonth()-hoje.getMonth();
  const vazios=(base.getDay()+6)%7,dias=new Date(base.getFullYear(),base.getMonth()+1,0).getDate(),cel=[];for(let i=0;i<vazios;i++)cel.push("<span></span>");
  for(let d=1;d<=dias;d++){const k=ymd(new Date(base.getFullYear(),base.getMonth(),d)),n=porDia[k]?.length||0;
    cel.push(n?`<button type="button" class="tem" data-dia="${k}" aria-label="${d}: ${n} ${n===1?"saída":"saídas"}">${d}<i>${n}</i></button>`:`<span class="${k===ymd(hoje)?"hoje":""}">${d}</span>`)}
  box.dataset.mes=mes;box.innerHTML=`<div class="sc-cal-cab"><button type="button" data-mes-ir="-1" ${mes<=0?"disabled":""} aria-label="Mês anterior">‹</button><strong>${(t=>t[0].toUpperCase()+t.slice(1))(base.toLocaleDateString("pt-PT",{month:"long",year:"numeric"}))}</strong><button type="button" data-mes-ir="1" ${mes>=maxMes?"disabled":""} aria-label="Mês seguinte">›</button></div>
    <div class="sc-cal-sem">${["seg","ter","qua","qui","sex","sáb","dom"].map(x=>`<span>${x}</span>`).join("")}</div><div class="sc-cal-grelha">${cel.join("")}</div>`}
function ligarCal(c){const box=document.querySelector(".sc-cal");if(!box)return;const l=c.calendario||[],out=box.nextElementSibling;
  const prim=l[0]?new Date(String(l[0].partida).slice(0,10)+"T12:00"):new Date(),h=new Date();desenharCal(box,l,Math.max(0,(prim.getFullYear()-h.getFullYear())*12+prim.getMonth()-h.getMonth()));
  box.addEventListener("click",e=>{const ir=e.target.closest("[data-mes-ir]");if(ir)return desenharCal(box,l,+box.dataset.mes+ +ir.dataset.mesIr);
    const b=e.target.closest("[data-dia]");if(!b)return;box.querySelectorAll(".tem.on").forEach(x=>x.classList.remove("on"));b.classList.add("on");
    out.innerHTML=`<h3>${esc(longa(b.dataset.dia))}</h3><ul>${l.filter(x=>String(x.partida).slice(0,10)===b.dataset.dia).map(x=>`<li><strong>${esc(x.origem)} → ${esc(x.destino)}</strong><span>${esc([x.navio,x.prestador].filter(Boolean).join(" · "))}${x.fecho_carga?` · fecho de carga a ${esc(curta(x.fecho_carga))}`:""}</span></li>`).join("")}</ul><a class="sc-botao" href="simulador.html">Simular envio</a>`})}
/* fase 5: pré-visualização da administração. A consola guarda neste navegador o resultado de site_conteudo_previa (só a
   administração o consegue pedir ao servidor) e abre ?previa=<id>; quem não o tiver guardado vê o site normal. */
function previa(){const id=new URLSearchParams(location.search).get("previa");if(!/^[0-9a-f-]{36}$/i.test(id||""))return null;
  try{const p=JSON.parse(localStorage.getItem("elolog_previa")||"null");if(p&&p.id===id&&p.ate>Date.now()&&p.c&&p.c.previa===id)return p.c}catch(_){}return null}
function faixaPrevia(c){document.body.insertAdjacentHTML("beforeend",`<div class="sc-previa" role="status"><strong>Pré-visualização</strong> <span>Só a administração vê esta versão, neste navegador.${c.previa_tipo==="aviso"?" O aviso aparece no topo da página.":""}</span> <a href="inicio.html">Ver o site publicado</a></div>`);
  const el=document.querySelector(`[data-pub="${c.previa}"]`);if(el){el.classList.add("sc-nov-previa");setTimeout(()=>el.scrollIntoView({behavior:"smooth",block:"center"}),400)}}
async function mostrar(){let c=previa();const pv=!!c;if(!c){try{c=await pedir()}catch(_){return}}if(!c)return;window.elologSiteConteudo=c;
  const ref=document.getElementById("rastrear")||document.getElementById("contacto");if(!ref)return;
  const fx=faixa(c);if(fx)colocarFaixa(fx);
  const html=saidas(c.saidas)+calendario(c)+prestadores(c.prestadores)+feed(c.feed,c.prestadores);if(html){ref.insertAdjacentHTML("beforebegin",html);ligarCal(c)}
  const av=c.faixa===false?avisos(c.avisos):"";if(av){let fechado="";try{fechado=sessionStorage.getItem("elolog_aviso_fechado")||""}catch(_){}const chave=JSON.stringify(c.avisos).length+":"+(c.avisos[0]?.titulo||"");if(fechado!==chave){document.body.insertAdjacentHTML("beforeend",av);document.querySelector(".sc-aviso .sc-fechar")?.addEventListener("click",e=>{e.currentTarget.closest(".sc-aviso").remove();try{sessionStorage.setItem("elolog_aviso_fechado",chave)}catch(_){}})}}
  if(pv)faixaPrevia(c)}
if(document.readyState==="loading")document.addEventListener("DOMContentLoaded",mostrar);else mostrar();
})();
