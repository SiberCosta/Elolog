/* Elolog — permissões por área de cada funcionário (v195, migração 00219).
   O administrador da empresa abre «Permissões» na lista da equipa e escolhe que áreas do menu o funcionário vê.
   - Desmarcar uma área que a função traz → fica em areas_negadas (no servidor corta Propostas e Financeiro).
   - Marcar uma área que a função não traz → fica em areas_concedidas (só mostra o menu; não alarga o acesso aos dados).
   Propostas e Financeiro só podem ser dados a operadores e financeiros (a base de dados recusa o resto).
   Também lê as áreas do próprio funcionário ao entrar, refaz o menu e impede abrir páginas de áreas negadas. */
(function(){"use strict";
const S=()=>window.ELOLogServidor,P=()=>window.elologProducao;
const FUNCAO_PAPEL={operador:"operador",armazem:"armazem",financeiro:"financeiro"};
const SO_COM_DADOS=["prop","fin"],PODE_DADOS=["operador","financeiro"];
const DESCR={prop:"Pedidos recebidos, cotações e propostas",op:"Criar, aprovar e acompanhar encomendas",rec:"Recolhas, entregas e ocorrências",
  arm:"Receção, expedição e manifestos",tr:"Cargas em trânsito e no destino",cli:"Lista de clientes, apoio e reclamações",
  eq:"Agenda e equipa de terreno",fin:"Recebimentos, faturação e regras de cobrança",doc:"Centro documental e relatórios"};
const noServidor=()=>{const u=typeof currentUser!=="undefined"?currentUser:null;return u?.role==="prestador"&&u?.providerCompany?.server===true};
const esc=t=>String(t??"").replace(/[&<>"']/g,c=>({"&":"&amp;","<":"&lt;",">":"&gt;",'"':"&quot;","'":"&#39;"}[c]));
const aviso=(m,t)=>window.showPlatformNotice?.(m,t||"info");
const areas=()=>(window.elologMenuAreas||[]).filter(([id])=>DESCR[id]);

/* Área visível por omissão para a função (o que o menu mostrava antes desta opção). */
function padrao(funcao,id){const g=(window.elologMenuAreas||[]).find(a=>a[0]===id);if(!g)return false;
  const perms=(typeof PROVIDER_PERMISSIONS!=="undefined"&&PROVIDER_PERMISSIONS[funcao])||[];
  return g[3].some(x=>!x[4]&&(!x[3]||perms.includes(x[3])))}
const concedivel=(funcao,id)=>!SO_COM_DADOS.includes(id)||PODE_DADOS.includes(funcao);

/* ---------- painel do administrador ---------- */
window.elologAreasFuncionario=function(id){
  if(typeof requireProviderPermission==="function"&&!requireProviderPermission("manage_employees"))return;
  const lista=typeof getProviderEmployees==="function"?getProviderEmployees():[],f=lista.find(x=>String(x.id)===String(id));
  if(!f||!FUNCAO_PAPEL[f.role])return aviso("Este funcionário não tem áreas configuráveis.","warning");
  if(!noServidor())return aviso("As permissões por área só funcionam com o servidor ligado.","warning");
  const neg=f.areasNegadas||[],con=f.areasConcedidas||[];
  const linhas=areas().map(([a,nome])=>{const base=padrao(f.role,a),marcada=base?!neg.includes(a):con.includes(a),bloq=!base&&!concedivel(f.role,a);
    const nota=bloq?"Só para operadores e financeiros":base?"Incluída na função":"Extra: só mostra o menu";
    return`<label class="af-linha${bloq?" af-bloq":""}"><input type="checkbox" data-area="${a}" data-base="${base?1:0}"${marcada?" checked":""}${bloq?" disabled":""}>
      <span><strong>${esc(nome)}</strong><small>${esc(DESCR[a])}</small></span><em>${esc(nota)}</em></label>`}).join("");
  const j=P().janela({eyebrow:"PERMISSÕES DE ACESSO",titulo:`${f.name}, ${providerRoleLabel(f.role)}`});
  j.mostrar(`<p class="af-intro">Escolha as áreas do menu que este funcionário pode abrir. Painel, Comunicação e «O meu perfil» ficam sempre disponíveis.</p>
    <div class="af-lista" role="group" aria-label="Áreas do menu">${linhas}</div>
    <p class="campo-ajuda">Ao retirar Propostas ou Financeiro, o servidor também bloqueia esses dados. As alterações valem no próximo carregamento da página do funcionário.</p>`,
    [{texto:"Repor função",acao:()=>{j.corpo.querySelectorAll("input[data-area]").forEach(c=>{if(!c.disabled)c.checked=c.dataset.base==="1"})}},
     {texto:"Cancelar",acao:()=>j.fechar()},
     {texto:"Guardar permissões",principal:true,acao:async()=>{
       const cx=[...j.corpo.querySelectorAll("input[data-area]")];
       const areasNegadas=cx.filter(c=>c.dataset.base==="1"&&!c.checked).map(c=>c.dataset.area);
       const areasConcedidas=cx.filter(c=>c.dataset.base==="0"&&c.checked).map(c=>c.dataset.area);
       try{const r=await S().gerirFuncionarios("atualizar",{id:f.id,alteracoes:{areasNegadas,areasConcedidas}});if(r&&r.aviso)aviso(r.aviso,"warning");
         f.areasNegadas=areasNegadas;f.areasConcedidas=areasConcedidas;j.fechar();aviso(`Permissões de ${f.name} guardadas.`,"success");
         if(typeof renderProviderEmployees==="function")renderProviderEmployees()}
       catch(e){aviso(S().mensagem(e),"error")}}}]);
};

/* ---------- o próprio funcionário: lê as suas áreas e refaz o menu ---------- */
let lidoPara=null;
async function lerMinhas(){if(!noServidor())return;let u;try{const c=await S().cliente();u=(await c.auth.getUser()).data.user;if(!u||lidoPara===u.id)return;lidoPara=u.id;
  const{data,error}=await c.from("funcionarios").select("areas_negadas,areas_concedidas").eq("id",u.id).maybeSingle();if(error)throw error;
  window.elologMinhasAreas={neg:data?.areas_negadas||[],con:data?.areas_concedidas||[]};window.elologReconstruirMenu?.()}
  catch(e){lidoPara=null;console.warn("Não foi possível ler as áreas do funcionário.",e)}}
const conf=window.configureRole;if(typeof conf==="function")window.configureRole=function(){const r=conf.apply(this,arguments);
  if(typeof currentUser!=="undefined"&&currentUser?.role==="prestador")lerMinhas();else{window.elologMinhasAreas=null;lidoPara=null}return r};

/* ---------- abrir diretamente uma página de área negada ---------- */
function bloqueada(pagina){const m=window.elologMinhasAreas;if(!m||!(m.neg||[]).length||!pagina)return false;
  try{if(providerFunction()==="admin")return false}catch(e){return false}
  const donos=(window.elologMenuAreas||[]).filter(([,,,its])=>its.some(x=>x[2]===pagina)).map(a=>a[0]);
  return donos.length>0&&donos.every(a=>m.neg.includes(a))}
const ver=window.showProviderPage;if(typeof ver==="function")window.showProviderPage=function(pagina){
  if(bloqueada(pagina)){aviso("Não tem acesso a esta área. Peça ao administrador da empresa.","warning");return}return ver.apply(this,arguments)};
})();
