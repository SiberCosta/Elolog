/* Elolog — listas compactas (v215, pedido da ana 18/12: «criar uma lista em vez de ser cartão»).
   Quatro ecrãs deixam de mostrar um cartão por registo e passam a uma lista com cabeçalho, como as tabelas do sistema
   (dados.css: cabeçalho em fundo afundado, linhas separadas por fio, sem sombra):
   - cliente › Encomendas «Ativas e em curso» (#clientOrdersList): a linha continua a abrir o estado do pedido;
   - cliente › Pagamentos (.client-payment-list);
   - prestador › Documentos › Declarações de carga «Todas as encomendas»: a ação principal fica à vista, as outras vão
     para o «⋯» do sistema (o mesmo de acoes-cartao.js);
   - prestador › Documentos › Simulações e encomendas: as encomendas diretas juntam-se numa lista.
   Só apresentação: os botões são os mesmos (onclick, permissões); nenhum dado muda. */
(function(){"use strict";
const esc=s=>String(s??"").replace(/[&<>"]/g,c=>({"&":"&amp;","<":"&lt;",">":"&gt;",'"':"&quot;"})[c]);
const tom=t=>/não emitid/i.test(t)?"":/pago|conclu|entreg|levant|assinad|dispon/i.test(t)?"ok":/cancel|rejeit|recus|atras|falh/i.test(t)?"erro":/pend|parcial|por pagar|aprova/i.test(t)?"aviso":"info";

/* cabeçalho da lista: o mesmo número de colunas das linhas (a grelha vem de --lc-cols no CSS) */
function cabecalho(lista,cols,tipo){if(!lista)return;lista.classList.add("lc-lista",tipo);
  let c=lista.querySelector(":scope>.lc-cab");const primeiro=lista.querySelector(":scope>article");
  if(!primeiro){c?.remove();lista.classList.remove("lc-lista");return}
  if(!c){c=document.createElement("div");c.className="lc-cab";c.setAttribute("aria-hidden","true");c.innerHTML=cols.map(t=>`<span>${esc(t)}</span>`).join("");}
  if(lista.firstElementChild!==c)lista.insertBefore(c,lista.firstElementChild)}

function encomendas(){cabecalho(document.getElementById("clientOrdersList"),["Encomenda","Estado","Chegada prevista",""],"lc-encomendas")}
function pagamentos(){document.querySelectorAll(".client-payment-list").forEach(l=>cabecalho(l,["Pagamento","Encomenda","Valor","Método e estado",""],"lc-pagamentos"))}

/* declarações: «Gerar declaração» à vista; as outras ações no «⋯» (marcado para acoes-cartao.js não o refazer) */
function declaracoes(){const sec=[...document.querySelectorAll("#providerDocumentosList .provider-declarations-section:not(.provider-process-register)")];
  sec.forEach(s=>{const l=s.querySelector(".provider-document-declaration-list");if(!l)return;
    l.querySelectorAll(":scope>.provider-document-declaration-card").forEach(card=>{const st=card.querySelector(".cargo-declaration-status");
      if(st&&!st.classList.contains("ds-etiqueta")){st.classList.add("ds-etiqueta");const t=tom(st.textContent);if(t)st.classList.add(t)}
      /* artigos e unidades numa só coluna «Conteúdo» (os valores continuam em «Alterar tabela») */
      const m=card.querySelector(".provider-document-declaration-metrics");if(m&&!m.querySelector(".lc-conteudo")){const sp=[...m.children],n=i=>Number(sp[i]?.querySelector("strong")?.textContent.replace(/\D/g,"")||0);
        if(sp.length>=5){sp[0].classList.add("lc-art");sp[1].classList.add("lc-uni");const a=n(0),u=n(1);
          m.insertAdjacentHTML("afterbegin",`<span class="lc-conteudo"><small>Conteúdo</small><strong>${a} ${a===1?"artigo":"artigos"}</strong><em>${u} ${u===1?"unidade":"unidades"}</em></span>`)}}
      const g=card.querySelector(".provider-document-declaration-actions");if(!g||g.dataset.lc)return;g.dataset.lc="1";
      g.querySelector(":scope>details.ac-mais")?.querySelectorAll("[role=menuitem]").forEach(b=>{b.removeAttribute("role");g.appendChild(b)});g.querySelector(":scope>details.ac-mais")?.remove();
      const bs=[...g.querySelectorAll(":scope>button")],principal=bs.find(b=>/generateCargoDeclaration/.test(b.getAttribute("onclick")||""))||bs[0];if(!principal)return;
      principal.classList.add("ac-principal");const resto=bs.filter(b=>b!==principal);g.dataset.acoesVista="1";g.classList.add("ac-grupo");
      if(!resto.length)return;const mais=document.createElement("details");mais.className="acoes-mais ds-mais ac-mais";
      mais.innerHTML='<summary aria-label="Outras ações" title="Outras ações">⋯</summary><div role="menu"></div>';
      mais.addEventListener("click",e=>{if(e.target.closest("[role=menuitem]"))mais.open=false});
      resto.forEach(b=>{b.classList.add("ac-sec");b.setAttribute("role","menuitem");mais.lastElementChild.appendChild(b)});
      const nome=g.querySelector(".provider-external-document-name");g.appendChild(mais);if(nome)mais.lastElementChild.appendChild(nome)});
    cabecalho(l,["Encomenda","Declaração","Conteúdo","Peso","Volume","Valor declarado",""],"lc-declaracoes")})}

/* encomendas diretas: linhas (encomenda, cliente, etapa) numa só lista, depois dos processos ligados */
function diretas(){const l=document.querySelector("#providerDocumentosList .provider-process-register .provider-document-declaration-list");if(!l)return;
  const cartoes=[...l.querySelectorAll(":scope>.provider-work-card")].filter(c=>/ENCOMENDA DIRETA/i.test(c.querySelector(".work-code")?.textContent||""));if(!cartoes.length)return;
  let lista=l.querySelector(":scope>.lc-diretas-bloco");
  if(!lista){lista=document.createElement("div");lista.className="lc-diretas-bloco";l.appendChild(lista)}
  const ops=typeof operations!=="undefined"&&Array.isArray(operations)?operations:[];
  cartoes.forEach(c=>{const id=c.querySelector("h4")?.textContent.trim()||"",o=ops.find(x=>String(x.id)===id)||{},etapa=o.status||o.stage||"—";
    const a=document.createElement("article");a.className="lc-linha-direta";
    a.innerHTML=`<strong class="lc-cod">${esc(id)}</strong><span class="lc-cel" data-rot="Cliente">${esc(o.client||"Cliente")}</span><span class="lc-cel" data-rot="Origem">Sem simulação associada</span><span class="lc-cel"><span class="ds-etiqueta ${tom(etapa)}">${esc(etapa)}</span></span>`;
    lista.appendChild(a);c.remove()});
  cabecalho(lista,["Encomenda direta","Cliente","Origem","Etapa"],"lc-diretas")}
function documentos(){declaracoes();diretas()}

const embrulhar=(nome,fn)=>{const f=window[nome];if(typeof f!=="function"||f.__lc)return;const n=function(){const r=f.apply(this,arguments);try{fn()}catch(e){console.warn("Listas compactas:",e)}return r};Object.assign(n,f);n.__lc=1;window[nome]=n};
function ligar(){embrulhar("renderClientTracking",encomendas);embrulhar("renderPayments",pagamentos);embrulhar("renderProviderDocumentos",documentos);
  try{encomendas();pagamentos();documentos()}catch(_){}}
ligar();setTimeout(ligar,400);setTimeout(ligar,1500);window.addEventListener("load",()=>setTimeout(ligar,0));
window.elologListasCompactas={atualizar:()=>{encomendas();pagamentos();documentos()}};
})();
