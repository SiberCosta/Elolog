/* Elolog — menu lateral do prestador (v58), igual ao do cliente e da administração: 12 áreas, submenus recolhíveis, só a secção ativa realçada.
   Substitui a barra de navegação superior. Cada entrada chama uma função que já existe; as permissões da função do funcionário decidem o que aparece.
   Formato de cada entrada: [texto, ação, página, permissão (ou ""), só administrador]. Carregar depois de permissoes.js e de acesso-por-funcao.js. */
(function(){
  const I=n=>`<i class="ic ic-${n}" aria-hidden="true"></i>`;
  /* v135: categorias pela ordem do trabalho (pedido → encomenda → recolha → armazém → trânsito → entrega), grupos de 2 a 7 entradas.
     Retirados: Automação (corre sozinha), Mapa marítimo e Navios em tempo real. */
  const AREAS=[
    ["dashboard","Painel","chart",[["Painel","showPage('dashboard',this)","dashboard",""]]],
    ["prop","Propostas","tag",[["Pedidos recebidos","showProviderProposalTab('new',this)","providerCotacao","create_quote"],["Criar cotação","showProviderProposalTab('create',this)","providerCotacao","create_quote"],
      ["Enviadas","showProviderProposalTab('sent',this)","providerCotacao","create_quote"],["Aceites","showProviderProposalTab('accepted',this)","providerCotacao","create_quote"],["Recusadas","showProviderProposalTab('rejected',this)","providerCotacao","create_quote"],["Pedidos concluídos","elologPropostasConcluidas.abrir(this)","provConcluidos","create_quote"]]],
    ["op","Encomendas","box",[["Criar encomenda","openProviderDirectMode('order',this)","providerDirectSimulation","create_order"],["Simular encomenda","openProviderDirectMode('simulation',this)","providerDirectSimulation","create_order"],
      ["Aprovar pedidos","showProviderPage('providerAprovacao',this)","providerAprovacao","approve"],["Atualizar estados","showProviderPage('providerOrder',this)","providerOrder","change_status"],
      ["Quadro de encomendas","showProviderPage('providerBoard',this)","providerBoard","view_loads"],["Histórico","showProviderPage('providerOrderHistory',this)","providerOrderHistory","view_loads"]]],
    ["rec","Recolhas e entregas","truck",[["Programar recolhas","showProviderPage('providerRecolha',this)","providerRecolha","view_loads"],["Recolhas","showProviderFieldPage('pickups',this)","providerFieldTeam","field_work"],
      ["Entregas","showProviderFieldPage('deliveries',this)","providerFieldTeam","field_work"],["Serviços ao vivo","elologTerreno.motorista(this)","","field_work"],["Acompanhamento ao vivo","elologTerreno.painel(this)","","field_work"],
      ["Ocorrências","showProviderFieldPage('incidents',this)","providerFieldTeam","field_work"]]],
    ["arm","Armazém","warehouse",[["Armazéns e moradas","elologArmazens.abrir(this)","","settings"],["Receção e localização","showProviderPage('providerArmazenamento',this)","providerArmazenamento","view_loads"],
      ["Expedição","showProviderPage('providerExpedicao',this)","providerExpedicao","view_loads"],["Manifestos de carga","showProviderPage('providerManifestos',this)","providerManifestos","view_manifests"],
      ["Calendário marítimo","showProviderPage('providerMaritimeCalendar',this)","providerMaritimeCalendar","view_loads"]]],
    ["tr","Em trânsito","ship",[["Em trânsito","showProviderPage('providerTransito',this)","providerTransito","view_loads"],["No destino","showProviderPage('providerDestino',this)","providerDestino","view_loads"],
      ["Disponível","showProviderPage('providerDisponivel',this)","providerDisponivel","view_loads"],["Entrega e levantamento","showProviderPage('providerLevantamento',this)","providerLevantamento","view_loads"]]],
    ["cli","Clientes e apoio","users",[["Lista de clientes","showProviderPage('providerClientList',this)","providerClientList","view_clients"],["Ficha do cliente","showProviderPage('providerClientProfile',this)","providerClientProfile","view_clients"],
      ["Pedidos de apoio","showProviderPage('providerSupport',this)","providerSupport","view_clients"],["Reclamações","showProviderPage('providerComplaints',this)","providerComplaints","view_clients"]]],
    ["eq","Equipa","user",[["Agenda de serviços","showProviderFieldPage('planning',this)","providerFieldTeam","field_work"],["Painel do terreno","showProviderFieldPage('dashboard',this)","providerFieldTeam","field_work"],
      ["Motoristas e operadores","showProviderFieldPage('operators',this)","providerFieldTeam","field_work"],["Viaturas","showProviderFieldPage('vehicles',this)","providerFieldTeam","field_work"]]],
    ["fin","Financeiro","euro",[["Resumo","showProviderFinanceTab('overview',this)","providerFinanceiro","manage_payments"],["Recebimentos","showProviderFinanceTab('receipts',this)","providerFinanceiro","manage_payments"],
      ["Faturação","showProviderFinanceTab('billing',this)","providerFinanceiro","manage_payments"],["Registar fatura","elologFaturas.abrir(this)","","manage_payments"],["Reconciliação","elologReconciliacao.abrir(this)","","manage_payments"],
      ["Regras de cobrança","showProviderFinanceTab('prices',this)","providerFinanceiro","manage_payments"],["Histórico","showProviderFinanceTab('history',this)","providerFinanceiro","manage_payments"]]],
    ["doc","Documentos","file",[["Centro documental","elologCentroDoc.abrir(this)","","view_loads"],["Documentos","showProviderPage('providerDocumentos',this)","providerDocumentos","download_manifest"],
      ["Relatórios","showProviderPage('providerReports',this)","providerReports","view_loads"]]],
    ["com","Comunicação","headset",[["Chat da equipa","elologChat.abrir(this)","",""],["Email","elologEmail.abrir(this)","",""]]],
    ["gest","Gestão","settings",[["Dados da empresa","showProviderPage('providerSettings',this)","providerSettings","settings",1],["Funcionários","showProviderPage('providerEmployees',this)","providerEmployees","manage_employees",1],
      ["Segurança e histórico","showProviderPage('providerSecurity',this)","providerSecurity",""],["Auditoria","elologAuditoriaPrestador.abrir(this)","provAuditoria","",1],["Subscrição","showProviderPage('providerSubscription',this)","providerSubscription","",1],
      ["Pagamentos online","elologPagamentos.config(this)","","settings",1],["Integrações (webhooks)","elologIntegracoes.abrir(this)","","settings"],["O meu perfil","showProviderPage('providerPerfil',this)","providerPerfil",""]]]];
  const CAMPO=[["Painel","dashboard","chart"],["Recolhas","pickups","truck"],["Entregas","deliveries","pin"],["Rota","route","map"],["Pagamentos","payments","euro"],["Ocorrências","incidents","warning"],["Histórico","history","clock"],["O meu perfil","profile","user"]];
  const pode=(perm,soAdmin)=>{try{const f=providerFunction();if(soAdmin&&f!=="admin")return false;return!perm||f==="admin"||hasProviderPermission(perm)}catch(e){return true}};
  /* v195: áreas negadas/concedidas pelo administrador a este funcionário (migração 00219; ver areas-funcionario.js) */
  const filtrar=(id,its)=>{const m=window.elologMinhasAreas||{},adm=(()=>{try{return providerFunction()==="admin"}catch(e){return false}})();
    if(!adm&&(m.neg||[]).includes(id))return[];if(!adm&&(m.con||[]).includes(id))return its.filter(x=>!x[4]);return its.filter(x=>pode(x[3],x[4]))};
  window.elologMenuAreas=AREAS;window.elologReconstruirMenu=()=>{const b=document.getElementById("providerMenuStructure");if(b)b.dataset.feito="";try{construir()}catch(e){}};
  const item=([t,ir,pg])=>`<button type="button" data-pagina="${pg}" onclick="${ir}">${t}</button>`;
  window.elologGrupoPrestador=function(id,b){const g=document.getElementById(id);if(!g)return;const abre=!g.classList.contains("open");
    document.querySelectorAll("#providerMenuStructure .provider-submenu").forEach(s=>s.classList.toggle("open",s===g&&abre));
    document.querySelectorAll("#providerMenuStructure .provider-menu-main").forEach(x=>x.setAttribute("aria-expanded",String(x===b&&abre)))};
  function construir(){const box=document.getElementById("providerMenuStructure");if(!box||typeof currentUser==="undefined"||currentUser?.role!=="prestador")return;
    let html="";const campo=(()=>{try{return providerFunction()==="field_operator"}catch(e){return false}})();
    if(campo)html=CAMPO.map(([t,k,ic])=>`<button type="button" data-pagina="providerFieldTeam" onclick="showProviderFieldPage(${jsArg(k)},this)"><span class="mi-l">${I(ic)}${t}</span></button>`).join("")+`<button type="button" onclick="elologChat.abrir(this)"><span class="mi-l">${I("users")}Chat da equipa</span></button>`;
    else html=AREAS.map(([id,nome,ic,its])=>{const ok=filtrar(id,its);if(!ok.length)return"";
      if(ok.length===1)return`<button type="button" data-pagina="${ok[0][2]}" onclick="${ok[0][1]}"><span class="mi-l">${I(ic)}${ok[0][0]}</span></button>`;
      return`<div class="provider-menu-group"><button type="button" class="provider-menu-main" aria-expanded="false" onclick="elologGrupoPrestador(${jsArg('pm-'+id)},this)"><span class="mi-l">${I(ic)}${nome}</span><span>⌄</span></button><div id="pm-${id}" class="provider-submenu">${ok.map(item).join("")}</div></div>`}).join("");
    if(box.dataset.feito===html)return;box.dataset.feito=html;box.innerHTML=html;box.classList.add("admin-menu-structure","prov-menu");box.style.display="block";
    const dash=document.getElementById("menuDashboard");if(dash)dash.style.display="none";document.body.classList.add("prov-lateral")}
  const orig=window.applyProviderPermissions;if(typeof orig==="function")window.applyProviderPermissions=function(){const r=orig.apply(this,arguments);try{construir()}catch(e){}return r};
  const conf=window.configureRole;if(typeof conf==="function")window.configureRole=function(){const r=conf.apply(this,arguments);if(currentUser?.role!=="prestador")document.body.classList.remove("prov-lateral");else try{construir();marcarInicio()}catch(e){}return r};
  /* v97: como nos outros perfis, a opção do painel aparece ativa ao entrar */
  function marcarInicio(){const m=document.getElementById("providerMenuStructure");if(!m||m.querySelector("button.active"))return;
    [...m.querySelectorAll("button")].find(b=>/showPage\('dashboard'/.test(b.getAttribute("onclick")||""))?.classList.add("active")}
})();
