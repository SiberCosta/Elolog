/* Elolog — tarifas de transporte de viaturas (modelo híbrido C, v189). Usado em «Regras de cobrança» do prestador e da administração.
   Prestador (administrador/financeiro): cria as suas tarifas, que entram logo em vigor; mudar preço cria uma nova versão com motivo.
   Administração: vê todas, cria referências gerais e suspende/reativa com motivo. O preço é sempre calculado no servidor (motor_preco_v). */
(function(){"use strict";
const P=()=>window.elologProducao,esc=s=>String(s??"").replace(/[&<>"']/g,c=>({"&":"&amp;","<":"&lt;",">":"&gt;",'"':"&quot;","'":"&#39;"})[c]);
const eur=v=>v==null||v===""?"—":Number(v).toLocaleString("pt-PT",{style:"currency",currency:"EUR"});
const METODO={categoria:"Por categoria",marca_modelo:"Por marca/modelo",volume_m3:"Por volume (m³)",dimensoes:"Por dimensões",contentor:"Por contentor",cotacao:"Só cotação manual"};
const CAT={mota:"Mota",ligeiro:"Ligeiro",suv:"SUV / jipe",carrinha:"Carrinha",pesado:"Pesado",outro:"Outro"};
const CONT={"20":"20 pés","40":"40 pés","40hc":"40 pés HC",partilhado:"Partilhado"};
const EST={aprovada:["Em vigor","ok"],substituida:["Substituída","neutro"],inativa:["Desativada","neutro"],suspensa:["Suspensa pela Elolog","erro"],rascunho:["Rascunho","aviso"]};
let modo="prestador",lista=[],erro="",verAntigas=false,emEdicao=null;
const aviso=(m,t)=>P()?.aviso?.(m,t);
const pode=()=>modo==="admin"||["admin","financeiro"].includes(typeof providerFunction==="function"?providerFunction():"");
async function sb(){const c=await P()?.sb?.();if(!c)throw new Error("Sem ligação ao servidor.");return c}
const limpar=e=>{const m=String(e?.message||e||"");return/tarifas_viaturas|does not exist|PGRST20/.test(m)?"As tarifas de viaturas ficam disponíveis depois da atualização do servidor.":m.replace(/^.*?ERROR:\s*/,"")};

async function carregar(){const box=document.getElementById("tvCentro");if(!box)return;try{const{data,error}=await (await sb()).from("tarifas_viaturas")
  .select(modo==="admin"?"*, empresas(nome)":"*").order("created_at",{ascending:false}).limit(300);if(error)throw error;lista=data||[];erro=""}catch(e){lista=[];erro=limpar(e)}desenhar()}

function preco(t){switch(t.metodo){case"volume_m3":case"dimensoes":return`${eur(t.preco_m3)} / m³${Number(t.preco_minimo)>0?`, mínimo ${eur(t.preco_minimo)}`:""}`;
  case"cotacao":return"Cotação caso a caso";default:return eur(t.preco)}}
function alvo(t){return t.metodo==="categoria"?CAT[t.categoria]||t.categoria:t.metodo==="marca_modelo"?[t.marca,t.modelo].filter(Boolean).join(" "):t.metodo==="contentor"?`Contentor ${CONT[t.contentor]||t.contentor}`
  :t.metodo==="dimensoes"?`Até ${[t.comprimento_max,t.largura_max,t.altura_max].map(v=>v??"—").join(" × ")} m`:t.categoria?CAT[t.categoria]:"Todas"}
function extras(t){const x=[];if(Number(t.seguro_pct)>0)x.push(`seguro ${t.seguro_pct} %${Number(t.seguro_minimo)>0?` (mín. ${eur(t.seguro_minimo)})`:""}`);
  if(Number(t.inoperacional_valor)>0)x.push(`inoperacional +${t.inoperacional_tipo==="percentual"?t.inoperacional_valor+" %":eur(t.inoperacional_valor)}`);
  (t.taxas||[]).forEach(f=>x.push(`${f.nome} ${f.tipo==="percentual"?f.valor+" %":eur(f.valor)}`));if(Number(t.custo_operacional)>0)x.push(`custos operacionais ${eur(t.custo_operacional)}`);return x.join(" · ")}
function botoes(t){const b=(txt,a,cl="btn-secondary")=>`<button type="button" class="${cl}" ${a}>${txt}</button>`;if(!pode()||t.estado==="substituida")return"";
  if(modo==="admin")return(t.estado==="suspensa"?b("Reativar",`data-tv-estado="aprovada" data-id="${t.id}"`):b("Suspender",`data-tv-estado="suspensa" data-id="${t.id}"`,"btn-secondary tf-perigo"))
    +(t.empresa_id?"":b("Nova versão",`data-tv-versao="${t.id}"`));
  if(t.estado==="suspensa")return"";return b("Nova versão",`data-tv-versao="${t.id}"`)+(t.estado==="aprovada"?b("Desativar",`data-tv-estado="inativa" data-id="${t.id}"`):b("Reativar",`data-tv-estado="aprovada" data-id="${t.id}"`))}
function linha(t){const[e,c]=EST[t.estado]||[t.estado,"neutro"];
  return`<div class="tf-linha tv-linha"><div><strong>${esc(t.nome)}</strong><small>${esc(METODO[t.metodo]||t.metodo)} · ${esc(alvo(t))}${t.destino||t.origem?` · ${esc(t.origem||"qualquer origem")} → ${esc(t.destino||"qualquer destino")}`:""}${modo==="admin"?` · ${esc(t.empresas?.nome||"Referência Elolog")}`:""}</small>
    ${extras(t)?`<small>${esc(extras(t))}</small>`:""}${(t.servicos_incluidos||[]).length?`<small>Inclui: ${esc(t.servicos_incluidos.join(", "))}</small>`:""}</div>
    <div><b>${esc(preco(t))}</b><small>${t.prazo_dias?`${t.prazo_dias} dias`:"Prazo não indicado"}${t.modalidade?` · ${esc(t.modalidade)}`:""} · v${t.versao}</small></div>
    <div><span class="tf-estado ${c}">${esc(e)}</span></div><div class="tf-acoes">${botoes(t)}</div></div>`}

function desenhar(){const box=document.getElementById("tvCentro");if(!box)return;const vis=lista.filter(t=>verAntigas||t.estado!=="substituida");
  const ant=lista.length-lista.filter(t=>t.estado!=="substituida").length;
  box.innerHTML=`<div class="tf-topo"><p>${modo==="admin"?"Tarifas de transporte de viaturas de todos os prestadores e as referências gerais da Elolog.":
    "Preços para transportar viaturas (carros, motas, carrinhas). Cada tarifa entra logo em vigor; para mudar o preço guarde uma nova versão: os pedidos já feitos mantêm o preço."}
    Se faltar um dado de que o método precisa, o pedido segue para cotação manual — nunca se inventa um preço.</p>${pode()?`<button type="button" class="btn-primary" data-tv-novo="1">${modo==="admin"?"Nova referência geral":"Nova tarifa de viatura"}</button>`:""}</div>
    ${erro?`<p class="tf-nota">${esc(erro)}</p>`:vis.length?`<div class="tf-tabela">${vis.map(linha).join("")}</div>`:`<p class="tf-nota">Ainda não há tarifas de viaturas. Sem elas, os pedidos de viaturas vão para cotação manual.</p>`}
    ${ant?`<button type="button" class="btn-secondary tv-antigas" data-tv-antigas="1">${verAntigas?"Esconder":"Ver"} versões anteriores (${ant})</button>`:""}`}

function campo(id,rot,html){return`<div class="form-group"><label for="${id}">${rot}</label>${html}</div>`}
const inp=(id,v,a="")=>`<input id="${id}" value="${esc(v??"")}" ${a}>`,num=(id,v,a="")=>inp(id,v,`type="number" inputmode="decimal" min="0" step="0.01" ${a}`);
const sel=(id,o,v)=>`<select id="${id}">${Object.entries(o).map(([k,t])=>`<option value="${k}"${k===(v??"")?" selected":""}>${esc(t)}</option>`).join("")}</select>`;
function formulario(t){t=t||{metodo:"categoria",inoperacional_tipo:"fixo"};const taxas=(t.taxas||[]).map(f=>`${f.nome}; ${f.tipo==="percentual"?"%":"fixo"}; ${f.valor}`).join("\n");
  return`<form method="dialog" class="tv-form" novalidate><h3>${emEdicao?"Nova versão de «"+esc(t.nome)+"»":modo==="admin"?"Nova referência geral":"Nova tarifa de viatura"}</h3>
  <div class="form-grid tv-grelha">${campo("tvNome","Nome *",inp("tvNome",t.nome,'maxlength="120" required'))}${campo("tvMetodo","Método de cálculo *",sel("tvMetodo",METODO,t.metodo))}
  ${campo("tvCat","Categoria",sel("tvCat",{"":"—",...CAT},t.categoria))}${campo("tvMarca","Marca",inp("tvMarca",t.marca,'maxlength="60"'))}${campo("tvModelo","Modelo",inp("tvModelo",t.modelo,'maxlength="60"'))}
  ${campo("tvCont","Contentor",sel("tvCont",{"":"—",...CONT},t.contentor))}${campo("tvPreco","Preço (€)",num("tvPreco",t.preco))}${campo("tvPrecoM3","Preço por m³ (€)",num("tvPrecoM3",t.preco_m3))}
  ${campo("tvMin","Preço mínimo (€)",num("tvMin",t.preco_minimo))}${campo("tvMax","Preço máximo (€)",num("tvMax",t.preco_maximo))}
  ${campo("tvCompMax","Comprimento máx. (m)",num("tvCompMax",t.comprimento_max))}${campo("tvLargMax","Largura máx. (m)",num("tvLargMax",t.largura_max))}${campo("tvAltMax","Altura máx. (m)",num("tvAltMax",t.altura_max))}
  ${campo("tvOrig","Origem",inp("tvOrig",t.origem,'placeholder="Qualquer"'))}${campo("tvDest","Destino",inp("tvDest",t.destino,'placeholder="Qualquer"'))}
  ${campo("tvPrazo","Prazo (dias)",inp("tvPrazo",t.prazo_dias,'type="number" min="1" max="365" step="1"'))}${campo("tvMod","Modalidade",inp("tvMod",t.modalidade,'maxlength="60" placeholder="Ex.: Ro-Ro, contentor"'))}
  ${campo("tvSegPct","Seguro (% do valor)",num("tvSegPct",t.seguro_pct,'max="20"'))}${campo("tvSegMin","Seguro mínimo (€)",num("tvSegMin",t.seguro_minimo))}
  ${campo("tvInoTipo","Sobretaxa inoperacional",sel("tvInoTipo",{fixo:"Valor fixo (€)",percentual:"% do transporte"},t.inoperacional_tipo))}${campo("tvInoVal","Valor da sobretaxa",num("tvInoVal",t.inoperacional_valor))}
  ${campo("tvCustoOp","Custos operacionais (€)",num("tvCustoOp",t.custo_operacional))}${campo("tvFim","Válida até",inp("tvFim",t.validade_fim,'type="date"'))}</div>
  ${campo("tvServ","Serviços incluídos (separados por vírgulas)",inp("tvServ",(t.servicos_incluidos||[]).join(", ")))}${campo("tvExcl","Exclusões (separadas por vírgulas)",inp("tvExcl",(t.exclusoes||[]).join(", ")))}
  ${campo("tvTaxas","Taxas adicionais (uma por linha: nome; fixo ou %; valor)",`<textarea id="tvTaxas" rows="3" placeholder="Taxa portuária; fixo; 50">${esc(taxas)}</textarea>`)}
  ${emEdicao?campo("tvMotivo","Motivo da alteração *",inp("tvMotivo","",'maxlength="300" required')):""}<p class="tv-erro" id="tvErro" role="alert"></p>
  <div class="tv-botoes"><button type="button" class="btn-secondary" data-tv-fechar="1">Cancelar</button><button type="submit" class="btn-primary">Guardar</button></div></form>`}
function abrir(t){emEdicao=t||null;let d=document.getElementById("tvDialogo");if(!d){d=document.createElement("dialog");d.id="tvDialogo";d.className="tv-dialogo";document.body.append(d)}
  d.innerHTML=formulario(t);d.showModal();d.querySelector("#tvNome").focus()}

function ler(){const v=id=>document.getElementById(id)?.value.trim()||"",n=id=>v(id)===""?null:Number(v(id).replace(",","."));const lst=id=>v(id).split(",").map(x=>x.trim()).filter(Boolean).slice(0,20);
  const taxas=v("tvTaxas").split("\n").map(l=>l.split(";").map(x=>x.trim())).filter(p=>p[0]).map(([nome,tipo,valor])=>({nome:nome.slice(0,60),tipo:/%|perc/i.test(tipo||"")?"percentual":"fixo",valor:Number(String(valor||"").replace(",","."))}));
  const d={nome:v("tvNome"),metodo:v("tvMetodo"),categoria:v("tvCat")||null,marca:v("tvMarca")||null,modelo:v("tvModelo")||null,contentor:v("tvCont")||null,preco:n("tvPreco"),preco_m3:n("tvPrecoM3"),
    preco_minimo:n("tvMin")??0,preco_maximo:n("tvMax"),comprimento_max:n("tvCompMax"),largura_max:n("tvLargMax"),altura_max:n("tvAltMax"),origem:v("tvOrig")||null,destino:v("tvDest")||null,
    prazo_dias:n("tvPrazo"),modalidade:v("tvMod")||null,seguro_pct:n("tvSegPct")??0,seguro_minimo:n("tvSegMin")??0,inoperacional_tipo:v("tvInoTipo"),inoperacional_valor:n("tvInoVal")??0,
    custo_operacional:n("tvCustoOp")??0,validade_fim:v("tvFim")||null,servicos_incluidos:lst("tvServ"),exclusoes:lst("tvExcl"),taxas};
  const falta=!d.nome?"o nome":d.metodo==="categoria"&&(!d.categoria||d.preco==null)?"a categoria e o preço":d.metodo==="marca_modelo"&&(!d.marca||d.preco==null)?"a marca e o preço"
    :["volume_m3","dimensoes"].includes(d.metodo)&&d.preco_m3==null?"o preço por m³":d.metodo==="contentor"&&(!d.contentor||d.preco==null)?"o contentor e o preço":"";
  if(falta)throw new Error(`Indique ${falta}.`);if(taxas.some(t=>!Number.isFinite(t.valor)||t.valor<0))throw new Error("Cada taxa precisa de um valor numérico (ex.: «Taxa portuária; fixo; 50»).");
  if(Object.values(d).some(x=>typeof x==="number"&&(!Number.isFinite(x)||x<0)))throw new Error("Os valores têm de ser números positivos.");return d}

async function guardar(){const err=document.getElementById("tvErro");err.textContent="";try{const d=ler(),c=await sb();
  if(emEdicao){const m=document.getElementById("tvMotivo").value.trim();if(m.length<3)throw new Error("Indique o motivo da alteração: fica no histórico.");
    const{error}=await c.rpc("viatura_nova_versao",{p_base:emEdicao.id,p_dados:d,p_motivo:m});if(error)throw error}
  else{if(modo!=="admin"){const e=await P()?.minhaEmpresa?.();if(!e?.empresa_id)throw new Error("Não foi possível identificar a sua empresa.");d.empresa_id=e.empresa_id}else d.empresa_id=null;
    const{error}=await c.from("tarifas_viaturas").insert(d);if(error)throw error}
  document.getElementById("tvDialogo").close();aviso(emEdicao?"Nova versão guardada: já entra nas simulações.":"Tarifa guardada: já entra nas simulações.","success");carregar()}
  catch(e){err.textContent=limpar(e)}}

function pedirMotivo(id){let d=document.getElementById("tvDialogo");if(!d){d=document.createElement("dialog");d.id="tvDialogo";d.className="tv-dialogo";document.body.append(d)}emEdicao=null;
  d.innerHTML=`<form class="tv-form" data-tv-suspender="${esc(id)}" novalidate><h3>Suspender tarifa</h3>${campo("tvMotivoS","Motivo (o prestador vai lê-lo) *",'<textarea id="tvMotivoS" rows="3" maxlength="300" required></textarea>')}
  <p class="tv-erro" id="tvErro" role="alert"></p><div class="tv-botoes"><button type="button" class="btn-secondary" data-tv-fechar="1">Cancelar</button><button type="submit" class="btn-primary tf-perigo">Suspender</button></div></form>`;
  d.showModal();d.querySelector("textarea").focus()}
async function mudarEstado(id,estado,motivo){if(modo==="admin"&&estado==="suspensa"&&!motivo)return pedirMotivo(id);
  try{const{error}=await (await sb()).from("tarifas_viaturas").update({estado,...(motivo?{motivo_decisao:motivo.trim()}:{})}).eq("id",id);if(error)throw error;
    aviso(estado==="aprovada"?"Tarifa em vigor.":estado==="suspensa"?"Tarifa suspensa: deixa de entrar nas simulações.":"Tarifa desativada.","success");carregar()}catch(e){aviso(limpar(e),"error")}}

document.addEventListener("click",e=>{const x=e.target.closest("[data-tv-novo],[data-tv-versao],[data-tv-estado],[data-tv-antigas],[data-tv-fechar]");if(!x)return;const d=x.dataset;
  if(d.tvNovo)return abrir(null);if(d.tvVersao)return abrir(lista.find(t=>t.id===d.tvVersao));if(d.tvEstado)return mudarEstado(d.id,d.tvEstado);
  if(d.tvAntigas){verAntigas=!verAntigas;return desenhar()}if(d.tvFechar)return document.getElementById("tvDialogo")?.close()});
document.addEventListener("submit",e=>{if(!e.target.closest("#tvDialogo"))return;e.preventDefault();const s=e.target.dataset.tvSuspender;
  if(s){const m=document.getElementById("tvMotivoS").value.trim();if(m.length<3){document.getElementById("tvErro").textContent="Indique o motivo.";return}
    document.getElementById("tvDialogo").close();return mudarEstado(s,"suspensa",m)}guardar()});
window.elologTarifasViaturas={html(m){modo=m||"prestador";setTimeout(carregar,0);return`<div id="tvCentro" data-modo="${esc(modo)}"><p class="tf-nota">A carregar…</p></div>`},carregar};
})();
