/* Elolog — Centro de Comando: «Rede logística», armazéns e saídas marítimas de todos os prestadores.
   Só leitura, com a permissão de leitura da administração (armazens: admin_plataforma_le; viagens_maritimas: viagens_gerir_ler).
   Os prestadores continuam a gerir os seus armazéns e calendário; o que o site mostra decide-se em «Site público». */
(function(){"use strict";
const C=()=>window.elologCC;
const EST_V={planeada:["Planeada","neutro"],aberta:["Aberta a carga","ok"],lotada:["Lotada","aviso"],atrasada:["Atrasada","erro"],partiu:["Partiu","info"],chegou:["Chegou","ok"],cancelada:["Cancelada","neutro"]};

async function viagens({filtros:f,ordem,pagina,porPagina}){const cc=C(),c=await cc.sb();
  let q=c.from("viagens_maritimas").select("id,empresa_id,navio,viagem,linha,sentido,porto_origem,porto_destino,partida,chegada,fecho_carga,estado,publicada",{count:"exact"});
  if(f.empresa)q=q.eq("empresa_id",f.empresa);if(f.estado)q=q.eq("estado",f.estado);
  if(f.quando==="futuras")q=q.gte("partida",new Date().toISOString().slice(0,10));else if(f.quando==="passadas")q=q.lt("partida",new Date().toISOString().slice(0,10));
  const t=cc.limpo(f.texto);if(t)q=q.or(["navio","viagem","linha","porto_origem","porto_destino"].map(k=>`${k}.ilike.*${t}*`).join(","));
  q=q.order(ordem?.k==="chegada"?"chegada":"partida",{ascending:ordem?ordem.asc:true,nullsFirst:false});
  const de=(pagina-1)*porPagina,r=cc.resposta(await q.range(de,de+porPagina-1));return{linhas:r.data||[],total:r.count||0}}

async function armazens({filtros:f,pagina,porPagina}){const cc=C(),c=await cc.sb();
  let q=c.from("armazens").select("id,empresa_id,nome,morada,ativo,created_at",{count:"exact"});
  if(f.empresa)q=q.eq("empresa_id",f.empresa);if(f.ativo)q=q.eq("ativo",f.ativo==="sim");
  const t=cc.limpo(f.texto);if(t)q=q.or(["nome","morada"].map(k=>`${k}.ilike.*${t}*`).join(","));
  const de=(pagina-1)*porPagina,r=cc.resposta(await q.order("nome").range(de,de+porPagina-1));return{linhas:r.data||[],total:r.count||0}}

async function montar(corpo,acoes){const cc=C(),esc=cc.esc;let emp=[];try{emp=await cc.listaEmpresas()}catch(_){}
  const optEmp={k:"empresa",t:"Prestador",tipo:"opcoes",opcoes:emp.map(e=>[e.id,e.nome]),todos:"Todos"};
  corpo.innerHTML='<section aria-labelledby="ccRedeV"><h3 id="ccRedeV" class="cc-sub-tit">Saídas marítimas</h3><div id="ccRedeViagens"></div></section><section aria-labelledby="ccRedeA" class="cc-bloco"><h3 id="ccRedeA" class="cc-sub-tit">Armazéns</h3><div id="ccRedeArmazens"></div></section>';
  const v=window.EloUI.tabela("ccRedeViagens",{nome:"Saídas marítimas",csv:"saidas-elolog.csv",porPagina:15,
    filtros:[{k:"texto",t:"Pesquisar",ph:"Navio, viagem, linha ou porto"},optEmp,{k:"quando",t:"Período",tipo:"opcoes",valor:"futuras",opcoes:[["futuras","Próximas saídas"],["passadas","Saídas passadas"]],todos:"Todas"},
      {k:"estado",t:"Estado",tipo:"opcoes",opcoes:Object.entries(EST_V).map(([k,x])=>[k,x[0]]),todos:"Todos"}],
    colunas:[{k:"navio",t:"Navio",html:r=>`<strong>${esc(r.navio||"—")}</strong><small class="cc-sub">${esc([r.viagem&&"viagem "+r.viagem,r.linha].filter(Boolean).join(", "))}</small>`,csv:r=>`${r.navio||""} ${r.viagem||""}`.trim()},
      {k:"rota",t:"Rota",cls:"cc-curto",html:r=>`${esc(r.porto_origem||"—")} → ${esc(r.porto_destino||"—")}`},
      {k:"prestador",t:"Prestador",html:r=>esc(cc.nomeEmpresa(r.empresa_id)||"—")},
      {k:"fecho",t:"Fecho de carga",html:r=>esc(cc.dia(r.fecho_carga)),csv:r=>r.fecho_carga||""},
      {k:"partida",t:"Partida",ord:true,html:r=>esc(cc.dia(r.partida)),csv:r=>r.partida||""},
      {k:"chegada",t:"Chegada",ord:true,html:r=>esc(cc.dia(r.chegada)),csv:r=>r.chegada||""},
      {k:"estado",t:"Estado",html:r=>(EST_V[r.estado]?cc.etiqueta(...EST_V[r.estado]):cc.etiqueta(r.estado||"Planeada","neutro"))+(r.publicada?"":" "+cc.etiqueta("Não publicada","neutro")),
        csv:r=>(EST_V[r.estado]?.[0]||r.estado||"")+(r.publicada?"":" (não publicada)")}],
    vazio:{titulo:"Sem saídas registadas",texto:"Os prestadores registam as saídas no calendário marítimo da sua área."},carregar:viagens});
  const a=window.EloUI.tabela("ccRedeArmazens",{nome:"Armazéns",csv:"armazens-elolog.csv",porPagina:15,
    filtros:[{k:"texto",t:"Pesquisar",ph:"Nome ou morada"},optEmp,{k:"ativo",t:"Situação",tipo:"opcoes",opcoes:[["sim","Ativos"],["nao","Inativos"]],todos:"Todos"}],
    colunas:[{k:"nome",t:"Armazém",html:r=>`<strong>${esc(r.nome||"—")}</strong>`},{k:"morada",t:"Morada",cls:"cc-longo",html:r=>esc(r.morada||"—")},
      {k:"prestador",t:"Prestador",html:r=>esc(cc.nomeEmpresa(r.empresa_id)||"—")},
      {k:"ativo",t:"Situação",html:r=>r.ativo===false?cc.etiqueta("Inativo","neutro"):cc.etiqueta("Ativo","ok"),csv:r=>r.ativo===false?"Inativo":"Ativo"}],
    vazio:{titulo:"Sem armazéns registados",texto:"Cada prestador regista os seus armazéns nas Configurações da empresa."},carregar:armazens});
  acoes.innerHTML='<button type="button" class="btn-secondary">Atualizar</button>';acoes.querySelector("button").onclick=()=>{v.recarregar();a.recarregar()};
  return{recarregar(){v.recarregar();a.recarregar()}}}

C().registar("rede",{id:"adminCcRede",titulo:"Rede logística",descricao:"Saídas marítimas e armazéns de todos os prestadores.",montar});
})();
