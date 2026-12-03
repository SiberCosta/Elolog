# Auditoria integral Elolog — registo persistente

Este ficheiro guarda o progresso da auditoria integral (website, plataforma, perfis, fluxos, segurança, mobile e PWA).
Cada fase continua a partir do ponto anterior. Não se marca como testado o que não foi testado.

## Fase 1 — 25/11/2026 (v176)

### Método

- **Plataforma:** corrida automática com Playwright (Chrome), em modo de demonstração (dados locais, sem servidor) e com os 4 perfis: administração, prestador (administrador da empresa), cliente e operador de terreno. Larguras de 1280, 820 e 390 px.
- **Inventário:** todas as entradas de menu, incluindo submenus abertos. Para cada ecrã registou-se:
  - botões, ligações, campos, formulários e tabelas;
  - elementos sem nome acessível e campos sem rótulo;
  - alvos de toque pequenos;
  - deslocamento horizontal e erros de JavaScript e de consola.
- **Interações:** cada botão visível de cada ecrã foi clicado, com verificação de reação: mudança no ecrã, janela, transferência, janela de ficheiro, nova página ou diálogo. Ações sensíveis (apagar, suspender, pagar, sair…) não foram clicadas. Os casos «sem efeito» foram revistos um a um.
- **Permissões no ecrã:** tentou-se abrir cada página de outro perfil, chamando `showPage`, `showProviderPage` e `showAdminPage`.
- **Servidor (Supabase, produção, só leitura ou com rollback):**
  - avisos de segurança;
  - leitura de todas as tabelas como visitante anónimo e como cliente;
  - bloqueios e verificação de estado nas funções críticas;
  - transições de estado das encomendas.
- **Site público:** 8 páginas a 3 larguras, com metadados, títulos, `h1`, robots, ligações internas, acessibilidade básica e erros.
- **Emails:** registos de envio, fila de emails e registos DNS (ver v175).

### Inventário de ecrãs

59 ecrãs (`section.page`) no documento da aplicação, mais 8 páginas públicas.

| Perfil | Ecrãs a que chega pelo menu ou por ações | Ecrãs com interações testadas |
|---|---|---|
| Administração | 21 `admin*` + painel + modo suporte (ecrãs do prestador em leitura) | 25 |
| Prestador | 35 | 29 |
| Cliente | 9: início, simulação, encomendas, propostas, pagamentos, documentos, apoio, perfil, rastreio | 8 |
| Operador de terreno | 1 no menu (`providerFieldTeam`) + ligações internas | 9 |
| Site público | inicio, simulador, legal, seguimento, validar, index, 404, entrada na app | 8 |

Os mapas «menu → ecrã» de cada perfil estão em `ferramentas/auditoria-integral/alcance.json`.

### Matriz de cobertura (interações)

| Perfil | Pares ecrã/botão | Funciona | Sem efeito (justificado) | Não testado |
|---|---|---|---|---|
| Cliente | 34 | 28 | 0 | 6 (pagar, eliminar conta, dependem de contexto) |
| Operador de terreno | 52 | 47 | 0 | 5 (fotografia e envio sem serviço aberto) |
| Prestador | 170 | 132 | 5 | 33 (ações sensíveis ou que precisam de uma encomenda/tab aberta) |
| Administração | 97 | 86 | 2 | 9 |
| **Total** | **353** | **293 (83 %)** | **7 (2 %)** | **53 (15 %)** |

Notas sobre a matriz:
- Os 8 filtros de etapa do «Quadro de encomendas» e o «Guardar» da ficha de cliente foram confirmados à mão; contam em «Funciona».
- «Sem efeito (justificado)»: filtros que já estavam ativos («Todas», «Pendentes», «Hoje», «Visão geral»).
- **Botões decorativos ou sem ação encontrados: 0.**

### Outros resultados

