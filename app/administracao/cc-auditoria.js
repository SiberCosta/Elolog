/* Elolog — Centro de Comando: «Registo de auditoria», a tabela auditoria inteira com filtros e paginação no servidor.
   Antes a página «Segurança e auditoria» mostrava só os últimos 50 eventos. Lê com a permissão admin_plataforma_le (só leitura;
   o registo não pode ser alterado nem apagado). «Ver» mostra o que mudou, campo a campo (antes → depois), escondendo valores
   de campos sensíveis (segredos, códigos, PIN, hashes), mesmo que a linha os tenha. */
(function(){"use strict";
const C=()=>window.elologCC;
const COLS="id,empresa_id,user_id,papel,acao,entidade,entidade_id,motivo,created_at";
const ENT={encomendas:"Encomendas",pagamentos:"Pagamentos",empresas:"Prestadores",clientes:"Clientes",funcionarios:"Funcionários",subscricoes:"Subscrições",
  faturas_plataforma:"Faturas da plataforma",regras_comissao:"Regras de comissão",tarifas:"Tarifas",simulacoes:"Simulações",viagens_maritimas:"Viagens marítimas",
  administradores_plataforma:"Equipa ELOLog",codigos_reserva:"Códigos de reserva",codigos_email:"Códigos por email",dispositivos_confiaveis:"Dispositivos",
  "auth.mfa_factors":"Segundo fator (MFA)",empresa_segredos:"Segredos da empresa",webhooks:"Webhooks"};
const PAPEL={admin_empresa:"Administrador da empresa",operador:"Operador",operador_terreno:"Operador de terreno",armazem:"Armazém",financeiro:"Financeiro",admin:"Administração ELOLog",cliente:"Cliente"};
const SENSIVEL=/segredo|secret|chave|key|token|hash|senha|password|pin|codigo_email|otp|iban/i;
let pessoas=null;
async function nomes(){if(pessoas)return pessoas;pessoas={};const c=await C().sb();
  const[f,e]=await Promise.all([c.from("funcionarios").select("id,nome"),c.rpc("equipa_plataforma").then(r=>r,()=>({data:[]}))]);
  (f.data||[]).forEach(x=>pessoas[x.id]=x.nome);(Array.isArray(e.data)?e.data:e.data?.lista||[]).forEach(x=>{if(x?.user_id||x?.id)pessoas[x.user_id||x.id]=x.nome});return pessoas}
const quem=r=>(pessoas&&pessoas[r.user_id])||(r.papel?PAPEL[r.papel]||r.papel:r.user_id?"Utilizador "+String(r.user_id).slice(0,8):"Sistema");
const acao=a=>String(a||"").replace(/_/g," ").replace(/^./,c=>c.toUpperCase());

async function carregar({filtros:f,ordem,pagina,porPagina}){const c=await C().sb();
  let q=c.from("auditoria").select(COLS,{count:"exact"});
  if(f.entidade)q=q.eq("entidade",f.entidade);if(f.empresa)q=q.eq("empresa_id",f.empresa);
  q=C().intervalo(q,"created_at",f);
  const t=C().limpo(f.texto);if(t)q=q.or(["acao","entidade_id","motivo","papel"].map(k=>`${k}.ilike.*${t}*`).join(","));
  q=q.order(ordem?.k==="acao"?"acao":"id",{ascending:!!ordem?.asc});
  const de=(pagina-1)*porPagina,r=C().resposta(await q.range(de,de+porPagina-1));
  return{linhas:r.data||[],total:r.count||0}}

/* esconde campos sensíveis a qualquer profundidade (objetos e listas aninhados), antes de mostrar o valor */
const tapar=(v,n=0)=>n>8||v==null||typeof v!=="object"?v:Array.isArray(v)?v.map(x=>tapar(x,n+1)):Object.fromEntries(Object.entries(v).map(([k,x])=>[k,SENSIVEL.test(k)?"[oculto]":tapar(x,n+1)]));
function valor(k,v){if(v==null)return"—";if(SENSIVEL.test(k))return"[oculto]";v=tapar(v);const s=typeof v==="object"?JSON.stringify(v):String(v);return s.length>300?s.slice(0,300)+"…":s}
async function detalhe(r){const cc=C(),esc=cc.esc;let x=r;
  try{const c=await cc.sb();x=cc.resposta(await c.from("auditoria").select("antes,depois").eq("id",r.id).single()).data||{}}catch(e){x={}}
  const a=x.antes&&typeof x.antes==="object"?x.antes:{},d=x.depois&&typeof x.depois==="object"?x.depois:{};
  const chaves=[...new Set([...Object.keys(a),...Object.keys(d)])].filter(k=>JSON.stringify(a[k])!==JSON.stringify(d[k])&&!/^(updated_at)$/.test(k));
  const tabela=chaves.length?`<div class="table-wrapper"><table class="cc-tabela cc-dif sem-cartoes" data-cartoes="nao"><caption class="sr-only">Campos alterados</caption><thead><tr><th scope="col">Campo</th><th scope="col">Antes</th><th scope="col">Depois</th></tr></thead><tbody>${chaves.map(k=>`<tr><td data-r="Campo"><code>${esc(k)}</code></td><td data-r="Antes">${esc(valor(k,a[k]))}</td><td data-r="Depois">${esc(valor(k,d[k]))}</td></tr>`).join("")}</tbody></table></div>`
    :'<p class="cc-texto">Este evento não guarda campos alterados (por exemplo, uma entrada ou um envio).</p>';
  const l=(t,v)=>v?`<div><dt>${esc(t)}</dt><dd>${esc(v)}</dd></div>`:"";
  window.EloUI.ficha(acao(r.acao),`<dl class="cc-dados">${l("Quando",cc.hora(r.created_at))}${l("Quem",quem(r))}${l("Função",PAPEL[r.papel]||r.papel)}${l("Prestador",cc.nomeEmpresa(r.empresa_id))}
    ${l("Entidade",ENT[r.entidade]||r.entidade)}${l("Registo",r.entidade_id)}${l("Motivo",r.motivo)}</dl><h3 class="cc-sub-tit">O que mudou</h3>${tabela}`)}

async function montar(corpo,acoes){const cc=C(),esc=cc.esc;let emp=[];try{[emp]=await Promise.all([cc.listaEmpresas(),nomes()])}catch(_){}
  const vista=window.EloUI.tabela(corpo,{nome:"Registo de auditoria",csv:"auditoria-elolog.csv",porPagina:50,ordem:{k:"quando",asc:false},
    aviso:"O registo não pode ser alterado nem apagado. Valores de campos sensíveis aparecem como «[oculto]».",
    filtros:[{k:"texto",t:"Pesquisar",ph:"Ação, registo, função ou motivo"},{k:"entidade",t:"Entidade",tipo:"opcoes",opcoes:Object.entries(ENT),todos:"Todas"},
      {k:"empresa",t:"Prestador",tipo:"opcoes",opcoes:emp.map(e=>[e.id,e.nome]),todos:"Todos"},{k:"desde",t:"Desde",tipo:"data"},{k:"ate",t:"Até",tipo:"data"}],
    colunas:[{k:"quando",t:"Quando",ord:true,html:r=>esc(cc.hora(r.created_at)),csv:r=>r.created_at},
      {k:"acao",t:"Ação",ord:true,html:r=>`<strong>${esc(acao(r.acao))}</strong>`,csv:r=>r.acao},
      {k:"entidade",t:"Entidade",html:r=>`${esc(ENT[r.entidade]||r.entidade||"—")}${r.entidade_id?`<small class="cc-sub">${esc(String(r.entidade_id).slice(0,36))}</small>`:""}`,csv:r=>`${r.entidade||""} ${r.entidade_id||""}`.trim()},
      {k:"quem",t:"Quem",html:r=>esc(quem(r)),csv:quem},
      {k:"prestador",t:"Prestador",html:r=>esc(cc.nomeEmpresa(r.empresa_id)||"—"),csv:r=>cc.nomeEmpresa(r.empresa_id)},
      {k:"motivo",t:"Motivo",cls:"cc-longo",html:r=>esc(r.motivo||"—")}],
    vazio:{titulo:"Sem eventos registados",texto:"Cada alteração feita na plataforma fica aqui registada automaticamente."},
    rotuloAbrir:"Ver",aoAbrir:detalhe,carregar});
  acoes.innerHTML='<button type="button" class="btn-secondary">Atualizar</button>';acoes.querySelector("button").onclick=()=>vista.recarregar();
  return vista}

C().registar("auditoria",{id:"adminCcAuditoria",titulo:"Registo de auditoria",descricao:"Quem fez o quê, quando e o que mudou, em toda a plataforma.",montar});
})();
