/* Elolog — Centro de Comando: «Alertas e ocorrências», as ocorrências de todas as encomendas numa lista central.
   Lê pela função admin_ocorrencias (migração 20261218100000: só administração da ELOLog com MFA, filtros e paginação no
   servidor; abertas primeiro, as mais graves à frente). Só leitura: tratar a ocorrência continua na ficha da encomenda,
   onde já existem ocorrencia_atualizar e o registo de cada passo. */
(function(){"use strict";
const C=()=>window.elologCC;
const TIPO={atraso:"Atraso",dano:"Dano",perda:"Perda",documentacao:"Documentação",alfandega:"Alfândega",pagamento:"Pagamento",endereco:"Endereço",outro:"Outro"};
const GRAV={critica:["Crítica","erro"],alta:["Alta","erro"],media:["Média","aviso"],baixa:["Baixa","neutro"]};
const EST={aberta:["Aberta","aviso"],em_resolucao:["Em resolução","info"],resolvida:["Resolvida","ok"],encerrada:["Encerrada","neutro"]};
const et=(m,k)=>m[k]?C().etiqueta(m[k][0],m[k][1]):C().etiqueta(k||"—","neutro");

async function carregar({filtros:f,pagina,porPagina}){const c=await C().sb();
  const r=C().resposta(await c.rpc("admin_ocorrencias",{p_estado:f.estado||null,p_gravidade:f.gravidade||null,p_tipo:f.tipo||null,
    p_texto:C().limpo(f.texto)||null,p_limite:porPagina,p_desvio:(pagina-1)*porPagina}));
  return{linhas:r.data?.linhas||[],total:Number(r.data?.total||0)}}

function detalhe(o){const cc=C(),esc=cc.esc,l=(t,v)=>v?`<div><dt>${esc(t)}</dt><dd>${v}</dd></div>`:"";
  const html=`<dl class="cc-dados">${l("Estado",et(EST,o.estado))}${l("Gravidade",et(GRAV,o.gravidade))}${l("Tipo",esc(TIPO[o.tipo]||o.tipo))}
    ${l("Encomenda",esc(o.encomenda||"—"))}${l("Rota",esc([o.origem,o.destino].filter(Boolean).join(" → ")))}${l("Prestador",esc(o.prestador||"—"))}
    ${l("Responsável",esc(o.responsavel||"Por atribuir"))}${l("Aberta",esc(cc.hora(o.criada))+(o.do_cliente?" pelo cliente":""))}${l("Encerrada",o.encerrada?esc(cc.hora(o.encerrada)):"")}
    ${l("Suspendeu a encomenda",o.suspendeu?"Sim":"")}${l("Visível ao cliente",o.visivel_cliente?"Sim":"Não")}</dl>
    <h3 class="cc-sub-tit">Descrição</h3><p class="cc-texto">${esc(o.descricao||"—")}</p>${o.resolucao?`<h3 class="cc-sub-tit">Resolução</h3><p class="cc-texto">${esc(o.resolucao)}</p>`:""}`;
  const d=window.EloUI.ficha(`Ocorrência ${o.codigo}`,html,o.encomenda?'<button type="button" class="btn-secondary" data-cc-ficha>Tratar na ficha da encomenda</button>':"");
  d.querySelector("[data-cc-ficha]")?.addEventListener("click",()=>{d.close();window.elologFicha?.abrir?.(o.encomenda)})}

async function montar(corpo,acoes){const cc=C(),esc=cc.esc;
  const vista=window.EloUI.tabela(corpo,{nome:"Ocorrências",csv:"ocorrencias-elolog.csv",porPagina:25,
    filtros:[{k:"texto",t:"Pesquisar",ph:"Código, encomenda, prestador ou descrição"},
      {k:"estado",t:"Estado",tipo:"opcoes",valor:"abertas",opcoes:[["abertas","Por resolver (abertas e em resolução)"]].concat(Object.entries(EST).map(([k,v])=>[k,v[0]])),todos:"Todos os estados"},
      {k:"gravidade",t:"Gravidade",tipo:"opcoes",opcoes:Object.entries(GRAV).map(([k,v])=>[k,v[0]]),todos:"Todas"},
      {k:"tipo",t:"Tipo",tipo:"opcoes",opcoes:Object.entries(TIPO),todos:"Todos os tipos"}],
    colunas:[{k:"codigo",t:"Ocorrência",html:r=>`<strong>${esc(r.codigo)}</strong><small class="cc-sub">${esc(TIPO[r.tipo]||r.tipo)}</small>`},
      {k:"gravidade",t:"Gravidade",html:r=>et(GRAV,r.gravidade),csv:r=>GRAV[r.gravidade]?.[0]||r.gravidade},
      {k:"estado",t:"Estado",html:r=>et(EST,r.estado),csv:r=>EST[r.estado]?.[0]||r.estado},
      {k:"encomenda",t:"Encomenda",html:r=>`${esc(r.encomenda||"—")}<small class="cc-sub">${esc([r.origem,r.destino].filter(Boolean).join(" → "))}</small>`,csv:r=>r.encomenda||""},
      {k:"prestador",t:"Prestador",html:r=>esc(r.prestador||"—")},
      {k:"descricao",t:"Descrição",cls:"cc-longo",html:r=>esc(String(r.descricao||"").slice(0,120))+(String(r.descricao||"").length>120?"…":""),csv:r=>r.descricao||""},
      {k:"criada",t:"Aberta",html:r=>esc(cc.hora(r.criada)),csv:r=>r.criada||""}],
    vazio:{titulo:"Não há ocorrências registadas",texto:"Quando um prestador ou um cliente regista um atraso, dano, perda ou outro problema numa encomenda, aparece aqui."},
    rotuloAbrir:"Ver",aoAbrir:detalhe,carregar});
  acoes.innerHTML='<button type="button" class="btn-secondary">Atualizar</button>';acoes.querySelector("button").onclick=()=>vista.recarregar();
  return vista}

C().registar("ocorrencias",{id:"adminCcOcorrencias",titulo:"Alertas e ocorrências",descricao:"Problemas registados nas encomendas de todos os prestadores, por resolver primeiro.",montar});
})();