- **Mobile, tablet e desktop:** 0 ecrãs com deslocamento horizontal e 0 erros de JavaScript, nos 4 perfis e nas 3 larguras. Regressão no fim: 363 aberturas de ecrã, sem erros.
- **Acessibilidade básica:** 0 botões ou ligações sem nome acessível e 0 campos sem rótulo nos ecrãs dos 4 perfis. Os 2 casos do site público eram falsos positivos (usam `aria-labelledby` e `alt` na imagem).
  - Alvos de toque: no centro de comando havia 20 controlos entre 24 e 30 px (períodos, ordenação, ligações). Cumprem o mínimo do WCAG 2.2 (24 px), mas foram aumentados no telemóvel.
- **Site público:** cada página tem 1 `h1`, descrição e canónico. As páginas privadas, de seguimento e de validação têm `noindex`. Ligações internas partidas: 0.
- **PWA:**
  - manifesto válido: nome, ícones 192/512 e *maskable*, `start_url`, `scope`, `standalone`;
  - *service worker* com cache versionada (v223) e página offline.
  - Instalação, offline real e ecrã de abertura **não testados** em aparelho.

### Segurança (servidor)

| Verificação | Resultado |
|---|---|
| Leitura de tabelas como visitante anónimo | 0 tabelas com dados |
| Leitura como cliente (conta real, em rollback) | Só os seus dados: cliente, encomendas, propostas, simulações, notificações; mais planos e viagens publicadas, que são públicos |
| Funções críticas (`aceitar_proposta`, `aceitar_simulacao`, `avancar_encomenda`) | Bloqueiam a linha (`for update`) e verificam o estado: um duplo clique não duplica nem salta estados |
| `admin_registar_pedido` | Não é idempotente, mas o botão do assistente fica desativado durante o envio (`producao-1.js`) |
| `validar_empresa` (anónimo) | Bloqueio de 15 min após 5 falhas por empresa |
| Avisos do Supabase | 31 tabelas sem política (de propósito: só o servidor lhes acede); funções `SECURITY DEFINER` expostas, todas com verificação interna, e as anónimas são públicas por desenho (rastreio, site, 1.º passo do prestador); proteção contra palavras-passe divulgadas **desligada** |

### Problemas

| ID | Prioridade | Ecrã / perfil | Problema | Estado |
|---|---|---|---|---|
| A-01 | P1 | Todos | Qualquer perfil abria ecrãs de outro perfil ao chamar `showPage('adminSettings')`, `showProviderPage('providerFinanceiro')`, etc. Os dados continuavam protegidos pelo servidor, mas o ecrã abria | **Corrigido**: `app/comum/guarda-paginas.js`. Cliente: 57 → 9 ecrãs; terreno sem finanças, definições, segurança, funcionários, subscrição, relatórios nem integrações |
| A-02 | P1 | Entrada da empresa | 1.º código de entrada só era enviado depois de tocar num botão | Corrigido em v175 |
| A-03 | P2 | Registo de cliente | Sem forma de pedir outro email de confirmação | Corrigido em v175 |
| A-04 | P2 | Supabase Auth | Proteção contra palavras-passe divulgadas desligada (só existe no plano Pro) | **Corrigido na plataforma (v177)**: `app/comum/senha-segura.js` verifica no aparelho (Have I Been Pwned, k-anonimato) ao criar ou mudar palavras-passe: registo de cliente e prestador, primeiro acesso, recuperação, funcionários. O início de sessão não é verificado. Quando passar ao plano Pro, ligar também no painel |
| A-05 | P2 | Fluxo de encomenda | Uma recolha falhada não podia voltar a «Agendamento» (só cancelar) | **Corrigido (v177, migração 00208)**: «Reagendar a recolha» para administrador da empresa e operador, com motivo obrigatório (o cliente recebe-o); os serviços de recolha abertos no terreno ficam cancelados. Teste 38 |
| A-06 | P2 | Operador de terreno | Podia abrir ecrãs operacionais do prestador fora do seu menu | **Corrigido (v177)**: só abre os serviços de terreno, «Ao vivo» e o registo de encomenda no terreno (privilégio mínimo); o resto volta aos serviços com aviso |
| A-07 | P3 | Centro de comando (telemóvel) | Controlos de 24–30 px | **Corrigido**: 36–40 px abaixo de 900 px |
| A-08 | P3 | Ficha do cliente (prestador) | Sem cliente escolhido, «Guardar» só avisava com uma janela do navegador | **Corrigido (v178)**: campo e «Guardar» desativados até escolher um cliente, com indicação; aviso da plataforma em vez de `alert` |
| A-09 | P3 | Início (cliente) | «Pesquisar» com o campo vazio | Revisto: já mostrava «Indique o código da encomenda para pesquisar.» (leitura por leitor de ecrã); **melhorado (v178)**: o cursor volta ao campo |
| A-11 | P1 | PWA (todos) | O *service worker* guardava na cache do aparelho as respostas do servidor (dados pessoais lidos com sessão), que lá ficavam depois de sair | **Corrigido (v177)**: só se guardam ficheiros do próprio site; a cache antiga é apagada ao atualizar (v224) |
| A-12 | P3 | Fluxo de encomenda | `destino → entregue` estava na tabela de transições mas era sempre recusado (é obrigatório passar por «Disponível») | **Corrigido (00208)**: sai da tabela e da lista de passos |
| A-13 | P2 | Todos os botões | `componentes.js` marcava `aria-disabled="true"` num botão desativado quando aparecia no ecrã, mas não o retirava quando o botão era ativado depois; o clique ficava bloqueado | **Corrigido (v178)**: acompanha as mudanças de `disabled`. Encontrado ao corrigir A-08; na varredura dos ecrãs não havia outros casos |
| A-10 | P3 | `validar_empresa` | 5 tentativas erradas bloqueiam a empresa 15 min; um terceiro pode provocar esse bloqueio | Aceite: é a contrapartida da proteção contra força bruta |

