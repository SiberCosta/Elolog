/* Elolog — inglês da área de cliente, prestador e administração (v280, pedido do Siber 10/12: plataforma pronta para uso
   internacional). Carrega ENTRE partilhado/scripts/idioma-en.js e idioma.js, sem mexer nesses ficheiros (ADR-015):
   1) acrescenta ao dicionário as frases dos ecrãs novos (painéis, separadores, entrada, avisos…);
   2) traduz frases com números ou nomes («3 por fazer», «A seguir: Expedição»), que o dicionário não apanha.
   Ao voltar a português, as frases do ponto 2 regressam ao original. */
(function(){"use strict";
const EN=`A aguardar verificação => Awaiting verification ¦ Abrir perfil => Open profile ¦ Acesso rápido => Quick access ¦ Agenda de hoje => Today's schedule
Aguardam resolução => Awaiting resolution ¦ Ainda não chegou nenhuma simulação => No simulations have arrived yet ¦ Ainda não há documentos => No documents yet
Antes de aceitar, confirme que a carga corresponde ao que o cliente declarou. Comece por gerar o ficheiro de análise. => Before accepting, check that the cargo matches what the customer declared. Start by generating the review file.
Armazéns e moradas => Warehouses and addresses ¦ As faturas e os comprovativos das suas encomendas ficam aqui. Também pode enviar os seus. => Your orders' invoices and receipts are kept here. You can also upload your own.
As simulações criadas pelos clientes ficam disponíveis aqui. Reveja os dados, corrija informações quando necessário e transforme a simulação num envio. => Simulations created by customers appear here. Review the details, correct them if needed and turn the simulation into a shipment.
Avançar para propostas => Continue to quotes ¦ Centro de operações => Operations centre ¦ Comunicação => Communication ¦ Configurar preços => Set up prices
Combine o dia com o cliente, vá buscar a carga e registe tudo no terreno: quem foi, em que viatura, fotografias e a assinatura de quem entregou. => Agree the day with the customer, collect the cargo and record everything on site: who went, which vehicle, photos and the signature of whoever handed it over.
Confira a quantidade e o estado ao chegar, diga onde ficou guardada e registe qualquer dano com fotografia. => Check quantity and condition on arrival, say where it was stored and record any damage with a photo.
Confirmar ou ajustar valores antes do envio. => Confirm or adjust amounts before sending. ¦ Cotação => Quote ¦ Criar cotação => Create quote ¦ Criar e atribuir serviço => Create and assign job
Criar envio => Create shipment ¦ Dados de quem envia a carga. => Details of the sender. ¦ Dados de quem recebe a encomenda. => Details of the recipient. ¦ Definir equipa e horário => Set team and hours
Descrição da carga => Cargo description ¦ Devolver para correção => Return for correction ¦ Disponíveis agora => Available now ¦ Distância da recolha => Pickup distance ¦ Elolog: início => Elolog: home
Escolha outro separador para ver os restantes pagamentos. => Choose another tab to see the other payments. ¦ Estado dos recursos => Resource status ¦ Exigem responsável => Need an owner
Faturado no mês => Invoiced this month ¦ Fazer uma simulação => Run a simulation ¦ Ficha do cliente => Customer record ¦ Ficheiro de análise => Review file ¦ Forma de cobrança => Charging method
Fotografias e documentos por pedido => Photos and documents per request ¦ Gestão => Management ¦ Integrações (webhooks) => Integrations (webhooks) ¦ Intervenção prioritária => Priority action
Livro de Reclamações => Complaints Book ¦ Mantenha a previsão de chegada atualizada e registe qualquer atraso: o cliente vê o mesmo que você. => Keep the arrival estimate up to date and record any delay: the customer sees what you see.
Máximo de documentos => Maximum documents ¦ Máximo de fotografias => Maximum photos ¦ Nada agendado para hoje => Nothing scheduled for today ¦ Nada agendado para hoje. => Nothing scheduled for today.
Nada à sua espera. Quando algo precisar de si, aparece aqui. => Nothing waiting for you. When something needs you, it shows up here. ¦ Nenhuma encomenda => No orders ¦ Ninguém ficou sem dono. => Everything has an owner.
Não tem encomendas a caminho. => You have no orders on the way. ¦ Não tem encomendas a caminho. Faça uma simulação e escolha a proposta que lhe serve. => You have no orders on the way. Run a simulation and choose the quote that suits you.
Não tem pagamentos por fazer. => You have no payments due. ¦ O seu perfil será usado como remetente. Preencha os dados essenciais para obter propostas. => Your profile will be used as the sender. Fill in the essentials to get quotes.
Ocorrências abertas => Open incidents ¦ Os serviços que lhe forem atribuídos para hoje aparecem aqui por ordem de hora. => Jobs assigned to you today appear here in time order. ¦ Pagamento => Payment ¦ Pagamento pendente => Payment pending
Passos da simulação => Simulation steps ¦ Pedidos concluídos => Completed requests ¦ Pedidos de apoio => Support requests ¦ Percurso da encomenda => Order journey ¦ Percurso de uma encomenda => Journey of an order
Por atribuir => Unassigned ¦ Por verificar => To check ¦ Preços ativos => Active prices ¦ Prontas para serviço => Ready for service ¦ Próximos serviços => Upcoming jobs
Quando um cliente pedir preço para uma rota sua, o pedido aparece aqui para responder. => When a customer asks for a price on one of your routes, the request appears here for you to answer.
Quantos ficheiros os clientes e a sua equipa podem anexar a cada pedido. Deixe vazio para não ter limite. => How many files customers and your team can attach to each request. Leave empty for no limit.
Receção => Receiving ¦ Receção e localização => Receiving and location ¦ Registe cada carga. O volume é calculado por Comprimento × Largura × Altura. => Record each item. Volume is Length × Width × Height.
Regras de cobrança => Charging rules ¦ Secções desta área => Sections in this area ¦ Segurança e histórico => Security and history ¦ Sem atribuição => Unassigned
Sem viagens em curso. Aparecem aqui quando uma encomenda passa a Expedição. => No voyages under way. They appear here when an order moves to Dispatch. ¦ Serviços ao vivo => Live jobs ¦ Serviços de hoje => Today's jobs ¦ Serviços hoje => Jobs today
Simular encomenda => Simulate order ¦ Simulação => Simulation ¦ Simulação de cotação => Quote simulation ¦ Todos os serviços têm responsável => Every job has an owner ¦ Unidade, volume, peso ou preço fixo. => Unit, volume, weight or fixed price.
Validar e guardar armazéns => Validate and save warehouses ¦ Veja se chegaram novas simulações => See if new simulations have arrived ¦ Ver o meu perfil => View my profile ¦ Ver ocorrências => View incidents
Ver planeamento => View planning ¦ Ver toda a operação => View the whole operation ¦ Válido => Valid ¦ a caminho do destino => on the way to destination ¦ clique numa encomenda para a abrir => click an order to open it
expedição e trânsito => dispatch and transit ¦ nenhuma fora do prazo => none overdue ¦ o percurso e o pagamento de cada uma => the journey and payment of each ¦ Recebido hoje => Received today ¦ Em trânsito => In transit ¦ Atrasadas => Late
Encomendas por etapa => Orders by stage ¦ Viagens => Voyages ¦ Terreno hoje => Field work today ¦ Nova encomenda => New order ¦ Nova simulação => New simulation ¦ Em curso => In progress ¦ Levantadas => Collected ¦ Canceladas => Cancelled
A pagar => To pay ¦ Documentos recentes => Recent documents ¦ Pagar => Pay ¦ Encomenda suspensa => Order suspended ¦ Atualizar dados => Refresh data ¦ A atualizar… => Refreshing… ¦ Outras ações => Other actions
Carregue para ler já os dados mais recentes do servidor. => Click to load the latest data from the server now. ¦ Os dados podem estar desatualizados até voltar a ligação. => Data may be out of date until the connection is back.
Os seus envios, do pedido ao levantamento. => Your shipments, from request to collection. ¦ Levantado => Collected ¦ Proposta => Quote ¦ Esqueceu-se da palavra-passe? => Forgot your password? ¦ ou => or
Antes de aprovar => Before approving ¦ Destinatário indicado => Stated recipient ¦ Agendar entrega => Schedule delivery ¦ Agendar recolha => Schedule pickup ¦ Cada carga aparece aqui assim que a recolha ficar registada. Confira a quantidade e o estado quando chegar. => Each load appears here once its pickup is recorded. Check quantity and condition when it arrives. ¦ Entrega e levantamento => Delivery and collection ¦ Equipa e frota => Team and fleet ¦ Escreva a morada e carregue em «Validar morada». => Type the address and press «Validate address». ¦ Origem, destino, data e recolha. => Origin, destination, date and pickup. ¦ Pagamentos, saldos e comprovativos. => Payments, balances and receipts. ¦ em falta => missing ¦ Validar morada => Validate address ¦ Recolhas e entregas => Pickups and deliveries ¦ recolhas e entregas => pickups and deliveries ¦ Clientes e apoio => Customers and support ¦ Equipa => Team ¦ Estimativa => Estimate ¦ A chegar => Arriving ¦ Recomendação => Recommendation ¦ Prazo => Lead time ¦ Fiabilidade => Reliability ¦ Ordenar propostas => Sort quotes ¦ No armazém => In the warehouse ¦ Com ocorrência => With incident ¦ Confirmar receção => Confirm receipt ¦ Ver receção => View receipt ¦ Abrir ficha => Open record ¦ Abrir registo => Open record ¦ Volumes => Packages ¦ Peso => Weight ¦ Receção => Receipt ¦ Filtrar => Filter ¦ Ações => Actions ¦ Nenhuma carga a caminho. Aparece aqui quando a recolha fica registada. => No cargo on the way. It appears here once the pickup is recorded. ¦ Ainda não há cargas no armazém. => No cargo in the warehouse yet. ¦ Sem ocorrências na receção. => No incidents at receipt. ¦ Programar recolhas => Schedule pickups ¦ Precisa de ajuda com uma encomenda, pagamento ou simulação? Envie a sua questão e a nossa equipa poderá acompanhar o pedido. => Need help with an order, payment or simulation? Send us your question and our team will follow it up.`;
window.ELOLOG_EN=String(window.ELOLOG_EN||"")+" ¦ "+EN.replace(/\n/g," ¦ ");

/* frases com partes variáveis */
const ETAPA={Aprovação:"Approval",Agendamento:"Scheduling",Recolha:"Pickup",Pagamento:"Payment",Armazenamento:"Storage",Armazém:"Warehouse",Expedição:"Dispatch","Em trânsito":"In transit",Destino:"Destination",Disponível:"Available",Levantado:"Collected"};
const R=[[/^(\S+) por fazer$/,"$1 to do"],[/^(\S+) em execução$/,"$1 in progress"],[/^(\S+) por resolver$/,"$1 open"],[/^(.+) por receber$/,"$1 to collect"],[/^(\S+) pagamentos?$/,"$1 payment(s)"],
  [/^A seguir: (.+)$/,(m,e)=>"Next: "+(ETAPA[e]||e)],[/^Concluídos \((\d+)\)$/,"Completed ($1)"],[/^Todos \((\d+)\)$/,"All ($1)"],[/^Todas \((\d+)\)$/,"All ($1)"],[/^Cliente: (.+)$/,"Customer: $1"],[/^NIF: (.+), Sem contacto$/,"VAT no.: $1, No contact"],
  [/^Simulação: (.+), Proposta aceite: A confirmar$/,"Simulation: $1, Accepted quote: to be confirmed"],[/^Atualizado às (.+)$/,"Updated at $1"],[/^Sem ligação · dados de (.+)$/,"Offline · data from $1"],[/^Sem ligação$/,"Offline"],
  [/^(.+)\. Priorize atrasos, distribua serviços e acompanhe a execução\.$/,"$1. Prioritise delays, assign jobs and follow progress."]];
R.push(...(window.ELOLOG_EN_R||[]));/* v290: frases com números da administração (administracao/idioma-admin.js) */
/* frase do dia da receção no armazém (rececao-armazem.js): traduz frase a frase */
const DIA=[[/^Chegam? hoje (\d+) encomendas?\.$/,(m,n)=>`${n} order${n==="1"?"":"s"} arriving today.`],[/^Mais (\d+) a caminho do armazém\.$/,"$1 more on the way to the warehouse."],
  [/^(\d+) encomendas? a caminho do armazém\.$/,(m,n)=>`${n} order${n==="1"?"":"s"} on the way to the warehouse.`],[/^Nada a caminho do armazém\.$/,"Nothing on the way to the warehouse."],
  [/^Já est(á|ão) (\d+) no armazém\.$/,(m,x,n)=>`${n} already in the warehouse.`],[/^O armazém está vazio\.$/,"The warehouse is empty."]];
R.push([/^(?:Chegam? hoje|Mais \d+ a caminho|\d+ encomendas? a caminho|Nada a caminho|Já est|O armazém está vazio).*\.$/,m=>{const f=m.split(/(?<=\.) /);const o=f.map(x=>{for(const[re,rp]of DIA)if(re.test(x))return x.replace(re,rp);return null});return o.every(Boolean)?o.join(" "):m}]);
const orig=new WeakMap,en=()=>document.documentElement.lang==="en";
function tr(n){const v=n.nodeValue,t=v.trim();if(!t||t.length>200)return;for(const[re,rep]of R){if(re.test(t)){const o=t.replace(re,rep);if(o!==t){orig.set(n,v);n.nodeValue=v.replace(t,o)}return}}
  /* texto do HTML partido em várias linhas: o dicionário só o encontra com espaços simples */
  if(/\s\s/.test(t)&&window.elologIdioma){const o=elologIdioma.tr(t.replace(/\s+/g," "));if(o){orig.set(n,v);n.nodeValue=v.replace(t,o)}}}
/* v290: rótulos com números em aria-label e title (ex.: «Frase 1 de 4», «Aprovação: 9») */
const origA=new Map;function trA(e){["aria-label","title"].forEach(a=>{const v=e.getAttribute(a),t=v&&v.trim();if(!t||t.length>200)return;
  for(const[re,rep]of R){if(re.test(t)){const o=t.replace(re,rep);if(o!==t){if(!origA.has(e))origA.set(e,{});origA.get(e)[a]=v;e.setAttribute(a,o)}return}}})}
function passar(r){if(!en())return;if(r.querySelectorAll){if(r.matches?.("[aria-label],[title]"))trA(r);r.querySelectorAll("[aria-label],[title]").forEach(trA)}const w=document.createTreeWalker(r,NodeFilter.SHOW_TEXT);let n;while(n=w.nextNode()){const p=n.parentElement;if(p&&!/^(SCRIPT|STYLE|TEXTAREA)$/.test(p.tagName)&&!p.closest('[translate="no"]'))tr(n)}}
function repor(){origA.forEach((o,e)=>{for(const a in o)e.setAttribute(a,o[a])});origA.clear();const w=document.createTreeWalker(document.body,NodeFilter.SHOW_TEXT);let n;while(n=w.nextNode()){const o=orig.get(n);if(o!==undefined){n.nodeValue=o;orig.delete(n)}}}
function iniciar(){let fila=new Set,raf=0;
  new MutationObserver(ms=>{if(!en())return;ms.forEach(m=>fila.add(m.type==="characterData"?m.target.parentNode||m.target:m.target));
    if(!raf)raf=requestAnimationFrame(()=>{raf=0;const l=[...fila];fila=new Set;l.forEach(x=>x&&x.isConnected&&passar(x))})})
  .observe(document.body,{childList:true,subtree:true,characterData:true});
  new MutationObserver(()=>en()?passar(document.body):repor()).observe(document.documentElement,{attributes:true,attributeFilter:["lang"]});
  setTimeout(()=>passar(document.body),400)}
document.readyState==="loading"?document.addEventListener("DOMContentLoaded",iniciar):iniciar();
})();
