/* Elolog — lista de Recolhas e Entregas da equipa de terreno, versão limpa (v202, pedido da ana a 18/12).
   Substitui o renderFieldServicePanel que estava em equipa-terreno-1.js (cartões grandes com ícone em cada campo).
   Uma tabela compacta (uma linha por serviço), filtros pequenos na mesma linha do botão «Agendar», sem o título repetido.
   Serviços concluídos ou cancelados abrem um resumo só de leitura (openFieldJobSummary), com «Editar» para quem gere a equipa;
   antes pediam «Escolher responsável» e o formulário ficava bloqueado (a encomenda já não estava na lista).
   Estilos em app/comum/recolhas-v3.css. Carregar depois de equipa-terreno-1.js. */
function renderFieldServicePanel(jobs,type,isFieldRole){
/* v202 (pedido da ana, 18/12): ecrã de Recolhas/Entregas mais limpo. Uma tabela compacta (uma linha por serviço, sem ícones em
   cada campo), filtros pequenos na mesma linha do botão «Agendar», sem o título repetido. Os serviços concluídos ou cancelados
   já não pedem «Escolher responsável»: abrem um resumo só de leitura (com «Editar» para quem gere a equipa).
   Os campos vazios mostram «—» em vez de «Contacto por indicar»/«Viatura por escolher». Primeiro o que está por fazer
   (por data), depois o que já fechou (mais recente primeiro). */
const finished=j=>String(j.status||"").includes("Conclu"),cancelled=j=>String(j.status||"").includes("Cancel"),closed=j=>finished(j)||cancelled(j),
active=j=>["Em serviço","No local"].includes(j.status),hasIncident=j=>(j.incidents||[]).some(i=>i.status!=="Resolvida"),
openIncidents=jobs.reduce((n,j)=>n+(j.incidents||[]).filter(i=>i.status!=="Resolvida").length,0),scheduled=jobs.filter(j=>!closed(j)&&!active(j)).length;
const visibleJobs=jobs.filter(j=>fieldServiceStatusFilter==="all"||fieldServiceStatusFilter==="scheduled"&&!closed(j)&&!active(j)||fieldServiceStatusFilter==="active"&&active(j)||fieldServiceStatusFilter==="done"&&finished(j)||fieldServiceStatusFilter==="issues"&&hasIncident(j));
const t=j=>{const v=Date.parse(j.scheduledAt||"");return isNaN(v)?null:v};
visibleJobs.sort((a,b)=>{const ca=closed(a),cb=closed(b);if(ca!==cb)return ca?1:-1;const ta=t(a),tb=t(b);if(ta===tb)return 0;if(ta===null)return ca?1:-1;if(tb===null)return ca?-1:1;return ca?tb-ta:ta-tb});
const sem='<span class="rq-vazio">—</span>',podeGerir=!isFieldRole&&(typeof hasProviderPermission!=="function"||hasProviderPermission("manage_field_team"));
const rows=visibleJobs.map(job=>{const order=fieldJobOperation(job),operator=fieldOperators().find(o=>o.id===job.operatorId),
address=type==="Recolha"?order?.pickupAddress||order?.origin:order?.deliveryAddress||order?.destination,contact=type==="Recolha"?order?.senderPhone:order?.recipientPhone,
fechado=closed(job),estado=active(job)?"curso":hasIncident(job)?"aviso":finished(job)?"feito":cancelled(job)?"cancelado":job.operatorId?"agendado":"pendente",
quando=job.scheduledAt&&!isNaN(new Date(job.scheduledAt))?new Date(job.scheduledAt).toLocaleString("pt-PT",{day:"2-digit",month:"2-digit",hour:"2-digit",minute:"2-digit"}).replace(","," ·"):"",
resp=operator?.name?`<b>${escapeHtml(operator.name)}</b>${job.vehicle?`<small>${escapeHtml(job.vehicle)}</small>`:""}`:fechado?sem:`<span class="rq-falta">Por atribuir</span>`;
return`<tr class="rq-linha${fechado?" fechado":""}"><td data-r="Serviço"><span class="rq-cod">${escapeHtml(job.code||job.operationId||"")}</span></td>
<td data-r="Cliente"><b>${escapeHtml(order?.client||"Cliente")}</b>${contact?`<small>${escapeHtml(contact)}</small>`:""}</td>
<td data-r="Morada" class="rq-morada">${address?escapeHtml(address):sem}</td><td data-r="Data">${quando?escapeHtml(quando):`<span class="rq-falta">Por agendar</span>`}</td>
<td data-r="Responsável">${resp}</td><td data-r="Estado"><span class="rq-estado ${estado}">${escapeHtml(job.status||"Por atribuir")}</span></td>
<td class="rq-acao">${fechado||!isFieldRole&&!podeGerir?`<button type="button" class="rq-btn" onclick="openFieldJobSummary(${jsArg(job.id)})">Ver</button>`:isFieldRole?`<button type="button" class="rq-btn" onclick="openFieldTask(${jsArg(job.id)})">Abrir</button>`:`<button type="button" class="rq-btn${job.operatorId?"":" forte"}" onclick="openFieldAssignment(${jsArg(job.operationId)},${jsArg(type)},${jsArg(job.id)})">${job.operatorId?"Gerir":"Atribuir"}</button>`}</td></tr>`}).join("");
const pl=type==="Recolha"?"recolhas":"entregas",FILTROS=[["all","Todas",jobs.length],["scheduled","Agendadas",scheduled],["active","Em curso",jobs.filter(active).length],["done","Concluídas",jobs.filter(finished).length],...(openIncidents?[["issues","Com ocorrência",openIncidents]]:[])];
const atual=FILTROS.find(x=>x[0]===fieldServiceStatusFilter)||FILTROS[0];
const filtros=jobs.length?`<div class="rq-filtros" role="tablist" aria-label="Filtrar ${pl}">${FILTROS.map(([id,nome,n])=>`<button type="button" role="tab" aria-selected="${atual[0]===id}" class="rq-filtro${atual[0]===id?" on":""}${id==="issues"?" aviso":""}" onclick="setFieldServiceStatusFilter(${jsArg(id)})">${nome}<b>${n}</b></button>`).join("")}</div>`:"<span></span>";
const vazio=window.elologVazio?elologVazio.terreno(type,jobs.length?fieldServiceStatusFilter:"all",isFieldRole):`<div class="provider-order-empty">Ainda não há ${pl} aqui.</div>`;
return`<section class="rq-v3"><div class="rq-barra">${filtros}${podeGerir?`<button type="button" class="rq-agendar" onclick="openFieldAssignment('',${jsArg(type)})"><i class="ic ic-plus" aria-hidden="true"></i> Agendar ${type.toLowerCase()}</button>`:""}</div>
${rows?`<div class="rq-tabela-wrap"><table class="rq-tabela sem-cartoes" data-cartoes="nao"><thead><tr><th>Serviço</th><th>Cliente</th><th>Morada</th><th>Data</th><th>Responsável</th><th>Estado</th><th><span class="sr-only">Ação</span></th></tr></thead><tbody>${rows}</tbody></table></div>`:vazio}</section>`}
/* v202: resumo só de leitura de um serviço (usado nos concluídos e cancelados). «Editar» continua a abrir a atribuição para quem gere a equipa. */
function openFieldJobSummary(id){const job=getFieldJobs().find(j=>String(j.id)===String(id));if(!job)return showPlatformNotice("Serviço não encontrado.","warning");
const order=fieldJobOperation(job),operator=fieldOperators().find(o=>o.id===job.operatorId),rec=job.type!=="Entrega",
address=rec?order?.pickupAddress||order?.origin:order?.deliveryAddress||order?.destination,contact=rec?order?.senderPhone:order?.recipientPhone,
podeGerir=providerFunction()!=="field_operator"&&hasProviderPermission("manage_field_team"),
linha=(r,v)=>`<div><dt>${r}</dt><dd>${v?escapeHtml(v):"—"}</dd></div>`,hist=(job.history||[]).slice(-5).reverse();
openPlatformRecordDrawer(`${job.type||"Serviço"} ${job.code||""}`.trim(),"RESUMO DO SERVIÇO",`<div class="rq-resumo"><p class="rq-resumo-estado"><span class="rq-estado ${String(job.status).includes("Conclu")?"feito":String(job.status).includes("Cancel")?"cancelado":"agendado"}">${escapeHtml(job.status||"—")}</span></p>
<dl class="rq-dados">${linha("Cliente",order?.client)}${linha("Contacto",contact)}${linha(rec?"Morada de recolha":"Morada de entrega",address)}${linha("Data",job.scheduledAt&&!isNaN(new Date(job.scheduledAt))?new Date(job.scheduledAt).toLocaleString("pt-PT",{day:"2-digit",month:"2-digit",year:"numeric",hour:"2-digit",minute:"2-digit"}):"")}${linha("Responsável",operator?.name)}${linha("Viatura",job.vehicle)}${linha("Encomenda",job.operationId)}${job.instructions?linha("Notas",job.instructions):""}</dl>
${hist.length?`<h4 class="rq-resumo-t">Histórico</h4><ul class="rq-hist">${hist.map(h=>`<li><b>${escapeHtml(h.action||"")}</b><small>${h.at&&!isNaN(new Date(h.at))?escapeHtml(new Date(h.at).toLocaleString("pt-PT",{day:"2-digit",month:"2-digit",year:"numeric",hour:"2-digit",minute:"2-digit"})):""}${h.by?" · "+escapeHtml(h.by):""}</small></li>`).join("")}</ul>`:""}
<div class="admin-provider-form-actions"><button type="button" class="btn-secondary" onclick="closeProviderDrawer('platformRecordDrawer')">Fechar</button>${podeGerir?`<button type="button" class="btn-primary" onclick="closeProviderDrawer('platformRecordDrawer');openFieldAssignment(${jsArg(job.operationId)},${jsArg(job.type||"Recolha")},${jsArg(job.id)})">Editar</button>`:""}</div></div>`)}