### Não testado nesta fase (próximas fases)

- Fluxos completos com o servidor real e dados de teste: simulação → proposta → aprovação → recolha → pagamento → armazém → expedição → entrega. Não se criam dados fictícios em produção, por isso é preciso um projeto de testes (*branch* Supabase) ou contas de teste autorizadas.
- Pagamentos reais, carregamento de ficheiros reais e transferências de PDF com o servidor.
- Ações sensíveis (apagar, suspender, recusar, pagar): verificadas só pela presença de confirmação, não executadas.
- Ecrãs que dependem de uma encomenda ou tab aberta (53 pares ecrã/botão).
- PWA em aparelho (instalação, offline, atualização), teclado do telemóvel e leitor de ecrã.
- Contraste de cores (precisa de axe-core, que não está instalado neste ambiente).

### Cobertura real desta fase

- Ecrãs inventariados: 59 de 59 da aplicação e 8 de 8 públicos.
- Pares ecrã/botão: 300 de 353 testados (85 %); 53 por testar.
- Problemas encontrados: 13. Corrigidos: 12 (A-01 a A-09, A-11 a A-13). Aceite: 1 (A-10). Pendentes da fase 1: 0.

## Fase 2 — 25/11/2026 (v179): fluxo completo com o servidor real

### Método

O fluxo de ponta a ponta correu na base real **dentro de uma única transação desfeita no fim**: nada fica gravado e não há dados fictícios em produção. Ver o teste 39 (`servidor/supabase/testes/39_fluxo_completo.sql`).
- Atores reais: um cliente e o operador, o armazém e o operador de terreno da empresa aprovada.
- As sessões de empresa existem só dentro da transação.

### Resultado (22 passos)

| # | Passo | Resultado |
|---|---|---|
| 1 | Cliente cria e envia simulação | OK, preço calculado pelas tarifas (1 900 €) |
| 2 | Reenviar a mesma simulação | Recusado (correto) |
| 3 | Prestador aceita | OK, encomenda criada em «Aprovação» |
| 4 | Aceitar outra vez (duplo clique) | Recusado (correto) |
| 5–6 | Aprovação → agendamento → recolha | OK |
| 7 | Saltar recolha → expedição | Recusado (correto) |
| 8 | Armazém sem receção registada | Recusado (correto) |
| 9–11 | Receção registada pelo armazém (2 volumes, conferida) → armazenamento → expedição | OK |
| 12 | Em trânsito sem navio | Recusado (correto) |
| 13–14 | Navio indicado → em trânsito → destino (cria tarefa no destino) | OK |
| 15 | Disponível sem processar o destino | Recusado (correto) |
| 16 | Destino processado → disponível | OK |
| 17 | Entregar sem confirmar o levantamento | Recusado (correto) |
| 18 | Confirmar o levantamento só com identificação | Recusado: exige o comprovativo assinado (regra correta; o carregamento de ficheiros não é possível num teste SQL) |
| 19 | Cancelar depois de «Disponível» | Recusado (correto) |
| 20 | Cliente vê a encomenda | OK: 11 passos de histórico e 9 notificações |
| 21 | Cliente avalia antes da entrega | Recusado (correto: só depois de entregue) |
| 22 | Rastreio público pelo código | OK |

