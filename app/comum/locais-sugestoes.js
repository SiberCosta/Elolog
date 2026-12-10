/* Elolog — sugestões de origem e destino (v289).
   Os campos de origem/destino aceitam texto livre, por isso o mesmo sítio aparecia escrito de várias formas
   («São Tomé», «SÃO TOMÉ», «Sao Tome»). Aqui cada campo ganha uma lista de sugestões (<datalist>, funciona no telemóvel)
   com as principais localidades de Portugal e de São Tomé e Príncipe, mais os locais que este utilizador já usou.
   Ao sair do campo, se o texto corresponder a uma sugestão (sem contar maiúsculas nem acentos), passa à forma oficial.
   Não há tabela de localidades no servidor (CAOP/INE pendente, GEO-001/002): esta lista é só de nomes, sem códigos. */
(function(){
const PT=["Lisboa","Porto","Braga","Coimbra","Aveiro","Leiria","Setúbal","Faro","Évora","Beja","Santarém","Viseu","Guarda","Castelo Branco","Portalegre","Bragança","Vila Real","Viana do Castelo",
  "Funchal","Ponta Delgada","Angra do Heroísmo","Horta","Almada","Amadora","Sintra","Cascais","Oeiras","Loures","Odivelas","Seixal","Barreiro","Montijo","Vila Franca de Xira",
  "Matosinhos","Vila Nova de Gaia","Maia","Gondomar","Guimarães","Famalicão","Sines","Figueira da Foz","Torres Vedras","Caldas da Rainha","Portimão","Albufeira","Covilhã"].map(c=>c+", Portugal");
const ST=["São Tomé","Água Grande","Mé-Zóchi","Trindade","Cantagalo","Santana","Caué","São João dos Angolares","Lembá","Neves","Lobata","Guadalupe","Príncipe","Santo António"].map(c=>c+", São Tomé e Príncipe");
const BASE=[...PT,...ST];
const CAMPOS=["clientSimOrigin","clientSimDestination","operationOrigin","operationDestination","providerDirectOrigin","providerDirectDestination","proposalSimOrigin","proposalSimDestination",
  "providerApprovalEditOrigin","providerApprovalEditDestination","manifestOrigin","manifestDestination","maritimeOrigin","maritimeDestination","finTariffOrigin","finTariffDestination"];
const norm=v=>String(v||"").normalize("NFD").replace(/[̀-ͯ]/g,"").toLowerCase().replace(/\s+/g," ").replace(/\s*,\s*/g,", ").trim();
const cidade=v=>norm(v).split(",")[0].trim();

function usados(){const v=[];try{(operations||[]).forEach(o=>{v.push(o.origin||o.origem,o.destination||o.destino)})}catch(_){}return v.filter(Boolean).map(s=>String(s).trim()).filter(s=>s.length>1&&s.length<80)}
function lista(){const vistos=new Set(),r=[];[...BASE,...usados()].forEach(s=>{const k=norm(s),c=cidade(s);
  if(vistos.has(k)||(!s.includes(",")&&BASE.some(b=>cidade(b)===c)))return;vistos.add(k);r.push(s)});return r}
/* forma oficial: igual a uma sugestão, ou a mesma cidade/localidade de uma só sugestão da lista base */
function oficial(v){const k=norm(v);if(!k)return null;const igual=BASE.find(b=>norm(b)===k);if(igual)return igual;
  const c=cidade(v),pais=k.includes(",")?k.split(",").slice(1).join(",").trim():"",m=BASE.filter(b=>cidade(b)===c);
  if(m.length!==1)return null;const p=norm(m[0]).split(",").slice(1).join(",").trim();
  return!pais||p.includes(pais)||pais.includes("sao tome")&&p.includes("sao tome")||pais==="pt"&&p==="portugal"||pais==="stp"&&p.includes("principe")?m[0]:null}

let dl=null;function datalist(){if(!dl){dl=document.createElement("datalist");dl.id="elologLocais";document.body.appendChild(dl)}
  const l=lista(),h=l.map(s=>`<option value="${s.replace(/&/g,"&amp;").replace(/"/g,"&quot;")}"></option>`).join("");if(dl.innerHTML!==h)dl.innerHTML=h;return dl}
function ligar(i){if(i.dataset.locais)return;i.dataset.locais="1";i.setAttribute("list","elologLocais");i.setAttribute("autocomplete","off");
  i.addEventListener("focus",datalist);
  i.addEventListener("change",()=>{const o=oficial(i.value);if(o&&o!==i.value.trim()){i.value=o;i.dispatchEvent(new Event("input",{bubbles:true}))}})}
function varrer(){CAMPOS.forEach(id=>{const i=document.getElementById(id);if(i&&i.tagName==="INPUT")ligar(i)})}
let pend=false;const mo=new MutationObserver(()=>{if(pend)return;pend=true;requestAnimationFrame(()=>{pend=false;varrer()})});
function arrancar(){datalist();varrer();mo.observe(document.body,{childList:true,subtree:true})}
if(document.readyState==="loading")document.addEventListener("DOMContentLoaded",arrancar);else arrancar();
window.elologLocais={oficial,lista,norm};
})();
