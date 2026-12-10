/* Elolog — moeda de cada encomenda (v287). Portugal paga em euros (EUR), São Tomé e Príncipe em dobras (STN).
   A moeda vem da própria encomenda (encomendas.moeda) ou do pagamento; sem ela, EUR.
   Valores em moedas diferentes nunca se somam: os totais mostram-se lado a lado («1 200,00 € + 23 000,00 STN»). */
(function(){
const norm=m=>{const s=String(m||"").trim().toUpperCase();return/^[A-Z]{3}$/.test(s)?s:"EUR"};
function fmt(v,m){m=norm(m);const n=Number(v||0);try{return n.toLocaleString("pt-PT",{style:"currency",currency:m})}catch(_){return n.toFixed(2)+" "+m}}
function op(id){try{return(operations||[]).find(o=>String(o.id)===String(id))||null}catch(_){return null}}
function de(x){if(!x)return"EUR";const m=x.currency||x.moeda;if(m)return norm(m);if(x.operationId!=null){const o=op(x.operationId);if(o&&o!==x)return de(o)}return"EUR"}
function total(lista,valor){const t={};(lista||[]).forEach(x=>{const m=de(x);t[m]=(t[m]||0)+Number(valor(x)||0)});const k=Object.keys(t);
  if(!k.length)return fmt(0,"EUR");return k.sort((a,b)=>a==="EUR"?-1:b==="EUR"?1:a.localeCompare(b)).map(m=>fmt(t[m],m)).join(" + ")}
window.elologMoeda={fmt,de,total,norm};
})();