Os passos 1 a 18 e o reagendamento (teste 38) confirmam que o servidor impõe a ordem das etapas, os documentos e as confirmações de cada uma.

### Problema encontrado

| ID | Prioridade | Problema | Estado |
|---|---|---|---|
| A-14 | **P1** | Pedido de cotação ou preço acima do calculado criava a encomenda sem o cliente concordar; o cliente não tinha onde aceitar ou recusar propostas | **Corrigido (v179–v180, migração 00209 aplicada com autorização)**. Teste em rollback: abaixo do calculado → encomenda direta; acima → proposta de 7 dias e notificação; o cliente recusa → o prestador é avisado e propõe outro preço; o cliente aceita → encomenda ao preço aceite |

### Regras aprovadas e aplicadas (v180, migração 00210)

- **Pagar antes de expedir:** para passar a «Expedição», os pagamentos confirmados têm de cobrir o preço total. Só o administrador da empresa pode expedir sem pagamento, indicando o motivo (fica no histórico e na auditoria). Na ficha da encomenda, o botão passa a «Expedir sem pagamento total (indique o motivo)».
- **Aviso ao prestador:** quando o cliente aceita uma proposta de preço, o prestador recebe a notificação «O cliente aceitou o preço: nova encomenda …».
- Teste 40 em rollback, na base real:
  - sem pagamento → recusado, com «pago 0,00 de 2 200,00 EUR»;
  - metade paga → recusado;
  - tudo pago → avança para expedição;
  - o aviso ao prestador e a notificação ao cliente saem.
- 00211: os valores nas mensagens do servidor passam ao formato português («2 200,00», não «2,200.00»).

### Observações de regra de negócio (antes de v180)

- O pagamento não é exigido para avançar etapas (só nas encomendas criadas no terreno, antes do armazém). Se a Elolog quiser «pagar antes de expedir», é uma regra a acrescentar em `encomenda_falta`.
- `aceitar_proposta` não avisa o prestador. A encomenda aparece em «Aprovar pedidos», mas sem notificação.

### Pagamento em prestações (v181, migração 00212 — aplicada em 2026-11-25 com autorização)

- O cliente, ao pagar online (Multibanco ou MB WAY), escolhe «Tudo» ou «Em prestações» e indica o valor desta prestação.
- Mínimo por prestação: 25 % do total ou 10 € (o maior); a última prestação é sempre o que falta. O servidor valida (não confia no navegador).
- Cada pagamento online fica com tipo `prestacao` (se não salda) ou `total` (se salda). Avisos ao cliente e à empresa dizem quanto falta.
- Mantém-se a regra de 00210: só expede com tudo pago.
- O prestador já registava recebimentos parciais à mão («Registar recebimento» aceita valor menor e grava `prestacao`).
- Testes:
  - teste 41 em rollback na base real, com a migração dentro da transação: 9/9 (mínimo, recusa abaixo/acima, prestação, expedição bloqueada, resto, já paga, estranho sem acesso);
  - função `pagamentos`: 23/23 (inclui 4 novos de prestação);
  - Playwright com servidor simulado a 1280 e 390 px: escolha, recusa de 20 € (mínimo 50 €), envio de `valor: 60`, referência mostrada, sem erros nem overflow.
- Aplicado: 00212 na base e função `pagamentos` versão 27. Depois de aplicar:
  - teste 41 repetido: 9/9;
  - a função responde 401 «Inicie sessão para pagar» sem sessão, ou seja, arranca bem.
