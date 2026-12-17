/* Elolog — Centro de Comando: «Encomendas», todas as encomendas de todos os prestadores numa tabela única.
   Antes era preciso escolher primeiro a empresa (Operações). Lê a tabela encomendas com a permissão de leitura da administração
   (política admin_plataforma_le e colunas autorizadas desde a migração 20261217930000), com filtros, ordenação e paginação
   no servidor. «Abrir» mostra a ficha da operação (encomenda_ficha), onde estão as ações. Em demonstração usa as encomendas
   locais da demonstração e diz que são de exemplo. */
(function(){"use strict";
const C=()=>window.elologCC;
const COLS="id,codigo,estado,suspensa,origem,destino,cliente_nome,empresa_id,preco_total,moeda,created_at,chegada_prevista,navio";
const ORDEM={codigo:"codigo",estado:"estado",criada:"created_at",chegada:"chegada_prevista",valor:"preco_total"};

async function servidor({filtros:f,ordem,pagina,porPagina}){const c=await C().sb();
  let q=c.from("encomendas").select(COLS,{count:"exact"});
  if(f.estado==="ativas")q=q.not("estado","in","(entregue,cancelada)");else if(f.estado)q=q.eq("estado",f.estado);
  if(f.empresa)q=q.eq("empresa_id",f.empresa);
  if(f.suspensa==="sim")q=q.eq("suspensa",true);
  q=C().intervalo(q,"created_at",f);
  const t=C().limpo(f.texto);if(t)q=q.or(["codigo","cliente_nome","origem","destino","navio"].map(k=>`${k}.ilike.*${t}*`).join(","));
  const o=ordem&&ORDEM[ordem.k]||"created_at";q=q.order(o,{ascending:!!(ordem&&ordem.asc),nullsFirst:false}).order("codigo",{ascending:false});
  const de=(pagina-1)*porPagina,r=C().resposta(await q.range(de,de+porPagina-1));
  return{linhas:(r.data||[]).map(x=>({...x,prestador:C().nomeEmpresa(x.empresa_id)})),total:r.count||0}}

/* demonstração: as encomendas locais (operations, global da demonstração), com os mesmos filtros, sem servidor */
function local({filtros:f,ordem,pagina,porPagina}){const ops=typeof operations!=="undefined"&&Array.isArray(operations)?operations:[];
  const norm=v=>String(v||"").toLowerCase(),t=norm(f.texto);
  let l=ops.map(o=>({codigo:o.id,estado:null,estadoTexto:o.status||o.stage||"",suspensa:false,origem:o.origin,destino:o.destination,cliente_nome:o.client,prestador:o.provider,
    preco_total:o.amount??null,moeda:"EUR",created_at:o.date||null,chegada_prevista:null}))
    .filter(x=>(!t||norm([x.codigo,x.cliente_nome,x.origem,x.destino,x.prestador].join(" ")).includes(t))&&(!f.desde||String(x.created_at||"")>=f.desde)&&(!f.ate||String(x.created_at||"")<=f.ate));
  if(ordem){const k={codigo:"codigo",criada:"created_at",valor:"preco_total"}[ordem.k];if(k)l.sort((a,b)=>String(a[k]??"").localeCompare(String(b[k]??""),"pt",{numeric:true})*(ordem.asc?1:-1))}
  return{linhas:l.slice((pagina-1)*porPagina,pagina*porPagina),total:l.length}}

async function montar(corpo,acoes){const cc=C(),real=cc.real(),esc=cc.esc;let emp=[];
  if(real)try{emp=await cc.listaEmpresas()}catch(_){}
  const estado=r=>r.estado?cc.etiqueta(cc.ESTADO[r.estado]||r.estado,cc.TOM_ESTADO[r.estado])+(r.suspensa?" "+cc.etiqueta("Suspensa","erro"):""):cc.etiqueta(r.estadoTexto||"—","neutro");
  const vista=window.EloUI.tabela(corpo,{nome:"Encomendas",csv:"encomendas-elolog.csv",porPagina:25,ordem:{k:"criada",asc:false},
    aviso:real?"":"Demonstração: encomendas de exemplo guardadas neste navegador.",
    filtros:[{k:"texto",t:"Pesquisar",ph:"Código, cliente, rota ou navio"},
      {k:"estado",t:"Estado",tipo:"opcoes",opcoes:[["ativas","Em curso (todas)"]].concat(Object.entries(cc.ESTADO)),todos:"Todos os estados"},
      ...(real?[{k:"empresa",t:"Prestador",tipo:"opcoes",opcoes:emp.map(e=>[e.id,e.nome]),todos:"Todos os prestadores"},
        {k:"suspensa",t:"Situação",tipo:"opcoes",opcoes:[["sim","Só suspensas"]],todos:"Todas"}]:[]),
      {k:"desde",t:"Criada desde",tipo:"data"},{k:"ate",t:"Até",tipo:"data"}],
    colunas:[{k:"codigo",t:"Encomenda",ord:true,html:r=>`<strong>${esc(r.codigo)}</strong><small class="cc-sub">${esc(r.cliente_nome||"Cliente sem nome")}</small>`,csv:r=>r.codigo},
      {k:"cliente",t:"Cliente",cls:"cc-so-csv",html:r=>esc(r.cliente_nome||""),csv:r=>r.cliente_nome||""},
      {k:"rota",t:"Rota",cls:"cc-curto",html:r=>`${esc(r.origem||"—")} <span aria-label="para">→</span> ${esc(r.destino||"—")}`,csv:r=>`${r.origem||""} → ${r.destino||""}`},
      {k:"prestador",t:"Prestador",html:r=>esc(r.prestador||"—")},
      {k:"estado",t:"Estado",ord:real,html:estado,csv:r=>(cc.ESTADO[r.estado]||r.estadoTexto||"")+(r.suspensa?" (suspensa)":"")},
      {k:"criada",t:"Criada",ord:true,html:r=>esc(cc.dia(r.created_at)),csv:r=>r.created_at||""},
      {k:"chegada",t:"Chegada prevista",ord:real,html:r=>esc(r.chegada_prevista?cc.dia(r.chegada_prevista):"—")+(r.navio?`<small class="cc-sub">${esc(r.navio)}</small>`:""),csv:r=>r.chegada_prevista||""},
      {k:"valor",t:"Valor",ord:true,cls:"cc-num",html:r=>esc(cc.dinheiro(r.preco_total,r.moeda)),csv:r=>r.preco_total==null?"":String(r.preco_total).replace(".",",")}],
    vazio:{titulo:"Ainda não há encomendas",texto:"As encomendas aparecem aqui quando um cliente aceita uma proposta ou um prestador cria uma encomenda."},
    rotuloAbrir:"Ver ficha",aoAbrir:r=>{if(window.elologFicha?.abrir)window.elologFicha.abrir(r.codigo);else window.showPlatformNotice?.("A ficha da operação não está disponível nesta sessão.","info")},
    carregar:real?servidor:local});
  acoes.innerHTML='<button type="button" class="btn-secondary" data-cc-atualizar>Atualizar</button>';acoes.querySelector("button").onclick=()=>vista.recarregar();
  return vista}

C().registar("encomendas",{id:"adminCcEncomendas",titulo:"Encomendas",descricao:"Todas as encomendas da plataforma, de todos os prestadores, com pesquisa e filtros.",montar,demo:true});
})();
