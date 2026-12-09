/* Elolog — Alterar a comissão de uma encomenda aprovada (contrato CT-COM-3, alterar_comissao_encomenda; Siber 09/12/2026 15:17).
   Só o administrador da ELOLog (Siber 15:27; o operador da plataforma não), indicado pelo servidor em pode_alterar_comissao. Motivo sempre obrigatório (5 ou mais).
   Só existe para encomendas com comissão congelada: sem comissão (null, ou «aceite sem regra de comissão») não há botão.
   O preço do cliente não muda; o líquido do prestador acerta a diferença; a empresa é avisada (comissao_alterada).
   Os limites (0 a base) e a correção no livro de comissões ficam no servidor. */
(function(){"use strict";
const P=()=>window.elologProducao,F=()=>window.elologFichaDados;
const esc=v=>String(v??"").replace(/[&<>"]/g,c=>({"&":"&amp;","<":"&lt;",">":"&gt;",'"':"&quot;"})[c]);
const aviso=(t,k)=>window.showPlatformNotice?.(t,k||"info");
const moeda=f=>String(f?.financeiro?.moeda||f?.encomenda?.moeda||"EUR").toUpperCase();
const din=(v,m)=>{try{return Number(v||0).toLocaleString("pt-PT",{style:"currency",currency:m||"EUR"})}catch(_){return Number(v||0).toFixed(2)+" "+(m||"")}};
const SEM="aceite sem regra de comissão";
const temComissao=f=>{const x=f?.financeiro||{};return x.comissao!=null&&(x.comissao_manual===true||(x.comissao_regra&&x.comissao_regra!==SEM))};
/* Siber 15:27: só o administrador da plataforma (não o operador). O servidor diz-o em encomenda_ficha.pode_alterar_comissao. */
const pode=f=>!!f&&!f.demo&&f.papel==="administracao"&&f.pode_alterar_comissao===true&&f.encomenda?.estado!=="cancelada"&&temComissao(f);

function historico(f){const a=f?.financeiro?.comissao_ajustes,m=moeda(f);if(!Array.isArray(a)||!a.length)return"";
  return`<h5>Alterações de comissão</h5><ol class="pa-hist">${a.slice().reverse().map(x=>`<li><strong>${din(x.antes,m)} → ${din(x.depois,m)}</strong>
    <small>${esc(x.motivo==="limitado pela base"?"Automático, depois de uma alteração de preço":x.papel==="plataforma"?"ELOLog":"Empresa")}, ${esc(x.em?new Date(x.em).toLocaleString("pt-PT"):"")}</small>
    <p>${esc(x.motivo==="limitado pela base"?"A comissão ficou limitada à base do preço novo.":x.motivo)}</p></li>`).join("")}</ol>`}

function botao(f){const x=f?.financeiro||{};
  const marca=x.comissao_manual?'<p class="fo-nota">A comissão desta encomenda foi alterada pela ELOLog e já não segue a regra da aceitação.</p>':"";
  if(!pode(f))return marca+historico(f);
  return`<div class="pa-bloco"><div class="fo-acoes"><button type="button" class="btn-secondary" data-comissao-alterar>Alterar comissão</button></div>
    ${marca||'<p class="fo-nota">Só o administrador da ELOLog. O preço do cliente não muda; o prestador recebe a diferença e é avisado.</p>'}</div>${historico(f)}`}

function nota(f,nova){const x=f.financeiro||{},m=moeda(f),atual=Number(x.comissao||0);if(!(nova>=0)||nova===atual)return"";
  const dif=nova-atual,base=x.comissao_base!=null?Number(x.comissao_base):null;
  if(base!=null&&nova>base)return`<p class="pa-erro">A comissão não pode passar a base (${esc(din(base,m))}).</p>`;
  return`<p class="pa-info">${esc(`A comissão ${dif>0?"sobe":"desce"} ${din(Math.abs(dif),m)}. O prestador recebe ${dif>0?"menos":"mais"} ${din(Math.abs(dif),m)}; o cliente paga o mesmo. Se a comissão já estiver lançada, o livro é corrigido com um lançamento novo.`)}</p>`}

function abrir(f){if(!pode(f)||!P()?.janela)return;const e=f.encomenda,x=f.financeiro||{},m=moeda(f);
  const j=P().janela({eyebrow:"Encomenda "+e.codigo,titulo:"Alterar comissão"});
  j.mostrar(`<p class="ed-intro">Comissão atual: <b>${din(x.comissao,m)}</b>${x.comissao_regra&&!x.comissao_manual?` (${esc(x.comissao_regra)})`:""}. Preço do cliente: ${din(x.preco,m)}.</p>
    <div class="pc-grelha"><div class="pc-campo"><label for="caValor">Comissão nova (${esc(m)}) *</label>
      <input id="caValor" type="number" inputmode="decimal" step="0.01" min="0"${x.comissao_base!=null?` max="${esc(x.comissao_base)}"`:""} value="${esc(x.comissao??"")}"></div>
    <div class="pc-campo ed-largo"><label for="caMotivo">Motivo * <small>(a empresa vê-o no aviso)</small></label>
      <textarea id="caMotivo" rows="2" maxlength="300" placeholder="Ex.: acordo comercial com o prestador"></textarea></div></div>
    <div id="caNota" aria-live="polite"></div><p class="campo-erro" id="caErro" role="alert"></p>`,
    [{texto:"Voltar",acao:()=>j.fechar()},{texto:"Guardar comissão",principal:true,acao:async()=>{const er=document.getElementById("caErro");er.textContent="";
      try{const r=await guardar(f);j.fechar();aviso(`Comissão alterada para ${din(r.comissao,r.moeda||m)}. O prestador foi avisado.`,"success");await window.elologFicha?.recarregar?.()}
      catch(z){er.textContent=mensagem(z)}}}]);
  const inp=document.getElementById("caValor");inp?.addEventListener("input",()=>{document.getElementById("caNota").innerHTML=nota(f,Number(inp.value))})}

async function guardar(f){const x=f.financeiro||{},v=(document.getElementById("caValor")?.value||"").trim(),mot=(document.getElementById("caMotivo")?.value||"").trim();
  const nova=Math.round(Number(v.replace(",","."))*100)/100;
  if(v===""||!Number.isFinite(nova)||nova<0)throw new Error("Indique uma comissão válida (0 ou mais).");
  if(x.comissao_base!=null&&nova>Number(x.comissao_base))throw new Error("A comissão não pode passar a base.");
  if(nova===Math.round(Number(x.comissao||0)*100)/100)throw new Error("A comissão indicada é igual à atual.");
  if(mot.length<5)throw new Error("Indique o motivo da alteração da comissão (5 caracteres ou mais).");
  const c=await P().sb();const{data,error}=await c.rpc("alterar_comissao_encomenda",{p_encomenda:f.encomenda.id,p_comissao:nova,p_motivo:mot});if(error)throw error;return data||{}}

function mensagem(z){const c=z?.code;if(c==="PGRST202"||c==="42883")return"A alteração de comissão ainda não está disponível no servidor.";return F()?.erro?F().erro(z):z?.message||String(z)}

document.addEventListener("click",ev=>{if(!ev.target.closest("[data-comissao-alterar]"))return;ev.preventDefault();abrir(window.elologFicha?.dados?.())});
window.elologComissaoAlterar={botao,abrir,nota,pode};
})();