- Erro antigo corrigido na mesma publicação: a função recusava códigos com «_» (ELO_…), por isso nenhum pagamento online de encomendas reais podia ser pedido. Passa a aceitar «_»; teste novo na função (24/24).

## Fase 1b — 25/11/2026 (v182): pares por testar e contraste

- **Pares por testar:** repetiram-se os 100 pares ecrã/botão que tinham ficado por testar, desta vez procurando o botão pelo texto e, nas ações sensíveis, confirmando que aparece uma confirmação (que é depois cancelada). Corre em modo demonstração, sem servidor.
  - 56 funcionam;
  - 8 pedem confirmação, como devem;
  - 3 abrem o ecrã de pagamentos (correto);
  - 25 não existem no estado de demonstração (dependem de dados ou de outro perfil; o terreno não tem acesso a Pagamentos nem a Perfil, o que é correto);
  - 4 são frases de um carrossel que só se pode clicar quando estão à vista.
- Problemas encontrados e corrigidos (v182):
  - A-15 (P2): «Anular» manifesto de carga anulava logo, sem confirmação, e mexia nas encomendas associadas. Agora pede confirmação.
  - A-16 (P3): «Limpar formulário» na simulação do prestador apagava o que estava preenchido sem perguntar. Agora pergunta quando há dados.
  - Teste Playwright: cancelar mantém o manifesto e os dados; confirmar anula e limpa; sem erros.
- Aceite: em modo demonstração, «Suspender» prestador atua sem perguntar; com sessão real pede motivo (o caminho de produção está certo).
- **Contraste (WCAG 2.1 AA, script próprio, sem axe-core):**
  - aplicação: 1 308 textos verificados nos ecrãs dos 4 perfis, 0 abaixo do mínimo;
  - site público: os avisos no menu, no herói e no rodapé eram falsos (texto branco sobre fotografia ou fundo escuro, confirmado por imagem);
  - 1 caso real corrigido: «Propostas personalizadas» no simulador (4,14:1 → 5,18:1).

## Ecrã «Site público» da administração — 25/11/2026 (v184)

Testado com servidor simulado (nada chega à base real), a 1280 e a 390 px. Foram vistas as 4 opções (Saídas e calendário, Prestadores, Novidades e avisos, Automatização) e as ações de cada uma.

| ID | Prioridade | Problema | Estado |
|---|---|---|---|
| A-17 | P2 | O menu ficava com duas opções marcadas: ao mudar de aba dentro do ecrã, a opção antiga continuava marcada como «página atual» | Corrigido: só a aba aberta fica marcada |
| A-18 | P2 | Era possível publicar um aviso com «até» antes de «Mostrar de» (nunca aparecia) | Corrigido: recusado com aviso |
| A-19 | P2 | Não se podia corrigir uma novidade ou aviso já publicado: era preciso apagar e publicar de novo | Corrigido: botão «Editar» preenche o formulário; «Guardar alterações» atualiza; «Cancelar edição» |
| A-20 | P3 | «Para quem» podia ser escolhido num anúncio só para o site, onde não tem efeito | Corrigido: só fica ativo quando o anúncio aparece na plataforma |
| A-21 | P3 | Plurais errados no resumo («1 saídas previstas», «1 novidades») | Corrigido |
| A-22 | P3 | Caixas «No site», «Ativo» e texto de destaque sem nome para leitores de ecrã (todas diziam só «No site») | Corrigido: cada uma diz a que saída, prestador ou publicação se refere |
| A-23 | P3 | O conteúdo começava colado às abas | Corrigido: espaço de 16 px |

Verificado depois das correções:
- só uma opção marcada no menu em cada aba;
- ocultar uma saída grava a lista certa;
- datas trocadas não gravam;
- editar grava só a publicação certa (update com o id);
- apagar pede confirmação;
- sem erros nem conteúdo fora do ecrã;
- varrimento geral dos 4 perfis sem erros.

## Cartões, botões e efeitos inspirados no React Bits — 26/11/2026 (v185)

