/* Elolog — administração: estado de conformidade por prestador e Configurações só de leitura (servidor).
   Conformidade: com sessão real de administrador, por baixo das regras aparece o estado de cada prestador por regra (rpc conformidade_prestadores):
   ok, a vencer, vencido (dentro da tolerância ou não), em falta. Só informa: nada limita ou suspende prestadores.
   Configurações: não há definições da plataforma no servidor (nada lê nome nem domínio), por isso os campos editáveis que só mexiam no navegador
   deixam de aparecer; fica o que o sistema decide e onde se altera. */
(function(){"use strict";
const P=()=>window.elologProducao,esc=s=>String(s??"").replace(/[&<>"']/g,c=>({"&":"&amp;","<":"&lt;",">":"&gt;",'"':"&quot;","'":"&#39;"})[c]);
const ativo=()=>typeof currentUser!=="undefined"&&currentUser?.role==="admin"&&currentUser?.authenticatedBy==="servidor"&&!!P()?.online?.();
const EST={ok:["Em dia","sa-ok"],a_vencer:["A vencer","sa-neutro"],em_tolerancia:["Vencido, em tolerância","sa-neutro"],vencido:["Vencido","sa-mau"],em_falta:["Em falta","sa-mau"],opcional:["Opcional, sem documento","sa-info"],sem_data:["Sem data de validade","sa-neutro"]};
let linhas=null,lidoEm=0,aLer=null;
async function ler(forcar){if(!ativo())return null;if(!forcar&&linhas&&Date.now()-lidoEm<60000)return linhas;if(aLer)return aLer;
  aLer=(async()=>{try{const c=await P().sb(),{data,error}=await c.rpc("conformidade_prestadores");if(error)throw error;linhas=data||[];lidoEm=Date.now();return linhas}
    catch(e){console.warn("Conformidade (servidor):",e?.message||e);return linhas}finally{aLer=null}})();return aLer}
const data=d=>d?new Date(d+"T12:00").toLocaleDateString("pt-PT"):"—";
function desenhar(){const box=document.getElementById("adminComplianceList");if(!box||!ativo()||!linhas)return;box.querySelector("#cfEstado")?.remove();
  const linhasHtml=linhas.map(l=>{const e=EST[l.estado]||[l.estado,"sa-info"];
    return`<div class="admin-record-row"><div><strong>${esc(l.empresa)}</strong><small>${esc(l.regra)}${l.valido_ate?`, válido até ${data(l.valido_ate)}${l.dias!=null?` (${l.dias<0?`venceu há ${-l.dias}`:`faltam ${l.dias}`} dias)`:""}`:""}</small></div><span class="estado-pill ${e[1]}">${esc(e[0])}</span></div>`}).join("");
  box.insertAdjacentHTML("beforeend",`<div id="cfEstado"><div class="admin-access-staff-heading"><strong>Estado por prestador</strong><small>Só regras ativas com tipo de documento. Conta o documento verificado mais recente de cada empresa. Documento em falta aparece aqui mas não gera aviso por agora.</small></div>${linhasHtml||'<div class="provider-order-empty">Sem regras ativas para avaliar.</div>'}</div>`)}
function configuracoes(){const box=document.getElementById("adminSettingsList");if(!box||!ativo())return;
  const itens=[["Nome da plataforma","Elolog (fixo no sistema; os emails e documentos usam este nome)."],["Moeda e fuso","Definidos em cada encomenda (EUR ou STN) e nas datas de Lisboa; não há valor global."],
    ["Estados do processo","Definidos no servidor e só mudam por migração. «Pagamento» é um estado paralelo, não uma etapa da encomenda."],["Pagamentos","ifthenpay (Multibanco e MB WAY), com as chaves de cada prestador."],
    ["Notificações","Email e avisos no portal, pelos acontecimentos de cada área."],["Comissões","Em Subscrições, Comissões."],["Conformidade","Em Conformidade e segurança, Documentos e conformidade."]];
  box.innerHTML=itens.map(([t,d])=>`<div class="admin-setting-card"><label>${esc(t)}</label><p>${esc(d)}</p></div>`).join("");
  const b=box.parentElement?.querySelector("button.btn-primary");if(b)b.style.display="none"}
async function atualizar(forcar){if(!ativo())return;await ler(forcar);desenhar();configuracoes()}
function ligar(){const r=window.renderAdminPlatformPages;if(typeof r==="function"&&!r.__cfe){const n=function(){const x=r.apply(this,arguments);if(ativo()){desenhar();configuracoes()}return x};n.__cfe=1;window.renderAdminPlatformPages=n}
  const sp=window.showAdminPage;if(typeof sp==="function"&&!sp.__cfe){const n=function(pg){const x=sp.apply(this,arguments);if(/^admin(Compliance|Settings)$/.test(pg||""))atualizar(true);return x};n.__cfe=1;window.showAdminPage=n}}
ligar();window.addEventListener("load",()=>{ligar();setTimeout(()=>atualizar(true),2500)});
window.elologAdminConformidade={ler,atualizar};
})();
