/* Elolog — Ficha da operação (v100): próximo passo e ações de etapa.
   Mostra o que falta para avançar (calculado no servidor) e só ativa «Avançar» quando os requisitos estão cumpridos.
   Dispensar a aprovação (entrada direta no armazém) exige motivo de exceção; o cancelamento exige motivo e, se houver pagamentos, o valor retido. */
(function(){"use strict";
const F=()=>window.elologFichaDados,P=()=>window.elologProducao;
const esc=v=>String(v??"").replace(/[&<>"]/g,c=>({"&":"&amp;","<":"&lt;",">":"&gt;",'"':"&quot;"})[c]);
const aviso=(t,k)=>window.showPlatformNotice?.(t,k||"info");
const moeda=(v,m)=>{m=String(m||"EUR").toUpperCase();try{return Number(v).toLocaleString("pt-PT",{style:"currency",currency:m})}catch(_){return Number(v).toFixed(2)+" "+m}};
const B=(k,t,extra,p)=>`<button type="button" class="${p?"btn-primary":"btn-secondary"}" data-fa="${k}" ${extra||""}>${t}</button>`;

function passo(f){if(f.demo)return`<div class="fo-passo-in"><p class="fo-nota">Demonstração: a ficha mostra os dados guardados neste navegador. As ações de etapa ficam disponíveis com o servidor.</p></div>`;
  const e=f.encomenda,N=F().nomeEstado,adm=f.papel==="administracao",acoes=[];
  /* v144: encomenda à espera de recolha: o único passo é escolher quem vai buscar a carga */
  if(e.estado==="agendamento")return`<div class="fo-passo-in"><h5>Próximo passo</h5>${adm?'<p class="fo-nota">A empresa prestadora escolhe o operador de terreno que vai buscar a carga.</p>':
    `<p class="fo-nota">A encomenda está pronta para recolha. Escolha o operador de terreno e o dia: ele recebe o serviço no telemóvel.</p><div class="fo-acoes">${B("atribuir","Atribuir operador de recolha",'',1)}</div>`}
    ${f.pode_cancelar&&!adm?`<div class="fo-acoes fo-secundarias">${B("avancar","Cancelar encomenda",'data-para="cancelada"')}</div>`:""}</div>`;
  if(!adm){const a=f.armazem;if(e.estado==="recolha")acoes.push(B("atribuir","Operador de recolha"));
    if(["aprovacao","recolha","armazenamento"].includes(e.estado)&&!(a?.confirmado&&a?.carga_conferida))acoes.push(B("rececao","Confirmar receção no armazém"));
    if(["armazenamento","expedicao"].includes(e.estado))acoes.push(B("expedicao",e.navio?"Alterar navio e viagem":"Associar navio e viagem"));
    if(e.estado==="destino"&&f.tarefa_destino?.estado!=="concluida")acoes.push(B("processamento","Concluir processamento no destino",'',1));
    if(e.estado==="disponivel"&&!f.entrega?.identificacao)acoes.push(B("levantamento","Confirmar levantamento",'',1))}
  /* v180: pagar antes de expedir (00210) — só falta o pagamento e quem está é o administrador da empresa → pode expedir com motivo */
  const prox=(f.proximos||[]).map(p=>{let falta=(p.falta||[]).filter(x=>!/motivo de exceção/.test(x)).map(x=>x==="primeiro pagamento"?"primeiro pagamento confirmado pelo financeiro":x);
    const soPag=p.para==="expedicao"&&f.papel==="admin_empresa"&&falta.length&&falta.every(x=>/^pagamento total do cliente/.test(x));const ok=p.permitido&&(!falta.length||soPag);
    const rot=p.excecao?"Entrada direta no armazém (dispensar aprovação)":soPag?"Expedir sem pagamento total (indique o motivo)":`Avançar para ${N(p.para)}`;
    return`<div class="fo-prox ${ok?"ok":""}">${adm||!p.permitido?`<strong>${esc(rot)}</strong>`:B("avancar",rot,`data-para="${esc(p.para)}" data-exc="${p.excecao?1:soPag?"pag":""}" ${ok?"":"disabled"}`,ok&&!p.excecao&&!soPag)}
      ${falta.length?`<small>Falta: ${falta.map(esc).join(", ")}</small>`:`<small>${p.permitido||adm?"Requisitos cumpridos.":"A sua função não executa esta etapa."}</small>`}</div>`}).join("");
  return`<div class="fo-passo-in"><h5>Próximo passo</h5>${adm?'<p class="fo-nota">Só a empresa prestadora executa as etapas; a administração acompanha.</p>':""}
    ${acoes.length?`<div class="fo-acoes">${acoes.join("")}</div>`:""}${prox||'<p class="fo-nota">Sem etapas seguintes.</p>'}
    ${f.pode_cancelar&&!adm?`<div class="fo-acoes">${B("avancar","Cancelar encomenda",'data-para="cancelada"')}</div>`:""}</div>`}

function janela(titulo,f,html,txtOk,fazer){const j=P().janela({eyebrow:"ENCOMENDA "+f.encomenda.codigo,titulo});
  j.mostrar(html+'<p class="campo-erro" id="faErro" role="alert"></p>',[{texto:"Voltar",acao:()=>j.fechar()},{texto:txtOk,principal:true,acao:async()=>{
    try{await fazer();j.fechar()}catch(x){document.getElementById("faErro").textContent=F().erro(x)}}}]);return j}
const v=id=>(document.getElementById(id)?.value||"").trim();
const campo=(id,rot,tipo,x)=>`<div class="pc-campo"><label for="${id}">${rot}</label><input id="${id}" type="${tipo||"text"}" ${x||""}></div>`;

function clique(ev,f,depois){const b=ev.target.closest("[data-fa]");if(!b||b.disabled||!f)return;const k=b.dataset.fa,e=f.encomenda,N=F().nomeEstado;
  const ok=t=>{aviso(t,"success");depois()};
  if(k==="avancar"){const para=b.dataset.para,exc=!!b.dataset.exc,canc=para==="cancelada",pago=Number(f.financeiro?.pago)||0,podeReter=["admin_empresa","financeiro"].includes(f.papel);
    janela(canc?"Cancelar encomenda":exc?(b.dataset.exc==="pag"?"Expedir sem pagamento total":"Entrada direta no armazém"):`Avançar para ${N(para)}`,f,
      `<p class="ed-intro">${N(e.estado)} <b>${N(para)}</b>. Fica no histórico com data, hora, responsável e prestador.</p>
      ${exc?`<div class="pc-campo"><label for="faExc">Motivo de exceção * <small>(${b.dataset.exc==="pag"?"expedir sem o pagamento total, ex.: crédito acordado ou pagamento no destino":"dispensa a aprovação"})</small></label><textarea id="faExc" rows="2" maxlength="300"></textarea></div>`:""}
      <div class="pc-campo"><label for="faNota">${canc?"Motivo do cancelamento *":"Observações"}</label><textarea id="faNota" rows="2" maxlength="500"></textarea></div>
      ${canc&&pago>0&&!podeReter?`<p class="ed-intro">O cliente pagou ${moeda(pago,e.moeda)}. Ao cancelar, o valor fica todo como reembolso pendente. Para reter parte, peça ao administrador da empresa ou ao financeiro.</p>`:""}
      ${canc&&pago>0&&podeReter?`<div class="pc-campo"><label for="faRet">Valor retido <small>(pago: ${moeda(pago,e.moeda)}; o resto fica como reembolso pendente${Number(f.financeiro?.comissao)>0?"; a ELOLog cobra 3 % do valor retido":""})</small></label><input id="faRet" type="number" min="0" max="${pago}" step="0.01" value="0"></div>`:""}
      <div class="pc-campo"><label for="faDoc">Documento ou comprovativo <small>(opcional)</small></label><input id="faDoc" type="file" accept=".pdf,.jpg,.jpeg,.png"></div>`,
      canc?"Cancelar encomenda":"Avançar",async()=>{if(exc&&v("faExc").length<5)throw new Error("Indique o motivo de exceção.");if(canc&&v("faNota").length<5)throw new Error("Indique o motivo do cancelamento.");
        if(canc){const ret=pago>0&&podeReter?Number(v("faRet")||0):0;if(!(ret>=0&&ret<=pago+0.005))throw new Error("O valor retido tem de estar entre 0 e o que o cliente pagou.");
          const r=await F().cancelar(f,v("faNota"),ret,document.getElementById("faDoc").files[0]);ok(Number(r?.a_devolver)>0?`Encomenda cancelada. Ficou ${moeda(r.a_devolver,e.moeda)} como reembolso pendente.`:"Encomenda cancelada.");return}
        await F().avancar(f,para,v("faNota"),document.getElementById("faDoc").files[0],exc?v("faExc"):null);ok(`Encomenda em ${N(para)}.`)});return}
  if(k==="atribuir"){atribuir(f,ok);return}
  if(k==="rececao"){rececao(f,ok);return}
  if(k==="expedicao"){janela("Navio, viagem e datas",f,`<div class="pc-grelha">${campo("faNavio","Navio *","text",`value="${esc(e.navio||"")}" maxlength="80"`)}${campo("faViagem","Viagem *","text",`value="${esc(e.viagem||"")}" maxlength="40"`)}
      ${campo("faPart","Partida prevista *","date",`value="${esc(e.partida_prevista||"")}"`)}${campo("faCheg","Chegada prevista","date",`value="${esc(e.chegada_prevista||"")}"`)}</div>`,
      "Guardar",async()=>{await F().expedicao(f,{navio:v("faNavio"),viagem:v("faViagem"),partida:v("faPart")||null,chegada:v("faCheg")||null});ok("Expedição associada.")});return}
  if(k==="processamento"){janela("Processamento no destino",f,`<p class="ed-intro">Confirme que a carga foi conferida no destino e está pronta para ser disponibilizada ao cliente.</p>
      <div class="pc-campo"><label for="faNota">Observações</label><textarea id="faNota" rows="2" maxlength="300"></textarea></div>`,"Concluir",async()=>{await F().processamento(f,v("faNota"));ok("Processamento concluído. Pode avançar para Disponível.")});return}
  if(k==="levantamento"){janela("Confirmar levantamento",f,`<div class="pc-campo"><label for="faId">Identificação de quem levanta * <small>(nome e documento)</small></label><input id="faId" maxlength="120"></div>
      <div class="pc-campo"><label for="faDoc">Comprovativo de entrega assinado *</label><input id="faDoc" type="file" accept=".pdf,.jpg,.jpeg,.png"></div>`,
      "Confirmar",async()=>{await F().levantamento(f,v("faId"),document.getElementById("faDoc").files[0]);ok("Levantamento confirmado. Pode avançar para Levantado.")})}}
/* v290: a receção diz em que armazém fica a carga (antes gravava sempre sem armazém); escolhido sozinho quando a empresa só tem um */
async function rececao(f,ok){const e=f.encomenda,q=e.quantidade,sb=await P().sb(),emp=await P().minhaEmpresa();
  const{data:arms}=await sb.from("armazens").select("id,nome").eq("empresa_id",emp?.empresa_id).eq("ativo",true).order("nome");const lista=arms||[],atual=f.armazem?.armazem_id||(lista.length===1?lista[0].id:"");
  const escolha=lista.length?`<div class="pc-campo"><label for="faArm">Armazém *</label><select id="faArm"><option value="">Escolher…</option>${lista.map(a=>`<option value="${esc(a.id)}"${a.id===atual?" selected":""}>${esc(a.nome)}</option>`).join("")}</select></div>`:"";
  janela("Confirmar receção no armazém",f,`<div class="pc-grelha">${escolha}${campo("faQt","Quantidade recebida *","number",`min="0" step="1" value="${q??""}"`)}${campo("faLoc","Localização no armazém")}
      <div class="pc-campo ed-largo"><label><input id="faConf" type="checkbox"> Carga conferida (estado, etiquetas e volumes)</label></div>
      <div class="pc-campo ed-largo"><label for="faOc">Ocorrências ${q!=null?`<small>(obrigatório se não forem ${q} volumes)</small>`:""}</label><textarea id="faOc" rows="2" maxlength="500"></textarea></div></div>`,
      "Confirmar receção",async()=>{const n=v("faQt");if(lista.length&&!v("faArm"))throw new Error("Escolha o armazém.");if(n==="")throw new Error("Indique a quantidade recebida.");
        await F().rececao(f,{quantidade:Math.round(Number(n)),conferida:document.getElementById("faConf").checked,ocorrencias:v("faOc"),localizacao:v("faLoc"),armazem:v("faArm")||null});ok("Receção registada.")})}
/* v144: atribuir a recolha a um operador de terreno (trabalhos_terreno) e passar a encomenda para «Recolha» */
async function atribuir(f,ok){const e=f.encomenda,sb=await P().sb(),emp=await P().minhaEmpresa();
  const{data:ops}=await sb.from("funcionarios").select("id,nome,papel,ativo").eq("empresa_id",emp?.empresa_id).eq("ativo",true).in("papel",["operador_terreno","operador","admin_empresa"]).order("nome");
  const lista=(ops||[]).sort((x,y)=>(x.papel!=="operador_terreno")-(y.papel!=="operador_terreno"));
  if(!lista.length){aviso("Ainda não há operadores de terreno ativos. Crie um em Funcionários.","warning");return}
  const{data:ja}=await sb.from("trabalhos_terreno").select("id,operador_id,data,notas").eq("encomenda_id",e.id).eq("tipo","recolha").in("estado",["planeada","em_curso"]).limit(1);const atual=ja?.[0];
  const hoje=new Date().toISOString().slice(0,10),dia=atual?.data||(e.data_prevista&&e.data_prevista>=hoje?e.data_prevista:hoje);
  janela("Atribuir operador de recolha",f,`<p class="ed-intro">Recolha em <b>${esc(e.morada_recolha||e.origem||"morada por indicar")}</b>.</p><div class="pc-grelha">
    <div class="pc-campo"><label for="faOp">Operador de terreno *</label><select id="faOp"><option value="">Escolher…</option>${lista.map(o=>`<option value="${esc(o.id)}"${atual?.operador_id===o.id?" selected":""}>${esc(o.nome)}${o.papel==="operador_terreno"?"":" (escritório)"}</option>`).join("")}</select></div>
    ${campo("faDia","Dia da recolha *","date",`value="${esc(dia)}" min="${hoje}"`)}
    <div class="pc-campo ed-largo"><label for="faNota">Indicações para o operador</label><textarea id="faNota" rows="2" maxlength="300" placeholder="Ex.: ligar antes de chegar">${esc(atual?.notas||"")}</textarea></div></div>`,
    atual?"Guardar":"Atribuir recolha",async()=>{const op=v("faOp"),d=v("faDia");if(!op)throw new Error("Escolha o operador de terreno.");if(!d)throw new Error("Indique o dia da recolha.");
      const nome=lista.find(o=>o.id===op)?.nome||"";
      const reg={operador_id:op,data:d,notas:v("faNota")||null};
      const{error}=atual?await sb.from("trabalhos_terreno").update(reg).eq("id",atual.id):await sb.from("trabalhos_terreno").insert({empresa_id:emp.empresa_id,encomenda_id:e.id,tipo:"recolha",estado:"planeada",...reg});if(error)throw error;
      if(e.estado==="agendamento")await F().avancar(f,"recolha",`Recolha atribuída a ${nome} para ${new Date(d+"T12:00").toLocaleDateString("pt-PT")}.${v("faNota")?" "+v("faNota"):""}`,null,null);
      ok(`Recolha atribuída a ${nome}.`)})}
window.elologFichaAcoes={passo,clique};
})();