### React Bits: análise
- Biblioteca de componentes **React** (React 19). Muitos componentes dependem de gsap, motion, ogl ou three.
- Licença MIT + Commons Clause: pode usar-se e alterar-se dentro de um produto; não se podem vender nem redistribuir os componentes ou as ferramentas.
- A Elolog é um site estático em JavaScript simples, sem React nem passo de compilação. Integrar os componentes obrigaria a trazer React e bibliotecas de animação para dentro de um PWA que hoje não as usa. Por isso **não se instalou nenhuma dependência**.
- Os padrões escolhidos foram escritos de raiz em JavaScript e CSS simples (sem código copiado).

| Componente | Decisão | Porquê |
|---|---|---|
| CountUp | **Usado** (painéis) | Os números dos indicadores contam até ao valor em 0,6 s quando aparecem ou mudam; não voltam a animar a cada atualização automática de 30 s |
| FadeContent / AnimatedContent | **Usado** (painéis) | Os blocos entram com um deslize curto só na primeira vez; o site já tinha revelação ao rolar (mantida) |
| Spotlight Card | **Usado** (site) | Já existia nos cartões de serviço; foi alargado aos cartões que o conteúdo do site acrescenta (saídas, prestadores, novidades). Ficou um só mecanismo; o duplicado foi retirado |
| SplitText | Mantido como estava | O título do herói já se revela palavra a palavra, sem bibliotecas e com «reduzir movimento» |
| Tilted Card | **Retirado** | A inclinação 3D automática nos cartões de serviço distraía num produto profissional; ficou só a subida ligeira |
| Aurora, DotGrid | Rejeitados | Fundos em WebGL ou com gsap por cima de uma fotografia: custo de GPU e bateria sem ganho de compreensão |
| Magnet | Rejeitado | Botões que fogem do cursor prejudicam a precisão do clique |
| RotatingText, ScrollReveal | Rejeitados | Texto que muda ou se desfoca ao ler prejudica a leitura e a acessibilidade |

Tabelas, encomendas, financeiro, formulários, armazém, operações, documentos e aprovações ficaram sem efeitos.

### Menos cartões e botões no sítio certo

Altura dos painéis, contada em ecrãs com 800 px de altura:

| Painel | Antes | Depois |
|---|---|---|
| Cliente, computador | 1,9 | 1,4 |
| Cliente, telemóvel | 2,5 | 2,1 |
| Prestador, computador | 2,2 | 1,7 |
| Prestador, telemóvel | 3,6 | 2,9 |
| Administração, computador | 2,6 | 2,4 |
| Administração, telemóvel | 4,4 | 3,9 |

O que mudou:
- **«Próximo passo» (cliente e prestador):**
  - o texto e o botão principal ficam à esquerda e a simulação rápida à direita (antes ficava por baixo, com metade do cartão vazia);
  - no telemóvel, origem e destino ficam lado a lado.
- **Blocos repetidos fora do painel por omissão** (continuam disponíveis em Personalizar):
  - cliente: «Pagamentos pendentes», que repetia «Por pagar» e o «Próximo passo»;
  - prestador (administrador): «Alertas» e «Pagamentos por receber», que repetiam «Precisa da sua ação» e o indicador «Por receber».
- **Ações rápidas:** no máximo 4. As tabelas de recentes mostram 5 linhas.
- **Administração:**
  - os navios ficam em 3 colunas no computador e numa fila deslizante no telemóvel (antes eram 3 cartões empilhados);
  - as etapas da cadeia logística ficam 3 por linha no telemóvel.
- **Indicadores:**
  - o selo repetido «1» saía do sítio no telemóvel e foi escondido;
  - os rótulos deixam de partir a palavra a meio («Encomen-das»).
- Os números dos indicadores têm largura fixa por algarismo, para não tremerem.

### Testes
- **Contagem:** nos 120 ms iniciais mostra «544» a caminho de «1 250» e termina em «1 250». Com «reduzir movimento» mostra logo o valor final, sem entrada dos blocos.
- **Site:** a luz segue o rato no cartão de serviço, sem inclinação.
- **Painéis:** computador (1280 px) e telemóvel (390 px) dos 4 perfis; varrimento geral sem erros nem conteúdo fora do ecrã.
- **Contraste:** nenhum caso novo. O aviso em «Ver todas as operações» é falso, porque o sublinhado é um gradiente da mesma cor.
- **Erro encontrado e corrigido antes de publicar:** a primeira versão da grelha do «Próximo passo» perdia para uma regra mais específica e deixava o título numa coluna de 41 px.

