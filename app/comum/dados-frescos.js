/* Elolog — dados sempre atuais (v277, pedido do Siber 10/12: «a plataforma sempre atualizada com informações credíveis,
   sem se basear na cache»).
   - Mostra no topo «Atualizado às HH:MM» (hora da última leitura ao servidor) e um botão para atualizar já.
   - Atualiza sozinho a cada 60 s, ao voltar ao separador e ao recuperar a ligação: dispara o mesmo sinal que os módulos
     de sincronização já ouvem (cliente/sincronizar.js, prestador/encomendas-sincronizar.js, notificações, tempo real).
   - Sem ligação, avisa «Sem ligação · a mostrar dados de HH:MM», para ninguém tomar dados antigos por atuais.
   - Só com servidor ativo; no modo de demonstração não aparece. A versão da aplicação é verificada em pwa.js. */
(function(){"use strict";
const S=()=>window.ELOLogServidor;let ultima=0,chip=null,emCurso=false;
const ativo=()=>{try{return !!S()?.ativo?.()&&typeof currentUser!=="undefined"&&!!currentUser}catch(_){return false}};
const hora=t=>new Date(t).toLocaleTimeString("pt-PT",{hour:"2-digit",minute:"2-digit"});
function desenhar(){if(!ativo()){chip?.remove();chip=null;return}
  const zona=document.querySelector("header.topbar .notification-center");if(!zona)return;
  if(!chip||!chip.isConnected){chip=document.createElement("button");chip.type="button";chip.className="df-chip";chip.id="dadosFrescos";
    chip.addEventListener("click",()=>atualizar(true));zona.parentElement.insertBefore(chip,zona)}
  const off=navigator.onLine===false;chip.classList.toggle("df-off",off);chip.classList.toggle("df-a-ler",emCurso);
  const vivo=window.elologSinc?.ligado?.();/* v224: canal Realtime ligado */
  const t=off?`Sem ligação${ultima?" · dados de "+hora(ultima):""}`:emCurso?"A atualizar…":vivo?"Em tempo real":ultima?`Atualizado às ${hora(ultima)}`:"Atualizar dados";
  chip.innerHTML=`<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M20 11a8 8 0 1 0-2.3 5.7M20 5v6h-6"/></svg><span>${t}</span>`;
  chip.title=off?"Os dados podem estar desatualizados até voltar a ligação.":"Carregue para ler já os dados mais recentes do servidor.";
  chip.setAttribute("aria-label",t)}
async function atualizar(manual){if(!ativo()||emCurso)return;if(navigator.onLine===false)return desenhar();
  emCurso=true;desenhar();
  try{document.dispatchEvent(new Event("visibilitychange"));                 // os módulos de sincronização leem de novo
    window.dispatchEvent(new Event("elolog:atualizar"));
    if(manual)await window.elologVerificarVersao?.()}catch(_){}
  setTimeout(()=>{emCurso=false;ultima=Date.now();desenhar()},manual?900:300)}
setInterval(()=>{if(document.visibilityState==="visible"&&!window.elologSinc?.ativo?.())atualizar(false)},60000);/* v224: com o motor ativo, os dados chegam pelo Realtime ou pelo polling incremental */
/* v224: com o motor ativo, cada mudança recebida conta como dados frescos */
window.addEventListener("elolog:sinc-mudou",()=>{ultima=Date.now();desenhar()});window.addEventListener("elolog:sinc-ligacao",()=>desenhar());
window.addEventListener("focus",()=>{if(Date.now()-ultima>15000)atualizar(false)});
window.addEventListener("online",()=>atualizar(false));window.addEventListener("offline",desenhar);
/* a primeira leitura acontece ao entrar; depois disso o chip passa a mostrar a hora */
const st=window.startApp;if(typeof st==="function")window.startApp=function(){const r=st.apply(this,arguments);setTimeout(()=>{ultima=Date.now();desenhar()},1500);return r};
window.elologDadosFrescos={atualizar,desenhar};
document.addEventListener("DOMContentLoaded",()=>setTimeout(desenhar,1500));
})();
