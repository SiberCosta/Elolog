/* Elolog — só informação do servidor (v291, pedido do Siber 10/12: «só deve apresentar as informações credíveis no servidor»).
   Com sessão real, três listas antigas da administração ainda liam o que ficou guardado neste navegador
   (histórico de recibos gerados aqui, histórico antigo de comissões, clientes bloqueados aqui). Passam a vir vazias:
   o que conta está no servidor (faturas_plataforma, regras_comissao_eventos, Operações › Clientes).
   O pedido de mudança de plano do prestador deixa de ficar no navegador: vai para a Elolog como pedido de apoio (tickets). */
(function(){"use strict";
const real=()=>!!window.elologSoServidor?.real?.();
const SO_LOCAL=new Set(["elolog_admin_receipt_history","elolog_admin_commission_history","elolog_admin_blocked_clients","elolog_provider_plan_requests"]);
const ler=Storage.prototype.getItem;
Storage.prototype.getItem=function(k){if(this===window.localStorage&&SO_LOCAL.has(k)&&real())return null;return ler.call(this,k)};

const aviso=(t,k)=>typeof showPlatformNotice==="function"?showPlatformNotice(t,k):alert(t);
function ligar(){const f=window.submitProviderPlanRequest;if(typeof f!=="function"||f.__srv)return;
  const n=async function(ev){if(!real()||currentUser?.role!=="prestador"||!window.elologApoio?.criar)return f.apply(this,arguments);ev?.preventDefault?.();
    const v=id=>document.getElementById(id)?.value?.trim()||"",acao=v("providerPlanAction"),plano=v("providerRequestedPlan");
    const corpo=[`Pedido: ${acao}`,`Plano: ${plano}`,`Faturação: ${v("providerPlanBilling")}`,v("providerPlanStartDate")?`Início pretendido: ${v("providerPlanStartDate")}`:"",v("providerPlanRequestNotes")?`Notas: ${v("providerPlanRequestNotes")}`:""].filter(Boolean).join("\n");
    const b=document.querySelector("#providerPlanRequestForm [type=submit]");if(b)b.disabled=true;
    try{await window.elologApoio.criar({origem:"prestador",assunto:`Plano: ${acao}, ${plano}`.slice(0,200),corpo});
      if(typeof closeProviderDrawer==="function")closeProviderDrawer("providerPlanRequestDrawer");
      aviso("Pedido enviado à Elolog. Acompanhe a resposta em Clientes e apoio › Apoio.","success")}
    catch(e){aviso("Não foi possível enviar o pedido: "+String(e?.message||e).replace(/^.*?ERROR:\s*/,""),"warning")}
    finally{if(b)b.disabled=false}};
  n.__srv=1;window.submitProviderPlanRequest=n}
if(document.readyState==="loading")document.addEventListener("DOMContentLoaded",ligar);else ligar();
window.addEventListener("load",()=>setTimeout(ligar,700));
})();
