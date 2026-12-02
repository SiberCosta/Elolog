/* Elolog — dados da viatura no pedido do cliente (modelo híbrido C, v189).
   Quando o tipo de carga é «Veículo», aparece um bloco com categoria, marca, modelo, medidas, se a viatura anda e o contentor
   preferido. Estes dados vão para o motor de preço (tarifas de viaturas de cada prestador) e ficam guardados no pedido.
   Nada é obrigatório para pedir cotação; o que faltar faz o prestador cotar à mão em vez de dar preço automático. */
(function(){"use strict";
const CATEGORIAS=[["","Escolher"],["ligeiro","Ligeiro de passageiros"],["suv","SUV / jipe"],["carrinha","Carrinha / comercial"],["mota","Mota"],["pesado","Pesado"],["outro","Outro"]];
const CONTENTOR=[["","Sem preferência"],["partilhado","Contentor partilhado"],["20","Contentor de 20 pés"],["40","Contentor de 40 pés"],["40hc","Contentor de 40 pés HC"]];
const op=l=>l.map(([v,t])=>`<option value="${v}">${t}</option>`).join("");
const eVeiculo=()=>/ve[ií]culo|viatura/i.test(document.getElementById("clientSimCargo")?.value||"");

function bloco(){return`<div class="client-sim-section vt-bloco" id="clientVehicleBlock" hidden>
  <div class="sim-goods-list-head"><div><h5><i class="ic ic-truck" aria-hidden="true"></i> Dados da viatura</h5>
  <small>Com estes dados os prestadores dão preço logo. Se faltar algum, o pedido segue como cotação.</small></div></div>
  <div class="form-grid vt-grelha">
    <div class="form-group"><label for="vtCategoria">Categoria</label><select id="vtCategoria">${op(CATEGORIAS)}</select></div>
    <div class="form-group"><label for="vtMarca">Marca</label><input id="vtMarca" maxlength="60" autocomplete="off" placeholder="Ex.: Toyota"></div>
    <div class="form-group"><label for="vtModelo">Modelo</label><input id="vtModelo" maxlength="60" autocomplete="off" placeholder="Ex.: Hilux"></div>
    <fieldset class="form-group vt-anda"><legend>A viatura anda?</legend>
      <label><input type="radio" name="vtAnda" value="true"> Sim, anda</label><label><input type="radio" name="vtAnda" value="false"> Não (inoperacional)</label></fieldset>
    <div class="form-group"><label for="vtComp">Comprimento (m)</label><input id="vtComp" type="number" inputmode="decimal" min="0" max="25" step="0.01"></div>
    <div class="form-group"><label for="vtLarg">Largura (m)</label><input id="vtLarg" type="number" inputmode="decimal" min="0" max="5" step="0.01"></div>
    <div class="form-group"><label for="vtAlt">Altura (m)</label><input id="vtAlt" type="number" inputmode="decimal" min="0" max="5" step="0.01"></div>
    <div class="form-group"><label for="vtContentor">Contentor</label><select id="vtContentor">${op(CONTENTOR)}</select></div>
  </div><p class="vt-nota" id="vtNota" role="status"></p></div>`}

function num(id){const v=parseFloat(document.getElementById(id)?.value);return Number.isFinite(v)&&v>0?Math.round(v*100)/100:null}
function dados(){if(!eVeiculo())return null;const t=id=>(document.getElementById(id)?.value||"").trim().slice(0,60)||null;
  const anda=document.querySelector('input[name="vtAnda"]:checked')?.value;
  const d={categoria:t("vtCategoria"),marca:t("vtMarca"),modelo:t("vtModelo"),comprimento_m:num("vtComp"),largura_m:num("vtLarg"),altura_m:num("vtAlt"),
    operacional:anda==="true"?true:anda==="false"?false:null,contentor:t("vtContentor")};
  Object.keys(d).forEach(k=>d[k]===null&&delete d[k]);return d}
function nota(){const n=document.getElementById("vtNota");if(!n)return;const d=dados()||{};const falta=[];
  if(!d.categoria&&!d.marca)falta.push("categoria ou marca");if(d.operacional===undefined)falta.push("se a viatura anda");
  if(!(parseFloat(document.getElementById("clientSimDeclaredPrice")?.value)>0))falta.push("o valor declarado (para o seguro)");
  n.textContent=falta.length?`Para receber preços imediatos indique também ${falta.join(", ")}.`:"Dados completos: os prestadores com tarifa para esta viatura dão preço logo."}

function montar(){if(document.getElementById("clientVehicleBlock"))return true;const ref=document.querySelector(".client-cargo-information");if(!ref)return false;
  ref.insertAdjacentHTML("afterend",bloco());atualizar();return true}
function atualizar(){const b=document.getElementById("clientVehicleBlock");if(!b)return;b.hidden=!eVeiculo();nota()}
function avisarMudanca(){nota();if(typeof atualizarPrestadoresCliente==="function")try{atualizarPrestadoresCliente()}catch(_){}}

document.addEventListener("change",e=>{if(e.target.id==="clientSimCargo"){montar();atualizar();return}
  if(e.target.closest?.("#clientVehicleBlock")||e.target.id==="clientSimDeclaredPrice")avisarMudanca()});
let espera;document.addEventListener("input",e=>{if(!e.target.closest?.("#clientVehicleBlock"))return;clearTimeout(espera);espera=setTimeout(avisarMudanca,500)});
if(!montar())document.addEventListener("DOMContentLoaded",montar,{once:true});
window.elologViatura={dados,limpar(){const b=document.getElementById("clientVehicleBlock");if(!b)return;b.querySelectorAll("input,select").forEach(i=>{if(i.type==="radio")i.checked=false;else i.value=""});atualizar()}};
})();
