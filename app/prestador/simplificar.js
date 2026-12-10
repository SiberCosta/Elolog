/* Elolog — ecrãs mais simples (v293, pedido do Siber 10/12: «simplificar as informações»).
   Lista de clientes do prestador: sem nenhum cliente, a pesquisa e o filtro não servem para nada e ficam escondidos
   (voltam assim que houver clientes ou se já houver texto na pesquisa). */
(function(){"use strict";
const SEM=/Não existem clientes associados exclusivamente a esta empresa\.|Ainda sem clientes próprios/;
function rever(){const box=document.getElementById("providerClientListContent"),f=document.querySelector("#providerClientList .provider-work-filters");if(!box||!f)return;
  const q=document.getElementById("providerClientSearch")?.value||"",a=document.getElementById("providerClientActivity")?.value||"";
  if(!q&&!a&&SEM.test(box.textContent||""))f.style.setProperty("display","none","important");else f.style.removeProperty("display")}
let pend=false;function vigiar(){new MutationObserver(()=>{if(pend)return;pend=true;requestAnimationFrame(()=>{pend=false;rever()})}).observe(document.body,{childList:true,subtree:true})}
document.addEventListener("input",e=>{if(e.target?.id==="providerClientSearch")rever()});
if(document.readyState==="loading")document.addEventListener("DOMContentLoaded",vigiar);else vigiar();
})();
