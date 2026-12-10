/* Elolog — inglês da administração da plataforma (v290). Carrega antes de comum/idioma-app.js:
   acrescenta ao dicionário (window.ELOLOG_EN) as frases fixas dos ecrãs da administração e
   deixa em window.ELOLOG_EN_R as frases com números, que o idioma-app.js traduz. Nomes de empresas, navios e locais ficam como estão. */
(function(){"use strict";
const EN=`Subscrições => Subscriptions ¦ Receita recorrente (MRR) => Recurring revenue (MRR) ¦ Prestadores ativos => Active providers ¦ Site público => Public website ¦ Escolha um navio para ver as encomendas que leva. => Choose a ship to see the orders it carries.
Em rota => En route ¦ Valor em curso => Value in progress ¦ Pagamentos por confirmar => Payments to confirm ¦ Apoio escalado => Escalated support
Com atraso, pagamento pendente ou suspensas, entre as atualizadas mais recentemente => Delayed, payment pending or suspended, among the most recently updated
Em armazém => In warehouse ¦ Rotas com mais pedidos => Routes with the most requests ¦ Prestadores com mais encomendas => Providers with the most orders ¦ Ver prestadores => View providers
Valor do período => Value for the period ¦ Operações em curso por etapa da cadeia logística => Operations in progress by logistics stage ¦ em curso => in progress ¦ Negócio => Business
Simulações dos clientes => Customer simulations ¦ Negócio nos últimos 30 dias => Business in the last 30 days ¦ Simulações feitas => Simulations made ¦ Encomendas criadas => Orders created
Novos prestadores => New providers ¦ Novos clientes => New customers ¦ Encomendas canceladas => Cancelled orders ¦ Pesquisar encomenda, cliente, destino, referência… => Search order, customer, destination, reference…
Estado do negócio agora => Business status now ¦ Ecrã inteiro => Full screen ¦ Ecrã inteiro (modo apresentação) => Full screen (presentation mode) ¦ Estado da plataforma => Platform status
Ver as encomendas deste navio => View this ship's orders ¦ Indicadores da plataforma => Platform indicators ¦ Abrir a ficha da operação => Open the operation record
Há um pagamento por confirmar (ver Faturação) => There is a payment to confirm (see Billing) ¦ Abrir as operações => Open operations ¦ Negócio e simulações => Business and simulations ¦ Período => Period
Classificações => Ratings ¦ As transportadoras que trabalham na Elolog. Abra uma empresa para ver a equipa, as faturas e o histórico. => The carriers working on Elolog. Open a company to see its team, invoices and history.
Nenhuma empresa com estes filtros => No company matches these filters ¦ Limpe a pesquisa ou escolha «Todos os estados» para ver as restantes. => Clear the search or choose «All statuses» to see the others.
Prazo para validar novas empresas => Deadline to validate new companies ¦ Auditoria do prestador => Provider audit ¦ De => From ¦ Até => To ¦ Escolha um prestador => Choose a provider
Verá as verificações, a atividade e poderá exportar os relatórios dessa empresa. => You will see the checks and activity, and can export that company's reports. ¦ Escolher prestador… => Choose provider…
Encomendas diretas => Direct orders ¦ Selecione uma empresa prestadora => Select a provider company ¦ Escolha a empresa para consultar todas as operações sob a sua responsabilidade. => Choose the company to see all operations it is responsible for.
Nenhuma empresa com essa pesquisa => No company matches that search ¦ Experimente o NIF ou parte do nome. => Try the VAT number or part of the name. ¦ Saídas e calendário => Departures and schedule
Novidades e avisos => News and notices ¦ Automatização => Automation
Funcionários que gerem o portal. Cada um entra com o seu email, palavra-passe e código de autenticação (2.º fator). => Staff who manage the portal. Each signs in with their email, password and authentication code (2nd factor).
+ Novo funcionário => + New staff member ¦ Gere todo o portal e a equipa => Manages the whole portal and the team ¦ Sessões e acessos => Sessions and access ¦ Selecione uma empresa => Select a company
Funcionários organizados por prestador => Staff grouped by provider ¦ Clique numa empresa para consultar as contas, funções e ações de segurança. => Click a company to see its accounts, roles and security actions.
Ainda nenhuma empresa criou equipa => No company has created a team yet ¦ As equipas aparecem aqui à medida que os prestadores criarem funcionários. => Teams appear here as providers create staff accounts.
Planos => Plans ¦ Ainda não há clientes => No customers yet ¦ Os clientes aparecem aqui quando fizerem a primeira encomenda. => Customers appear here when they place their first order.
Motor de busca => Search engine ¦ Visão geral => Overview ¦ Tarifários gerais ELOLog => ELOLog general tariffs ¦ Tarifários dos prestadores => Provider tariffs ¦ Tarifários de veículos => Vehicle tariffs
Transporte de viaturas => Vehicle transport ¦ Simulador de preços => Price simulator ¦ Histórico e auditoria => History and audit ¦ Nova regra de comissão => New commission rule ¦ Comissão geral => General commission
Todos os prestadores, todos os métodos e viaturas/cotações, todas as rotas => All providers, all methods and vehicles/quotes, all routes ¦ Sem período => No period ¦ Comissões por prestador => Commissions by provider
Demonstração: lançamentos de exemplo. => Demo: sample entries. ¦ Total do mês (EUR) => Month total (EUR) ¦ Total do mês (STN) => Month total (STN) ¦ Por emitir => Not issued ¦ Ver lançamentos => View entries
Escreva a descrição da carga ou o nome de uma regra (ex.: frigorífico, palete, carrinha) => Type the cargo description or a rule name (e.g. fridge, pallet, van) ¦ Mês do extrato => Statement month
Mês anterior => Previous month ¦ Mês seguinte => Next month ¦ Documentos na plataforma => Documents on the platform ¦ Prestadores pendentes => Pending providers ¦ A vencer em 30 dias => Expiring in 30 days
Ativa, Obrigatório => Active, Mandatory ¦ Editar regra => Edit rule ¦ Alertas e medidas automáticas => Alerts and automatic measures ¦ Validade, notificações, bloqueios e suspensão por irregularidade. => Validity, notifications, blocks and suspension for irregularities.
Editar plano => Edit plan ¦ Suporte prioritário => Priority support ¦ Ilimitados funcionários => Unlimited staff ¦ Personalizadas operações/mês => Custom operations/month
Ainda não há prestadores => No providers yet ¦ Crie o primeiro ou aguarde os pedidos de inscrição. => Create the first one or wait for sign-up requests.
Autenticação de dois fatores => Two-factor authentication ¦ A configurar no servidor => To be configured on the server ¦ Sessões locais registadas => Recorded local sessions ¦ Tentativas inválidas => Invalid attempts
Políticas e recuperação => Policies and recovery ¦ O bloqueio, recuperação e backups tornam-se efetivos após ativação do backend. => Blocking, recovery and backups take effect once the backend is activated.
Modo demonstração => Demo mode ¦ Exportar auditoria => Export audit ¦ Ainda sem eventos => No events yet ¦ Cada ação sensível fica registada aqui, com quem a fez e quando. => Every sensitive action is recorded here, with who did it and when.
Nome da plataforma => Platform name ¦ Logótipo e identidade visual => Logo and visual identity ¦ Idioma, moeda e fuso horário => Language, currency and time zone ¦ Domínio dos prestadores => Provider domain
Estados do processo logístico => Logistics process stages ¦ Tipos de carga e serviços => Cargo types and services ¦ Modelos e notificações => Templates and notifications ¦ Integrações => Integrations
Numeração automática => Automatic numbering ¦ Funcionalidades por prestador => Features by provider ¦ Português, EUR, Europe/Lisbon => Portuguese, EUR, Europe/Lisbon ¦ Português, STN, Africa/Sao_Tome => Portuguese, STN, Africa/Sao_Tome
E-mail, SMS e notificações ativados => Email, SMS and notifications enabled ¦ Controladas pelo plano => Controlled by the plan ¦ Configuração individual => Individual setup ¦ Chat da equipa => Team chat
Prazo médio => Average time ¦ Ninguém precisa de ajuda agora => Nobody needs help right now ¦ Quando um cliente ou prestador pedir apoio, o pedido aparece aqui com a conversa toda. => When a customer or provider asks for support, the request appears here with the whole conversation.
Nenhuma empresa suspensa => No suspended companies ¦ Quando suspender um prestador, ele fica aqui até o voltar a ativar. => When you suspend a provider, it stays here until you reactivate it.
A regra mais específica ganha: prestador, modalidade e rota. Em empate, a promocional e depois a de maior prioridade. «Incluída»: retida ao preço do prestador. «À parte»: o cliente vê uma taxa de serviço. => The most specific rule wins: provider, mode and route. On a tie, the promotional one, then the highest priority. «Included»: withheld from the provider's price. «Separate»: the customer sees a service fee.
Centro de controlo comercial e tarifário. Os prestadores publicam as suas tarifas sem esperar pela Elolog; aqui define as regras gerais e as comissões, e pode suspender o que não estiver correto. => Commercial and tariff control centre. Providers publish their tariffs without waiting for Elolog; here you set the general rules and commissions, and can suspend anything that is not correct.
Centro de controlo comercial e tarifário. Os prestadores publicam as suas tarifas sem esperar pela Elolog; aqui define as regras gerais e as comissões, e pode suspender o que não estiver correto. Na demonstração, os dados são exemplos só de leitura. => Commercial and tariff control centre. Providers publish their tariffs without waiting for Elolog; here you set the general rules and commissions, and can suspend anything that is not correct. In the demo, the data are read-only examples.
Centro de controlo comercial e tarifário da sua empresa. => Your company's commercial and tariff control centre.
Quando uma transportadora pedir para entrar na Elolog, o pedido aparece aqui com os documentos para rever. Também pode criar um prestador em «Prestadores ativos». => When a carrier asks to join Elolog, the request appears here with the documents to review. You can also create a provider in «Active providers».`;
window.ELOLOG_EN=String(window.ELOLOG_EN||"")+" ¦ "+EN.replace(/\n/g," ¦ ");
const ETAPA={Aprovação:"Approval",Recolha:"Pickup",Armazém:"Warehouse",Expedição:"Dispatch","Em trânsito":"In transit","No destino":"At destination",Disponível:"Available",Agendamento:"Scheduling"};
const s=(n,a,b)=>n==="1"?a:b;
window.ELOLOG_EN_R=(window.ELOLOG_EN_R||[]).concat([
  [/^Demonstração, (\d\d:\d\d)$/,"Demo, $1"],[/^viagem (\S+)$/,"voyage $1"],[/^Chega a (.+)$/,"Arrives $1"],[/^Chegou a (.+)$/,"Arrived $1"],[/^(\d+) pendentes?$/,"$1 pending"],[/^(\d+) abertos?$/,"$1 open"],[/^(\d+) subscriç(?:ão|ões) ativas?$/,(m,n)=>`${n} active ${s(n,"subscription","subscriptions")}`],[/^(\d+) assuntos? esperam? por uma decisão sua\.$/,(m,n)=>`${n} ${s(n,"matter awaits","matters await")} your decision.`],
  [/^([\d,]+) % das encomendas foram levantadas dentro do prazo nos últimos 30 dias\.$/,"$1% of orders were collected on time in the last 30 days."],
  [/^(\d+) prestador(?:es)? trabalham? hoje com a Elolog\.$/,(m,n)=>`${n} ${s(n,"provider works","providers work")} with Elolog today.`],
  [/^(\d+) encomendas?, (.+)$/,(m,n,r)=>`${n} ${s(n,"order","orders")}, ${r.replace(/^estornos /,"reversals ")}`],[/^(\d+) encomendas?$/,(m,n)=>`${n} ${s(n,"order","orders")}`],
  [/^(\d+)% da viagem$/,"$1% of the voyage"],[/^(\d+) subscriç(?:ão|ões) ativas?$/,(m,n)=>`${n} active ${s(n,"subscription","subscriptions")}`],
  [/^(\d+) prestador(?:es)? já pag(?:ou|aram) e esperam? a sua confirmação$/,(m,n)=>`${n} ${s(n,"provider has","providers have")} paid and ${s(n,"is","are")} waiting for your confirmation`],
  [/^(\d+) empresas? esperam? resposta há mais de (\d+) dias$/,(m,n,d)=>`${n} ${s(n,"company has","companies have")} been waiting for a reply for more than ${d} days`],
  [/^(Aprovação|Recolha|Armazém|Expedição|Em trânsito|No destino|Disponível|Agendamento): (\d+)$/,(m,e,n)=>`${ETAPA[e]}: ${n}`],[/^Frase (\d+) de (\d+)$/,"Sentence $1 of $2"],[/^(.+): (\d+) em curso, abrir operações$/,(m,e,n)=>`${ETAPA[e]||e}: ${n} in progress, open operations`],[/^(.+): (\d+), abrir o quadro$/,(m,e,n)=>`${ETAPA[e]||e}: ${n}, open the board`],
  [/^(\d+) encomendas em (\d+) semanas; a última ainda está a decorrer\.$/,"$1 orders in $2 weeks; the last one is still in progress."],[/^Encomendas por semana: (.+)$/,"Orders per week: $1"],
  [/^(\d+) regras? ativas?$/,(m,n)=>`${n} active ${s(n,"rule","rules")}`],[/^(.+) €\/mês$/,"€$1/month"],[/^(\d+) funcionários?$/,(m,n)=>`${n} staff`],[/^([\d.]+) operações\/mês$/,(m,n)=>`${n.replace(/\./g,",")} operations/month`],
  [/^(\d+) (?:emails?|e-mails?) por ler$/,(m,n)=>`${n} unread ${s(n,"email","emails")}`],[/^(\d+) mensagens? por ler$/,(m,n)=>`${n} unread ${s(n,"message","messages")}`],
  [/^(\d+(?:,\d+)?) % \(incluída no preço\)$/,"$1% (included in the price)"],[/^De sempre a (.+?)(, promocional)?$/,(m,d,p)=>`Always until ${d}${p?", promotional":""}`],
  [/^(.+), Todos os prestadores, Validade: (\d+) meses$/,(m,d,n)=>`${({"Licença de atividade":"Business licence","Seguro de responsabilidade":"Liability insurance","Certidão comercial":"Commercial certificate"})[d]||d}, All providers, Valid for ${n} months`],
  [/^Não foi possível ler (.+): Servidor não configurado\.$/,(m,x)=>`Could not read ${x.replace(/^o conteúdo do site$/,"the site content").replace(/^as classificações$/,"the ratings")}: server not configured.`]]);
})();
