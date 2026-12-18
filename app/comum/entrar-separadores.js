/* Elolog — ecrã de entrada dividido (v212, escolha da ana 18/12, prancha «Entrar · alternativa A: dividido»).
   Só estrutura e texto: separadores E-mail / NIF de funcionário no topo do formulário (o componente de separadores do sistema,
   [role=tablist] em controlos.css), rótulos por cima dos campos, «Esqueceu-se?» por baixo da palavra-passe e a linha
   Termos de utilização · Política de privacidade. Os ids, os campos e os fluxos de entrada (entrada-email.js,
   login-funcionario.js) ficam iguais; os separadores navegam como a ligação antiga «Entrar com NIF…». Consola: sem mudanças. */
(function(){"use strict";
const $=id=>document.getElementById(id);
const q=new URLSearchParams((window.ELOLOG_RETORNO||location).search||""),porta=q.get("acesso")||"cliente",modoNif=q.has("nif");
const card=document.querySelector("#loginScreen .login-card");if(!card||porta==="administracao")return;
document.getElementById("loginScreen").classList.add("ent-dividido");
const ir=s=>{try{localStorage.setItem("elolog_porta",JSON.stringify(s==="?cliente"?"cliente":"prestador"))}catch(_){}location.href=location.pathname+s};

/* painel da foto: uma frase por porta */
const h2=document.querySelector("#loginScreen .auth-brand-copy h2"),ap=document.querySelector("#loginScreen .auth-brand-copy p");
if(h2)h2.textContent=porta==="prestador"?"Toda a operação da sua transitária num só lugar.":"Os seus envios, do pedido ao levantamento.";
if(ap)ap.textContent=porta==="prestador"?"Pedidos, recolhas, armazém e faturação no mesmo painel.":"Simule o preço, aprove a proposta e acompanhe cada encomenda.";

/* separadores */
const tab=(id,txt,on,alvo)=>`<button type="button" role="tab" id="${id}" aria-selected="${on}" tabindex="${on?0:-1}" data-ir="${alvo}">${txt}</button>`;
card.insertAdjacentHTML("afterbegin",`<div class="ent-separadores" role="tablist" aria-label="Forma de entrar">${tab("entTabEmail","E-mail",!modoNif,"?cliente")}${tab("entTabNif","NIF de funcionário",modoNif,"?acesso=prestador&nif")}</div>`);
const lista=card.querySelector(".ent-separadores");
lista.addEventListener("click",e=>{const b=e.target.closest("[role=tab]");if(b&&b.getAttribute("aria-selected")!=="true")ir(b.dataset.ir)});
lista.addEventListener("keydown",e=>{if(e.key!=="ArrowLeft"&&e.key!=="ArrowRight")return;const o=e.target.id==="entTabEmail"?$("entTabNif"):$("entTabEmail");o.focus();e.preventDefault()});

/* e-mail: rótulos por cima dos campos e «Esqueceu-se?» curto */
const em=$("directLoginEmail"),pw=$("directLoginPassword");
if(em&&!$("entRotEmail"))em.insertAdjacentHTML("beforebegin",'<label id="entRotEmail" class="ent-rotulo" for="directLoginEmail">E-mail ou telemóvel</label>');
const pwWrap=pw?.closest(".auth-password-wrap");
if(pwWrap&&!$("entRotSenha"))pwWrap.insertAdjacentHTML("beforebegin",'<label id="entRotSenha" class="ent-rotulo" for="directLoginPassword">Palavra-passe</label>');
const esq=$("forgotClientPasswordButton");if(esq){esq.textContent="Esqueceu-se?";esq.setAttribute("aria-label","Esqueceu-se da palavra-passe?")}

/* NIF: sem passo nem frase; título «Entrar»; «Esqueceu-se?» por baixo da palavra-passe */
const fp=$("providerFuncPage");
if(fp){const h=fp.querySelector("h1");if(h)h.textContent="Entrar";
  const fe=$("funcEsqueci"),grupo=$("funcSenha")?.closest(".form-group");
  if(fe&&grupo){fe.textContent="Esqueceu-se?";fe.setAttribute("aria-label","Esqueceu-se da palavra-passe?");grupo.insertAdjacentElement("afterend",fe)}}

/* criar conta e termos */
const reg=card.querySelector(".auth-register-actions");
if(reg){const s=reg.querySelector("strong");if(s)s.textContent="Ainda não tem conta?";
  if(!card.querySelector(".ent-legal"))reg.insertAdjacentHTML("afterend",'<p class="ent-legal"><a href="../site/legal.html#termos">Termos de utilização</a> · <a href="../site/legal.html#privacidade">Política de privacidade</a></p>')}
})();
