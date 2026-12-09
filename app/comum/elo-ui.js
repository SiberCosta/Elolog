/* Elolog — EloUI (v201): base dos componentes de interface aprovados (proposta v19, ADR-020). Script clássico, sem framework.
   Dá só utilitários comuns: escapar texto, valores com moeda, nomes dos estados da encomenda e a leitura defensiva de pagamento_resumo.
   Os componentes (percurso.js, pagamento-etapas.js) acrescentam-se a window.EloUI e devolvem HTML; quem os chama decide onde o pôr. */
(function(){"use strict";
const UI=window.EloUI=window.EloUI||{};
UI.esc=v=>String(v??"").replace(/[&<>"']/g,c=>({"&":"&amp;","<":"&lt;",">":"&gt;",'"':"&quot;","'":"&#39;"})[c]);
UI.num=v=>{const n=Number(v);return Number.isFinite(n)?n:null};
UI.dinheiro=(v,moeda)=>{const n=UI.num(v);if(n===null)return"—";try{return n.toLocaleString("pt-PT",{style:"currency",currency:moeda||"EUR"})}catch(_){return n.toLocaleString("pt-PT",{minimumFractionDigits:2,maximumFractionDigits:2})+" "+(moeda||"EUR")}};
UI.data=v=>{if(!v)return"";const d=new Date(v);return isNaN(d)?String(v):d.toLocaleDateString("pt-PT",{day:"2-digit",month:"2-digit"})};
/* As nove estações operacionais = estado_encomenda, por esta ordem. «cancelada» não é estação; «entregue» aparece ao cliente como «Levantado».
   O pagamento não é um estado: tem o seu carril. */
UI.ESTACOES=["aprovacao","agendamento","recolha","armazenamento","expedicao","em_transito","destino","disponivel","entregue"];
UI.NOMES={aprovacao:"Aprovação",agendamento:"Agendamento",recolha:"Recolha",armazenamento:"Armazenamento",expedicao:"Expedição",em_transito:"Em trânsito",
  destino:"Destino",disponivel:"Disponível",entregue:"Levantado",cancelada:"Cancelada"};
UI.nomeEstado=e=>UI.NOMES[e]||String(e||"");
/* Variante de .ds-etiqueta (partilhado/estilos/sistema/dados.css) para cada estado: sem classes novas. */
UI.variante=e=>e==="cancelada"?"erro":["destino","disponivel","entregue"].includes(e)?"ok":e==="aprovacao"?"aviso":"info";
UI.etiqueta=e=>`<span class="ds-etiqueta ${UI.variante(e)}">${UI.esc(UI.nomeEstado(e))}</span>`;
/* pagamento_resumo pode vir com os campos de hoje (total, pago, falta, minimo) ou já alargada (pct_pago, etapas, calendario,
   excesso_pendente, reembolsos, condicao). Tudo o que faltar fica vazio: nunca se inventa um valor. */
UI.lerPagamento=r=>{r=r||{};const total=UI.num(r.total),pago=UI.num(r.pago)??0,falta=UI.num(r.falta)??(total===null?null:Math.max(0,total-pago));
  let pct=UI.num(r.pct_pago);if(pct===null&&total>0)pct=Math.round(Math.min(100,pago/total*100));
  return{total,pago,falta,pct:pct??0,moeda:r.moeda||"EUR",etapas:Array.isArray(r.etapas)?r.etapas:[],calendario:Array.isArray(r.calendario)?r.calendario:[],
    excesso:UI.num(r.excesso_pendente)??0,versao:r.condicao?.versao??null,origem:r.condicao?.origem||null}};
/* Nome da condição aplicada: versão própria do prestador, ou «regras gerais» enquanto não houver condições por prestador. */
UI.nomeCondicao=p=>!p?"":p.versao!=null?`Condição v${p.versao}`:p.origem==="regras_gerais"?"Regras gerais":"";
})();
