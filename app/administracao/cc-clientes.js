/* Elolog — Centro de Comando: «Todos os clientes» (redesign enterprise, fase 4).
   Lista de todos os clientes com conta, com contagem por estado, pesquisa, filtros, ordenação e paginação no servidor.
   Lê a tabela clientes (política admin_plataforma_le). A ficha 360° está em cc-cliente-ficha.js.
   A página antiga (pedidos de alteração e eliminação, clientes sem conta) continua em Clientes > «Pedidos e contas». */
(function(){"use strict";
const C=()=>window.elologCC;
const EST={ativo:["Ativo","ok"],bloqueado:["Bloqueado","erro"],eliminado:["Eliminado","neutro"]};
const ORDEM={nome:"nome",criado:"created_at"};
const et=k=>EST[k]?C().etiqueta(EST[k][0],EST[k][1]):C().etiqueta(k||"—","neutro");

async function carregar({filtros:f,ordem,pagina,porPagina}){const cc=C(),c=await cc.sb();
  let q=c.from("clientes").select("id,nome,nif,email,telefone,morada,estado,created_at",{count:"exact"});
  if(f.estado)q=q.eq("estado",f.estado);
  const t=cc.limpo(f.texto);if(t)q=q.or(["nome","nif","email","telefone","morada"].map(k=>`${k}.ilike.*${t}*`).join(","));
  q=cc.intervalo(q,"created_at",f);
  const o=ordem&&ORDEM[ordem.k]||"created_at";q=q.order(o,{ascending:!!(ordem&&ordem.asc),nullsFirst:false}).order("nome");
  const r=cc.resposta(await q.range((pagina-1)*porPagina,pagina*porPagina-1));
  return{linhas:r.data||[],total:r.count??(r.data||[]).length}}

async function contagens(alvo){const cc=C(),c=await cc.sb();
  const n=await Promise.all(Object.keys(EST).map(async k=>{const r=await c.from("clientes").select("id",{count:"exact",head:true}).eq("estado",k);return[k,r.error?null:r.count]}));
  alvo.innerHTML=n.map(([k,v])=>`<button type="button" class="cc-contagem" data-estado="${k}" aria-label="${cc.esc(EST[k][0])}: ${v??"—"}. Filtrar"><strong>${v??"—"}</strong><span>${cc.esc(EST[k][0])}</span></button>`).join("")}

async function montar(corpo,acoes){const cc=C(),esc=cc.esc;
  corpo.innerHTML='<div class="cc-contagens cc-contagens-3" aria-label="Clientes por estado"></div><div class="cc-lista-cli"></div>';
  const topo=corpo.querySelector(".cc-contagens"),atualizar=()=>{vista.recarregar();contagens(topo).catch(()=>{topo.innerHTML=""})};
  const vista=window.EloUI.tabela(corpo.querySelector(".cc-lista-cli"),{nome:"Clientes",csv:"clientes-elolog.csv",porPagina:25,ordem:{k:"criado",asc:false},
    filtros:[{k:"texto",t:"Pesquisar",ph:"Nome, NIF, email, telefone ou morada"},
      {k:"estado",t:"Estado",tipo:"opcoes",opcoes:Object.entries(EST).map(([k,v])=>[k,v[0]]),todos:"Todos os estados"},
      {k:"desde",t:"Registo desde",tipo:"data"},{k:"ate",t:"Registo até",tipo:"data"}],
    colunas:[{k:"nome",t:"Cliente",ord:true,html:r=>`<strong>${esc(r.nome)}</strong><small class="cc-sub">${r.nif?"NIF "+esc(r.nif):"Sem NIF"}</small>`,csv:r=>r.nome},
      {k:"estado",t:"Estado",html:r=>et(r.estado),csv:r=>EST[r.estado]?.[0]||r.estado},
      {k:"email",t:"Contacto",cls:"cc-longo",html:r=>`${esc(r.email||"—")}<small class="cc-sub">${esc(r.telefone||"")}</small>`,csv:r=>r.email||""},
      {k:"morada",t:"Morada",cls:"cc-longo",html:r=>esc(r.morada||"—"),csv:r=>r.morada||""},
      {k:"criado",t:"Registo",ord:true,cls:"cc-curto",html:r=>esc(cc.dia(r.created_at)),csv:r=>r.created_at||""}],
    vazio:{titulo:"Nenhum cliente com estes filtros",texto:"Os clientes aparecem aqui quando criam conta no site ou na plataforma."},
    rotuloAbrir:"Abrir ficha",aoAbrir:r=>window.elologClienteFicha?.abrir(r.id,atualizar),carregar});
  topo.addEventListener("click",e=>{const b=e.target.closest("[data-estado]");if(!b)return;
    const s=corpo.querySelector('select[data-f="estado"]');if(s){s.value=s.value===b.dataset.estado?"":b.dataset.estado;s.dispatchEvent(new Event("input",{bubbles:true}))}});
  contagens(topo).catch(()=>{topo.innerHTML=""});
  acoes.innerHTML='<button type="button" class="btn-secondary">Atualizar</button>';acoes.querySelector("button").onclick=atualizar;
  return{recarregar:atualizar}}

C().registar("clientes",{id:"adminCcClientes",titulo:"Clientes",descricao:"Todos os clientes com conta. Abra a ficha para ver encomendas, propostas, pagamentos, documentos, ocorrências e atividade.",montar});
})();
