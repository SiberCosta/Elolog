/* Elolog — cliente: retomar simulações e acompanhamento com consentimento (CRM de recuperação, migração 20261219200000).
   - Sinais para o servidor só enquanto o ecrã de propostas está à vista: «propostas vistas» (o servidor calcula as propostas
     pelas tarifas reais e guarda o que mostrou), «proposta aberta» e um sinal de atividade a cada 60 s. Com atividade recente a
     simulação está «em utilização» e não é tratada como abandonada.
   - Consentimento explícito, por marcar, no ecrã de propostas: emails só se o cliente marcar a caixa.
   - «Pedir ajuda à equipa»: cria um contacto pendente no CRM da administração.
   - Início: cartão «Retomar a sua simulação» com os rascunhos dos últimos 30 dias; retomar volta a preencher o formulário a
     partir do servidor e recalcula as propostas (nada é repetido pelo cliente, nada é convertido em encomenda).
   - Ligação dos emails: area-cliente.html?retomar=<id>[&assistencia=1] (login.js guarda a pesquisa em ELOLOG_RETORNO).
   - Perfil: cartão «Comunicações» com as preferências e a oposição a comunicações comerciais.
   Sem servidor (demonstração) não faz nada: não há dados para retomar nem para onde enviar sinais. */
(function(){"use strict";
const $=id=>document.getElementById(id),S=()=>window.ELOLogServidor;
const esc=v=>String(v??"").replace(/[&<>"']/g,c=>({"&":"&amp;","<":"&lt;",">":"&gt;",'"':"&quot;","'":"&#39;"})[c]);
const aviso=(t,k)=>typeof showPlatformNotice==="function"?showPlatformNotice(t,k||"info"):null;
const ativo=()=>typeof currentUser!=="undefined"&&currentUser?.role==="cliente"&&currentUser?.authenticatedBy!=="local-demo"&&!!S()?.ativo?.();
const UUID=/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const rpc=async(f,a)=>{const sb=await S().cliente(),{data,error}=await sb.rpc(f,a);if(error)throw error;return data};
const simAtual=()=>window.__simRascunho||null;
const propostasVisiveis=()=>{const p=$("clientProviderProposals");return!!(p&&!p.hidden&&p.querySelector(".sim-provider-proposal"))};
const naPagina=()=>$("clientSimulation")?.classList.contains("active");
let vistasDe=null,consentimento={},pedidoRetomar=null;

/* ---------- sinais (nunca bloqueiam o cliente: uma falha fica só na consola) */
function sinal(ev,dados){const id=simAtual();if(!id||!ativo())return Promise.resolve();
  return rpc("simulacao_sinal",{p_simulacao:id,p_evento:ev,p_dados:dados||{}}).catch(e=>console.warn("Elolog: sinal não registado",e?.message||e))}
function aoVerPropostas(){const id=simAtual();if(!id||!propostasVisiveis()||vistasDe===id)return;vistasDe=id;sinal("propostas_vistas");montarExtras()}
setInterval(()=>{if(document.visibilityState==="visible"&&naPagina()&&propostasVisiveis())sinal("ativo")},6e4);
document.addEventListener("click",e=>{const c=e.target.closest("#clientProviderProposalsGrid .sim-provider-proposal");if(c&&c.dataset.empresaId)sinal("proposta_vista",{prestador_id:c.dataset.empresaId})});
/* as propostas chegam depois de um pedido ao servidor e o rascunho é registado em paralelo: observa até ter os dois */
function observar(){const g=$("clientProviderProposalsGrid");if(!g||g.dataset.recObs)return;g.dataset.recObs="1";
  new MutationObserver(()=>setTimeout(aoVerPropostas,400)).observe(g,{childList:true});
  const p=$("clientProviderProposals");if(p)new MutationObserver(()=>{if(p.hidden)vistasDe=null;setTimeout(aoVerPropostas,400)}).observe(p,{attributes:true,attributeFilter:["hidden"]})}
setInterval(()=>{if(naPagina())aoVerPropostas()},3e3);

/* ---------- consentimento e assistência no ecrã de propostas */
function montarExtras(){const p=$("clientProviderProposals");if(!p||!ativo())return;let box=$("recExtras");
  if(!box){box=document.createElement("div");box.id="recExtras";
    box.innerHTML=`<label class="seg-consent"><input type="checkbox" id="recConsent"><span>Avisar-me por email se eu não terminar esta simulação<small>No máximo 5 emails em 7 dias, com as propostas atualizadas e ajuda para escolher. Pode cancelar em qualquer email.</small></span></label>
      <div class="client-profile-actions"><button type="button" class="btn-secondary" id="recAjuda">Pedir ajuda à equipa</button><small id="recAjudaEstado" role="status"></small></div>`;
    p.appendChild(box);
    $("recConsent").addEventListener("change",async e=>{const id=simAtual(),on=e.target.checked;if(!id)return;e.target.disabled=true;
      try{const r=await rpc("seguimento_recuperacao",{p_simulacao:id,p_aceito:on});consentimento[id]=on&&r!==false;
        if(on&&r===false){e.target.checked=false;aviso("Não foi possível ativar os avisos. Se se opôs a comunicações no Perfil, pode mudar isso em Perfil › Comunicações.","info")}}
      catch(err){e.target.checked=!on;aviso(S()?.mensagem?.(err)||err.message,"error")}finally{e.target.disabled=false}});
    $("recAjuda").addEventListener("click",()=>pedirAjuda(simAtual()))}
  const c=$("recConsent");if(c)c.checked=!!consentimento[simAtual()];const st=$("recAjudaEstado");if(st)st.textContent=""}
async function pedirAjuda(id){if(!id||!ativo())return;const b=$("recAjuda"),st=$("recAjudaEstado");if(b)b.disabled=true;if(st)st.textContent="A enviar…";
  try{await rpc("pedir_assistencia_simulacao",{p_simulacao:id,p_mensagem:null});if(st)st.textContent="Pedido enviado. A equipa Elolog vai contactá-lo.";
    aviso("Pedido de ajuda enviado. A equipa Elolog vai contactá-lo.","success")}
  catch(e){if(st)st.textContent="";aviso(S()?.mensagem?.(e)||e.message,"error")}finally{if(b)b.disabled=false}}

/* ---------- retomar uma simulação guardada */
function definir(id,v){const el=$(id);if(!el||v==null)return;el.value=v;el.dispatchEvent(new Event("input",{bubbles:true}));el.dispatchEvent(new Event("change",{bubbles:true}))}
function opcao(id,v){const el=$(id);if(!el||!v)return;if([...el.options||[]].some(o=>o.value===v||o.textContent.trim()===v)){
  const o=[...el.options].find(o=>o.value===v)||[...el.options].find(o=>o.textContent.trim()===v);el.value=o.value;el.dispatchEvent(new Event("change",{bubbles:true}))}}
const attr=v=>String(v??"").replace(/"/g,"&quot;").replace(/</g,"&lt;");
async function retomar(id,ajuda){if(!UUID.test(String(id||""))||!ativo())return;
  try{const sb=await S().cliente(),{data:s,error}=await sb.from("simulacoes").select("id,codigo,estado,origem,destino,tipo_carga,volumes,recolha_na_morada,recolha_distancia_km,morada_recolha,data_prevista,destinatario,valor_declarado,observacoes").eq("id",id).maybeSingle();
    if(error)throw error;
    if(!s){aviso("Não encontrámos esta simulação na sua conta.","error");return}
    if(s.estado!=="rascunho"){aviso(`A simulação ${s.codigo||""} já foi enviada a um prestador. Acompanhe-a em Encomendas.`,"info");return}
    if(typeof showPage==="function")showPage("clientSimulation");
    definir("clientSimOrigin",s.origem);definir("clientSimDestination",s.destino);opcao("clientSimCargo",s.tipo_carga);
    const hoje=new Date().toISOString().slice(0,10);definir("clientSimDate",s.data_prevista&&s.data_prevista>=hoje?s.data_prevista:"");
    const d=s.destinatario||{};const rd=document.querySelector('input[type=radio][name="recipient-source"][value="new"]');if(rd)rd.checked=true;
    definir("destinatario-nome",d.nome||d.name||"");definir("destinatario-nif",d.nif||"");definir("destinatario-telefone",d.telefone||d.phone||"");definir("destinatario-email",d.email||"");definir("destinatario-morada",d.morada||d.address||"");
    opcao("clientSimPickup",s.recolha_na_morada?"sim":"nao");if(typeof atualizarRecolhaCliente==="function")try{atualizarRecolhaCliente()}catch(_){}
    if(s.recolha_na_morada){definir("clientSimPickupLocation",s.morada_recolha||"");if(s.recolha_distancia_km!=null)definir("clientSimDistance",s.recolha_distancia_km)}
    definir("clientSimDeclaredPrice",s.valor_declarado||"");definir("clientSimObservations",s.observacoes||"");
    const vols=Array.isArray(s.volumes)?s.volumes:[];
    if(vols.length&&typeof adicionarVolumeCliente==="function"){const box=$("clientSimVolumes");if(box)box.innerHTML="";
      vols.forEach(v=>adicionarVolumeCliente(Number(v.qtd)||1,Number(v.comprimento)||0,Number(v.largura)||0,Number(v.altura)||0,attr(v.descricao||""),Number(v.peso)||0,v.metodo||"unit",Number(v.precoUnitario)||0))}
    if(vols.length&&typeof adicionarBemCliente==="function"){const g=$("clientSimGoodsList");if(g)g.innerHTML="";vols.forEach(v=>adicionarBemCliente(attr(v.descricao||""),Number(v.qtd)||1));try{atualizarBensCliente?.()}catch(_){}}
    window.__simRascunho=s.id;vistasDe=null;
    try{calcularSimulacaoCliente?.()}catch(_){}
    if(!$("clientSimDate")?.value){aviso(`Recuperámos a simulação ${s.codigo||""}. A data prevista já passou: indique uma nova e carregue em «Avançar para propostas».`,"info");$("clientSimDate")?.focus()}
    else{if(typeof runClientSimulation==="function")runClientSimulation();aviso(`Recuperámos a simulação ${s.codigo||""}. Os preços foram calculados agora pelas tarifas de cada prestador.`,"success")}
    await rpc("simulacao_sinal",{p_simulacao:s.id,p_evento:"retomou",p_dados:{}}).catch(()=>{});
    setTimeout(()=>$("clientProviderProposals")?.scrollIntoView({behavior:"smooth",block:"start"}),900);
    if(ajuda)pedirAjuda(s.id)}
  catch(e){aviso(S()?.mensagem?.(e)||e.message,"error")}}

/* ---------- cartão «Retomar» no Início */
let rascunhos=[];
function desenharCartao(){const pag=$("dashboard");if(!pag)return;let box=$("recRetomar");const l=rascunhos.filter(r=>r.id!==simAtual());
  if(!l.length){box?.remove();return}
  if(!box){box=document.createElement("section");box.id="recRetomar";box.className="card pc-cartao";const ref=$("propostasCliente");ref?ref.after(box):pag.prepend(box)}
  box.innerHTML=`<header><h3>${l.length===1?"Tem uma simulação a meio":"Tem "+l.length+" simulações a meio"}</h3><p>Ficou tudo guardado. Ao retomar, os preços são calculados de novo pelas tarifas de cada prestador.</p></header>
    <div class="pc-grupo">${l.map(r=>`<div class="pc-linha"><div><strong>${esc(r.origem)} → ${esc(r.destino)}</strong><small>${esc(r.codigo||"")} · guardada a ${esc(new Date(r.updated_at||r.created_at).toLocaleDateString("pt-PT",{day:"numeric",month:"long"}))}</small></div>
      <span class="pc-acoes"><button type="button" class="btn-secondary" data-rec-retomar="${esc(r.id)}">Ver propostas</button></span></div>`).join("")}</div>`}
async function carregarRascunhos(){if(!ativo())return;
  try{const sb=await S().cliente(),{data:u}=await sb.auth.getUser();if(!u?.user)return;
    const desde=new Date(Date.now()-30*864e5).toISOString();
    const{data,error}=await sb.from("simulacoes").select("id,codigo,origem,destino,created_at,updated_at").eq("cliente_id",u.user.id).eq("estado","rascunho").gte("updated_at",desde)
      .not("origem","is",null).not("destino","is",null).order("updated_at",{ascending:false}).limit(3);
    if(error)throw error;rascunhos=(data||[]).filter(r=>r.origem&&r.destino);desenharCartao()}catch(_){/* sem rascunhos: nada aparece */}}
document.addEventListener("click",e=>{const b=e.target.closest("[data-rec-retomar]");if(b){b.disabled=true;retomar(b.dataset.recRetomar).finally(()=>{b.disabled=false})}});

/* ---------- Perfil › Comunicações */
const PREF=[["acompanhamento","Lembretes sobre simulações que deixo a meio","Na Área de Cliente. Por email só quando marcar a caixa no ecrã de propostas."],
  ["canal_email","A equipa pode contactar-me por email",""],["canal_whatsapp","A equipa pode contactar-me por WhatsApp",""],["canal_telefone","A equipa pode telefonar-me",""],
  ["oposicao_marketing","Não quero receber comunicações comerciais","Pára de imediato todos os lembretes e emails automáticos. Os avisos sobre as suas encomendas continuam."]];
async function montarPerfil(){const pag=$("clientProfile");if(!pag||!ativo()||$("recPrefs"))return;
  const box=document.createElement("div");box.id="recPrefs";box.className="card client-profile-card";
  box.innerHTML=`<div class="card-title"><h3>Comunicações</h3></div><p class="client-profile-note">Decida como a Elolog o pode contactar. Pode mudar quando quiser.</p>
    <form id="recPrefsForm">${PREF.map(([k,t,s])=>`<label class="seg-consent"><input type="checkbox" name="${k}"><span>${esc(t)}${s?`<small>${esc(s)}</small>`:""}</span></label>`).join("")}
    <div class="client-profile-actions"><button type="submit" class="btn-secondary">Guardar preferências</button><small role="status" id="recPrefsEstado"></small></div></form>`;
  pag.appendChild(box);const f=$("recPrefsForm"),st=$("recPrefsEstado");
  try{const p=await rpc("minhas_preferencias_comunicacao",{});PREF.forEach(([k])=>{f.elements[k].checked=!!p?.[k]})}catch(_){st.textContent="Não foi possível ler as preferências."}
  f.addEventListener("submit",async e=>{e.preventDefault();const b=f.querySelector("button");b.disabled=true;st.textContent="A guardar…";
    const p={};PREF.forEach(([k])=>p[k]=f.elements[k].checked);
    try{await rpc("gravar_preferencias_comunicacao",{p});st.textContent="Preferências guardadas.";aviso("Preferências de comunicação guardadas.","success")}
    catch(err){st.textContent="";aviso(S()?.mensagem?.(err)||err.message,"error")}finally{b.disabled=false}})}

/* ---------- arranque */
function lerLigacao(){try{const q=new URLSearchParams(window.ELOLOG_RETORNO?.search||"");const id=q.get("retomar");if(id&&UUID.test(id))pedidoRetomar={id,ajuda:q.get("assistencia")==="1"}}catch(_){}}
lerLigacao();
function iniciar(){if(!ativo())return;observar();carregarRascunhos();montarPerfil();
  if(pedidoRetomar){const p=pedidoRetomar;pedidoRetomar=null;setTimeout(()=>retomar(p.id,p.ajuda),1200)}}
const ini=window.startApp;if(typeof ini==="function")window.startApp=async function(){const r=await ini.apply(this,arguments);setTimeout(iniciar,900);return r};
setInterval(()=>{if(document.visibilityState==="visible"&&ativo()&&$("dashboard")?.classList.contains("active"))carregarRascunhos()},12e4);
window.elologRecuperacao={retomar,carregarRascunhos,pedirAjuda,montarPerfil,_teste:{desenharCartao,set:l=>{rascunhos=l;desenharCartao()}}};
})();
