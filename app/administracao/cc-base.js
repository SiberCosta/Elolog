/* Elolog — Centro de Comando (redesign enterprise, fase 2): base comum das páginas novas da administração.
   Cada página é uma secção .page própria, criada uma vez antes de «Configurações», e abre-se com elologCC.abrir(chave, botão).
   Não embrulha funções antigas: usa showAdminPage só para mostrar a secção e marcar o botão do menu.
   Em sessão real lê do servidor (permissões verificadas pelo RLS e pelas funções); em demonstração diz-o e não inventa dados. */
(function(){"use strict";
const $=id=>document.getElementById(id),esc=v=>window.EloUI.escapar(v);
const paginas={};
const real=()=>typeof currentUser!=="undefined"&&currentUser?.role==="admin"&&currentUser?.authenticatedBy==="servidor"&&!!window.elologProducao?.online?.();
const sb=async()=>{if(!real())throw new Error("Sem sessão no servidor.");return window.elologProducao.sb()};
const resposta=r=>{if(r.error)throw r.error;return r};
const dia=v=>v?new Date(String(v).length===10?v+"T12:00":v).toLocaleDateString("pt-PT",{day:"2-digit",month:"2-digit",year:"numeric"}):"—";
const hora=v=>v?new Date(v).toLocaleString("pt-PT",{day:"2-digit",month:"2-digit",year:"numeric",hour:"2-digit",minute:"2-digit"}):"—";
const dinheiro=(v,m)=>{if(v==null||v==="")return"—";try{return Number(v).toLocaleString("pt-PT",{style:"currency",currency:String(m||"EUR").trim().toUpperCase()})}catch(_){return Number(v).toFixed(2)+" "+(m||"")}};
/* etiqueta do sistema de design: tom = ok | aviso | erro | info | neutro */
const etiqueta=(t,tom)=>`<span class="ds-etiqueta ${esc(tom||"neutro")}">${esc(t)}</span>`;
const ESTADO={aprovacao:"Aprovação",agendamento:"Agendamento",recolha:"Recolha",armazenamento:"Armazenamento",expedicao:"Expedição",em_transito:"Em trânsito",
  destino:"Destino",disponivel:"Disponível",entregue:"Levantado",cancelada:"Cancelada"};
const TOM_ESTADO={entregue:"ok",disponivel:"ok",cancelada:"neutro",em_transito:"info",expedicao:"info",destino:"info"};
/* «%», «_», vírgulas e parênteses partem os filtros do PostgREST: a pesquisa usa só letras, números, espaço, «-», «.», «/» e «@» */
const limpo=t=>String(t||"").replace(/[^\p{L}\p{N}\s\-./@]/gu," ").replace(/\s+/g," ").trim().slice(0,60);
const intervalo=(q,col,f)=>{if(f.desde)q=q.gte(col,f.desde+"T00:00:00");if(f.ate)q=q.lte(col,f.ate+"T23:59:59.999");return q};
let empresas=null;
async function listaEmpresas(){if(empresas)return empresas;const c=await sb();
  const r=resposta(await c.from("empresas").select("id,nome,nome_comercial,estado").order("nome"));
  empresas=(r.data||[]).map(e=>({id:e.id,nome:e.nome_comercial||e.nome,estado:e.estado}));return empresas}
const nomeEmpresa=id=>empresas?.find(e=>e.id===id)?.nome||"";

function seccao(chave){const p=paginas[chave];let s=$(p.id);if(s)return s;const ref=$("adminSettings");if(!ref)return null;
  s=document.createElement("section");s.id=p.id;s.className="page admin-platform-page cc-pagina";s.setAttribute("aria-labelledby",p.id+"Tit");
  s.innerHTML=`<div class="card"><header class="cc-cabeca"><div><h2 id="${p.id}Tit">${esc(p.titulo)}</h2><p>${esc(p.descricao||"")}</p></div><div class="cc-cabeca-acoes"></div></header><div class="cc-corpo" id="${p.id}Corpo"></div></div>`;
  ref.before(s);return s}
function demo(corpo,p){corpo.innerHTML=`<div class="cc-vazio-pagina" role="status"><strong>Disponível com sessão real</strong><p>${esc(p.titulo)} lê os dados do servidor. Em modo de demonstração esta página não mostra números de exemplo.</p></div>`}
async function abrir(chave,botao){const p=paginas[chave];if(!p||typeof showAdminPage!=="function")return;const s=seccao(chave);if(!s)return;
  showAdminPage(p.id,botao);const titulo=()=>{const t=$("pageTitle");if(t)t.textContent=p.titulo};titulo();setTimeout(titulo,0);setTimeout(titulo,300);
  document.querySelectorAll("#adminMenuStructure [data-cc]").forEach(b=>{const on=b.dataset.cc===chave;b.classList.toggle("active",on);on?b.setAttribute("aria-current","page"):b.removeAttribute("aria-current")});
  const corpo=$(p.id+"Corpo");
  if(!real()&&!p.demo){demo(corpo,p);p.vista=null;return}
  if(p.vista&&p.modo===real())return p.vista.recarregar?.();
  p.modo=real();try{p.vista=await p.montar(corpo,s.querySelector(".cc-cabeca-acoes"))}catch(e){corpo.innerHTML=`<div class="cc-vazio-pagina" role="alert"><strong>Não foi possível abrir a página.</strong><p>${esc(window.ELOLogServidor?.mensagem?.(e)||e?.message||e)}</p></div>`}}
/* cada módulo regista a sua página: {id, titulo, descricao, montar(corpo, acoes) → {recarregar}, demo?:true} */
function registar(chave,def){paginas[chave]=def}

window.elologCC={registar,abrir,real,sb,resposta,dia,hora,dinheiro,etiqueta,ESTADO,TOM_ESTADO,limpo,intervalo,listaEmpresas,nomeEmpresa,esc};
})();