### v186 — centro de comando: «Negócio» e «Simulações dos clientes» em separadores
- Os dois últimos blocos do centro de comando passam a separadores, com um só visível de cada vez. O separador das simulações mostra quantas existem.
- Nada foi retirado: os blocos, os dados e as atualizações ficam iguais.
- O separador escolhido mantém-se quando o painel se atualiza sozinho. Os separadores também funcionam com as setas do teclado.
- Altura em ecrãs (início desta auditoria → antes deste passo → agora):
  - computador: 2,6 → 2,4 → 2,2;
  - telemóvel: 4,4 → 3,9 → 3,5.
- Testado a 1280 e 390 px:
  - clique e setas do teclado;
  - escolha mantida depois de «Atualizar agora»;
  - sem erros e sem deslocação horizontal.

## Pesquisa «elolog» — 26/11/2026 (v187)

Verificado no site publicado:
- `elolog.pt`, `robots.txt`, `sitemap.xml` e `/site/inicio.html` respondem 200 (GitHub Pages);
- o `robots.txt` deixa indexar `/site/`;
- canónicos, título com «Elolog», descrição e dados estruturados (Organization, WebSite, Service) estão corretos;
- numa pesquisa por `site:elolog.pt` não apareceu nenhuma página: o site ainda não está indexado.

Problemas e ações:

| # | Problema | Ação |
|---|---|---|
| 1 | O corpo das páginas públicas (início, simulador, legal) era escrito por JavaScript (`document.write`). Motores que não correm JavaScript (Bing/DuckDuckGo em parte, pré-visualizações das redes sociais) viam a página quase vazia | **Corrigido**: o corpo passa a estar no próprio HTML (`ferramentas/site/pre-render.py`). Comparação de imagens antes/depois nas 3 páginas a 1280 e 390 px: idênticas, sem erros |
| 2 | `https://www.elolog.pt` dá erro de certificado (o certificado do GitHub Pages só cobre `elolog.pt`) | **Por fazer pelo dono do domínio**: o registo `www` tem de ser CNAME para `sibercosta.github.io`; depois, em GitHub › Settings › Pages, tirar e voltar a pôr o domínio, para emitir o certificado também para `www` |
| 3 | O Google não conhece o site (domínio novo, sem ligações de outros sites) | **Por fazer pelo dono**: Google Search Console (verificar o domínio, enviar `sitemap.xml`, pedir indexação da página inicial) e Bing Webmaster Tools |
| 4 | Bing/IndexNow | Chave IndexNow publicada na raiz (`8eec5dadcdedd63eb527d467a77f2c2e.txt`). Depois de publicado, pode avisar-se o Bing das páginas novas |
| 5 | Pouca presença fora do site | Recomendado: Perfil de Empresa no Google, páginas no LinkedIn e no Facebook com ligação para elolog.pt (depois junta-se `sameAs` aos dados estruturados) |

## Alojamento no Cloudflare: verificação após a mudança (2 dez. 2026)

| # | Situação | Ação |
|---|---|---|
| 1 | `elolog.pt` e `www.elolog.pt` mostravam o mesmo site (conteúdo duplicado) | **Feito**: regra de redirecionamento 301 no Cloudflare `www` → `elolog.pt`, com caminho e parâmetros preservados. Quem tinha sessão aberta em `www` entra uma vez de novo |
| 2 | `/prestador` e `/admin` davam «Página não encontrada» desde a passagem para o Cloudflare (`html_handling: none`) | **Corrigido** em `_redirects` |
| 3 | Sem estatísticas de visitas | **Feito**: Cloudflare Web Analytics (sem cookies, configuração automática); CSP das 17 páginas autoriza `static.cloudflareinsights.com` e `cloudflareinsights.com` |
| 4 | Ninguém é avisado se o site ou o Supabase caírem | **Feito**: `.github/workflows/vigilancia.yml`, de hora a hora; falha ⇒ email do GitHub |
| 5 | A cópia de segurança diária (`copia-seguranca.yml`) falha todos os dias desde 27 nov.: faltam os segredos `SUPABASE_DB_URL` e `COPIA_SENHA` | **Por fazer pelo dono** (credenciais): GitHub › Settings › Secrets and variables › Actions, ver `COPIAS_DE_SEGURANCA.md` |
| 6 | As pré-visualizações dos PR falhavam (`wrangler preview` exige o bloco `previews`) | **Corrigido** em `wrangler.jsonc`; as pré-visualizações levam `X-Robots-Tag: noindex` |

