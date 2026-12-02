"""Texto das páginas-guia (pt-PT). Regras: sem preços nem prazos inventados; falar como a Elolog funciona de facto
(intermediação: o transporte é feito por prestadores aprovados; os preços e as saídas são os que eles publicam)."""

SIM = '<a href="simulador.html">simulador</a>'
SAIDAS = '<a href="inicio.html#saidas">próximas saídas</a>'
RAST = '<a href="inicio.html#rastrear">Rastrear carga</a>'

GUIAS = [
 {
  'ficheiro': 'enviar-para-sao-tome.html', 'curto': 'Enviar para São Tomé e Príncipe',
  'titulo': 'Enviar encomendas e carga para São Tomé e Príncipe',
  'h1': 'Enviar para São Tomé e Príncipe, <strong>sem andar de porta em porta.</strong>',
  'descricao': 'Como enviar caixas, bidões, móveis ou mercadoria de Lisboa para São Tomé e Príncipe: comparar prestadores, reservar, pagar e acompanhar o envio online.',
  'intro': 'Diga o que quer enviar e para onde. Os prestadores aprovados pela Elolog respondem com preço e prazo, e acompanha a carga desde a entrega no armazém até ao levantamento em São Tomé.',
  'selos': ['Lisboa → São Tomé', 'Prestadores aprovados', 'Acompanhamento online'],
  'seccoes': [
   {'id': 'como', 'titulo': 'Como funciona, passo a passo', 'icone': 'check', 'html':
    '<ol class="guia-passos">'
    f'<li><strong>Simule.</strong> No {SIM}, indique origem, destino e o peso ou o volume. Vê logo os prestadores com saída disponível, o preço e o prazo.</li>'
    '<li><strong>Escolha e reserve.</strong> Escolha a proposta que lhe convém e indique o remetente, o destinatário e o que vai na carga.</li>'
    '<li><strong>Entregue ou peça recolha.</strong> Leva a carga ao armazém do prestador em Lisboa ou, se o prestador o fizer, pede a recolha na sua morada.</li>'
    f'<li><strong>Acompanhe.</strong> Com o código da encomenda segue cada etapa em {RAST}: receção no armazém, saída do navio, chegada e disponível para levantar.</li>'
    '<li><strong>Levantamento.</strong> O destinatário levanta a carga em São Tomé com a identificação indicada pelo prestador.</li></ol>'},
   {'id': 'o-que-enviar', 'titulo': 'O que pode enviar', 'icone': 'box', 'html':
    '<p>O mais comum: caixas e bidões com bens pessoais e alimentos não perecíveis, eletrodomésticos, móveis, materiais de construção, peças e mercadoria para negócio. Cada prestador indica na proposta o que aceita e como deve ir embalado.</p>'
    '<p>Não são aceites mercadorias proibidas por lei, perigosas sem a documentação e o acondicionamento exigidos, ou de origem ilícita. Em caso de dúvida, pergunte ao prestador antes de entregar a carga.</p>'},
   {'id': 'porque', 'titulo': 'Porquê usar a Elolog', 'icone': 'shield', 'html':
    '<ul><li><strong>Compara num só sítio:</strong> em vez de telefonar a vários transitários, vê as propostas lado a lado.</li>'
    '<li><strong>Prestadores verificados:</strong> só entram na plataforma empresas aprovadas pela Elolog, e os clientes avaliam cada envio.</li>'
    '<li><strong>Tudo registado:</strong> documentos, pagamentos e estado da encomenda ficam na sua Área de Cliente.</li>'
    '<li><strong>Apoio em português:</strong> por email ou WhatsApp, do primeiro contacto ao levantamento.</li></ul>'},
  ],
  'faq': [
   ('Quanto custa enviar uma caixa para São Tomé?', 'Depende do peso ou do volume, do tipo de carga e do prestador. O simulador mostra o preço de cada prestador disponível antes de reservar, sem compromisso.'),
   ('Quanto tempo demora o envio de Lisboa para São Tomé?', 'Depende da data de saída do navio e do prestador. Cada proposta indica o prazo, e as próximas saídas publicadas aparecem na página inicial.'),
   ('Posso pagar em prestações?', 'Quando o prestador aceita pagamento online, pode pagar uma parte na reserva e o resto depois. A carga só segue para o navio quando estiver paga na totalidade.'),
   ('Como acompanho a minha encomenda?', 'Com o código da encomenda, na página Rastrear carga ou na Área de Cliente, onde também recebe avisos a cada etapa.'),
   ('A Elolog é que transporta a carga?', 'Não. A Elolog é a plataforma que liga clientes a prestadores logísticos aprovados. O transporte e a armazenagem são feitos pelo prestador que escolher.'),
  ],
 },
 {
  'ficheiro': 'custo-envio-sao-tome.html', 'curto': 'Quanto custa enviar para STP',
  'titulo': 'Quanto custa enviar carga para São Tomé e Príncipe',
  'h1': 'Quanto custa enviar para São Tomé? <strong>Veja o preço antes de decidir.</strong>',
  'descricao': 'O que conta no preço de um envio de Lisboa para São Tomé e Príncipe: peso, volume, tipo de carga, recolha e armazenagem. Simule e compare prestadores sem compromisso.',
  'intro': 'Não há um preço único: cada prestador tem as suas tarifas. O simulador da Elolog faz as contas com as tarifas reais de cada um e mostra-lhe o total, para comparar sem telefonar a ninguém.',
  'selos': ['Preço antes de reservar', 'Sem compromisso', 'Comparação entre prestadores'],
  'seccoes': [
   {'id': 'o-que-conta', 'titulo': 'O que conta no preço', 'icone': 'file', 'html':
    '<ul><li><strong>Peso ou volume:</strong> no transporte marítimo, o volume (m³) costuma pesar mais do que os quilos. Paga-se o que for maior, conforme as regras do prestador.</li>'
    '<li><strong>Tipo de carga:</strong> caixas, bidões, viaturas, móveis ou mercadoria paletizada têm tarifas diferentes.</li>'
    '<li><strong>Recolha:</strong> se pedir que o prestador vá buscar a carga a casa, a distância entra no preço; levá-la ao armazém sai mais barato.</li>'
    '<li><strong>Armazenagem e manuseamento:</strong> alguns prestadores cobram se a carga ficar muito tempo no armazém antes da saída.</li>'
    '<li><strong>Serviços extra:</strong> embalagem, seguro ou entrega ao domicílio no destino, quando o prestador os oferece.</li></ul>'},
   {'id': 'medir', 'titulo': 'Como calcular o volume', 'icone': 'box', 'html':
    '<p>Meça o comprimento, a largura e a altura em metros e multiplique. Uma caixa de 0,60 × 0,40 × 0,40 m tem 0,096 m³. Se tiver várias caixas, some os volumes. No simulador basta escrever as medidas de cada caixa em centímetros: ele faz a conta por si.</p>'},
   {'id': 'poupar', 'titulo': 'Como pagar menos', 'icone': 'check', 'html':
    '<ul><li>Junte tudo num envio só, em vez de vários pequenos.</li><li>Entregue a carga no armazém, em vez de pedir recolha.</li>'
    f'<li>Entregue antes do fecho de carga da saída que escolher (veja as {SAIDAS}).</li>'
    '<li>Compare: o mesmo volume pode ter preços bem diferentes entre prestadores.</li></ul>'},
  ],
  'faq': [
   ('O preço do simulador é o preço final?', 'É o preço calculado com as tarifas publicadas pelo prestador para os dados indicados. Se a carga entregue for diferente da declarada, o prestador pode acertar o valor antes da saída.'),
   ('Há taxas escondidas?', 'Não. A proposta mostra o total e o que inclui. Se houver taxa de serviço da Elolog, aparece separada no valor.'),
   ('Como posso pagar?', 'Conforme o prestador: por Multibanco ou MB WAY na Área de Cliente, ou diretamente ao prestador. Pode pagar em prestações quando o pagamento online está disponível.'),
   ('Paga-se alfândega em São Tomé?', 'Pode haver direitos e taxas no destino, conforme a carga e as regras de São Tomé e Príncipe. Confirme com o prestador o que está incluído na proposta.'),
  ],
 },
 {
  'ficheiro': 'navios-lisboa-sao-tome.html', 'curto': 'Navios Lisboa → São Tomé',
  'titulo': 'Navios de Lisboa para São Tomé: saídas, fecho de carga e prazos',
  'h1': 'Navios de Lisboa para São Tomé: <strong>quando sai o próximo?</strong>',
  'descricao': 'Próximas saídas de navio de Lisboa para São Tomé e Príncipe, data de fecho de carga e prazos de viagem, publicados pelos prestadores na Elolog.',
  'intro': 'Os prestadores publicam na Elolog as saídas de navio que têm marcadas, com a data de partida e o último dia para entregar a carga. Escolha a saída e reserve o seu lugar.',
  'selos': ['Saídas publicadas', 'Fecho de carga indicado', 'Reserva online'],
  'seccoes': [
   {'id': 'saidas', 'titulo': 'Onde ver as próximas saídas', 'icone': 'ship', 'html':
    f'<p>As {SAIDAS} aparecem na página inicial da Elolog, com o porto de partida, o destino, a data prevista e o fecho de carga. Quando um prestador publica uma nova viagem, ela aparece ali e no simulador.</p>'},
   {'id': 'fecho', 'titulo': 'O que é o fecho de carga', 'icone': 'clipboard', 'html':
    '<p>É o último dia em que o prestador recebe carga para aquela saída. A carga entregue depois segue no navio seguinte. Conte com o tempo de entregar no armazém ou de agendar a recolha antes dessa data.</p>'},
   {'id': 'prazos', 'titulo': 'Quanto tempo demora a viagem', 'icone': 'file', 'html':
    '<p>O prazo depende do navio, das escalas e do prestador, e vem indicado em cada proposta. Ao prazo da viagem soma-se o tempo de descarga e de disponibilização no destino. Na Área de Cliente vê a data prevista de chegada e recebe aviso quando a carga estiver pronta a levantar.</p>'},
  ],
  'faq': [
   ('De quanto em quanto tempo há navios para São Tomé?', 'Depende dos armadores e dos prestadores. As saídas marcadas aparecem na página inicial à medida que são publicadas.'),
   ('Posso reservar lugar num navio que ainda não saiu?', 'Sim. No simulador escolhe a saída, reserva e entrega a carga até ao fecho de carga indicado.'),
   ('E se perder o fecho de carga?', 'A carga segue na saída seguinte do mesmo prestador. Fale com ele pela Área de Cliente para combinar.'),
   ('Consigo seguir o navio?', 'Segue a sua encomenda em cada etapa na página Rastrear carga, com o código da encomenda.'),
  ],
 },
]
