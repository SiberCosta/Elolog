/* Elolog — botões da administração em sessão real (decisão do Siber, 17/12/2026: «ligar 2, esconder 7»).
   Carrega DEPOIS de administracao/servidor.js (que lista em NAO_LIGADAS os botões ainda sem servidor).
   - «Redefinir palavra-passe» de um prestador: pede ao servidor (Edge Function recuperar-acesso, ação empresa_pedir)
     que envie ao email oficial da empresa a ligação para definir uma nova palavra-passe. A administração nunca vê nem escolhe a senha.
   - «Comprovativo» de um recibo pago (faturas_plataforma): gera o PDF no navegador com o mesmo modelo do modo de demonstração.
     É um comprovativo de pagamento, não uma fatura (faturas só por software certificado, ADR-013).
   - Os outros 7 (criar e eliminar prestador, enviar comprovativo por email, nota de crédito, emitir fatura, carregar e
     descarregar fatura licenciada) ficam escondidos em sessão real pela classe body.admin-servidor (regra em visual-v19.css).
   Sem servidor (modo de demonstração) tudo fica como estava. */
(function(){
const sessaoAdmin=()=>typeof currentUser!=="undefined"&&currentUser?.role==="admin"&&currentUser?.authenticatedBy==="servidor";
const S=()=>window.ELOLogServidor;
const aviso=(texto,tipo)=>typeof showPlatformNotice==="function"?showPlatformNotice(texto,tipo):alert(texto);
const e=v=>String(v??"").replace(/[&<>"']/g,c=>({"&":"&amp;","<":"&lt;",">":"&gt;",'"':"&quot;","'":"&#39;"}[c]));
const empresa=id=>(typeof getProviderProfiles==="function"?getProviderProfiles():[]).find(p=>String(p.id)===String(id));

function marcar(){document.body.classList.toggle("admin-servidor",sessaoAdmin())}

/* ---------- Redefinir palavra-passe ---------- */
function redefinir(id){const p=empresa(id);if(!p)return aviso("A empresa já não está disponível.","warning");
  const aprovada=p.validationStatus==="approved",email=p.email||"";
  openPlatformRecordDrawer(`Redefinir acesso: ${p.name}`,"SEGURANÇA DO PRESTADOR",`<form class="admin-provider-form" onsubmit="elologAdminBotoes.redefinirEnviar(event,${jsArg(p.id)})">
    <div class="provider-panel-grid"><div><small>Empresa</small><strong>${e(p.name)}</strong></div><div><small>NIF</small><strong>${e(p.nif||"—")}</strong></div><div><small>Email oficial</small><strong>${e(email||"Não registado")}</strong></div></div>
    <section class="admin-provider-form-section"><h4>Como funciona</h4><p>A Elolog envia para o email oficial da empresa uma ligação e um código. A empresa abre a ligação e escolhe a nova palavra-passe. A administração nunca vê nem define a palavra-passe.</p>
    ${aprovada&&email?"":`<p class="campo-erro">${aprovada?"A empresa não tem email oficial registado: não é possível enviar a ligação.":"Só empresas aprovadas podem redefinir a palavra-passe."}</p>`}</section>
    <div id="adminRedefinirErro" class="admin-provider-form-error"></div>
    <div class="admin-provider-form-actions"><button type="button" class="btn-secondary" onclick="closeProviderDrawer('platformRecordDrawer')">Cancelar</button><button type="submit" class="btn-primary"${aprovada&&email?"":" disabled"}>Enviar ligação</button></div></form>`)}
async function redefinirEnviar(ev,id){ev.preventDefault();const erro=document.getElementById("adminRedefinirErro"),b=ev.submitter;const p=empresa(id);if(!p)return;
  if(b){b.disabled=true;b.setAttribute("aria-busy","true")}
  try{await S().chamarFuncao("recuperar-acesso",{acao:"empresa_pedir",id:p.id});closeProviderDrawer("platformRecordDrawer");
    aviso(`Ligação enviada para o email oficial de ${String(p.name).replace(/\.+$/,"")}. Vale cerca de 20 minutos; se não chegar, veja o spam ou peça outra daqui a 15 minutos.`,"success")}
  catch(z){if(erro){erro.textContent=S()?.mensagem?S().mensagem(z):z?.message||String(z);erro.classList.add("show")}}
  finally{if(b){b.disabled=false;b.removeAttribute("aria-busy")}}}

/* ---------- Comprovativo PDF de um recibo pago ---------- */
const TIPO={subscricao:"Subscrição Elolog",comissao:"Comissão Elolog"};
function comprovativo(id){const r=(typeof adminBillingRecords==="function"?adminBillingRecords():[]).find(x=>x.invoice===id);
  if(!r)return aviso("Recibo não encontrado. Atualize a página.","warning");
  if(r.status!=="Pago")return aviso("O comprovativo só pode ser gerado depois de o pagamento estar confirmado.","warning");
  if(r.moeda&&r.moeda!=="EUR")return aviso(`O comprovativo em PDF só existe para valores em euros (este recibo está em ${r.moeda}).`,"warning");
  if(typeof createEloLogServiceReceiptPdf!=="function")return aviso("Não foi possível gerar o PDF neste navegador.","error");
  const p=empresa(r.providerId)||{},quando=r.issueDate?new Date(r.issueDate):new Date();
  const recibo={receiptNo:r.numeroFiscal||r.invoice,invoice:r.invoice,providerId:r.providerId,provider:r.provider,nif:p.nif||"—",address:"—",email:p.email||"",
    plan:TIPO[r.origem]||r.plan||"Serviço Elolog",period:quando.toLocaleDateString("pt-PT",{month:"long",year:"numeric"}),amount:Number(r.amount||0),subtotal:Number(r.amount||0),vat:0,discount:0,
    method:"—",reference:r.invoice,paymentDate:quando.toISOString(),generatedAt:new Date().toISOString()};
  const blob=createEloLogServiceReceiptPdf(recibo),a=document.createElement("a");a.href=URL.createObjectURL(blob);a.download=`Comprovativo-${recibo.receiptNo}.pdf`;
  document.body.appendChild(a);a.click();a.remove();setTimeout(()=>URL.revokeObjectURL(a.href),1200)}

/* ---------- ligar ---------- */
for(const[nome,nova]of[["adminResetProviderPassword",redefinir],["adminReceipt",comprovativo]]){const original=window[nome];if(typeof original!=="function")continue;
  window[nome]=function(){return sessaoAdmin()?nova.apply(this,arguments):original.apply(this,arguments)}}
for(const nome of["startApp","showAdminPage"]){const original=window[nome];if(typeof original!=="function")continue;
  window[nome]=function(){const r=original.apply(this,arguments);marcar();if(r&&typeof r.then==="function")r.then(marcar,()=>{});return r}}
window.elologAdminBotoes={redefinir,redefinirEnviar,comprovativo,marcar};
if(document.body)marcar();
})();