## Área de cliente lenta a abrir (2 dez. 2026)

- **Causa**: `pagina-3.js` escrevia 158 `<script>` que o navegador carregava um a seguir ao outro (cada um com uma ida ao servidor). Medido no Chrome: cerca de 7,4 s só em scripts.
- **Correção**: os 158 ficheiros vão num só `app/comum/pacote.js`, pela mesma ordem (`ferramentas/app/pacote-lista.txt`, gerado com `node ferramentas/app/pacote.mjs`). Sem embrulho, para as funções e variáveis continuarem globais. Verificado antes de juntar: nenhum `"use strict"`, nenhuma função ou `const` repetida, nenhuma referência no carregamento a algo declarado num ficheiro posterior.
- **Resultado** (Playwright, 40 ms de latência): 9,9 s → 2,6 s. Mesmas 713 funções globais e 755 ids, sem erros novos, mesmos ecrãs em `?acesso=prestador`, `?acesso=administracao` e `?confirmado=1`.
- **Regra nova**: depois de mudar um ficheiro da lista, correr `node ferramentas/app/pacote.mjs`. A verificação dos PR e a auditoria avisam se faltar.
- **Endereço `www`**: a regra de redirecionamento `www` → `elolog.pt` foi **desligada**: chocava com o redirecionamento contrário que os navegadores guardaram do GitHub Pages (o ficheiro CNAME estava `www.elolog.pt`) e o site andava às voltas à primeira visita. Os dois endereços servem o site; os canónicos indicam `elolog.pt`.

### Verificação da velocidade de todas as páginas (2 dez. 2026)

Medido com Playwright, 40 ms de latência e 2,5 MB/s (tempo até a página estar carregada; «ondas» = pedidos que só começam quando o anterior acaba).

| Página | Antes | Depois | Ondas antes → depois |
|---|---|---|---|
| Início | 0,94 s | 0,80 s | 2 → 1 |
| Simulador | 0,72 s | 0,58 s | 2 → 1 |
| Legal e 3 guias | 0,95–0,97 s | 0,50–0,52 s | 10 → 1 |
| Seguimento / Validar | 0,17 s | 0,13–0,17 s | 1–2 → 1 |
| Área de cliente (cliente, prestador, consola) | 9,9 s (sem pacote) / 2,6 s | 1,9–2,0 s | 15 → 1 |

- **Causa das ondas**: scripts normais no fim das páginas (e estilos depois de um script) só eram pedidos quando o anterior acabava.
- **Correção**: `ferramentas/site/precarregar.py` põe no `<head>` um `<link rel="preload">` para cada um; a ordem de execução não muda.
- **Verificado**: mesmo texto, mesmos ids, mesmas funções globais e mesmas folhas de estilo; capturas de ecrã idênticas (0,0 % de diferença com animações paradas) em início, simulador, legal, validar e área de cliente; nenhum aviso novo na consola.
- **Regra**: depois de juntar ou tirar um `<script>`/estilo de uma página, correr `python3 ferramentas/site/precarregar.py`. A verificação dos PR e a auditoria avisam se faltar.

## Modelo híbrido C (3 dez. 2026)
Ver `documentacao/MODELO_HIBRIDO.md`. Aplicadas 00213–00216 e 00218; 00217 (comissão 8 %) por aplicar, por decisão do dono. Erro de `text[] || 'texto'` em `precos_comparar` encontrado na verificação em produção e corrigido (00218) antes de a interface o usar.
