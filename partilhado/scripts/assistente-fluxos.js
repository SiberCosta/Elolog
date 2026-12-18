/* Elolog — fluxos automáticos do ELO (assistente virtual), por perfil.
   Cada fluxo reconhece um pedido escrito por palavras do utilizador (ou um atalho) e executa o passo certo da plataforma:
   abre a página, a janela em etapas ou o formulário já preparado. O assistente (assistente.js) consulta window.eloFluxos
   antes das respostas genéricas; window.eloChips define os atalhos de cada perfil. */
(function(){
  const chama=(nome,...a)=>()=>{try{const f=nome.split(".").reduce((o,k)=>o?.[k],window);if(typeof f==="function")f(...a)}catch(_){}};
  const pagina=(papel,id,depois)=>()=>{try{const b=document.querySelector(`[onclick*="'${id}'"]`);
    if(papel==="admin")showAdminPage(id,b);else if(papel==="prestador")showProviderPage(id,b);else showPage(id,b||document.querySelector(`[onclick*="${id}"]`))}catch(_){}if(depois)setTimeout(depois,350)};
  const ir=id=>()=>{const el=document.getElementById(id);if(el){el.scrollIntoView({behavior:"smooth",block:"start"});el.classList.add("elo-realce");setTimeout(()=>el.classList.remove("elo-realce"),2500)}};
  const servidor=()=>!!window.elologProducao?.online();
  /* v202: serviços de recolha/entrega e ecrã de Recolhas (prestador) */
  const terreno=()=>{try{return typeof getFieldJobs==="function"?getFieldJobs()||[]:[]}catch(_){return[]}};
  const terrenoOperador=()=>{try{return providerFunction()==="field_operator"}catch(_){return false}};
  const recolhas=vista=>()=>{try{showProviderFieldPage(vista,document.querySelector(`#sidebar [onclick*="showProviderFieldPage('${vista}'"]`))}catch(_){}};

  window.eloChips={
    admin:["Pedido por contacto","Pedidos de inscrição","Resumo"],
    prestador:["Pedidos de cotação","Nova tarifa","Resumo"],
    cliente:["Nova simulação","Última encomenda","Pagar encomenda"],
    visitante:["Nova simulação","Que documentos preciso?","Quanto tempo demora?"]};
  /* v109: atalhos que antecipam a dúvida do momento (simulador: prazos e documentos; encomendas: desalfandegamento) */
  const visivel=id=>{const e=document.getElementById(id);return !!e&&e.classList.contains("active")};
  Object.defineProperty(window.eloChips,"cliente",{enumerable:true,get:()=>visivel("clientSimulation")?["Quanto tempo demora?","Que documentos preciso?","Pedir cotação"]
    :visivel("operations")?["Última encomenda","Preparar o desalfandegamento","Quando chega a minha encomenda?"]:["Nova simulação","Última encomenda","Preparar o desalfandegamento"]});

  window.eloFluxos=[
    /* ---------- administração ---------- */
    {papeis:["admin"],re:/pedido por contacto|cliente (ligou|telefonou|escreveu|contactou)|criar (uma )?encomenda para|registar pedido|em nome do cliente|simular para (um )?cliente/,
      fazer:()=>({texto:"Abri o pedido por contacto em 4 etapas: cliente, rota e carga, escolha do prestador e confirmação. O prestador escolhido é notificado logo que confirmar.",go:chama("elologPedidoContacto")})},
    {papeis:["admin"],re:/simulac\w* dos clientes|cotac\w*|simulac\w* (recentes|registadas)|ver simulac/,
      fazer:()=>({texto:"Estas são as simulações dos clientes no Centro de comando. Use os filtros «Simuladas», «Enviadas», «Cotação» e «Convertidas».",go:pagina("admin","dashboard",ir("paSimulacoes"))})},
    {papeis:["admin"],re:/(novo|criar|adicionar) (funcionario|colaborador|membro)|equipa elolog|gerir equipa/,
      fazer:()=>({texto:"A abrir «Funcionários e acessos» com o formulário de novo funcionário. Escolha a função: administrador, operador ou apoio. No 1.º acesso o funcionário configura o código de autenticação.",
        go:pagina("admin","adminAccess",chama("elologEquipa.novo"))})},
    /* ---------- prestador ---------- */
    /* v202 (pedido da ana, 18/12): recolhas e entregas do prestador. Antes, «como agendo uma recolha?» recebia a resposta do cliente
       (morada na simulação) e um código de serviço (REC-27BD1) caía na resposta genérica. Agora o ELO procura o serviço pelo código
       e explica o ecrã de Recolhas com os números reais deste navegador. */
    {papeis:["prestador"],re:/\b(rec|ent)-[0-9a-z]{4,6}\b/,
      fazer:(t,n)=>{const c=(n.match(/\b(rec|ent)-[0-9a-z]{4,6}\b/)||[""])[0].toUpperCase();const j=terreno().find(x=>String(x.code||"").toUpperCase()===c);
        if(!j)return{texto:`Não encontrei o serviço ${c} nas recolhas e entregas desta empresa. Confirme o código em Recolhas e entregas.`,go:recolhas(c.startsWith("ENT")?"deliveries":"pickups"),chips:["Resumo"]};
        let o=null,op=null;try{o=fieldJobOperation(j)}catch(_){}try{op=fieldOperators().find(x=>x.id===j.operatorId)}catch(_){}
        const fechado=/conclu|cancel/i.test(j.status||""),quando=j.scheduledAt&&!isNaN(new Date(j.scheduledAt))?new Date(j.scheduledAt).toLocaleString("pt-PT",{day:"2-digit",month:"2-digit",hour:"2-digit",minute:"2-digit"}):"sem data marcada";
        return{texto:`${j.type||"Serviço"} ${c}${o?.client?` (${o.client})`:""}: ${j.status||"Por atribuir"}, ${quando}. Responsável: ${op?.name||(fechado?"não registado":"por atribuir")}${j.vehicle?`, viatura ${j.vehicle}`:""}.`+(fechado?" Abri o resumo do serviço.":op?"":" Abri a atribuição para escolher o operador."),
          go:()=>{recolhas(j.type==="Entrega"?"deliveries":"pickups")();setTimeout(()=>{try{fechado||typeof hasProviderPermission==="function"&&!hasProviderPermission("manage_field_team")?openFieldJobSummary(j.id):op?openFieldJobSummary(j.id):openFieldAssignment(j.operationId,j.type||"Recolha",j.id)}catch(_){}},400)},chips:["Resumo"]}}},
    {papeis:["prestador"],re:/(agend|marc|program|atribu)\w*.{0,25}\b(recolha|entrega)s?\b|\b(recolha|entrega)s?\b.{0,25}(agend|marc|program|atribu)\w*|quem vai (buscar|levar|recolher|entregar)|escolher (o )?responsavel/,
      fazer:(t,n)=>{const ent=/entrega/.test(n)&&!/recolha/.test(n),tipo=ent?"Entrega":"Recolha";
        if(terrenoOperador())return{texto:`Os seus serviços estão em ${ent?"Entregas":"Recolhas"}. Abra o serviço e siga os passos: Iniciar rota, Cheguei ao local e Registar ${tipo.toLowerCase()}.`,go:recolhas(ent?"deliveries":"pickups"),chips:["Resumo"]};
        return{texto:`Abri «Agendar ${tipo.toLowerCase()}»: escolha a encomenda, a data e hora, o operador e a viatura, e toque em «Confirmar agendamento». O operador recebe o serviço no telemóvel e confirma no local.`,
          go:()=>{recolhas(ent?"deliveries":"pickups")();setTimeout(chama("openFieldAssignment","",tipo),400)},chips:["Resumo"]}}},
    {papeis:["prestador"],re:/\b(recolhas?|entregas?)\b/,
      fazer:(t,n)=>{const ent=/entrega/.test(n)&&!/recolha/.test(n),tipo=ent?"Entrega":"Recolha",l=terreno().filter(j=>(j.type||"Recolha")===tipo),
          aberto=j=>!/conclu|cancel/i.test(j.status||""),curso=l.filter(j=>["Em serviço","No local"].includes(j.status)).length,sem=l.filter(j=>aberto(j)&&!j.operatorId).length,
          ag=l.filter(j=>aberto(j)&&!["Em serviço","No local"].includes(j.status)).length,pl=ent?"entregas":"recolhas";
        return{texto:`${ent?"Entregas":"Recolhas"}: ${ag} agendada${ag===1?"":"s"}, ${curso} em curso${sem?`, ${sem} sem responsável`:""}. Abri a lista: use os filtros no topo; «Atribuir» escolhe o operador e «Ver» mostra o resumo das ${pl} concluídas.`,
          go:recolhas(ent?"deliveries":"pickups"),chips:["Resumo"]}}},
    {papeis:["prestador"],re:/pedidos? de cotac|cotac\w* (pendentes|recebidas)|simulac\w* recebidas/,
      fazer:()=>({texto:"A abrir as cotações recebidas. Nos pedidos sem tarifa, use «Indicar preço e aceitar»; para não voltar a receber pedidos sem preço, crie a tarifa da rota.",go:pagina("prestador","providerCotacao")})},
    {papeis:["prestador"],re:/(nova|criar|adicionar|configurar) tarifa|tabela de precos|definir precos?/,
      fazer:()=>({texto:"A abrir «Nova tarifa». Indique nome, rota (origem e destino), tipo de carga, método (peso, volume, unidade ou fixo) e valor. Ao guardar, passa logo a aparecer no simulador dos clientes.",
        go:()=>{try{showProviderFinanceTab("prices",document.querySelector(`[onclick*="showProviderFinanceTab('prices'"]`))}catch(_){}setTimeout(chama("openFinanceTariff",""),400)}})},
    {papeis:["prestador"],re:/registar fatura|fatura certificada|emitir fatura/,
      fazer:()=>({texto:"Abri o registo de fatura certificada: carregue o PDF do seu programa certificado, eu leio o código QR e mostro o resumo para confirmar.",go:chama("elologFaturas.abrir")})},
    {papeis:["prestador"],re:/navios?( em tempo real)?|onde (esta|anda) o navio|\bais\b/,
      fazer:()=>({texto:"O rastreio de navios em tempo real foi retirado da plataforma. As saídas e chegadas previstas estão no Calendário marítimo.",go:pagina("prestador","providerMaritimeCalendar")})},
    {papeis:["prestador"],re:/pagamentos? online|multibanco|mb ?way|ifthenpay/,
      fazer:()=>({texto:"A abrir a configuração dos pagamentos online (Multibanco e MB WAY pela ifthenpay).",go:chama("elologPagamentos.config")})},
    /* ---------- cliente ---------- */
    {papeis:["cliente"],re:/encomenda direta|ja negociei|negociei (com|diretamente)|registar encomenda direta|comprovativo da negociac/,
      fazer:()=>({texto:"Abri o registo de encomenda direta: escolha o prestador da lista, indique a carga e o valor acordado e anexe o comprovativo. A administração valida e encaminha ao prestador.",go:chama("elologEncDireta.nova")})},
    {papeis:["cliente"],re:/^nova simulac|^simular$|quero simular|fazer (uma )?simulac/,
      fazer:()=>({texto:"A abrir a simulação. Preencha rota, destinatário e volumes; o resumo e as propostas aparecem à direita. Se um prestador ainda não tiver preço para a rota, pode pedir-lhe cotação.",go:pagina("cliente","clientSimulation")})},
    {papeis:["cliente"],re:/pagar (a )?encomenda|pagar agora|referencia multibanco/,
      fazer:()=>({texto:"A abrir os pagamentos. Escolha a encomenda e pague por Multibanco ou MB WAY; o valor é sempre o calculado pelo servidor.",go:pagina("cliente","payments")})},
    {papeis:["cliente"],re:/(os meus |meus )?documentos|faturas?$|ver fatura/,
      fazer:()=>({texto:"A abrir os seus documentos: faturas certificadas e ficheiros das encomendas.",go:pagina("cliente","documents")})},
    {papeis:["cliente"],re:/pedir cotac|sem preco|aguardar tarifa/,
      fazer:()=>({texto:"Na simulação, os prestadores sem tarifa aparecem com «Pedir cotação». Escolha-o e crie o envio: o prestador indica o preço e é notificado quando aceitar."})}
  ];
})();
