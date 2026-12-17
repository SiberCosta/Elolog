/* Elolog — tabela profissional reutilizável (redesign enterprise, fase 1): EloUI.tabela(alvo, cfg).
   Pesquisa (com espera de 300 ms), filtros, ordenação por coluna (aria-sort), paginação e exportação CSV, sempre com os
   estados «a carregar», «vazio» e «erro» (com «Tentar de novo»). Os dados vêm de cfg.carregar, que filtra e pagina no
   servidor; a tabela nunca inventa linhas. No telemóvel cada linha passa a cartão com o nome da coluna (data-r).
   cfg: {nome, colunas:[{k,t,ord,html(r),csv(r),cls}], filtros:[{k,t,tipo:"pesquisa"|"opcoes"|"data",opcoes:[[v,t]],ph}],
         ordem:{k,asc}, porPagina, carregar({filtros,ordem,pagina,porPagina})→{linhas,total}, aoAbrir(r), rotuloAbrir,
         vazio:{titulo,texto}, csv:"ficheiro.csv", aviso}. Devolve {recarregar, filtros}. */
(function(){"use strict";
const esc=v=>String(v??"").replace(/[&<>"']/g,c=>({"&":"&amp;","<":"&lt;",">":"&gt;",'"':"&quot;","'":"&#39;"})[c]);
const msg=e=>{try{return window.ELOLogServidor?.mensagem?.(e)||e?.message||String(e)}catch(_){return e?.message||String(e)}};
let seq=0;
/* CSV: «;» separa (Excel em pt-PT), aspas duplicadas e proteção contra fórmulas (=, +, -, @ no início) */
const celula=v=>{let s=String(v??"");if(/^[=+\-@\t\r]/.test(s))s="'"+s;return'"'+s.replace(/"/g,'""')+'"'};
const texto=h=>{const d=document.createElement("div");d.innerHTML=String(h??"");return d.textContent.replace(/\s+/g," ").trim()};

function tabela(alvo,cfg){
  const box=typeof alvo==="string"?document.getElementById(alvo):alvo;if(!box)return null;
  const id="tb"+(++seq),n=cfg.porPagina||25,cols=cfg.colunas||[],abrir=typeof cfg.aoAbrir==="function";
  const st={filtros:{},ordem:cfg.ordem||null,pagina:1,total:0,linhas:[],pedido:0};
  (cfg.filtros||[]).forEach(f=>{if(f.valor!=null)st.filtros[f.k]=f.valor});
  const campo=f=>{const fid=`${id}-${f.k}`,lab=`<label for="${fid}">${esc(f.t)}</label>`;
    if(f.tipo==="opcoes")return`<div class="cc-campo">${lab}<select id="${fid}" data-f="${esc(f.k)}"><option value="">${esc(f.todos||"Todos")}</option>${(f.opcoes||[]).map(([v,t])=>`<option value="${esc(v)}"${st.filtros[f.k]===v?" selected":""}>${esc(t)}</option>`).join("")}</select></div>`;
    if(f.tipo==="data")return`<div class="cc-campo cc-data">${lab}<input type="date" id="${fid}" data-f="${esc(f.k)}"></div>`;
    return`<div class="cc-campo cc-pesquisa">${lab}<input type="search" id="${fid}" data-f="${esc(f.k)}" placeholder="${esc(f.ph||"Pesquisar")}" autocomplete="off"></div>`};
  box.innerHTML=`<div class="cc-tab" id="${id}">
    ${cfg.aviso?`<p class="cc-aviso" role="note">${cfg.aviso}</p>`:""}
    <form class="cc-filtros" role="search" aria-label="Filtrar ${esc(cfg.nome||"lista")}" onsubmit="return false">${(cfg.filtros||[]).map(campo).join("")}
      ${cols.some(c=>c.ord)?`<div class="cc-campo cc-so-movel"><label for="${id}-ord">Ordenar por</label><select id="${id}-ord" data-ordem>${cols.filter(c=>c.ord).map(c=>[[c.k+":0",c.t+" (descendente)"],[c.k+":1",c.t+" (ascendente)"]]).flat().map(([v,t])=>`<option value="${esc(v)}"${st.ordem&&v===st.ordem.k+":"+(st.ordem.asc?1:0)?" selected":""}>${esc(t)}</option>`).join("")}</select></div>`:""}
      <div class="cc-filtros-acoes"><button type="button" class="btn-secondary cc-so-movel-b" data-cc="filtros" aria-expanded="false" aria-controls="${id}">Mais filtros</button><button type="reset" class="btn-secondary">Limpar</button>${cfg.csv?'<button type="button" class="btn-secondary" data-cc="csv">Exportar CSV</button>':""}</div></form>
    <div class="cc-resumo" aria-live="polite"></div>
    <div class="table-wrapper cc-envolve"><table class="cc-tabela sem-cartoes" data-cartoes="nao"><caption class="sr-only">${esc(cfg.nome||"Lista")}</caption>
      <thead><tr>${cols.map(c=>`<th scope="col" class="${esc(c.cls||"")}"${c.ord?` aria-sort="none" data-k="${esc(c.k)}"`:""}>${c.ord?`<button type="button" data-ord="${esc(c.k)}">${esc(c.t)}<span aria-hidden="true" class="cc-seta"></span></button>`:esc(c.t)}</th>`).join("")}${abrir?'<th scope="col"><span class="sr-only">Ações</span></th>':""}</tr></thead>
      <tbody></tbody></table></div>
    <nav class="cc-paginas" aria-label="Paginação de ${esc(cfg.nome||"lista")}"></nav></div>`;
  const raiz=box.querySelector(".cc-tab"),corpo=raiz.querySelector("tbody"),resumo=raiz.querySelector(".cc-resumo"),pags=raiz.querySelector(".cc-paginas");
  const span=cols.length+(abrir?1:0);
  const linhaUnica=(cls,html)=>{corpo.innerHTML=`<tr class="${cls}"><td colspan="${span}">${html}</td></tr>`};
  function marcarOrdem(){raiz.querySelectorAll("th[data-k]").forEach(th=>{const on=st.ordem&&st.ordem.k===th.dataset.k;
    th.setAttribute("aria-sort",on?(st.ordem.asc?"ascending":"descending"):"none");th.querySelector(".cc-seta").textContent=on?(st.ordem.asc?" ↑":" ↓"):""})}
  function desenhar(){const {linhas,total,pagina}=st;
    if(!linhas.length){const v=cfg.vazio||{};const filtrado=Object.values(st.filtros).some(Boolean);
      linhaUnica("cc-vazio",`<strong>${esc(filtrado?"Nenhum resultado com estes filtros":v.titulo||"Ainda não há registos")}</strong><p>${esc(filtrado?"Experimente limpar os filtros ou mudar a pesquisa.":v.texto||"")}</p>`)}
    else corpo.innerHTML=linhas.map((r,i)=>`<tr>${cols.map(c=>`<td data-r="${esc(c.t)}" class="${esc(c.cls||"")}"><span class="cc-v">${c.html?c.html(r):esc(r[c.k])}</span></td>`).join("")}${abrir?`<td class="cc-abrir"><button type="button" class="btn-secondary" data-i="${i}">${esc(cfg.rotuloAbrir||"Abrir")}</button></td>`:""}</tr>`).join("");
    const pag=Math.max(1,Math.ceil(total/n)),de=total?(pagina-1)*n+1:0,ate=Math.min(total,pagina*n);
    resumo.textContent=total?`${de}–${ate} de ${total.toLocaleString("pt-PT")} ${total===1?"registo":"registos"}`:"0 registos";
    pags.innerHTML=pag>1?`<button type="button" class="btn-secondary" data-pag="${pagina-1}"${pagina<=1?" disabled":""}>← Anterior</button><span>Página ${pagina} de ${pag}</span><button type="button" class="btn-secondary" data-pag="${pagina+1}"${pagina>=pag?" disabled":""}>Seguinte →</button>`:"";
    marcarOrdem()}
  async function carregar(){const meu=++st.pedido;raiz.setAttribute("aria-busy","true");if(!st.linhas.length)linhaUnica("cc-carregar","A carregar…");resumo.textContent="A carregar…";
    try{const r=await cfg.carregar({filtros:{...st.filtros},ordem:st.ordem,pagina:st.pagina,porPagina:n});if(meu!==st.pedido)return;
      st.linhas=r?.linhas||[];st.total=Number(r?.total||0);
      if(!st.linhas.length&&st.total>0&&st.pagina>1){st.pagina=Math.max(1,Math.ceil(st.total/n));return carregar()}
      desenhar()}
    catch(e){if(meu!==st.pedido)return;st.linhas=[];resumo.textContent="";
      linhaUnica("cc-erro",`<strong>Não foi possível carregar a lista.</strong><p>${esc(msg(e))}</p><button type="button" class="btn-secondary" data-cc="repetir">Tentar de novo</button>`)}
    finally{if(meu===st.pedido)raiz.removeAttribute("aria-busy")}}
  async function exportar(b){if(b.disabled)return;b.disabled=true;const antes=b.textContent;b.textContent="A preparar…";
    try{const tudo=[];for(let p=1;p<=25;p++){const r=await cfg.carregar({filtros:{...st.filtros},ordem:st.ordem,pagina:p,porPagina:200});const l=r?.linhas||[];tudo.push(...l);if(l.length<200||tudo.length>=5000)break}
      const l=[cols.map(c=>celula(c.t)).join(";")].concat(tudo.map(r=>cols.map(c=>celula(c.csv?c.csv(r):c.html?texto(c.html(r)):r[c.k])).join(";")));
      const a=document.createElement("a");a.href=URL.createObjectURL(new Blob(["\ufeff"+l.join("\r\n")],{type:"text/csv;charset=utf-8"}));a.download=cfg.csv;document.body.appendChild(a);a.click();a.remove();setTimeout(()=>URL.revokeObjectURL(a.href),1500)}
    catch(e){window.showPlatformNotice?.("Não foi possível exportar: "+msg(e),"error")}
    finally{b.disabled=false;b.textContent=antes}}
  let espera=null;
  raiz.addEventListener("change",e=>{const o=e.target.closest("[data-ordem]");if(!o)return;const[k,a]=o.value.split(":");st.ordem={k,asc:a==="1"};st.pagina=1;carregar()});
  raiz.addEventListener("input",e=>{const f=e.target.closest("[data-f]");if(!f)return;const v=f.value.trim();
    clearTimeout(espera);espera=setTimeout(()=>{if((st.filtros[f.dataset.f]||"")===v)return;st.filtros[f.dataset.f]=v;st.pagina=1;carregar()},f.type==="search"?300:0)});
  raiz.addEventListener("reset",()=>{setTimeout(()=>{st.filtros={};st.pagina=1;carregar()},0)});
  raiz.addEventListener("click",e=>{const b=e.target.closest("button");if(!b||!raiz.contains(b))return;
    if(b.dataset.ord){const k=b.dataset.ord;st.ordem=st.ordem&&st.ordem.k===k?{k,asc:!st.ordem.asc}:{k,asc:true};st.pagina=1;carregar()}
    else if(b.dataset.pag){st.pagina=Number(b.dataset.pag);carregar();raiz.scrollIntoView({block:"start",behavior:"smooth"})}
    else if(b.dataset.i!=null){const r=st.linhas[Number(b.dataset.i)];if(r)cfg.aoAbrir(r)}
    else if(b.dataset.cc==="filtros"){const f=raiz.querySelector(".cc-filtros"),on=f.classList.toggle("cc-abertos");b.setAttribute("aria-expanded",String(on));b.textContent=on?"Menos filtros":"Mais filtros"}
    else if(b.dataset.cc==="csv")exportar(b);else if(b.dataset.cc==="repetir")carregar()});
  carregar();
  return{recarregar:carregar,get filtros(){return{...st.filtros}}};
}

/* Ficha lateral (diálogo nativo: Esc fecha, foco preso e devolvido a quem a abriu); op.larga = ficha com separadores */
function ficha(titulo,html,acoes,op){let d=document.getElementById("ccFicha");
  if(!d){d=document.createElement("dialog");d.id="ccFicha";d.className="cc-ficha";d.setAttribute("aria-labelledby","ccFichaTit");document.body.appendChild(d);
    d.addEventListener("click",e=>{if(e.target===d||e.target.closest("[data-fechar]"))d.close()})}
  d.innerHTML=`<div class="cc-ficha-corpo"><header><h2 id="ccFichaTit">${esc(titulo)}</h2><button type="button" class="btn-secondary" data-fechar aria-label="Fechar">✕</button></header><div class="cc-ficha-conteudo">${html}</div>${acoes?`<footer>${acoes}</footer>`:""}</div>`;
  d.classList.toggle("cc-ficha-larga",!!op?.larga);if(!d.open)d.showModal();return d}

window.EloUI=Object.assign(window.EloUI||{},{tabela,ficha,escapar:esc});
})();
