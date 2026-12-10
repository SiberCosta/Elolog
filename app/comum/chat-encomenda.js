/* Elolog — «Falar sobre esta encomenda» (v292, pedido do Siber 10/12: a equipa trocar informações).
   Na ficha da operação (só equipa: administração e prestador) aparece um botão que abre o Chat da equipa
   com a mensagem já começada pela referência da encomenda. Escolhe-se o colega ou o grupo e envia-se.
   Usa o chat que já existe no servidor (chat_enviar / chat_grupo_enviar); não grava nada no navegador. */
(function(){"use strict";
let pendente="",limite=0,dica="";
function sobre(cod){if(!window.elologChat?.abrir)return;pendente=`Sobre a encomenda ${cod}: `;limite=Date.now()+5*60e3;window.elologChat.abrir();
  dica=cod}
function mostrarDica(){if(!dica)return;const l=document.querySelector("#pmJanela .ch-janela .em-lado");if(!l)return;if(!document.querySelector("#pmJanela .ch-janela")){dica="";return}
  if(!l.querySelector(".chE-dica")){const d=document.createElement("p");d.className="chE-dica";d.textContent=`Escolha um colega ou um grupo: a mensagem já começa com ${dica}.`;l.prepend(d)}}
function preencher(){if(!pendente)return;if(Date.now()>limite){pendente="";return}const t=document.getElementById("chTexto");
  if(t&&!t.value){t.value=pendente;pendente="";dica="";try{t.focus();t.setSelectionRange(t.value.length,t.value.length)}catch(_){}}}
function botao(){const topo=document.querySelector(".fo-topo");if(!topo||topo.querySelector(".chE-falar"))return;
  const papel=typeof currentUser!=="undefined"?currentUser?.role:"";if(!["admin","prestador"].includes(papel))return;
  const cod=topo.querySelector("h3")?.textContent?.trim();if(!cod||!topo.querySelector(".fo-fechar")||!topo.querySelector(".fo-chip"))return;
  const b=document.createElement("button");b.type="button";b.className="chE-falar";b.title="Abrir o Chat da equipa com esta encomenda";
  b.setAttribute("aria-label","Falar com a equipa sobre esta encomenda");b.innerHTML='<i class="ic ic-users" aria-hidden="true"></i><span class="chE-t">Falar com a equipa</span>';b.addEventListener("click",()=>sobre(cod));topo.insertBefore(b,topo.querySelector(".fo-fechar"))}
let pend=false;new MutationObserver(()=>{if(pend)return;pend=true;requestAnimationFrame(()=>{pend=false;botao();mostrarDica();preencher()})}).observe(document.documentElement,{childList:true,subtree:true});
window.elologChatEncomenda={sobre};
})();
