/* Elolog — Centro de Comando: «Todos os prestadores» (redesign enterprise, fase 3).
   Uma lista única de todas as empresas prestadoras (pendentes, aprovadas, suspensas e recusadas), com pesquisa, filtro por
   estado, ordenação e paginação no servidor. Lê a tabela empresas (o RLS já dá a leitura à administração da ELOLog).
   A ficha de cada prestador (separadores e ações) está em cc-prestador-ficha.js. As páginas antigas de prestadores
   («Ativos», validação, auditoria do prestador) continuam no menu: esta lista não as substitui. */
(function(){"use strict";
const C=()=>window.elologCC;
const EST={pendente:["Por aprovar","aviso"],aprovada:["Aprovado","ok"],suspensa:["Suspenso","erro"],rejeitada:["Recusado","neutro"]};
const ORDEM={nome:"nome",criada:"created_at",aprovada:"aprovada_em",cidade:"cidade"};
const et=k=>EST[k]?C().etiqueta(EST[k][0],EST[k][1]):C().etiqueta(k||"—","neutro");

async function carregar({filtros:f,ordem,pagina,porPagina}){const cc=C(),c=await cc.sb();
  let q=c.from("empresas").select("id,nome,nome_comercial,nif,email,telefone,cidade,pais,estado,referencia,created_at,aprovada_em",{count:"exact"});
  if(f.estado)q=q.eq("estado",f.estado);
  const t=cc.limpo(f.texto);if(t)q=q.or(["nome","nome_comercial","nif","email","cidade","referencia"].map(k=>`${k}.ilike.*${t}*`).join(","));
  q=cc.intervalo(q,"created_at",f);
  const o=ordem&&ORDEM[ordem.k]||"created_at";q=q.order(o,{ascending:!!(ordem&&ordem.asc),nullsFirst:false}).order("nome");
  const r=cc.resposta(await q.range((pagina-1)*porPagina,pagina*porPagina-1));
  return{linhas:r.data||[],total:r.count??(r.data||[]).length}}

/* contagem por estado para o resumo do topo (uma leitura leve por estado, só a contagem) */
async function contagens(alvo){const cc=C(),c=await cc.sb();
  const n=await Promise.all(Object.keys(EST).map(async k=>{const r=await c.from("empresas").select("id",{count:"exact",head:true}).eq("estado",k);return[k,r.error?null:r.count]}));
  alvo.innerHTML=n.map(([k,v])=>`<button type="button" class="cc-contagem" data-estado="${k}" aria-label="${cc.esc(EST[k][0])}: ${v??"—"}. Filtrar"><strong>${v??"—"}</strong><span>${cc.esc(EST[k][0])}</span></button>`).join("")}

async function montar(corpo,acoes){const cc=C(),esc=cc.esc;
  corpo.innerHTML='<div class="cc-contagens" aria-label="Prestadores por estado"></div><div class="cc-lista-pr"></div>';
  const topo=corpo.querySelector(".cc-contagens");
  const vista=window.EloUI.tabela(corpo.querySelector(".cc-lista-pr"),{nome:"Prestadores",csv:"prestadores-elolog.csv",porPagina:25,ordem:{k:"criada",asc:false},
    filtros:[{k:"texto",t:"Pesquisar",ph:"Nome, NIF, email, cidade ou referência"},
      {k:"estado",t:"Estado",tipo:"opcoes",opcoes:Object.entries(EST).map(([k,v])=>[k,v[0]]),todos:"Todos os estados"},
      {k:"desde",t:"Registo desde",tipo:"data"},{k:"ate",t:"Registo até",tipo:"data"}],
    colunas:[{k:"nome",t:"Prestador",ord:true,html:r=>`<strong>${esc(r.nome_comercial||r.nome)}</strong><small class="cc-sub">${esc(r.nome_comercial&&r.nome_comercial!==r.nome?r.nome+" · ":"")}NIF ${esc(r.nif||"—")}</small>`,csv:r=>r.nome_comercial||r.nome},
      {k:"estado",t:"Estado",html:r=>et(r.estado),csv:r=>EST[r.estado]?.[0]||r.estado},
      {k:"cidade",t:"Localização",ord:true,html:r=>esc([r.cidade,r.pais].filter(Boolean).join(", ")||"—"),csv:r=>[r.cidade,r.pais].filter(Boolean).join(", ")},
      {k:"email",t:"Contacto",cls:"cc-longo",html:r=>`${esc(r.email||"—")}<small class="cc-sub">${esc(r.telefone||"")}</small>`,csv:r=>r.email||""},
      {k:"criada",t:"Registo",ord:true,cls:"cc-curto",html:r=>esc(cc.dia(r.created_at)),csv:r=>r.created_at||""},
      {k:"aprovada",t:"Aprovado em",ord:true,cls:"cc-curto",html:r=>esc(r.aprovada_em?cc.dia(r.aprovada_em):"—"),csv:r=>r.aprovada_em||""}],
    vazio:{titulo:"Nenhum prestador com estes filtros",texto:"Os prestadores aparecem aqui assim que se registam na plataforma."},
    rotuloAbrir:"Abrir ficha",aoAbrir:r=>window.elologPrestadorFicha?.abrir(r.id,()=>{vista.recarregar();contagens(topo).catch(()=>{})}),carregar});
  topo.addEventListener("click",e=>{const b=e.target.closest("[data-estado]");if(!b)return;
    const s=corpo.querySelector('select[data-f="estado"]');if(s){s.value=s.value===b.dataset.estado?"":b.dataset.estado;s.dispatchEvent(new Event("input",{bubbles:true}))}});
  contagens(topo).catch(()=>{topo.innerHTML=""});
  acoes.innerHTML='<button type="button" class="btn-secondary">Atualizar</button>';
  acoes.querySelector("button").onclick=()=>{vista.recarregar();contagens(topo).catch(()=>{})};
  return{recarregar(){vista.recarregar();contagens(topo).catch(()=>{})}}}

C().registar("prestadores",{id:"adminCcPrestadores",titulo:"Prestadores",descricao:"Todos os prestadores da rede, por aprovar, aprovados, suspensos e recusados. Abra a ficha para ver tudo e decidir.",montar});
})();
