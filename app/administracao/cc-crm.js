/* Elolog — Centro de Comando: «CRM — Recuperação de clientes» (migração 20261219200000).
   Simulações que o cliente deixou sem escolher prestador: indicadores do período, lista com pesquisa e filtros (EloUI.tabela)
   e ficha individual (EloUI.ficha) com propostas vistas, histórico de atividade e contactos, e as ações da equipa:
   email e WhatsApp manuais (abrem o programa de quem está a trabalhar; o contacto fica registado ao confirmar), registo de
   chamadas e contactos com resultado, responsável, motivo do abandono, próximo contacto e pausa da sequência automática.
   A sequência (30 min, 24 h, 48 h, 4 dias, 7 dias) é configurável só pelo papel admin. Papéis admin e operador da ELOLog;
   o servidor verifica tudo (crm_*). Em demonstração diz-o e não mostra números de exemplo. Só componentes que já existem:
   cc-contagens, cc-pr-nums, cc-pr-abas, cc-pr-lista, cc-dados, cc-pr-decisao, cc-campo, ds-etiqueta. */
(function(){"use strict";
const C=()=>window.elologCC,esc=v=>C().esc(v),msg=e=>window.ELOLogServidor?.mensagem?.(e)||e?.message||String(e);
const EST={abandonada:["Abandonada","aviso"],interessado:["Interessado","info"],contacto_pendente:["Contacto pendente","aviso"],em_negociacao:["Em negociação","info"],
  recuperada:["Recuperada","ok"],convertida:["Convertida","ok"],perdida:["Perdida","neutro"]};
const MANUAIS=["abandonada","interessado","contacto_pendente","em_negociacao","perdida"];
const MOTIVO={preco:"Preço",prazo:"Prazo",sem_prestador:"Sem prestador adequado",a_comparar:"Só estava a comparar",mais_tarde:"Vai decidir mais tarde",servico:"Dúvidas sobre o serviço",outro:"Outro"};
const CANAL={email:"Email",whatsapp:"WhatsApp",telefone:"Chamada",app:"Área de Cliente",outro:"Outro"};
const RES={enviado:"Enviado",falhou:"Falhou",sem_resposta:"Sem resposta",interessado:"Interessado",vai_decidir:"Vai decidir",pediu_assistencia:"Pediu ajuda",recusou:"Recusou contactos",recuperado:"Recuperado",outro:"Outro"};
const ATIV={sinal:"Esteve no ecrã de propostas",propostas_vistas:"Viu as propostas",proposta_vista:"Abriu a proposta",comparou:"Comparou propostas",retomou:"Retomou a simulação",assistencia:"Pediu ajuda"};
const PASSO={1:"Lembrete (30 min)",2:"Propostas (24 h)",3:"Ajuda (48 h)",4:"Alternativas (4 dias)",5:"Último contacto (7 dias)"};
const et=(m,k)=>m[k]?C().etiqueta(m[k][0],m[k][1]):C().etiqueta(k||"—","neutro");
const l=(t,v)=>v!=null&&v!==""?`<div><dt>${esc(t)}</dt><dd>${v}</dd></div>`:"";
const num=(v,t)=>`<div class="cc-pr-num"><strong>${v??"—"}</strong><span>${esc(t)}</span></div>`;
const pct=v=>v==null?"—":String(v).replace(".",",")+" %";
const vazio=t=>`<p class="cc-pr-vazio">${esc(t)}</p>`;
const sb=async()=>C().sb(),rpc=async(f,a)=>C().resposta(await (await sb()).rpc(f,a)).data;
const soDigitos=t=>String(t||"").replace(/\D/g,"");
/* número para o WhatsApp: com indicativo; números portugueses de 9 dígitos ganham o 351 */
const whatsapp=t=>{let d=soDigitos(t);if(d.startsWith("00"))d=d.slice(2);if(d.length===9&&/^[29]/.test(d))d="351"+d;return d.length>=11?d:""};
function envio(r){if(r.envio==="falhou")return"Envio automático falhou";if(r.envio==="concluido")return"Sequência terminada";if(!r.consentimento)return"Sem emails automáticos (sem consentimento)";
  if(r.envio==="ativo")return r.passo>0?`Sequência: passo ${r.passo} de 5 enviado`:"Sequência por iniciar";return r.envio==="saiu"?"Saiu da sequência":r.envio==="cancelado"?"Pediu para não receber":"Sem envios automáticos"}

/* ------------------------------------------------------------ página */
let periodo=30,equipa=null,cfgPode=false;
async function listaEquipa(){if(equipa)return equipa;const r=C().resposta(await (await sb()).from("administradores_plataforma").select("user_id,nome,papel,ativo").eq("ativo",true).in("papel",["admin","operador"]).order("nome"));
  equipa=(r.data||[]).map(x=>({id:x.user_id,nome:x.nome}));return equipa}

async function resumo(alvo,nums){const r=await rpc("crm_resumo",{p_dias:periodo});
  const b=(k,v,t)=>`<button type="button" class="cc-contagem" data-crm-f="${k}" aria-label="${esc(t)}: ${v??"—"}. Filtrar"><strong>${v??"—"}</strong><span>${esc(t)}</span></button>`;
  alvo.innerHTML=b("",r.abandonadas,"Simulações abandonadas")+b("interessado",r.interessados,"Clientes interessados")+b("pendentes",r.pendentes,"Contactos pendentes")+b("em_negociacao",r.negociacao,"Em negociação")
    +b("recuperada",r.recuperadas,"Simulações recuperadas")+b("convertida",r.conversoes,"Conversões em encomenda")+b("perdida",r.perdidas,"Perdidas")+b("falhou",r.falhas,"Envios falhados");
  nums.innerHTML=num(pct(r.taxa_recuperacao),"Taxa de recuperação")+num(pct(r.taxa_conversao),"Taxa de conversão")+num(r.em_utilizacao,"Simulações em utilização agora")+num(`${r.dias} dias`,"Período dos indicadores")}

async function carregar({filtros:f,ordem,pagina,porPagina}){
  const dias=Number(f.dias)||periodo;if(dias!==periodo){periodo=dias;atualizarResumo?.()}
  let linhas=await rpc("crm_lista",{p_estado:f.estado||null,p_texto:C().limpo(f.texto)||null,p_responsavel:f.responsavel||null,p_dias:dias,p_limite:500})||[];
  if(ordem?.k){const k={abandono:"abandonada_em",proximo:"proximo_contacto",cliente:"cliente"}[ordem.k];if(k)linhas=[...linhas].sort((a,b)=>{const x=a[k]??"",y=b[k]??"";return(x>y?1:x<y?-1:0)*(ordem.asc?1:-1)})}
  return{linhas:linhas.slice((pagina-1)*porPagina,pagina*porPagina),total:linhas.length}}
let atualizarResumo=null;

async function montar(corpo,acoes){const cc=C();
  try{const c=await rpc("crm_configuracao_ler",{});cfgPode=!!c?.pode_configurar}catch(_){cfgPode=false}
  let eq=[];try{eq=await listaEquipa()}catch(_){}
  corpo.innerHTML='<div class="cc-contagens ds-varias-acoes" aria-label="Recuperação por estado"></div><div class="cc-pr-nums" aria-label="Taxas do período"></div><div class="cc-lista-crm"></div>';
  const topo=corpo.querySelector(".cc-contagens"),nums=corpo.querySelector(".cc-pr-nums");
  atualizarResumo=()=>resumo(topo,nums).catch(e=>{topo.innerHTML=`<div class="cc-vazio-pagina" role="alert"><strong>Não foi possível ler os indicadores.</strong><p>${esc(msg(e))}</p></div>`;nums.innerHTML=""});
  const vista=window.EloUI.tabela(corpo.querySelector(".cc-lista-crm"),{nome:"Recuperação de clientes",csv:"crm-recuperacao-elolog.csv",porPagina:25,ordem:{k:"abandono",asc:false},
    filtros:[{k:"texto",t:"Pesquisar",ph:"Cliente, email, telefone, código ou rota"},
      {k:"estado",t:"Estado",tipo:"opcoes",opcoes:[["pendentes","Contactos pendentes"],["falhou","Envio automático falhou"]].concat(Object.entries(EST).map(([k,v])=>[k,v[0]])),todos:"Todos os estados"},
      {k:"responsavel",t:"Responsável",tipo:"opcoes",opcoes:eq.map(x=>[x.id,x.nome]),todos:"Toda a equipa"},
      {k:"dias",t:"Período",tipo:"opcoes",opcoes:[["7","Últimos 7 dias"],["90","Últimos 90 dias"],["365","Último ano"]],todos:"Últimos 30 dias"}],
    colunas:[{k:"cliente",t:"Cliente",ord:true,html:r=>`<strong>${esc(r.cliente||"Cliente")}</strong><small class="cc-sub">${esc([r.email,r.telefone].filter(Boolean).join(" · "))}</small>`,csv:r=>r.cliente},
      {k:"simulacao",t:"Simulação",cls:"cc-longo",html:r=>`${esc(r.origem||"")} → ${esc(r.destino||"")}<small class="cc-sub">${esc(r.codigo||"")} · ${r.propostas} proposta${r.propostas==1?"":"s"} vista${r.propostas==1?"":"s"}</small>`,csv:r=>`${r.codigo} ${r.origem} → ${r.destino}`},
      {k:"estado",t:"Estado",html:r=>`${et(EST,r.crm_estado)}<small class="cc-sub">${esc(envio(r))}</small>`,csv:r=>EST[r.crm_estado]?.[0]||r.crm_estado},
      {k:"abandono",t:"Abandonou",ord:true,cls:"cc-curto",html:r=>esc(r.abandonada_em?cc.hora(r.abandonada_em):"—"),csv:r=>r.abandonada_em||""},
      {k:"proximo",t:"Próximo contacto",ord:true,cls:"cc-curto",html:r=>r.proximo_contacto?(new Date(r.proximo_contacto)<=new Date()?cc.etiqueta("Agora","aviso")+`<small class="cc-sub">${esc(cc.hora(r.proximo_contacto))}</small>`:esc(cc.hora(r.proximo_contacto))):"—",csv:r=>r.proximo_contacto||""},
      {k:"responsavel",t:"Responsável",html:r=>esc(r.responsavel||"Sem responsável"),csv:r=>r.responsavel||""}],
    vazio:{titulo:"Sem simulações abandonadas neste período",texto:"Uma simulação entra aqui quando o cliente vê as propostas e sai sem escolher prestador durante 30 minutos."},
    rotuloAbrir:"Acompanhar",aoAbrir:r=>abrir(r.simulacao_id,()=>{vista.recarregar();atualizarResumo()}),carregar});
  topo.addEventListener("click",e=>{const b=e.target.closest("[data-crm-f]");if(!b)return;const s=corpo.querySelector('select[data-f="estado"]');
    if(s){s.value=s.value===b.dataset.crmF?"":b.dataset.crmF;s.dispatchEvent(new Event("input",{bubbles:true}))}});
  atualizarResumo();
  acoes.innerHTML=`<button type="button" class="btn-secondary" data-crm-seq>Sequência automática</button><button type="button" class="btn-secondary" data-crm-atualizar>Atualizar</button>`;
  acoes.querySelector("[data-crm-atualizar]").onclick=()=>{vista.recarregar();atualizarResumo()};
  acoes.querySelector("[data-crm-seq]").onclick=()=>sequencia();
  return{recarregar:()=>{vista.recarregar();atualizarResumo()}}}

/* ------------------------------------------------------------ ficha individual */
const ABAS=[["resumo","Resumo"],["historico","Histórico"],["contacto","Registar contacto"],["acompanhamento","Acompanhamento"]];
let atual=null;
function mensagem(d,t,tom){const m=d.querySelector(".cc-pr-msg");if(m){m.className="cc-pr-msg ds-etiqueta "+(tom||"info");m.textContent=t;m.hidden=!t}}
function abaResumo(f){const s=f.simulacao,c=f.cliente||{},g=f.seguimento||{},cc=C(),pv=f.propostas_vistas,lista=pv?.lista||[];
  const tel=c.telefone,wa=whatsapp(tel),pref=f.preferencias||{};
  const contactar=`<div class="cc-pr-botoes">${c.email&&pref.canal_email!==false&&!g.opos?`<a class="btn-secondary" href="mailto:${esc(c.email)}?subject=${encodeURIComponent("A sua simulação "+(s.codigo||"")+" na Elolog")}" data-crm-manual="email">Enviar email</a>`:""}
    ${wa&&pref.canal_whatsapp!==false&&!g.opos?`<a class="btn-secondary" href="https://wa.me/${esc(wa)}?text=${encodeURIComponent(`Olá ${String(c.nome||"").split(" ")[0]}, fala a equipa Elolog sobre a sua simulação ${s.codigo||""} (${s.origem||""} → ${s.destino||""}). Podemos ajudar a escolher a transportadora?`)}" target="_blank" rel="noopener" data-crm-manual="whatsapp">Abrir WhatsApp</a>`:""}
    ${tel&&pref.canal_telefone!==false&&!g.opos?`<a class="btn-secondary" href="tel:${esc(soDigitos(tel))}" data-crm-manual="telefone">Ligar ${esc(tel)}</a>`:""}</div>`;
  const avisos=[g.opos?"O cliente opôs-se a comunicações no perfil. Não o contacte por iniciativa da equipa.":"",
    pref.canal_whatsapp===false&&wa?"O cliente não aceita WhatsApp.":"",pref.canal_telefone===false&&tel?"O cliente não aceita chamadas.":""].filter(Boolean);
  return`<div class="cc-pr-nums">${num(lista.length,"Propostas vistas")}${num((f.contactos||[]).length,"Contactos")}${num(g.passo?`${g.passo} de 5`:"0 de 5","Emails automáticos")}${num(g.consentimento&&!g.opos?"Sim":"Não","Aceita emails")}</div>
  ${avisos.map(a=>`<p class="cc-pr-msg ds-etiqueta aviso">${esc(a)}</p>`).join("")}
  <dl class="cc-dados">${l("Estado",et(EST,g.crm_estado))}${l("Cliente",esc(c.nome||"—"))}${l("Email",esc(c.email||"—"))}${l("Telefone",esc(tel||"—"))}
    ${l("Simulação",esc(`${s.codigo||""} · ${s.origem||""} → ${s.destino||""}`))}${l("Carga",esc([s.tipo_carga,s.quantidade?s.quantidade+" vol.":"",s.peso_kg?s.peso_kg+" kg":"",s.volume_m3?String(s.volume_m3).replace(".",",")+" m³":""].filter(Boolean).join(" · ")))}
    ${l("Abandonou",g.abandonada_em?esc(cc.hora(g.abandonada_em)):"")}${l("Recuperada",g.recuperada_em?esc(cc.hora(g.recuperada_em)):"")}${l("Convertida",g.convertida_em?esc(cc.hora(g.convertida_em)):"")}
    ${l("Motivo do abandono",g.motivo_abandono?esc(MOTIVO[g.motivo_abandono]||g.motivo_abandono):"Por registar")}${l("Próximo contacto",g.proximo_contacto?esc(cc.hora(g.proximo_contacto)):"Sem data")}
    ${l("Próximo email automático",g.proximo_envio&&g.estado==="ativo"?esc(cc.hora(g.proximo_envio)):"")}${l("Último erro de envio",g.erro?esc(g.erro):"")}</dl>
  ${contactar}
  <h3 class="cc-sub-tit">Propostas que o cliente viu${pv?.em?" a "+esc(cc.hora(pv.em)):""}</h3>
  ${lista.length?`<ul class="cc-pr-lista">${lista.map(p=>`<li><div><strong>${esc(p.prestador)}</strong>${p.prazo_dias?`<small class="cc-sub">Prazo ${esc(p.prazo_dias)} dias</small>`:""}</div><div class="cc-pr-dir">${p.disponivel&&p.preco!=null?esc(cc.dinheiro(p.preco,p.moeda)):cc.etiqueta("Por cotação","neutro")}</div></li>`).join("")}</ul>
    <small class="cc-sub">Preços calculados pelo servidor quando o cliente os viu. Não são alterados aqui.</small>`:vazio("O servidor não guardou propostas para esta simulação.")}`}
function abaHistorico(f){const cc=C();
  const ev=[...(f.contactos||[]).map(k=>({em:k.em,tit:`${CANAL[k.canal]||k.canal}${k.automatico?` · automático${k.passo?" · "+(PASSO[k.passo]||"passo "+k.passo):""}`:""}${k.direcao==="entrada"?" · do cliente":""}`,
      meta:[k.autor?"por "+k.autor:"",k.assunto||"",k.resumo||"",k.erro?"erro: "+k.erro:""].filter(Boolean).join(" · "),dir:et({enviado:["Enviado","ok"],falhou:["Falhou","erro"],recusou:["Recusou contactos","erro"],pediu_assistencia:["Pediu ajuda","aviso"]},k.resultado)+(RES[k.resultado]&&!["enviado","falhou","recusou","pediu_assistencia"].includes(k.resultado)?C().etiqueta(RES[k.resultado],"info"):"")})),
    ...(f.atividade||[]).map(a=>({em:a.em,tit:ATIV[a.tipo]||a.tipo,meta:a.prestador?esc(a.prestador):"",dir:""}))].sort((a,b)=>a.em<b.em?1:-1);
  return ev.length?`<ul class="cc-pr-lista">${ev.map(e=>`<li><div><strong>${esc(e.tit)}</strong><small class="cc-sub">${esc(cc.hora(e.em))}${e.meta?" · "+esc(e.meta):""}</small></div>${e.dir?`<div class="cc-pr-dir">${e.dir}</div>`:""}</li>`).join("")}</ul>`:vazio("Ainda não há histórico.")}
function abaContacto(f,canal){const opt=(m,sel)=>Object.entries(m).map(([k,v])=>`<option value="${k}"${k===sel?" selected":""}>${esc(v)}</option>`).join("");
  return`<form data-crm-form="contacto" novalidate>
    <div class="cc-campo"><label for="crmCanal">Canal</label><select id="crmCanal" name="canal">${opt({telefone:"Chamada",whatsapp:"WhatsApp",email:"Email",outro:"Outro"},canal||"telefone")}</select></div>
    <div class="cc-campo"><label for="crmDir">Quem iniciou</label><select id="crmDir" name="direcao">${opt({saida:"A equipa",entrada:"O cliente"},"saida")}</select></div>
    <div class="cc-campo"><label for="crmRes">Resultado *</label><select id="crmRes" name="resultado" required><option value="">Escolha o resultado</option>${opt({sem_resposta:"Sem resposta",interessado:"Interessado",vai_decidir:"Vai decidir",recusou:"Não quer ser contactado",recuperado:"Vai avançar com a escolha",outro:"Outro"})}</select></div>
    <label class="cc-pr-campo" for="crmResumo">Resumo da conversa</label><textarea id="crmResumo" name="resumo" rows="3" maxlength="2000" placeholder="O que foi dito, dúvidas, próximos passos"></textarea>
    <div class="cc-campo"><label for="crmProx">Próximo contacto</label><input id="crmProx" name="proximo" type="datetime-local"></div>
    <div class="cc-pr-botoes"><button type="submit" class="btn-secondary">Registar contacto</button></div></form>`}
function abaAcompanhamento(f){const g=f.seguimento||{},opt=(m,sel,vazio)=>(vazio?`<option value="">${esc(vazio)}</option>`:"")+Object.entries(m).map(([k,v])=>`<option value="${esc(k)}"${k===sel?" selected":""}>${esc(Array.isArray(v)?v[0]:v)}</option>`).join("");
  const fixo=["recuperada","convertida"].includes(g.crm_estado),eqs=Object.fromEntries((f.equipa||[]).map(x=>[x.id,x.nome]));
  const loc=g.proximo_contacto?new Date(new Date(g.proximo_contacto).getTime()-new Date().getTimezoneOffset()*6e4).toISOString().slice(0,16):"";
  return`<form data-crm-form="acompanhamento" novalidate>
    ${fixo?`<p class="cc-pr-msg ds-etiqueta ok">O cliente voltou e ${g.crm_estado==="convertida"?"a simulação deu uma encomenda":"enviou a simulação a um prestador"}. Este estado vem do que o cliente fez e não se muda à mão.</p>`:
      `<div class="cc-campo"><label for="crmEst">Estado</label><select id="crmEst" name="crm_estado">${opt(Object.fromEntries(MANUAIS.map(k=>[k,EST[k]])),g.crm_estado)}</select></div>`}
    <div class="cc-campo"><label for="crmResp">Responsável</label><select id="crmResp" name="responsavel_id">${opt(eqs,g.responsavel_id,"Sem responsável")}</select></div>
    <div class="cc-campo"><label for="crmMot">Motivo do abandono</label><select id="crmMot" name="motivo_abandono">${opt(MOTIVO,g.motivo_abandono,"Por registar")}</select></div>
    <div class="cc-campo"><label for="crmProx2">Próximo contacto</label><input id="crmProx2" name="proximo_contacto" type="datetime-local" value="${esc(loc)}"></div>
    ${g.estado==="ativo"?`<label class="seg-consent"><input type="checkbox" name="pausar"><span>Parar os emails automáticos desta simulação<small>A equipa passa a acompanhar à mão. O cliente pode voltar a pedi-los no ecrã de propostas.</small></span></label>`:""}
    <div class="cc-pr-botoes"><button type="submit" class="btn-secondary">Guardar acompanhamento</button></div></form>`}

async function abrir(id,depois,aba,aviso){const cc=C();
  const d0=window.EloUI.ficha("Recuperação",'<p class="cc-pr-vazio" role="status">A carregar…</p>',"",{larga:true});
  let f;try{f=await rpc("crm_ficha",{p_simulacao:id})}
  catch(err){d0.querySelector(".cc-ficha-conteudo").innerHTML=`<div class="cc-vazio-pagina" role="alert"><strong>Não foi possível abrir a ficha.</strong><p>${esc(msg(err))}</p></div>`;return}
  atual={f,id,depois};const sel=aba||"resumo";
  const DES={resumo:abaResumo,historico:abaHistorico,contacto:x=>abaContacto(x),acompanhamento:abaAcompanhamento};
  const tabs=`<div class="cc-pr-abas" role="tablist" aria-label="Secções da ficha">${ABAS.map(([k,t])=>`<button type="button" role="tab" id="crmT-${k}" aria-controls="crmP-${k}" aria-selected="${k===sel}" tabindex="${k===sel?0:-1}" data-aba="${k}">${esc(t)}</button>`).join("")}</div>`;
  const paineis=ABAS.map(([k])=>`<section role="tabpanel" id="crmP-${k}" aria-labelledby="crmT-${k}" tabindex="0"${k===sel?"":" hidden"}>${DES[k](f)}</section>`).join("");
  const d=window.EloUI.ficha(`${f.cliente?.nome||"Cliente"} · ${f.simulacao?.codigo||""}`,`<p class="cc-pr-msg" role="status" hidden></p><div class="cc-pr-decisao" hidden></div>${tabs}${paineis}`,
    '<button type="button" class="btn-secondary" data-aba-ir="contacto">Registar contacto</button>',{larga:true});
  if(aviso)mensagem(d,aviso,"ok");
  const ab=[...d.querySelectorAll("[data-aba]")],mudar=b=>{ab.forEach(x=>{const on=x===b;x.setAttribute("aria-selected",on);x.tabIndex=on?0:-1;d.querySelector("#crmP-"+x.dataset.aba).hidden=!on});b.focus()};
  d.querySelector(".cc-pr-abas").addEventListener("keydown",ev=>{const i=ab.indexOf(document.activeElement);if(i<0)return;
    const j={ArrowRight:i+1,ArrowLeft:i-1,Home:0,End:ab.length-1}[ev.key];if(j==null)return;ev.preventDefault();mudar(ab[(j+ab.length)%ab.length])});
  const corpo=d.querySelector(".cc-ficha-corpo");
  corpo.addEventListener("click",ev=>{const b=ev.target.closest("[data-aba],[data-aba-ir],[data-crm-manual]");if(!b)return;
    if(b.dataset.aba)mudar(b);else if(b.dataset.abaIr)mudar(d.querySelector(`[data-aba="${b.dataset.abaIr}"]`));
    else if(b.dataset.crmManual){/* o programa de email/WhatsApp/telefone abre fora; pede-se a confirmação para registar */
      const canal=b.dataset.crmManual;setTimeout(()=>{const p=d.querySelector("#crmP-contacto");p.innerHTML=abaContacto(f,canal);ligarForms();mudar(d.querySelector('[data-aba="contacto"]'));
        mensagem(d,`Depois de ${canal==="telefone"?"falar com o cliente":"enviar a mensagem"}, registe aqui o resultado.`,"info")},300)}});
  function ligarForms(){corpo.querySelectorAll("form[data-crm-form]").forEach(fm=>{if(fm.dataset.ligado)return;fm.dataset.ligado="1";fm.addEventListener("submit",async ev=>{ev.preventDefault();
    const b=fm.querySelector("button[type=submit]"),v=n=>fm.elements[n]?.value??"";mensagem(d,"");
    try{if(fm.dataset.crmForm==="contacto"){if(!v("resultado")){mensagem(d,"Escolha o resultado do contacto.","erro");fm.elements.resultado.focus();return}
        const px=v("proximo")?new Date(v("proximo")).toISOString():null;if(px&&new Date(px)<new Date()){mensagem(d,"O próximo contacto tem de ser no futuro.","erro");fm.elements.proximo.focus();return}
        b.disabled=true;b.textContent="A registar…";
        await rpc("crm_registar_contacto",{p_simulacao:id,p_canal:v("canal"),p_resultado:v("resultado"),p_resumo:v("resumo").trim()||null,p_proximo:px,p_direcao:v("direcao")});
        await abrir(id,depois,"historico","Contacto registado.");depois?.()}
      else{const dados={responsavel_id:v("responsavel_id")||null,motivo_abandono:v("motivo_abandono")||null,proximo_contacto:v("proximo_contacto")?new Date(v("proximo_contacto")).toISOString():null};
        if(fm.elements.crm_estado)dados.crm_estado=v("crm_estado");if(fm.elements.pausar?.checked)dados.pausar=true;
        b.disabled=true;b.textContent="A guardar…";await rpc("crm_atualizar",{p_simulacao:id,p_dados:dados});
        await abrir(id,depois,"acompanhamento","Acompanhamento guardado.");depois?.()}}
    catch(err){b.disabled=false;b.textContent=fm.dataset.crmForm==="contacto"?"Registar contacto":"Guardar acompanhamento";mensagem(d,msg(err),"erro")}})})}
  ligarForms()}

/* ------------------------------------------------------------ sequência automática (só o papel admin grava) */
async function sequencia(){let c;const d0=window.EloUI.ficha("Sequência automática",'<p class="cc-pr-vazio" role="status">A carregar…</p>',"");
  try{c=await rpc("crm_configuracao_ler",{})}catch(e){d0.querySelector(".cc-ficha-conteudo").innerHTML=`<div class="cc-vazio-pagina" role="alert"><strong>Não foi possível ler a sequência.</strong><p>${esc(msg(e))}</p></div>`;return}
  const pode=!!c.pode_configurar,dis=pode?"":" disabled";
  const passos=(c.passos||[]).map(p=>`<li><div><strong>${esc(PASSO[p.passo]?.replace(/ \(.*\)/,"")||"Passo "+p.passo)}</strong><small class="cc-sub">Passo ${p.passo}</small></div>
    <div class="cc-pr-dir"><div class="cc-campo"><label for="crmSeqM${p.passo}">Minutos depois de sair</label><input id="crmSeqM${p.passo}" type="number" min="30" max="43200" step="1" value="${Number(p.minutos)}" data-seq-min="${p.passo}"${dis}></div>
    <label class="seg-consent"><input type="checkbox" data-seq-ativo="${p.passo}"${p.ativo?" checked":""}${dis}><span>Ativo</span></label></div></li>`).join("");
  const campo=(id,t,v,min,max)=>`<div class="cc-campo"><label for="${id}">${esc(t)}</label><input id="${id}" type="number" min="${min}" max="${max}" value="${Number(v)}"${dis}></div>`;
  const d=window.EloUI.ficha("Sequência automática",`<p class="cc-pr-msg" role="status" hidden></p>
    <p class="cc-pr-vazio">Emails enviados só a quem deu consentimento na simulação e não se opôs. ${pode?"":"Só o administrador da plataforma pode mudar a sequência."}</p>
    <ul class="cc-pr-lista">${passos}</ul>
    ${campo("crmSeqInat","Minutos sem atividade para contar como abandono",c.inatividade_min,10,240)}${campo("crmSeqInt","Horas mínimas entre emails ao mesmo cliente",c.intervalo_horas,1,168)}
    ${campo("crmSeqIni","Enviar a partir das (hora de Lisboa)",c.hora_inicio,0,23)}${campo("crmSeqFim","Enviar até às (hora de Lisboa)",c.hora_fim,1,24)}${campo("crmSeqTent","Tentativas antes de marcar «falhou»",c.max_tentativas,1,10)}
    <label class="seg-consent"><input type="checkbox" id="crmSeqAtivo"${c.ativo?" checked":""}${dis}><span>Recuperação automática ligada<small>Desligada, nada é detetado nem enviado; o histórico fica.</small></span></label>`,
    pode?'<button type="button" class="btn-secondary" data-seq-gravar>Guardar sequência</button>':"");
  d.querySelector("[data-seq-gravar]")?.addEventListener("click",async ev=>{const b=ev.currentTarget,n=id=>Number(d.querySelector("#"+id).value);
    const p={passos:(c.passos||[]).map(x=>({passo:x.passo,minutos:Number(d.querySelector(`[data-seq-min="${x.passo}"]`).value),ativo:d.querySelector(`[data-seq-ativo="${x.passo}"]`).checked})),
      inatividade_min:n("crmSeqInat"),intervalo_horas:n("crmSeqInt"),hora_inicio:n("crmSeqIni"),hora_fim:n("crmSeqFim"),max_tentativas:n("crmSeqTent"),ativo:d.querySelector("#crmSeqAtivo").checked};
    b.disabled=true;try{await rpc("crm_configuracao_gravar",{p});mensagem(d,"Sequência guardada. Vale para os próximos envios.","ok")}catch(e){mensagem(d,msg(e),"erro")}finally{b.disabled=false}})}

C().registar("crm",{id:"adminCcCrm",titulo:"CRM — Recuperação de clientes",descricao:"Simulações em que o cliente viu as propostas e saiu sem escolher prestador. Acompanhe cada cliente, registe contactos e veja o que foi recuperado.",montar});
window.elologCRM={abrir,sequencia};
})();
