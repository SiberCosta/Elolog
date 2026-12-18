/* Elolog — entrar com Google (v211, pedido da ana 18/12).
   O Google só prova quem é a pessoa; o perfil continua a ser decidido pelo servidor, como na entrada por email
   (concluirEntrada em servidor-adaptador.js → tipo_conta / entrar_por_email):
   · cliente → área de cliente (conta nova: a ficha de cliente nasce com o nome e o email do Google);
   · funcionário → área do prestador, com as mesmas verificações;
   · administrador da empresa → continua a pedir a palavra-passe da empresa e o código de verificação;
   · equipa Elolog → termina a sessão e vai para a Consola, onde entra com palavra-passe e código.
   O Supabase liga a conta Google à conta que já existe quando o email é o mesmo e está confirmado.
   Fluxo PKCE: o Google devolve um código no endereço (?google=1&code=…), nunca os tokens. A verificação fica em
   sessionStorage, no mesmo separador, e o cliente principal troca-a pela sessão (exchangeCodeForSession).
   O botão só aparece com o servidor ativo e na entrada geral (não na Consola nem na entrada por NIF). */
(function(){"use strict";
const $=id=>document.getElementById(id),I=()=>window.__ELOLOG_INTERNO?.["servidor-adaptador@comum"];
const ret=window.ELOLOG_RETORNO||location,q=new URLSearchParams(ret.search||""),h=new URLSearchParams(String(ret.hash||"").replace(/^#/,""));
const porta=q.get("acesso")||"cliente",modoNif=q.has("nif");
const aviso=(m,t)=>{const a=I()?.aviso;if(a)a(m,t);else if(typeof showPlatformNotice==="function")showPlatformNotice(m,t)};
const G='<svg class="entrada-google-g" viewBox="0 0 18 18" aria-hidden="true"><path fill="#4285F4" d="M17.64 9.2c0-.64-.06-1.25-.16-1.84H9v3.48h4.84a4.14 4.14 0 0 1-1.8 2.72v2.26h2.92c1.7-1.57 2.68-3.88 2.68-6.62Z"/><path fill="#34A853" d="M9 18c2.43 0 4.47-.8 5.96-2.18l-2.92-2.26c-.8.54-1.84.86-3.04.86-2.34 0-4.32-1.58-5.03-3.7H.96v2.33A9 9 0 0 0 9 18Z"/><path fill="#FBBC05" d="M3.97 10.72a5.4 5.4 0 0 1 0-3.44V4.95H.96a9 9 0 0 0 0 8.1l3.01-2.33Z"/><path fill="#EA4335" d="M9 3.58c1.32 0 2.5.45 3.44 1.35l2.58-2.58A9 9 0 0 0 .96 4.95l3.01 2.33C4.68 5.16 6.66 3.58 9 3.58Z"/></svg>';
const disponivel=()=>!!I()?.ativo?.()&&/^https?:$/.test(location.protocol)&&porta!=="administracao"&&!modoNif;

/* ---- botão ---- */
function botao(){if(!disponivel()||$("entradaGoogle"))return;const grupo=$("directLoginGroup");if(!grupo)return;
  grupo.insertAdjacentHTML("beforebegin",`<div id="entradaGoogle" class="entrada-google">
    <button type="button" id="entradaGoogleBotao" class="entrada-google-botao">${G}<span>Continuar com Google</span></button>
    <p class="entrada-google-nota">Ao continuar com o Google, aceita a <a href="../site/legal.html#privacidade" target="_blank" rel="noopener">política de privacidade</a>.</p>
    <p class="entrada-google-ou"><span>ou</span></p></div>`);
  $("entradaGoogleBotao").addEventListener("click",e=>entrar(e.currentTarget))}

async function entrar(b){if(!b||b.disabled)return;b.disabled=true;
  try{const sa=I();await sa.carregarBiblioteca();const c=sa.config();
    /* cliente só para o arranque: o mesmo armazenamento e a mesma chave do cliente principal, mas em PKCE */
    const pkce=window.supabase.createClient(c.url,c.chave,{auth:{storage:window.sessionStorage,persistSession:true,autoRefreshToken:false,detectSessionInUrl:false,flowType:"pkce"}});
    const{error}=await pkce.auth.signInWithOAuth({provider:"google",options:{redirectTo:location.origin+location.pathname+"?google=1",queryParams:{prompt:"select_account"}}});
    if(error)throw error}
  catch(e){b.disabled=false;aviso(I()?.mensagem?.(e)||"Não foi possível abrir a entrada com Google.","error")}}

/* ---- regresso do Google ---- */
async function regresso(){if(q.get("google")!=="1")return;
  const erro=q.get("error")||h.get("error"),desc=q.get("error_description")||h.get("error_description")||"";
  if(erro){aviso(erro==="access_denied"&&!/signups? not allowed/i.test(desc)?"Entrada com Google cancelada.":"Não foi possível entrar com o Google. Tente de novo ou entre com email e palavra-passe.","error");return}
  const codigo=q.get("code");if(!codigo||!I()?.ativo?.())return;
  let sb=null;
  try{sb=await I().cliente();const{data,error}=await sb.auth.exchangeCodeForSession(codigo);if(error)throw error;
    const u=await I().concluirEntrada(sb,data.user,data.user.email||"");if(!u)return;
    currentUser=u;sessionStorage.setItem("th_user",JSON.stringify(currentUser));localStorage.removeItem("th_user");startApp()}
  catch(e){try{if(sb)await sb.auth.signOut()}catch(_){}
    aviso(/code verifier|flow state|invalid.*grant/i.test(String(e?.message||""))?"A entrada com Google expirou. Carregue outra vez em «Continuar com Google».":(I()?.mensagem?.(e)||"Não foi possível entrar com o Google."),"error")}}

/* ---- «Criar perfil»: só para conta pessoal de cliente (empresas e prestadores seguem o formulário, com NIF e validação) ---- */
const pessoal=()=>$("profileType")?.value==="cliente"&&(document.querySelector("input[name=regTipo]:checked")?.value||"particular")==="particular";
function botaoRegisto(){if(!disponivel())return;const grelha=$("regVia")&&$("profileEmail")?.closest(".profile-form-grid");if(!grelha)return;
  if(!$("registoGoogle")){grelha.insertAdjacentHTML("afterbegin",`<div id="registoGoogle" class="entrada-google full">
    <button type="button" class="entrada-google-botao" data-entrada-google>${G}<span>Criar conta com Google</span></button>
    <p class="entrada-google-nota">Ao continuar com o Google, aceita a <a href="../site/legal.html#privacidade" target="_blank" rel="noopener">política de privacidade</a>.</p>
    <p class="entrada-google-ou"><span>ou preencha os dados</span></p></div>`);
    $("registoGoogle").querySelector("[data-entrada-google]").addEventListener("click",e=>entrar(e.currentTarget))}
  $("registoGoogle").hidden=!pessoal()}
document.addEventListener("change",e=>{if(e.target.id==="profileType"||e.target.name==="regTipo")botaoRegisto()});
document.addEventListener("click",()=>setTimeout(botaoRegisto,0));

function arrancar(){botao();setTimeout(botao,300);setTimeout(botao,1200);botaoRegisto();regresso()}
if(document.readyState==="loading")document.addEventListener("DOMContentLoaded",arrancar);else arrancar();
window.elologEntradaGoogle={disponivel,entrar:()=>entrar($("entradaGoogleBotao"))};
})();
