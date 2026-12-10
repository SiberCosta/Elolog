/* Elolog — indicativo do país nos campos de telefone (v287).
   Cada <input type="tel"> ganha à esquerda um seletor com bandeira e indicativo (Portugal +351, São Tomé e Príncipe +239, …).
   O número fica guardado no próprio campo em formato internacional («+239 991 2345»), por isso nada muda em quem o lê.
   Ao sair do campo, um número sem «+» recebe o indicativo escolhido. O último país escolhido fica lembrado neste aparelho.
   Ficam de fora os campos que exigem outro formato: MB WAY (só Portugal, 9 algarismos) e WhatsApp (só algarismos). */
(function(){
const PAISES=[["PT","Portugal","351","Portugal"],["ST","São Tomé e Príncipe","239","São Tomé and Príncipe"],["AO","Angola","244","Angola"],["CV","Cabo Verde","238","Cape Verde"],["GW","Guiné-Bissau","245","Guinea-Bissau"],["MZ","Moçambique","258","Mozambique"],
  ["BR","Brasil","55","Brazil"],["GQ","Guiné Equatorial","240","Equatorial Guinea"],["GA","Gabão","241","Gabon"],["CM","Camarões","237","Cameroon"],["NG","Nigéria","234","Nigeria"],["ZA","África do Sul","27","South Africa"],
  ["ES","Espanha","34","Spain"],["FR","França","33","France"],["BE","Bélgica","32","Belgium"],["NL","Países Baixos","31","Netherlands"],["LU","Luxemburgo","352","Luxembourg"],["DE","Alemanha","49","Germany"],["CH","Suíça","41","Switzerland"],
  ["IT","Itália","39","Italy"],["GB","Reino Unido","44","United Kingdom"],["US","Estados Unidos e Canadá","1","United States and Canada"]];
const FORA="#pmTel,#providerSettingWhatsapp,[data-sem-indicativo]",CHAVE="elolog_tel_pais";
const EN=()=>document.documentElement.lang==="en",nome=p=>EN()?p[3]:p[1];
const bandeira=c=>String.fromCodePoint(...[...c].map(l=>127397+l.charCodeAt(0)));
const porCodigo=n=>PAISES.filter(p=>String(n).startsWith(p[2])).sort((a,b)=>b[2].length-a[2].length)[0]||null;
const lembrado=()=>{try{return localStorage.getItem(CHAVE)||"PT"}catch(_){return"PT"}};
const lembrar=c=>{try{localStorage.setItem(CHAVE,c)}catch(_){}};
const digitos=v=>String(v||"").replace(/\D/g,"");

function rotular(g){const s=g.querySelector("select");[...s.options].forEach((o,i)=>{const p=PAISES[i],t=`${bandeira(p[0])} ${nome(p)} (+${p[2]})`;if(o.textContent!==t)o.textContent=t})}
function mostrar(g,c){rotular(g);const p=PAISES.find(x=>x[0]===c)||PAISES[0];g.dataset.pais=p[0];g.querySelector(".tp-ver").textContent=`${bandeira(p[0])} +${p[2]}`;
  const s=g.querySelector("select");if(s.value!==p[0])s.value=p[0];s.setAttribute("aria-label",`${EN()?"Country code":"Indicativo"}: ${nome(p)} +${p[2]}`)}
function detetar(i,g){const v=String(i.value||"").trim().replace(/^00/,"+");if(!v.startsWith("+"))return;const p=porCodigo(digitos(v));if(p&&p[0]!==g.dataset.pais)mostrar(g,p[0])}
function semIndicativo(v){v=String(v||"").trim().replace(/^00/,"+");if(!v.startsWith("+"))return v;const p=porCodigo(digitos(v));return p?v.replace(new RegExp("^\\+\\s*"+p[2]+"\\s*"),""):v}

function ligar(i){if(i.dataset.tp||i.matches(FORA)||!i.parentNode)return;i.dataset.tp="1";
  const g=document.createElement("span");g.className="tp-grupo";
  g.innerHTML=`<span class="tp-pais"><span class="tp-ver" aria-hidden="true"></span><select>${PAISES.map(p=>`<option value="${p[0]}">${bandeira(p[0])} ${nome(p)} (+${p[2]})</option>`).join("")}</select></span>`;
  i.parentNode.insertBefore(g,i);g.appendChild(i);if(!i.getAttribute("autocomplete"))i.setAttribute("autocomplete","tel");
  mostrar(g,lembrado());detetar(i,g);
  const s=g.querySelector("select");
  s.addEventListener("change",()=>{const p=PAISES.find(x=>x[0]===s.value);mostrar(g,s.value);lembrar(s.value);
    const resto=semIndicativo(i.value);i.value=`+${p[2]} ${resto}`.trimEnd()+(resto?"":" ");i.dispatchEvent(new Event("input",{bubbles:true}));i.focus()});
  i.addEventListener("input",()=>detetar(i,g));
  i.addEventListener("blur",()=>{let v=String(i.value||"").trim();if(/^\+\d{1,4}$/.test(v)){i.value="";return}
    if(!v||v.startsWith("+")||v.startsWith("00")||!digitos(v))return;const p=PAISES.find(x=>x[0]===g.dataset.pais)||PAISES[0];
    i.value=`+${p[2]} ${v.replace(/^0+(?=\d)/,"")}`;i.dispatchEvent(new Event("input",{bubbles:true}))})}

function varrer(r){(r.querySelectorAll?r:document).querySelectorAll('input[type="tel"]:not([data-tp])').forEach(ligar)}
new MutationObserver(()=>document.querySelectorAll(".tp-grupo").forEach(g=>mostrar(g,g.dataset.pais))).observe(document.documentElement,{attributes:true,attributeFilter:["lang"]});
let pend=false;const mo=new MutationObserver(()=>{if(pend)return;pend=true;requestAnimationFrame(()=>{pend=false;varrer(document)})});
function arrancar(){varrer(document);mo.observe(document.body,{childList:true,subtree:true})}
if(document.readyState==="loading")document.addEventListener("DOMContentLoaded",arrancar);else arrancar();
window.elologTelefonePais={paises:PAISES,ligar};
})();
