# CHANGELOG — ELOLog

Registo das alterações feitas no âmbito da auditoria integral de 16/12/2026 (relatório e lista central de problemas AUD-001…068 em `elolog-producao`/projeto: `auditoria-2026-12-16/`). O histórico anterior está em `documentacao/HISTORICO_VERSOES.md`.

## [Por publicar] — 19/12/2026 · CRM de recuperação de simulações abandonadas
A ana aprovou o plano (19/12, cartão «Aprovar o plano do CRM e com que base legal para os emails?» → «Aprovar com consentimento explícito»): emails de recuperação só para quem marca a caixa no ecrã das propostas; WhatsApp só manual.
- **Base de dados** (`supabase/migrations/20261219200000_crm_recuperacao.sql`):
  - `seguimento_simulacoes` ganha o fluxo `recuperacao` e as colunas do CRM (estado, datas de abandono/recuperação/conversão, responsável, motivo, próximo contacto, tentativas, consentimento). Sem tabelas duplicadas.
  - Tabelas novas: `simulacao_atividade` (sinais e histórico), `crm_contactos` (contactos e resultados; um envio automático por passo e canal), `comunicacao_preferencias`, `crm_configuracao` (sequência 30 min / 24 h / 48 h / 4 dias / 7 dias, horas de silêncio, máximo de tentativas). RLS ligado, sem acesso direto.
  - Deteção: só é abandonada uma simulação sem atividade há 30 min e que não avançou; quem volta, envia ou recusa sai da sequência sozinho. Oposição a marketing cancela tudo.
  - Funções do cliente (`simulacao_sinal`, `seguimento_recuperacao`, `pedir_assistencia_simulacao`, preferências), da equipa (`crm_resumo`, `crm_lista`, `crm_ficha`, `crm_registar_contacto`, `crm_atualizar`, configuração só admin) e do serviço (`servico_recuperacao_pendentes`, `servico_recuperacao_marcar`).
  - Tarefas cron `elolog-recuperacao` (5 em 5 min) e `elolog-crm-limpeza` (anonimização ao fim de 24 meses).
- **Edge Function `seguimento`**: ação `recuperacao` com os 5 emails (`recuperacao.ts`). Preços só os que o servidor calcula, com a nota de que só ficam garantidos ao confirmar.
- **Cliente** (`cliente/recuperacao.js`): cartão «Continuar simulação» no painel e ligação `?retomar=`, que repõe o formulário e mostra de novo as propostas; caixa de consentimento e «Pedir ajuda à equipa» nas propostas; Perfil › Comunicações.
- **Centro de comando** (`administracao/cc-crm.js`, menu «Recuperação (CRM)»): contagens, taxas, tabela com pesquisa e filtros, ficha com histórico, registo de contactos (email, WhatsApp, chamada), acompanhamento e sequência automática. Só classes do sistema, sem CSS novo.
- Testes: `servidor/supabase/testes/96_crm_recuperacao.sql` (20 verificações) e `servidor/supabase/functions/_testes/recuperacao.test.mts` (18).
- Cache do service worker v317 → v318.
## [Por publicar] — 19/12/2026 · Sincronização em tempo real, fase 4: terreno, armazém, manifestos e encomendas diretas
- **Novo** `comum/sinc-terreno.js`: fontes `trabalhos_terreno`, `recibos_armazem` (chave `encomenda_id`), `manifestos` e `encomendas_diretas` (as três últimas no Realtime com a migração 20261219100000).
- `terreno-servidor.js` e `manifestos-servidor.js` releem quando o motor avisa; os seus relógios (60 s e 90 s) só correm sem o motor.
- `dados-frescos.js`: sem a atualização geral de 60 s com o motor ativo; o indicador do topo mostra «Em tempo real» com o canal ligado e a hora da última mudança recebida.
- `tempo-real.js`: com o motor, o canal genérico deixa de abrir (fica como reserva se o motor não existir).
- As ações do operador de terreno continuam a funcionar sem rede como antes (guardadas no telemóvel e enviadas quando a ligação volta).
- Teste `ferramentas/e2e/sincronizacao.cjs`: 24 OK. Versão 223 → 224; service worker v316 → v317.

## [Por publicar] — 19/12/2026 · Sincronização em tempo real, fase 3: notificações, apoio, notas e histórico
- **Novo** `comum/sinc-comunicacao.js`: fontes `notificacoes` (usa `updated_at` da migração 20261219100000), `tickets`, `ticket_mensagens` e `encomenda_historico` (só linhas novas, `created_at`), `cliente_notas` (administração).
- Marcar notificações como lidas sem rede: ficam lidas e a gravação repete (5/15/45 s e ao voltar a ligação), em vez de reaparecerem como novas.
- Relógios retirados com o motor ativo: notificações (60 s) e apoio (60 s); estas tabelas saem de `tempo-real.js` (fica só `trabalhos_terreno`, fase 4).
- O chat interno da equipa fica como está: lê-se por funções do servidor, sem leitura direta da tabela; pô-lo no Realtime pede abrir essa leitura (decisão de segurança à parte).
- Teste `ferramentas/e2e/sincronizacao.cjs`: 21 OK. Versão 222 → 223; service worker v315 → v316.

## [Por publicar] — 19/12/2026 · Sincronização em tempo real, fase 2: pedidos, propostas e pagamentos
- **Migração** `20261219100000_sincronizacao_realtime.sql` (aplicar ANTES de publicar esta fase: sem ela o Realtime recusa a subscrição de `propostas` e o motor fica em polling): `propostas`, `recibos_armazem`, `manifestos` e `encomendas_diretas` entram na publicação `supabase_realtime`; `notificacoes.updated_at` (com gatilho e índice; preenchido com `lida_em`/`created_at`); gatilho de `updated_at` em `encomendas_diretas`. Teste SQL `95_sincronizacao_realtime.sql`.
- **Novo** `comum/sinc-financeiro.js`: fontes `simulacoes`, `propostas` e `pagamentos` no motor; os ecrãs existentes releem uma vez por rajada (cotações e aprovação do prestador, área do cliente, propostas, pagamentos; evento `elolog:mudanca` para os restantes).
- Cliente: aceitar ou recusar uma proposta é otimista («A sincronizar…» no cartão; erro → volta como estava, com a mensagem; sem rede → repete).
- Pagamentos sem alteração otimista, de propósito: um valor só aparece registado depois de o servidor o confirmar.
- Motor: na primeira leitura de cada fonte só se marca o ponto de partida (os ecrãs já leram tudo ao entrar).
- Relógios retirados com o motor ativo: `prestador/servidor.js` (20 s), `cliente/propostas-cliente.js` (120 s); `simulacoes` e `pagamentos` saem do canal genérico de `tempo-real.js`.
- Teste `ferramentas/e2e/sincronizacao.cjs`: 18 OK. Versão 221 → 222; service worker v314 → v315.

## [Por publicar] — 19/12/2026 · Sincronização em tempo real, fase 1: motor e encomendas
Pedido da ana (19/12): Optimistic UI + Supabase Realtime + polling de reserva, para a plataforma toda, por fases (um PR por fase). Escolheu JavaScript com tipos JSDoc.
- **Novo motor** `comum/sincronizador.js` (`window.elologSinc`): um canal Realtime por sessão com `postgres_changes` por fonte registada (UPDATE com filtro `id=in.(…)`, até 100 ids; INSERT sem filtro, o RLS decide). Estados do canal num só sítio: SUBSCRIBED → última sincronização e polling desligado; CHANNEL_ERROR/TIMED_OUT/CLOSED → polling já e nova ligação ao fim de 15 s; 90 s sem mensagens → volta a subscrever. Polling incremental (`updated_at > lastSync`), 3 s → 60 s, 120 s em segundo plano. `mutar()` para alterações otimistas: pendente até à confirmação (resposta ou evento), rollback com a mensagem do servidor em caso de erro, repetição em falha de rede (2/5/10/20/40 s, verificando antes se a 1.ª chamada já chegou), conflito avisado e nunca sobrescrito.
- **Fase 1** `comum/sinc-encomendas.js`: «Avançar» na ficha da operação e «Aprovar pedidos» (`transitar_encomenda`) mudam a etapa logo, com `pendingMutation` e a etiqueta «A sincronizar…» (ou «Alterada por outra pessoa») nas listas de etapa. A etapa continua a mudar só por `avancar_encomenda` (o UPDATE direto de `estado` é recusado por `trg_encomenda_estado_direto`; a função verifica requisitos e grava histórico, auditoria e notificações). Cliente e administração atualizam os ecrãs logo que a encomenda muda.
- Saem os relógios das encomendas enquanto o motor está ativo: releitura completa a cada 60 s (prestador) e a cada 30 s (cliente); `encomendas` sai do canal genérico de `tempo-real.js`. A releitura completa não sobrescreve encomendas pendentes.
- Tipos: `// @ts-check` + JSDoc; verificação com `npx -p typescript@5 tsc -p ferramentas/app/tipos` (0 erros).
- Teste novo `ferramentas/e2e/sincronizacao.cjs` (Supabase simulado): 14 cenários OK — sucesso, erro, rede, conflito, queda e regresso do Realtime, pendente não sobrescrito, canal zumbi.
- Versão dos ficheiros 220 → 221; cache do service worker v313 → v314.

## [Por publicar] — 19/12/2026 · Etapas do prestador com o estado real do servidor
Pedido da ana (19/12): as encomendas «voltavam» à etapa anterior depois de avançadas, e os contadores do menu não batiam com as listas. «A aplicação não deve basear no cache do computador.»
- **Causa:** nas páginas Receção e localização, Expedição, Em trânsito, Destino, Disponível e Entrega e levantamento, «Abrir registo» abria a janela antiga (`submitProviderStageRecord`, `manifestos.js`), que só mudava a etapa neste navegador. O servidor não sabia de nada e a sincronização seguinte (até 60 s) repunha a etapa real. As listas filtravam pelo nome da etapa (`armazen`), que não apanha o nome que vem do servidor (`Armazém`): o menu contava 1 encomenda e a página aparecia vazia.
- **Novo** `prestador/etapas-servidor.js` (só com a empresa no servidor; a demonstração fica igual):
  - cada página de etapa lista as encomendas pelo estado do servidor (`estadoServidor`), por isso a lista e o contador do menu batem certo;
  - «Abrir ficha» (e «Abrir registo» de uma encomenda do servidor) abre a ficha da operação, que avança no servidor (`avancar_encomenda` e funções de etapa) e mostra o que falta;
  - `providerWorkflowTransition` deixa de mudar a etapa só no navegador para encomendas do servidor (volta a ler o servidor);
  - depois de cada ação na ficha, as listas são lidas de novo do servidor logo a seguir.
- `prestador/encomendas-sincronizar.js`: lê também `suspensa`; grava `estadoServidor`, `suspended`, `doServidor` e a empresa em todos os registos do servidor (os registos vistos antes como cliente no mesmo navegador ficavam fora das listas da empresa); a etapa do servidor ganha sempre; avisa com o evento `elolog:encomendas-sincronizadas`.
- Notificações: verificado que «Marcar como lidas» grava no servidor (teste com servidor simulado e teste das regras de acesso numa transação desfeita). As «notificações» das etapas eram os contadores do menu, corrigidos acima.
- Versão dos ficheiros 219 → 220; cache do service worker v312 → v313.

## [Por publicar] — 18/12/2026 · Padrão da Administração e do Centro de comando (fase 4 da auditoria de ecrãs)
A ana decidiu (18/12, cartão «Uniformizar também o Centro de comando?» → «Sim, entra no padrão») que o Centro de comando segue o sistema como os outros ecrãs.
- **Centro de comando** (`administracao/centro-comando/`):
  - `01-tokens.css`: os tokens `--acc-*` passam a apontar para os do sistema (cores, letra com mínimo de 12 px, cantos 4/6/8, alturas 38/32, cartões sem sombra).
  - Maiúsculas retiradas em 03 a 06.
  - `02-base.css`: ligações sublinhadas com o rato (antes, gradiente animado); cor âmbar fixa passa a `--acc-aviso`.
  - `05-componentes.css`: sem quadrados nem pontos antes dos estados, sem ponto a pulsar, sem barra lateral nas decisões e sem pontos na atividade. Cartões com moldura de 1 px e raio 8 (antes, régua só em cima). «Pedido por contacto» em contorno.
  - `06-analise.css`: painéis com a mesma moldura; período 7/30/90 dias como separador segmentado.
- **Outros ecrãs da administração** (`comum/padrao.css`, secção 11):
  - janela «Recuperar palavra-passe» com campos, fecho e cabeçalho do sistema;
  - botões das ações de risco e das tarifas a 38 px;
  - Documentação, Por prestador e Regras de cobrança: cartões sem gradiente nem sombra;
  - avatares da equipa em cor lisa;
  - vazios sem tracejado; histórico de tarifas sem pontos.
- Auditoria total, a 1280 px: 728 → 102 desvios. Os 102 que ficam são de propósito: linhas de lista (chat, email, atividade, navios), mosaicos, botões de ordenar nas tabelas, ligações de texto, barras de progresso e as linhas de grelha do gráfico.
- Versão dos ficheiros 218 → 219; cache do service worker v311 → v312.

## [Por publicar] — 18/12/2026 · Padrão do Prestador (fase 3 da auditoria de ecrãs)
- `comum/padrao.css`, secção 10:
  - botões nas barras de ações a 38 px (havia 34, 36, 40 e 42), setas do calendário a 32 px;
  - «Opções» do painel como botão secundário, sem gradiente;
  - cartões e blocos com raio 8, sem sombra nem gradiente: indicadores, aprovação, volumes, receção, terreno, regras de cobrança, Documentos;
  - lugar do mapa da Agenda como vazio do sistema;
  - barras de recursos em cor lisa;
  - «O meu perfil» com a capa como cartão claro (era faixa escura com gradiente).
- Títulos escritos em maiúsculas passam a texto normal: «Processo ligado», «Encomenda direta», «Registos do processo», «Outros documentos», «Ficha da operação», «Acesso do funcionário», «Estado atual», «Resumo em tempo real» e outros. Ficheiros: `manifestos.js`, `simulacao-direta.js`, `ficha-operacao.js`, `login-funcionario.js`, `equipa-terreno-1.js`, `pagina-1.js`, `pagina-2.js`. Os documentos impressos (declarações) ficam como estavam.
- Auditoria do prestador: 120 → 45 desvios. Os 45 que ficam são de propósito: linhas de lista (chat, email), mosaicos do quadro e do terreno e a barra de progresso.
- Versão dos ficheiros 217 → 218; cache do service worker v310 → v311.

## [Por publicar] — 18/12/2026 · Padrão do Cliente (fase 2 da auditoria de ecrãs)
- `comum/padrao.css`, secção 9:
  - cartões do painel (`.pa-cartao`, também no prestador) com raio 8 e sem sombra; Início sem sombra;
  - «Ver estado do pedido» e «Todos» do painel como botões pequenos (32 px);
  - contagens dos separadores a 12 px;
  - separadores de Pagamentos a 30 px no telemóvel; «Eliminar conta» a 38 px.
- Auditoria do cliente: 1280 px fica com 6 desvios e 390 px com 6. São os traços e pontos da barra de progresso da encomenda, que ficam de propósito.
- Versão dos ficheiros 216 → 217; cache do service worker v309 → v310.

## [Por publicar] — 18/12/2026 · Padrão comum (fase 1 da auditoria de ecrãs)
Pedido da ana (18/12: «auditar todos os ecrãs de todas opções e submenu, corrigir e seguir um padrão»). Relatório: Claude Doc «ELOLog — Auditoria de padrão dos ecrãs». A auditoria percorreu as opções de menu e os separadores dos três perfis a 1280 px: 728 desvios ao sistema de design. Depois desta fase ficam 470.
- **`comum/padrao.css`** (novo, no fim de `estilos-lista.txt`): leva ao sistema os componentes usados em mais de um perfil.
  - Sem maiúsculas forçadas em ecrãs e janelas.
  - Janelas (`.pm-caixa`): campos com raio 6 e fecho a 38 px.
  - Filtros (`.pa-periodo`, `.rc-chip`, `.cdoc-abas`): mesmo componente segmentado dos separadores.
  - Estados e contagens: forma das etiquetas (raio 4, sem ponto antes).
  - Escolher ficheiro: sem tracejado.
  - Nova simulação: raio 8, sem sombras.
  - Chat e email: avatar sem gradiente, sem barra lateral nas mensagens novas, raio 6.
  - Blocos de dados: raio 8.
- Só tokens do sistema; textos, dados e comportamento iguais. Versão dos ficheiros 215 → 216; cache do service worker v308 → v309.

## [Por publicar] — 18/12/2026 · Correções do redesign (cliente e prestador)
Pedido da ana (18/12, com imagens: «corrigir / retirar o segundo card / criar uma lista em vez de ser cartão / deu erro»).
- **Propostas dos prestadores** (`cliente/propostas-comparadas.css`): o cartão estava preso à grelha de 2 colunas de `paineis.css` e herdava a barra de 4 px de outro `.pc-cartao` (`atualizacoes-plataforma.css`), o que partia o nome letra a letra e sobrepunha o selo ao preço. Agora: selo, nome e preço na mesma linha, prazo/fiabilidade, avisos, porquê e ação. Selo com a forma das etiquetas (sem pílula); a recomendada só muda a cor da borda.
- **«O seu próximo passo»** (`comum/navegacao-viva.js`): deixa de ser desenhado no menu lateral (cliente, prestador e consola). O cálculo continua em `elologNavegacao.proximo()`; as contagens por etapa ficam.
- **Listas compactas** (`comum/listas-compactas.js/.css`, novo, depois de `prestador-v2`): Encomendas «Ativas e em curso» e Pagamentos do cliente, Declarações de carga e Encomendas diretas do prestador passam de um cartão por registo a lista com cabeçalho (padrão das tabelas de `dados.css`). Nas declarações fica «Gerar declaração» à vista e as outras ações no «⋯» do sistema; artigos e unidades numa coluna «Conteúdo». No telemóvel cada linha empilha com rótulos.
- **Agendar recolha: «a encomenda … ainda não está no servidor»** (`prestador/terreno-servidor.js`, `prestador/encomendas-sincronizar.js`): a encomenda existia no servidor, mas neste navegador tinha `servidor:true` (marca da sessão de cliente, sem id) e a sincronização do prestador não a corrigia. A sincronização passa a gravar o id quando falta, e ao gravar o serviço de terreno a encomenda é procurada pelo número na empresa antes de desistir.
- **Estado «disponivel» em bruto** na lista do cliente (`cliente/sincronizar.js`): acrescentados «Disponível» e «Levantado».
- Textos em inglês em `idioma-app.js`. Versão dos ficheiros 214 → 215; cache do service worker v307 → v308.

## [Por publicar] — 18/12/2026 · Redesign do Prestador (fase 2)
Pedido da ana (18/12, «sim» a avançar para o Prestador). Pranchas «Prestador · Painel / Encomendas / Plano / Gestão › Empresa › Logotipo». Só apresentação: dados, servidor e fluxos iguais; sem Supabase.
- **Painel** (`prestador/painel.js`): «Precisa da sua ação» passa para logo a seguir aos indicadores do dia (quem já arrumou o painel mantém a ordem); tipo na fila e etapas do quadro como etiquetas do sistema; códigos em letra monoespaçada.
- **Histórico de encomendas** (`prestador/prestador-v2.js`): contagem em cada separador; estado como etiqueta do sistema; indicadores sem pontos de cor antes dos títulos.
- **Subscrição**: indicadores em grelha de três colunas (duas no telemóvel) e ações com espaço por baixo.
- **Logotipo da empresa** (Configurações): pré-visualização, botão «Carregar logotipo» e a regra do sistema (só o logotipo é personalizável; aparece no perfil e nos documentos). O campo `#providerSettingLogo` é o mesmo, por isso «Guardar» e o envio para os documentos não mudam.
- Fora desta fase (precisam de funcionalidade nova): menu lateral recolhido só com ícones (proposta por aprovar no canvas), mudança de plano com resumo e IVA, lista de encomendas com «Última mudança».
- `prestador/prestador-v2.css` e `prestador/prestador-v2.js` no fim das listas; textos em inglês em `idioma-app.js`.
- Versão dos ficheiros 213 → 214; cache do service worker v306 → v307.

## [Por publicar] — 18/12/2026 · Redesign do Cliente (fase 1)
Pedido da ana (18/12, «continuar com o design na plataforma», escolha «Cliente primeiro»). Pranchas do canvas «Cliente · Início / Encomendas / Pagamentos / Apoio e perfil». Só apresentação: dados, pedidos ao servidor e fluxos ficam iguais; sem Supabase.
- **Início** (`cliente/painel-encomendas.js`): aviso de pagamento em `.ds-mensagem aviso` com «Pagar agora»; filtros Em curso / Levantadas / Canceladas como separadores segmentados, com contagem; cada encomenda com etiqueta de estado do sistema, rota e previsão de chegada; documentos recentes com etiqueta de estado.
- **Encomendas** (`cliente/cliente-v2.js`): botão «Criar encomenda», separadores Em curso / Histórico (as secções que já existiam), estado como etiqueta, «Ver estado do pedido» em botão de contorno pequeno.
- **Pagamentos**: linha de apoio em cada indicador e estado como etiqueta do sistema.
- **Perfil**: rótulo e frase de ajuda à esquerda, valor à direita, uma linha por campo. Continua a alteração por pedido validado pelo Elolog.
- Fora desta fase (precisam de funcionalidade nova, não só de desenho): edição direta do perfil, fotografia, notificações e segurança no perfil; pesquisa e exportação na lista de encomendas; mensagens com o prestador e página própria de detalhe da encomenda.
- `cliente/cliente-v2.css` no fim de `estilos-lista.txt`; `cliente/cliente-v2.js` no fim de `pacote-lista.txt`; textos em inglês em `idioma-app.js`.
- Versão dos ficheiros 212 → 213; cache do service worker v305 → v306. Assenta no PR 157.

## [Por publicar] — 18/12/2026 · Ecrã de entrada dividido
Escolha da ana (18/12, prancha «Entrar · alternativa A: dividido» do canvas de redesign). Só aspeto e texto; ids, campos e fluxos de entrada ficam iguais; sem mudanças no Supabase.
- **`comum/entrar-dividido.css`** (depois de `entrada-v19.css`): à esquerda a foto do site público (`hero-logistica-internacional.webp`) com véu escuro, logótipo e uma frase; à direita o formulário em branco. Sem gradiente, sem círculos nem percurso; cartão sem sombra; campos e botões 44 px com raio 6; título 28 px. No telemóvel a foto vira uma faixa curta com o logótipo.
- **`comum/entrar-separadores.js`** (depois de `entrada-email.js`): separadores E-mail / NIF de funcionário (componente `[role=tablist]` do sistema, setas do teclado), rótulos por cima dos campos, «Esqueceu-se?» por baixo da palavra-passe, «Termos de utilização · Política de privacidade» no fim. Os separadores navegam como a antiga ligação «Entrar com NIF…».
- A Consola (`?acesso=administracao`) fica como estava.
- Textos em inglês acrescentados em `idioma-app.js`.
- Versão dos ficheiros 210 → 212; cache do service worker v303 → v305 (211/v304 ficam para o PR 156, «Entrar com Google», ainda por rever).

## [Por publicar] — 18/12/2026 · Entrar com Google
Pedido da ana (18/12): opção «Entrar com Google». Só a app muda; sem migração.
- `comum/entrada-google.js` (novo): botão «Continuar com Google» por cima do email na entrada geral e «Criar conta com Google» em «Criar perfil» (só conta pessoal de cliente). Nota «Ao continuar com o Google, aceita a política de privacidade». Não aparece na Consola, na entrada por NIF nem em modo demonstração.
- Fluxo PKCE (`signInWithOAuth` num cliente só de arranque; no regresso `?google=1&code=…` o cliente principal faz `exchangeCodeForSession`). A recuperação de palavra-passe e a confirmação por email continuam no fluxo de sempre.
- `servidor-adaptador.js`: o passo depois de provar quem é passa para `concluirEntrada` (o mesmo para palavra-passe e Google): cliente → área de cliente; funcionário → área do prestador; administrador da empresa → palavra-passe da empresa e código; equipa Elolog → termina a sessão e vai para a Consola. `garantirCliente` usa também `full_name` do Google. O MFA da equipa e do administrador da empresa continua exigido no servidor (`mfa_ok`, `servico_admin_empresa_aal`).
- `producao-1.js`: o aviso de confirmação de email ignora o regresso do Google. Textos em inglês em `idioma-app.js`; estilos em `entrada-v19.css`.
- **Antes de publicar** (só a ana): credencial OAuth na Google Cloud (redirecionamento `https://wcggcpdiswbzrdpwgdpb.supabase.co/auth/v1/callback`) e, no Supabase, ativar o Google e acrescentar `https://www.elolog.pt/app/**` aos Redirect URLs. Sem isso o botão mostra erro do servidor.
- Versão dos ficheiros 210 → 211; cache do service worker v303 → v304.

## [Por publicar] — 18/12/2026 · Centro de comando: arquitetura CSS própria e isolada
Pedido da ana (18/12): arquitetura CSS profissional, identidade empresarial («Architectural Hybrid + Enterprise Operations»), isolada no centro de comando da administração. Mesmo PR 154.
- **Auditoria**: 21 folhas do pacote tocavam no centro de comando (cerca de 1 600 `!important`; as maiores: centro.css, painel-vivo*.css, visual-v19.css). A camada anterior `centro-v4.css` e as regras mortas da frase de destaque em `ecras-limpos.css` saem.
- **Nova pasta `administracao/centro-comando/`**, por responsabilidade: `01-tokens` (cor, letra, espaço, cantos, sombras, movimento), `02-base` (foco, botões primário/secundário/terciário/ícone, estados), `03-moldura` (cabeçalho, menu, notificações, modais, ficha lateral), `04-layout`, `05-componentes` (indicadores, alertas, linha cronológica, etapas, tabela, navios, carregamento), `06-analise` (gráficos, funil, rotas, simulações), `07-responsivo`.
- **Isolamento**: todas as regras começam por `#pvPainel.admin-command-center` ou `body.acc-ativo`; a classe do body só existe enquanto a administração está no centro de comando (`centro-v4-vivo.js → ambito`). Nenhum seletor solto (body, button, input, *).
- **Responsivo por consulta de contentor** (largura do painel, não do ecrã, porque o menu lateral muda o espaço): >1100 · ≤1100 · ≤900 · ≤700 · ≤480.
- Estado de carregamento em esqueleto; marcas de estado quadradas; régua de tinta no topo de cada módulo; números grandes tabulares; contraste AA verificado (texto secundário 5,0:1 em branco).
- **Validação**: 14 comparações de imagem (site público, cliente, prestador e 3 ecrãs da administração, a 1440 e 390 px) contra a versão anterior: 0 píxeis diferentes.
- Versão dos ficheiros 209 → 210; cache do service worker v302 → v303.

## [Por publicar] — 18/12/2026 · Centro de comando dinâmico
Pedido da ana (18/12): «criar um ecrã dinâmico». Mesmo PR 154.
- `administracao/centro-v4-vivo.js` (novo): ponto «ao vivo» e relógio «atualizado há X s» que anda sozinho (o painel continua a atualizar de 30 em 30 s); números que mudaram desde a última atualização ficam assinalados uns segundos com a diferença (↑ 3); bloco **Atividade ao vivo** com os 6 últimos movimentos das encomendas (os novos entram em destaque; toque abre a ficha).
- **Encomendas por etapa** passa a 7 colunas clicáveis: escolher uma etapa mostra, no próprio ecrã, as encomendas recentes nessa etapa (toque abre a ficha; «Ver todas em Operações» e × para fechar). No telemóvel as etapas deslizam na horizontal.
- Animações curtas e desligadas para quem pede «reduzir movimento». Só apresentação, com os dados já carregados.
- Versão dos ficheiros 208 → 209; cache do service worker v301 → v302.

## [Por publicar] — 18/12/2026 · Centro de comando redesenhado e painel de notificações
Pedido da ana (18/12): «modificar o centro de comando, ecrã ideal para o fluxo Elolog, CSS humanizado, cartões de raiz, painel de notificações em condições». Assenta no PR 153.
- `administracao/centro-v4.js` + `centro-v4.css` (novos): o separador **Hoje** segue a ordem do trabalho: resumo e ações no topo, régua de 5 números, **Para decidir** (uma ação por linha) ao lado de **Encomendas por etapa** (barras finas), **Encomendas a acompanhar** (tabela; no telemóvel linhas compactas) e **Navios em viagem** (uma linha por navio, toque mostra os códigos). Sai a faixa escura e a frase rotativa; cartões brancos com linha fina, um só azul, vermelho só para problemas. Mesmos dados e mesmas ações (`data-pv-*`); o desenho antigo fica como recurso (`htmlAntigo`) se o módulo novo faltar.
- **Análise**: o bloco «Negócio» deixa de ser escuro; separadores sublinhados.
- `comum/notificacoes.js` + `notificacoes-v4.css` (novo): cabeçalho com «Marcar como lidas» e botão de fechar, filtros Todas / Por ler / Urgentes com contagem, cada notificação com título, mensagem (2 linhas), «categoria · empresa» e a ação; por ler = ponto azul, urgente = filete vermelho. Sem ícones coloridos nem pílulas. No telemóvel ocupa o ecrã inteiro. O ⚙ de preferências deixa de aparecer a quem não é prestador (já estava marcado como escondido). Avisos temporários passam a abrir abaixo da barra de cima.
- Versão dos ficheiros 207 → 208; cache do service worker v300 → v301.

## [Por publicar] — 18/12/2026 · Cliente: menu realçado errado e separadores trocados (fase 5)
Pedido da ana (18/12), fase 5 (ecrãs do cliente). Assenta no PR 152.
- **Erro corrigido** (`menu-areas.js`, `limparAtivos`): depois de abrir Documentos e Apoio, a página Pagamentos ficava com 3 opções do menu realçadas e mostrava os separadores «Documentos | Centro documental» (o mesmo em Encomendas). As opções do cliente que abrem outra página deixam de ficar marcadas.
- As regras gerais das fases 1 e 2 (grupos de uma opção, menos botões por cartão, sem títulos repetidos) já valem para o cliente; os ecrãs do cliente eram os mais leves (34 botões nas 14 opções).
- Versão dos ficheiros 206 → 207; cache do service worker v299 → v300. Auditoria: 0 problemas. E2E de fumo: 13 OK.

## [Por publicar] — 18/12/2026 · Centro de comando em separadores «Hoje / Análise» (fase 4)
Pedido da ana (18/12), fase 4 (ecrãs da administração). Assenta no PR 151.
- `painel-vivo-abas.js`: separadores no topo do centro de comando. **Hoje** (abre por omissão): navios, números, atenção necessária, encomendas a acompanhar e onde estão as encomendas. **Análise**: funil, rotas, prestadores com mais encomendas e negócio dos últimos 30 dias. **Simulações dos clientes** como antes. Nenhum bloco sai; só se vê um separador de cada vez. Altura do ecrã de entrada: 2 440 → 1 355 px.
- `ecras-limpos.css`: frase de destaque a 19 px numa linha (era 28 px em duas), cartão dos navios mais compacto.
- Versão dos ficheiros 205 → 206; cache do service worker v298 → v299. Auditoria: 0 problemas. E2E de fumo: 13 OK.

## [Por publicar] — 18/12/2026 · Menu da administração em modelo de painel de gestão (fase 3)
Pedido da ana (18/12: «um modelo que combina com um painel de administração de modo a gerir o Elolog»). Assenta no PR 150.
- `menus-esquema.js` (`secoes`): o menu da administração passa a ter três secções com título: **Operação** (Encomendas, Operações, Rede logística, Alertas e ocorrências), **Negócio** (Clientes, Prestadores, Financeiro) e **Plataforma** (Comunicação, Auditoria e segurança, Relatórios, Site público, Configurações). O grupo da página aberta fica aberto. Os botões e permissões são os mesmos; só mudam a ordem e os títulos.
- `menus-simples.css`: entradas mais compactas (36 px), títulos de secção pequenos e discretos.
- Versão dos ficheiros 204 → 205; cache do service worker v297 → v298. Auditoria: 0 problemas. E2E de fumo: 13 OK.

## [Por publicar] — 18/12/2026 · Ecrãs mais limpos, fase 2 (prestador e regras gerais)
Pedido da ana (18/12), fase 2 do plano por fases. Assenta no PR 149.
- **Menos botões por cartão** (`acoes-cartao.js`): com mais de 3 ações ficam à vista a principal e mais uma; as outras vão para «⋯» (antes ficavam 4 à vista). Botões que outros módulos acrescentam depois (ex.: «Ficha», «Ocorrências») também vão para «⋯» em vez de ficarem soltos. Ex.: Aprovar pedidos passa de 7 botões soltos a Editar, Ficheiro de análise, «⋯», Aprovar e Rejeitar.
- **Cartão da etapa** («Etapa 8 de 11…»): uma linha com a etapa, o que fazer e a seguinte, e uma barra fina; o texto de ajuda passa para o title.
- **Sem espaço vazio** entre os separadores do topo e o 1.º cartão; **título do cartão igual ao da página** deixa de se repetir (`app/comum/ecras-limpos.js` e `.css`, novos).
- Versão dos ficheiros 203 → 204; cache do service worker v296 → v297. Auditoria: 0 problemas. E2E de fumo: 13 OK. Altura somada dos 63 ecrãs do prestador: 38 314 → 36 107 px.

## [Por publicar] — 18/12/2026 · Submenus mais simples, fase 1 (cliente, prestador, administração)
Pedido da ana (18/12: «alterações em todos os ecrãs… e melhorar as opções dos submenus»). Fase 1 de um plano por fases; assenta no PR 148.
- **Prestador, ordem pelo trabalho** (`menu-lateral.js`): em Encomendas, «Aprovar pedidos» passa a 1.º (é o que abre ao tocar na área), depois Quadro, Atualizar estados e Histórico; «Criar encomenda», «Simular» e «Encomendas diretas» no fim (`encomendas-diretas.js` deixa de a pôr antes de «Aprovar pedidos»). Em Recolhas e entregas: «Por agendar» (era «Programar recolhas»), Recolhas, Entregas, Ocorrências e só depois as duas vistas ao vivo.
- **Nomes curtos dentro da área** (os separadores já dizem a área): «Quadro de encomendas» → «Quadro», «Simular encomenda» → «Simular», «Pedidos concluídos» → «Concluídas». Nenhuma opção saiu.
- **Grupos com uma só opção** (`menus-esquema.js`, `diretos`): deixam de abrir uma lista com a opção repetida (ex.: Relatórios → Relatórios); o botão do grupo abre logo a página e perde a seta. Se o grupo voltar a ter 2 ou mais opções visíveis, volta ao normal. Estilos em `app/comum/menus-simples.css`.
- Traduções: «Por agendar», «Quadro». Versão dos ficheiros 202 → 203; cache do service worker v295 → v296. Auditoria: 0 problemas. E2E de fumo: 13 OK.

## [Por publicar] — 18/12/2026 · Ecrã de Recolhas e Entregas mais limpo e ELO no prestador
Pedido da ana (18/12, captura do ecrã de Recolhas): rever os erros visíveis e o ELO, ecrã com menos informação, cartões e botões, sem bloqueios.
- **Separadores do topo:** o contador do menu colava-se ao nome («Programar recolhas5», «Aprovar pedidos1»). `menu-areas.js` usa o nome sem o `.nv-conta` e mostra o número à parte, num círculo pequeno, só quando há alguma coisa (vale para todas as áreas).
- **Lista de Recolhas/Entregas** (`app/prestador/recolhas-lista.js`, novo; sai de `equipa-terreno-1.js`; estilos em `app/comum/recolhas-v3.css`): tabela compacta (Serviço, Cliente, Morada, Data, Responsável, Estado) em vez de cartões com ícone em cada campo; filtros pequenos e «Agendar» na mesma linha; sem o título «Todas as recolhas» repetido; texto de cima numa linha. Por fazer primeiro (por data), concluídas depois (mais recente primeiro). Campos vazios com «—». No telemóvel cada linha é um bloco curto.
- **Concluídas e canceladas:** deixam de mostrar «Escolher responsável», «Contacto por indicar» e «Viatura por escolher». «Ver» abre um resumo só de leitura (`openFieldJobSummary`) com histórico e «Editar» para quem gere a equipa. Uma linha só tem um botão: Atribuir, Gerir, Ver ou Abrir (operador).
- **Bloqueio corrigido:** ao editar um serviço já concluído, a lista de encomendas vinha vazia e «Confirmar agendamento» não fazia nada; a encomenda do próprio serviço passa a entrar sempre na lista.
- **ELO:** a marca vermelha vazia no botão do ELO (o `hidden` perdia para a regra das pílulas) deixa de aparecer; espaço no fim do conteúdo para o botão não tapar a última linha. No prestador, «como agendo uma recolha?» abre «Agendar recolha» (antes respondia como ao cliente), um código REC-/ENT- mostra estado, data e responsável e abre o serviço, e «recolhas» resume as agendadas, em curso e sem responsável.
- Versão dos ficheiros 201 → 202; cache do service worker v294 → v295. Auditoria: 0 problemas. E2E de fumo (modo demonstração): 13 OK, 0 falhas.

## [Publicado na produção 18/12 ~12:00: migrações 20261218600000 e 20261218700000, Edge Functions localizar-recolha e pagamentos-aviso, merge do PR 146] — 18/12/2026 · Correções da análise técnica de 18/12 (N-01 a N-06)
Pedido da ana (18/12, «autorizo», depois do relatório da análise inicial). Publicado a 18/12 com autorização da ana («tens autorização»), pela ordem de `documentacao/ORDEM_DE_PUBLICACAO.md`.
- **N-01 (publicação):** `documentacao/ORDEM_DE_PUBLICACAO.md` (base de dados → Edge Functions → site) e `ferramentas/supabase/migracoes-em-falta.mjs`, que escreve uma consulta só de leitura com as migrações que a produção ainda não tem. `servidor-adaptador.js`: quando o site sai antes da migração (função ou coluna em falta: PGRST202, PGRST204, 42883, 42703), a aplicação mostra «Esta opção ainda não está ativa no servidor…» em vez do erro técnico. `PRODUCAO.md` passa a indicar `supabase/migrations` num projeto novo.
- **N-02 (preço da recolha), decisão da ana: «morada deve ser localizada no servidor».** Migração `20261218700000_recolha_localizada_servidor`: colunas `recolha_lat_srv`, `recolha_lon_srv`, `recolha_morada_srv` e `recolha_localizada_em`, que só o servidor escreve (`servico_recolha_localizada`, só service_role); gatilho `recolha_servidor`: `recolha_lat`/`recolha_lon` passam a ser sempre as do servidor, e só enquanto a morada não mudar; ao enviar, um pedido com recolha sem morada localizada (e prestador com armazéns ativos) chega sem preço automático, como pedido de cotação. Edge Function nova `localizar-recolha` (HERE, com o teto mensal partilhado; sem chave ou acima do teto usa o Photon), chamada por `servidor-adaptador.js` antes de `enviar_simulacao`. O cartão do pedido no prestador avisa quando a morada não foi localizada. Teste SQL `94_recolha_localizada_servidor.sql` (7) e `_testes/recolha.test.mts` (16).
- **N-03 (aviso da ifthenpay):** `pagamentos-aviso` com limite por IP (300 em 10 min) e por orderId (10 por hora); chave errada, encomenda desconhecida e valor diferente têm a mesma resposta (400 «recusado»), o motivo fica só no registo. 4 verificações novas em `producao.test.mts`. Publicar a função com OK.
- **N-04 (bloqueio de clientes):** a página antiga «Pedidos e contas» pede o motivo e usa `admin_cliente_estado`, como a ficha 360°.
- **N-05 (ligações e imagens do site):** migração `20261218600000_ligacoes_imagens_seguras` (regras NOT VALID): ligações sem «//» nem «/\» a seguir à primeira barra; imagem das novidades e logótipo dos prestadores só do armazenamento `site-publico` do projeto `wcggcpdiswbzrdpwgdpb`, sem «..». As mesmas regras no site (`site-conteudo.js`), na plataforma (`atualizacoes-plataforma.js`) e na consola (`site-publicacoes.js`). Teste SQL `93_ligacoes_imagens_seguras.sql` (4 verificações).
- **N-06 (pré-pedido do PostgREST):** regra 11 em `ferramentas/auditoria.cjs`: falha se uma migração apagar ou renomear `public.verificar_pedido` sem `reset pgrst.db_pre_request`. A configuração já era confirmada pelo teste 91.
- Versão dos ficheiros 200 → 201; cache do service worker v293 → v294.

## [Publicado na produção 18/12 (site, com o main)] — 18/12/2026 · Página inicial empresarial, fase 6 (redesign enterprise)
- `site/inicio.html` + `site/estilos/inicio-empresa.css` (novo, só no site; não mexe em `partilhado/estilos`): faixa de garantias sob a capa (prestadores verificados, pagamento por etapas, acompanhamento até ao fim, rota Portugal ⇄ São Tomé e Príncipe); secção «Destinos e rotas» (rota Lisboa → São Tomé com «Simular esta rota» já preenchido, guias de São Tomé e atalhos para outros destinos do simulador); secção «Para prestadores» (registo da empresa na Área do prestador); «Perguntas frequentes» com 6 respostas tiradas das regras atuais (pagamento por etapas e prestações, verificação de prestadores, estados da encomenda).
- Menu: Destinos, Prestadores e Apoio; «Como funciona» sai do menu de cima (continua logo abaixo da capa e no rodapé). Rodapé com «Destinos e rotas» e «Perguntas frequentes».
- Sem números nem prestadores inventados: saídas, prestadores e novidades continuam a vir só do gestor de conteúdos (`site_conteudo`). Botões em contorno (regra da casa). Traduções em inglês em `idioma-en.js`.
- Versão dos ficheiros 199 → 200 (cache).

## [Publicado na produção 18/12: migração 20261218500000 aplicada; site com o main] — 18/12/2026 · Gestor de conteúdos do site, fase 5 (redesign enterprise)
- Migração `20261218500000_cms_publicacoes` (script 49): `site_publicacoes` ganha `estado` (rascunho/publicado), `fixado` e `imagem` (só do armazenamento `site-publico/publicacoes/`). `inicio`/`fim` passam a data e hora, sem perder dados (o dia «até» continua incluído). `site_conteudo` e `plataforma_avisos` só mostram o que está publicado e dentro das horas; fixadas primeiro. A novidade leva `id`, `empresa_id` (só de prestadores aprovados), `imagem` e `fixado`.
- `site_conteudo_previa(p_id)`: o site como ficaria com esta publicação, mesmo em rascunho. Só administração com MFA.
- Consola, Site público → Novidades e avisos (`app/administracao/site-publicacoes.js`): lista com estado (rascunho, agendada, publicada, terminada, escondida), filtros e pesquisa; editor com imagem, fixar no topo, «Mostrar de»/«Até» com hora, «Guardar rascunho», «Publicar»/agendar e «Pré-visualizar no site». As novas começam em rascunho.
- Site: imagem opcional no cartão; selo de verificado pelo id do prestador; modo de pré-visualização (`?previa=`) com faixa «Só a administração vê esta versão».
- Teste SQL `92_cms_publicacoes.sql` (10 verificações). Versão dos ficheiros 198 → 199.

## [Publicado na produção 18/12 (site, com o main)] — 18/12/2026 · Novidades do site público com o design novo (pedido do Siber)
- `site/scripts/site-conteudo.js` e `site/estilos/site-conteudo.css`: cada novidade num cartão escuro (verde Elolog; saídas a azul, novos parceiros a azul-noite; o fundo escolhido na administração substitui a cor), avatar com anel, selo de verificado, «há quanto tempo» com relógio, etiqueta no canto, linha sob o título, assinatura «— quem publica» e botão «Saber mais» em pílula.
- O selo de verificado só aparece na Equipa Elolog e nos prestadores aprovados que o site já mostra. Não há indicador «em linha» (não temos esse dado). O botão só aparece quando a novidade tem ligação (ou é saída/parceiro).
- Versão dos ficheiros 197 → 198 (cache).

## [Publicado na produção 18/12: migração 20261218400000 aplicada; verificar-ficheiro e mapas-here publicadas às 08:15] — 18/12/2026 · Cliente bloqueado recusado pelo servidor (Conselho, revisão do PR 140)
- Antes, «Bloquear» só fechava a app: o cliente continuava a chamar as RPC e a escrever com o token que tinha.
- Migração `20261218400000_cliente_bloqueado` (script 48): `private.cliente_ativo`, pré-pedido `public.verificar_pedido` (`pgrst.db_pre_request`, HTTP 403 em todos os pedidos de cliente bloqueado ou eliminado), gatilho em `pedidos_pagamento` (Edge Function «pagamentos») e `admin_cliente_estado(p_cliente, p_bloquear, p_motivo)` com motivo obrigatório na auditoria (papéis admin e operador).
- Storage: política restritiva `storage_cliente_ativo` em `storage.objects`. Edge Functions `verificar-ficheiro` e `mapas-here` recusam cliente bloqueado (`_shared/cliente-ativo.ts`, modo fechado; publicar com OK do Siber).
- App: a ficha 360° do cliente pede o motivo e usa a função nova; `perfil-servidor.js` termina a sessão do cliente quando o servidor responde «conta bloqueada».
- Teste SQL `91_cliente_bloqueado.sql` (11 verificações) e 5 verificações novas em `seguranca.test.mts`.

## [Publicado na produção 18/12: migração 20261218300000 aplicada; site com o main] — 18/12/2026 · Clientes 360°, fase 4 (redesign enterprise)
- Migração `20261218300000_clientes_ficha` (script 47):
  - `admin_cliente_ficha(p_cliente)`: perfil, encomendas, simulações e propostas, pagamentos, documentos, ocorrências, tickets, pedidos do cliente e atividade, numa só leitura. Só administração com MFA; sem `preco_detalhe`, `pin_validacao_hash`, nem antes/depois da auditoria.
  - Gatilho `auditar_estado` em `clientes`: bloquear e desbloquear passam a ficar no registo de auditoria (antes só INSERT e DELETE), sem empresa_id.
- Ecrã: Clientes passa a grupo no menu, com «Todos os clientes» (`cc-clientes.js`: contagem por estado, pesquisa, filtros, CSV) e «Pedidos e contas» (página antiga, sem mudanças). Ficha 360° (`cc-cliente-ficha.js`) com separadores Resumo, Encomendas, Simulações, Pagamentos, Documentos, Apoio e Atividade; «Bloquear conta»/«Desbloquear» com confirmação.
- Teste SQL `90_clientes_ficha.sql` (8 verificações).

## [Publicado na produção 18/12: migração 20261218200000 aplicada; site com o main] — 17/12/2026 · Prestadores, fase 3 (redesign enterprise)
- Pedido do Siber (17/12 22:56, «Seguir» depois da fase 2). Migração `20261218200000_prestadores_ficha` (script 46):
  - `admin_prestador_ficha(p_empresa)`: uma leitura com dados, subscrição, classificação, equipa, armazéns, documentos, tarifas, encomendas, desempenho (avaliações e ocorrências) e apresentação no site. Só administração da ELOLog com MFA.
  - `site_prestador_apresentacao(p_empresa, p_acao, p_valor)`: destacar, retirar, subir, descer, ocultar, mostrar e texto de destaque. Só o papel admin; recusa prestadores sem aprovação e subscrição ativa.
  - Gatilho `so_disponiveis` em `site_definicoes` e `site_publicacoes`: a base de dados recusa acrescentar aos destaques, ou publicar sobre, um prestador fora de `empresas_disponiveis`, venha a escrita de onde vier (ecrã antigo «Site público» incluído). Um destacado que foi suspenso depois não impede guardar o resto.
  - Auditoria (`auditar`) em `site_definicoes`, `site_publicacoes` e `prestador_classificacao`, que não tinham.
- Ecrã: Prestadores > «Todos os prestadores» (`cc-prestadores.js`): lista única com contagem por estado, pesquisa, filtros e CSV; ficha 360° (`cc-prestador-ficha.js`) com separadores Resumo, Documentos, Armazéns, Serviços, Encomendas, Desempenho e Site. Aprovar, recusar, suspender e reativar usam `decidir_empresa` (motivo obrigatório para recusar e suspender). As páginas antigas de prestadores continuam no menu.
- Teste SQL `89_prestadores_ficha.sql` (13 verificações).

## [Publicado na produção 18/12: migração 20261218100000 aplicada; site com o main] — 17/12/2026 · Centro de Comando, fases 1 e 2 (redesign enterprise)
- Pedido do Siber (17/12 22:25, opção «Começar pelo Centro de Comando»): plano em https://claude.ai/artifact/DoRps4owDReRAqSDUZpFv7.
- Fase 1, componente `EloUI.tabela` (`app/comum/tabela.js`): pesquisa com espera de 300 ms, filtros, ordenação (aria-sort), paginação e exportação CSV (com proteção contra fórmulas) feitas no servidor; estados a carregar, vazio e erro com «Tentar de novo»; no telemóvel cada linha é um cartão, «Mais filtros» e «Ordenar por». `EloUI.ficha` = ficha lateral em `<dialog>` (Esc e foco nativos). Estilos em `app/administracao/centro-comando.css` (só tokens `--ds-*`, nada em `partilhado/`).
- Fase 2, páginas novas da administração (`app/administracao/cc-*.js`), todas só de leitura:
  - **Encomendas**: todas as encomendas de todos os prestadores (antes era preciso escolher a empresa), filtros por estado, prestador, suspensas e datas; «Ver ficha» abre a ficha da operação. Lê `encomendas` com a política `admin_plataforma_le` e as colunas autorizadas.
  - **Alertas e ocorrências**: função nova `admin_ocorrencias` (migração `20261218100000`, script 45), só administração com MFA, filtros e paginação no servidor, abertas e mais graves primeiro. O tratamento continua na ficha da encomenda.
  - **Registo de auditoria**: a tabela `auditoria` inteira (antes só os últimos 50), com filtros; «Ver» mostra antes → depois campo a campo, com campos sensíveis como «[oculto]».
  - **Rede logística**: saídas marítimas e armazéns de todos os prestadores.
  - Em demonstração, Encomendas usa os dados locais e diz que são de exemplo; as outras dizem «Disponível com sessão real» em vez de mostrar números.
- Menu da administração em 9 áreas (`menus-esquema.js`): Encomendas, Clientes, Prestadores, Operações, Rede logística, Financeiro (era «Subscrições»), Alertas e ocorrências, Auditoria e segurança; depois Comunicação, Relatórios, Site público e Configurações. Os botões antigos abrem as mesmas páginas. `pedido-contacto.js` e `encomendas-diretas.js` deixam de duplicar o botão quando ele muda de grupo.
- Teste SQL `88_admin_ocorrencias.sql` (9 verificações, incluindo recusa a funcionário, cliente, administrador sem MFA e anónimo).

## [Publicado na produção 17/12, script 42 + Edge Functions] — 17/12/2026 · Recuperar a aplicação de autenticação sem SQL
- Pedido do Siber (17/12): criar uma opção para recuperar o código quando a aplicação de autenticação deixa de funcionar (telemóvel novo ou entrada desatualizada, como a da Consola que exigiu o script 31).
- Migração `20261217980000_repor_aplicacao_autenticacao`:
  - `repor_aplicacao_autenticacao()` só com o código de reserva ou do email/SMS usado NESTA sessão. Apaga os fatores da aplicação da própria conta, termina as outras sessões e marca a reposição como pendente (`mfa_reposicoes`). Limite de 3 por hora, auditoria e aviso de segurança na conta, que também segue por email (`alerta_seguranca` → `emails_fila`).
  - Correção E1 do Conselho: enquanto a reposição está pendente, a sessão aal2 não conta como reforçada (`private.sessao_reforcada`, `gerar_codigo_reserva`, Edge Functions via `servico_reposicao_pendente`). Assim, quem só sabe a palavra-passe não ganha acesso registando a sua própria aplicação nessa janela.
  - `confirmar_reposicao_autenticacao()` termina a reposição: exige a aplicação nova confirmada (aal2) na mesma sessão que repôs, com o código ainda válido.
- Edge Functions: `_shared/seguranca.ts` (`nivelSessao`) passa a ignorar aal2 com reposição pendente (fail closed); 3 testes novos.
- Teste SQL `86_repor_aplicacao_autenticacao.sql` (11 verificações).
- Ecrã: no código de reserva (Consola e empresa) há a caixa «Configurar de novo a aplicação de autenticação»; no código por email da empresa, «Depois deste código, configurar de novo a aplicação». Depois aparece logo o QR novo; o código da aplicação nova confirma a reposição e entra.
- Produção: script `42_repor_aplicacao_autenticacao.sql` corrido pelo Siber; gerir-equipa v30, criar-prestador v23, email-caixa v27 e gerir-funcionarios v32 publicadas do main. Conselho: conforme.
- Migração `20261217990000_funcoes_sem_cr_4` (script 43, aplicada na produção): tira os CR que o SQL Editor deixou nas 4 funções da 980000; não muda comportamento.

## [Publicado na produção 18/12 (site, com o main)] — 17/12/2026 · Lembrete ao cliente para escolher o plano de prestações
- Recomendação do Conselho ao PR 136, pedida pelo Siber («sim», 22:16): em «Ver estado do pedido», enquanto não há plano e falta pagar, o cliente vê uma nota: ainda não escolheu se quer pagar em prestações; se escolher, as datas contam do dia da escolha; o pagamento total é preciso antes da Expedição.
- Janela do plano: diz que as datas contam a partir de hoje (sem plano) ou do dia da 1.ª escolha (com plano).
- Só ecrã (`app/comum/plano-prestacoes.js`); sem migração nem script de produção.

## [Publicado na produção 18/12: migração 20261218000000 aplicada; site com o main] — 17/12/2026 · Prestações contam da escolha do plano
- Decisão do Siber (17/12 22:03): as prestações contam a partir da data em que o plano é escolhido, não da aceitação nem da criação da encomenda. No teste real (ELO_DEMO-000003) uma encomenda aceite a 02/12 ficava com prestações já vencidas no dia da escolha.
- Migração `20261218000000_prestacoes_desde_escolha`: `opcoes_prestacoes` e `escolher_plano_prestacoes` usam âncora = momento da 1.ª escolha (`now()`); mudar de plano depois mantém a âncora da 1.ª escolha. Planos já escolhidos não mudam. Só muda a linha da âncora nos dois corpos.
- Ecrã do prestador (Regras de cobrança › Prestações): coluna «Dias desde a escolha do plano» (era «desde a aceitação»).
- Teste SQL `87_prestacoes_desde_escolha.sql` (7 verificações).
- Produção: script `44_prestacoes_desde_escolha.sql`.

## [Publicado na produção: migração 20261217970000 aplicada; Edge Functions publicadas a 17/12 às 18:47] — 17/12/2026 · Correções da auditoria, fase C3: limites por IP e webhooks (AUD-028, AUD-032)
- `_shared/validar.ts` `ipDoPedido`: o IP para os limites vem só de `cf-connecting-ip` (ou `x-real-ip`), escritos pela rede da Supabase/Cloudflare; o `x-forwarded-for` deixa de contar, porque o cliente podia escrever um IP diferente em cada pedido e fugir ao limite. `seguimento`, `validar-documento`, `recuperar-acesso` e `entrar-funcionario` passam a usar a mesma função (como já fazia `registar-prestador`). Testes em `_testes/fn.test.mts`.
- Novo `_shared/destino-webhook.ts` (AUD-032): antes de cada entrega o nome do destino é resolvido (A e AAAA) e recusado se algum endereço for interno (privado, loopback, link-local, CGNAT, multicast, ULA, IPv4 mapeado/NAT64/6to4) ou se o DNS não responder (falha fechada); IP literal e formas numéricas estranhas também são verificados. Lista opcional de anfitriões permitidos no segredo `WEBHOOKS_DESTINOS_PERMITIDOS` (ex.: `erp.cliente.pt,*.parceiro.com`). Continua sem seguir redirecionamentos. Risco residual: DNS rebinding entre a verificação e a ligação (a lista de permitidos reduz). Novo `_testes/webhooks.test.mts` (48).
- Ecrã da reconciliação: os meses e o «hoje» passam a ser os de Lisboa (como `reconciliacao_mensal`), e a lista usa a data de criação quando o pagamento não tem `pago_em`, como o resumo.
- Migração `20261217970000_funcoes_sem_cr_3`: tira os CR que o SQL Editor deixou em `historico_cliente` (script 40). Script 41.
- Publicar as Edge Functions `seguimento`, `validar-documento`, `recuperar-acesso`, `entrar-funcionario`, `registar-prestador` e `webhooks` só com OK do Siber.

## [Publicado na produção 17/12, script 40] — 17/12/2026 · Correções da auditoria, fase C2: histórico do cliente e ecrã da reconciliação (AUD-025, AUD-082)
- Migração `20261217960000_historico_cliente`: o cliente deixa de ler `encomenda_historico` diretamente (política `enc_historico_empresa` só para a equipa da empresa, com as regras de `encomendas`); lê pela função `historico_cliente(encomendas)`, que devolve só estado anterior/novo, responsável, observação e data (sem `motivo_excecao`, funcionário nem documentos). A observação continua visível ao cliente, como até aqui. Teste 85 (6). Script 40, a correr ANTES do merge (a app antiga só deixa de mostrar o último passo ao cliente).
- `app/cliente/sincronizar.js` usa `historico_cliente`.
- Novo ecrã Financeiro › Reconciliação (`app/prestador/reconciliacao-servidor.js`): resumo do mês por moeda e conferência de cada pagamento/reembolso com a referência e a data do extrato (`reconciliar_pagamento`). Só com sessão real.
- `docs/audit/08`: AUD-025, 027 e 082 marcados como corrigidos na produção.

## [Publicado na produção 17/12 13:31, scripts 37–39] — 17/12/2026 · Correções da auditoria, fase C: privacidade da encomenda, entrada da empresa, reconciliação (AUD-025, AUD-027, AUD-082)
- Migração `20261217930000_encomendas_colunas_privadas` (AUD-025, decisão E6 = não): `authenticated` lê `encomendas` só por colunas; `preco_detalhe` (comissão, líquido do prestador, regra) e `pin_validacao_hash` deixam de sair pela API e pelo tempo real. A equipa continua a ver a comissão pelas funções do servidor. `listarEncomendas` passa a pedir colunas explícitas. Teste 82 (9); testes 02, 57 e 81 ajustados para não usarem `select *`. Script 37.
- Migração `20261217940000_empresa_bloqueio_por_utilizador` (AUD-027): as palavras-passe erradas da empresa contam por utilizador com sessão (5 em 15 min bloqueiam só esse utilizador); `validar_empresa` fica só para a chave de serviço (nem anónimos nem contas de cliente); o funcionário só testa a palavra-passe da sua própria empresa. `validarEmpresa` retirada do adaptador (já não era usada). Na app, o 1.º passo (empresa) já não chama o servidor: a palavra-passe da empresa é verificada no 2.º passo, depois da entrada do funcionário; se estiver errada, a app volta ao 1.º passo. Teste 83 (6). Script 38.
- Migração `20261217950000_reconciliacao_pagamentos` (AUD-082): `reconciliar_pagamento` (admin da empresa/financeiro, só movimentos pagos, uma vez, com referência e data do extrato, auditado) e `reconciliacao_mensal` (por moeda: recebido, reembolsado, líquido, reconciliados, comissão devida/faturada/paga). Sem ecrã ainda. Teste 84 (10). Script 39.
- Ordem na produção: merge e publicação da app primeiro; depois scripts 37 → 38 → 39 (a app antiga usa `select *` e chama `validar_empresa` como anónimo).

## [Publicado na produção 17/12, scripts 32–36] — 17/12/2026 · Correções da auditoria, fase D: declaração de carga (AUD-072)
- `app/prestador/manifestos.js`: a declaração de carga deixa de mostrar um «QR» desenhado ao acaso com «Validar na Elolog» (não validava nada); mostra a referência do documento em texto. Os valores declarados e os totais aparecem na moeda da encomenda (EUR ou STN), no ecrã, na impressão e no texto exportado. Pacote regenerado. E2E de fumo local: 13 OK.

## [Publicado na produção 17/12, scripts 32–36] — 17/12/2026 · Correções da auditoria, fase B: higiene de privilégios e funções (AUD-033, AUD-077, AUD-078)
- Migração `20261217920000_higiene_privilegios`: tabelas, sequências e funções novas em `public` deixam de nascer com acesso para `authenticated`, e as funções novas deixam de ser executáveis por PUBLIC (anon incluído), a pedido do Conselho; cada migração concede o que precisa; DELETE retirado onde nenhuma política permite apagar (a RLS já o recusava); `viatura_info` com `search_path` fixo; funções sem CR.
- Novo teste SQL `81_higiene_privilegios.sql` (8). Script de produção `elolog-producao/36_higiene_privilegios.sql`.

## [Publicado na produção 17/12, scripts 32–36] — 17/12/2026 · Correções da auditoria, fase A5: estados finais e dados da encomenda (AUD-023, AUD-071, AUD-024)
- Migração `20261217910000_encomendas_estados_finais`: encomenda levantada ou cancelada já não muda preço, rota nem dados da carga; depois de Expedição a API já não muda rota, carga, destinatário nem valor declarado (as funções do servidor mantêm as suas regras); receção no armazém só até Armazenamento.
- A API deixa de escrever o hash do PIN e a assinatura da encomenda. O portão de Armazenamento das encomendas de terreno passa a aceitar o comprovativo de recolha assinado, que é o que a app recolhe (antes só passava com escrita direta dessas colunas).
- A auditoria das encomendas passa a registar mudanças de rota, carga, cliente, destinatário, valor declarado, observações, morada e data.
- Atenção: depois de «Levantado» nem a ELOLog muda o preço; corrige-se só por reembolso.
- Novo teste SQL `80_encomendas_estados_finais.sql` (15). Script de produção `elolog-producao/35_encomendas_estados_finais.sql`.

## [Publicado na produção 17/12, scripts 32–36] — 17/12/2026 · Correções da auditoria, fase A4: tarifas W/M e por contentor (AUD-081)
- Migração `20261217900000_tarifa_wm_contentor`: W/M cobra a maior de peso em toneladas ou volume em m³ (1 t = 1 m³, ajustável na tarifa com `wmKgPorM3`); «por contentor» cobra por unidade. Antes ambos cobravam só m³. `preco_com_tarifa` usa a mesma regra. Peso, volume, quantidade e fixo não mudam. A produção não tinha tarifas destes tipos.
- Novo teste SQL `79_tarifa_wm_contentor.sql` (16). Script de produção `elolog-producao/34_tarifa_wm_contentor.sql`.

## [Publicado na produção 17/12, scripts 32–36] — 17/12/2026 · Correções da auditoria, fase A3: provas operacionais sem apagar (AUD-070)
- Migração `20261217800000_provas_sem_apagar`: entregas, recibos de armazém, declarações de carga, manifestos e trabalhos de terreno deixam de se apagar pela API (políticas FOR ALL substituídas por INSERT + UPDATE com as mesmas condições de antes; o INSERT de declarações, manifestos e trabalhos de terreno continua a exigir só a empresa). Encomendas só saem de um manifesto em rascunho, como a app já fazia.
- Gatilho `private.auditar_prova`: alterações e remoções destas 6 tabelas ficam em `auditoria` com empresa, utilizador, antes e depois (sem o hash do PIN).
- Novo teste SQL `78_provas_sem_apagar.sql` (14). Script de produção `elolog-producao/33_provas_sem_apagar.sql`.

## [Publicado na produção 17/12, scripts 32–36] — 17/12/2026 · Correções da auditoria, fase A2: navios e tarefas automáticas no GitHub (AUD-069, AUD-031)
- `servidor/supabase/functions/navios-ais` e `navios-mst`: código copiado da produção (v29 e v9) sem alterações. Continuam sem tarefa automática, como na produção.
- Novo teste `_testes/navios.test.mts` (24 verificações das funções puras: ETA, posições, rota PT⇄STP, MyShipTracking).
- Migração `20261217700000_cron_completo`: `private.agendar_tarefas` cria as 8 tarefas da produção; nova `private.agendar_tarefas_extra` (seguimento, terreno, webhooks, automação, conformidade), só para o dono. Na produção regrava as 5 tarefas com os mesmos comandos (md5 iguais aos de 17/12); no CI não agenda nada.
- Novo teste SQL `77_cron_completo.sql` (13). Script de produção `elolog-producao/32_cron_completo.sql`.

## [No main, só documentação: a pasta docs não vai para o site] — 17/12/2026 · Auditoria técnica integral (só leitura)
- Novos documentos `docs/audit/01-ARQUITETURA.md` … `10-RELATORIO-FINAL.md` e anexos de 16/12. Estado verificado dos 68 problemas de 16/12 e 14 novos (AUD-069…082). Sem correções.
- Novo teste SQL `76_matriz_isolamento.sql` (16): matriz de isolamento gerada do catálogo (todas as tabelas de `public`; 5 papéis de outra empresa; cliente contra cliente; anónimo; 6 RPCs). 0 fugas.
- `.assetsignore`: a pasta `docs` não é publicada no Cloudflare (o relatório descreve vulnerabilidades abertas).
- Sem migração nem script de produção.

## [Publicado na produção (site, com o main)] — 17/12/2026 · Código da aplicação de autenticação no 2.º passo da entrada
- Pedido do Siber (17/12): os códigos da aplicação de autenticação não eram aceites e o ecrã dava a entender que o 1.º código vinha por email.
- Diagnóstico (registos da Supabase, só leitura): o servidor recusa os códigos da conta da Consola desde 15/11 (último aceite a 09/11); no mesmo telemóvel, a 10/12, o código da conta da empresa foi aceite 2 minutos antes. A hora do telemóvel está certa: a entrada da Consola na aplicação já não corresponde ao servidor. Correção da conta: script `31_repor_autenticador_consola.sql` (corre o Siber), que apaga só esse fator; na entrada seguinte aparece o QR para configurar de novo.
- Administrador da empresa (`mfa-empresa.js`): o título, o rótulo e o texto dizem de onde vem o código: «Código da aplicação de autenticação» / «Código do email» / «Código do SMS». Com a aplicação, o texto indica a entrada a usar (o email da conta) e diz que não é um código enviado por email. Ligação passa a «Não consegue usar a aplicação? Receber um código por email». O texto do ecrã anterior já não fica à vista enquanto a verificação se prepara.
- Consola (`login.js`, `servidor-adaptador.js`): o 2.º passo passa a «Código da aplicação de autenticação», com o email da entrada a usar. Código recusado: a mensagem explica a causa provável (entrada errada ou hora do telemóvel) e lembra o código de reserva.
- Inglês dos textos novos em `idioma-app.js`. Sem alterações à base de dados.

## [Publicado na produção (site, com o main)] — 17/12/2026 · Teste real das prestações (cliente): duas correções
- Teste no Chrome do Siber, com sessão real da cliente Line Ilheu, na ELO_DEMO-000003 (225 €). O plano de 3 prestações ficou guardado (`encomenda_planos`, n=3: 74,99 + 74,99 + 75,02 €) e o calendário aparece na encomenda com «Mudar plano de prestações».
- `app/cliente/apoio-acompanhamento.js`: a atualização automática (a cada 60 s e ao voltar ao separador) redesenhava a lista e fechava a encomenda que o cliente tinha aberto, às vezes no momento do clique, que então ia parar à linha de baixo. Agora as encomendas abertas continuam abertas depois de cada atualização (`data-codigo` em cada cartão).
- `app/cliente/sincronizar.js`: as encomendas e os pagamentos que vieram do servidor e já lá não existem são retirados do navegador. Até agora ficavam para sempre: a cliente continuava a ver a ELO_SOIM-000005 (apagada na limpeza de 16/12) e um «pagamento por fazer» de 39,58 € com botões Multibanco e MB WAY. Só se limpa quando as listas lidas do servidor estão completas (menos de 100 simulações e menos de 200 encomendas).

## [Em uso: workflow no main, ensaios de 17/12 e 18/12 com êxito] — 17/12/2026 · AUD-022 Ensaio de reposição da cópia de segurança
- `copia-seguranca.yml`: novo job `ensaio`, que corre às segundas-feiras e em cada execução manual. Decifra a cópia acabada de fazer, repõe-a numa base Supabase descartável na máquina do GitHub, pelo mesmo método do `documentacao/COPIAS_DE_SEGURANCA.md`, e compara as contagens de linhas tabela a tabela com `ferramentas/supabase/ensaio-reposicao.py`. Não liga à produção e não mostra dados: o resumo da execução só tem nomes de tabelas e contagens. Apaga a cópia decifrada no fim.
- 1.º ensaio (17/12): repor o `data.sql` completo como `postgres` falha em `storage.buckets_vectors`. O método passa a retirar sempre os blocos COPY do esquema `storage` (`ensaio-reposicao.py filtrar`), porque os buckets e ficheiros voltam no passo 4. O ensaio repõe como `postgres` e usa `supabase_admin` só para ler as contagens.
- O CLI do Supabase fica fixado na versão 3.5.0 (era `latest`), a mesma do CI. As ações também ficam fixadas por SHA, porque este workflow tem segredos de produção.
- Documentação atualizada: o repositório é privado e o ensaio passa a ser automático. Os ficheiros do Storage continuam a ensaiar-se à mão uma vez por trimestre.

## [Publicado na produção: site com o main; recuperar-acesso publicada a 17/12 18:47] — 17/12/2026 · Botões da administração sem servidor (Siber: «ligar 2, esconder 7»)
- Novo `app/administracao/botoes-servidor.js` (depois de `administracao/servidor.js` no pacote). Só em sessão real de administrador; o modo de demonstração fica igual.
- «Redefinir palavra-passe» de um prestador: envia ao email oficial da empresa a ligação e o código para escolher nova palavra-passe (Edge Function `recuperar-acesso`, ação `empresa_pedir` com o id; só empresas aprovadas). A administração nunca vê nem define a senha. Sem alteração à Edge Function.
- «Comprovativo» de um recibo pago (`faturas_plataforma`): PDF gerado no navegador com o modelo já existente. Só em euros; recibos em STN recusados com aviso. É um comprovativo, não uma fatura (ADR-013). A leitura dos recibos passa a pedir também `origem` (coluna existente desde 09/12).
- Escondidos em sessão real (classe `body.admin-servidor`, regra em `visual-v19.css`): Criar prestador, Eliminar prestador, Enviar comprovativo por email, Nota de crédito, + Emitir fatura, Carregar e Descarregar fatura licenciada. O código continua (modo de demonstração e aviso de reserva em `NAO_LIGADAS`).
- Sem migração nem script de produção.

## [Publicado na produção (site, com o main)] — 17/12/2026 · Revisão de botões, ligações e textos inacabados
- Teste automático de ~1 560 botões nos 4 perfis (modo de demonstração): nenhum erro de JavaScript nem botão sem reação.
- Centro de comando (administração): o aviso «Decidir sobre as encomendas» abria um ecrã em branco quando a página «Encomendas diretas» ainda não tinha sido aberta pelo menu. Agora abre-a sempre (`elologEncDiretasGestao.abrir()`).
- Administração (sessão real): o aviso ao entrar dizia que «as restantes páginas são dados locais de demonstração», o que já não é verdade. Passa a «Administração ligada ao servidor.».
- Prestador › Aprovação (sessão real): a lista «Outras encomendas (servidor)» dizia «Só leitura nesta fase: o acompanhamento… ainda não está ligado ao servidor», também já falso. Agora explica que cada uma se acompanha pela «Ficha» (botão que já existia em cada cartão).
- Botões (só CSS da plataforma, `app/comum/visual-v19.css`; o site público não muda): ações dos cartões com raio de 6 px como os outros botões; «Bloquear» (clientes) em vermelho de risco; «Avançar estado» em verde; «Ver estado do pedido» e as etiquetas do painel com alvo mínimo de 24 px.
- Sem migração nem script de produção.

## [Publicado na produção (site, com o main)] — 17/12/2026 · AUD-036 Formulário de comissão só com «Incluída no preço»
- O formulário de regra de comissão (Tarifários › Regras de cobrança › Comissões) ainda oferecia «Taxa de serviço à parte», que o servidor recusa desde a migração `20261216950000` (CHECK `regras_comissao_apresentacao`). Agora mostra só «Incluída no preço do prestador» e grava sempre `incluida`.
- Servidor: o ramo `separada` dos motores de preço (7 funções) fica como está. Nunca é executado (0 regras, 0 encomendas e 0 simulações com `separada` na produção a 17/12) e reescrever as funções de preço só para o tirar traz mais risco do que ganho.
- Sem migração nem script de produção.

## [Publicado na produção: migração 20261217600000 aplicada; site com o main] — 17/12/2026 · AUD-014 Marcar a fatura da comissão como paga
- Nota do Conselho ao PR 120. Nova função `marcar_fatura_comissao_paga(fatura, data, referência)`:
  - só administradores da ELOLog; só faturas de comissão no estado «emitida» (anuladas e já pagas são recusadas);
  - data obrigatória, nem futura nem anterior ao 1.º dia do mês seguinte ao da comissão; referência do pagamento obrigatória (3 a 120 caracteres);
  - grava `paga_em` e `referencia_pagamento` (colunas novas em `faturas_plataforma`, vazias nas faturas de subscrição), regista auditoria e avisa o administrador e o financeiro da empresa.
- CHECK `faturas_comissao_paga_dados`: uma fatura de comissão paga tem sempre data e referência.
- Uma fatura paga continua a não se anular aqui (correção por nota de crédito no programa de faturação).
- Ecrã: botão «Marcar como paga» ao lado de «Anular fatura», com data (hoje por omissão) e referência.
- Migração `20261217600000_fatura_comissao_paga`; script `elolog-producao/30_fatura_comissao_paga.sql`. Testes: novo `75_fatura_comissao_paga.sql` (16); `72` ajustado ao CHECK.

## [Publicado na produção: migração 20261217500000 aplicada; site com o main] — 17/12/2026 · Aviso ao cliente num pagamento que chega a uma encomenda cancelada
- `servico_confirmar_pedido`: quando um pagamento online (aviso da ifthenpay) chega a uma encomenda já cancelada, o cliente deixa de ler «A encomenda está paga» e passa a ler que a encomenda está cancelada e que o valor vai ser devolvido.
- Nesse caso não se calcula excesso nem se cria um segundo reembolso: o gatilho `pagamento_depois_cancelar` (20261216970000) já cria o reembolso pendente do valor todo e avisa o financeiro. Também não sai o aviso de «pedido expirado». Para encomendas não canceladas nada muda.
- Migração `20261217500000_pagamento_cancelada_aviso`; script `elolog-producao/29_pagamento_cancelada_aviso.sql`. Testes: novo `74_pagamento_cancelada_aviso.sql` (5).

## [Publicado na produção: migração 20261217400000 aplicada; site com o main] — 17/12/2026 · Cancelamento pedido pela ELOLog (C1)
- Decisão do Siber (17/12, 00:12): o administrador da ELOLog abre o pedido de cancelamento, com motivo, e o prestador conclui-o em «Cancelar encomenda» (pode reter parte, como antes). Se o prestador não cancelar em 48 horas, o administrador da ELOLog conclui com devolução total.
- Tabela `cancelamento_pedidos`: um pedido aberto por encomenda; leitura pela empresa e pela plataforma; sem escrita direta.
- Funções novas: `pedir_cancelamento`, `retirar_pedido_cancelamento`, `concluir_cancelamento_plataforma` (só depois de 48 h; retido 0) e `pedido_cancelamento` (leitura). Só para encomendas em estados que ainda se podem cancelar.
- O corpo do cancelamento passa para `private.cancelar_nucleo`, sem mudar as regras. `cancelar_encomenda` mantém a assinatura e as verificações. Um gatilho fecha o pedido quando a encomenda fica cancelada.
- Ecrã: na ficha da operação, o administrador da ELOLog vê «Pedir cancelamento», «Retirar pedido» e «Cancelar com devolução total». O prestador vê o aviso com o motivo e o prazo.
- Migração `20261217400000_cancelamento_plataforma`; script `elolog-producao/28_cancelamento_plataforma.sql`. Testes: novo `73_cancelamento_plataforma.sql` (29).

## [Publicado na produção: migração 20261217300000 aplicada; site com o main] — 17/12/2026 · AUD-014 Anular a fatura mensal da comissão
- Recomendação 4 do Conselho ao PR 118. Nova função `anular_fatura_comissao(fatura, motivo)`:
  - só administradores da ELOLog, com motivo obrigatório (mínimo 5 caracteres);
  - só faturas de comissão no estado «emitida»; uma fatura já paga corrige-se com nota de crédito no programa de faturação;
  - passa a fatura a «anulada», desliga-lhe os lançamentos (voltam a «Por emitir») e regista auditoria e aviso à empresa;
  - o número anulado fica guardado e não pode ser reutilizado.
- `private.so_acrescentar`: o `fatura_id` de um lançamento só se limpa quando a fatura ligada já está anulada.
- Políticas de `faturas_plataforma`: as faturas de comissão já não se criam, alteram nem apagam diretamente pela API, só pelas duas funções.
- Ecrã: botão «Anular fatura» nas linhas com fatura emitida, com motivo e lembrete para anular também no programa de faturação.
- Migração `20261217300000_anular_fatura_comissao`; script `elolog-producao/27_anular_fatura_comissao.sql`. Testes: novo `72_anular_fatura_comissao.sql` (18).

## [Publicado na produção: migração 20261217200000 aplicada; site com o main] — 17/12/2026 · AUD-014 Fatura mensal da comissão (registo manual)
- Decisão do Siber (16/12, 23:34; D3): a fatura mensal da comissão emite-se à mão no programa de faturação atual, com base no resumo mensal do servidor. A ligação ao InvoiceXpress fica para depois, porque ainda faltam a conta, a chave da API e as regras de IVA e de STP.
- Nova função `registar_fatura_comissao(empresa, mês, moeda, número)`:
  - só pode ser usada pelos administradores da ELOLog e só para meses já terminados;
  - junta os lançamentos ainda sem fatura até ao fim desse mês e exige um total positivo;
  - cria a fatura em `faturas_plataforma` (origem comissão, estado emitida, com o número indicado) e liga-lhe os lançamentos;
  - há uma só fatura por empresa, mês e moeda;
  - avisa o administrador e o financeiro da empresa e fica registada na auditoria.
- Ecrã: em Comissões por prestador, as linhas de um mês já terminado que estejam «Por emitir» têm o botão «Registar fatura». No extrato do prestador, o estado passa a «Emitida» com o número.
- Migração `20261217200000_fatura_comissao_manual`; script `elolog-producao/26_fatura_comissao_manual.sql`.
- Testes: novo `71_fatura_comissao_manual.sql` (13).

## [Publicado na produção: migração 20261217100000 aplicada; site com o main] — 17/12/2026 · AUD-013 Prestações: ecrãs e ajustes do servidor
- Prestador, em Financeiro › Regras de cobrança, novo separador «Prestações». Em cada plano (2, 3, 4, 6) define a percentagem e os dias de cada prestação e se o oferece. Guardar cria uma versão nova, com motivo, e o histórico de versões fica visível. As regras de validação são as mesmas do servidor.
- Cliente: em «Ver estado do pedido», o botão «Pagar em prestações» (ou «Mudar plano») aparece por baixo do calendário, até haver pagamentos.
- Equipa: na ficha da operação, separador Financeiro, o botão «Escolher/Mudar plano de prestações». Depois do 1.º pagamento, só o administrador da empresa ou o financeiro podem mudar o plano, com motivo.
- A janela de escolha mostra cada plano com os valores e as datas. Também avisa quando a 1.ª prestação fica abaixo do pagamento mínimo.
- Servidor (recomendações do Conselho ao PR 116):
  - uma encomenda sem preço não aceita plano;
  - `opcoes_prestacoes` devolve o `minimo`;
  - a encomenda procura-se por id ou por código, sem ler a tabela toda.
  - Migração `20261217100000_prestacoes_ajustes`; script `elolog-producao/25_prestacoes_ajustes.sql` (corre depois do 24).
- `9b_apagar_demo.sql` passa a apagar também os planos das encomendas de demonstração (nota do Conselho).
- Testes: novo `70_prestacoes_ajustes.sql` (5).

## [Publicado na produção: migração 20261217000000 aplicada; site com o main] — 17/12/2026 · AUD-013 Prestações com percentagens do prestador (servidor)
- Decisões do Siber (16/12, 23:09 e 23:13; D2): 2, 3, 4 ou 6 prestações com percentagens e prazos definidos por cada prestador; o cliente escolhe o plano (ou a equipa, nas encomendas do prestador); antes do 1.º pagamento qualquer um muda, com aviso à outra parte; depois, só o administrador da empresa ou o financeiro, com motivo. Proposta `auditoria-2026-12-16/PROPOSTA_D2_prestacoes.md`, parecer do Conselho 8,0 com correções.
- Novas tabelas `condicoes_pagamento` (versões só de acrescentar, regras validadas no servidor: soma 100, 1.ª ≥ 25 %, dias de 0 a 365 a subir) e `encomenda_planos` (plano congelado com versão, âncora e histórico `ajustes`). Sem condição registada vale a condição geral (1.ª ≥ 25 %, partes iguais, 30 dias).
- Novas funções `opcoes_prestacoes`, `escolher_plano_prestacoes`, `guardar_condicao_pagamento`. `pagamento_estado` passa a devolver a condição e o calendário (paga, parcial, vencida, por pagar). O calendário só informa: as exigências de Armazenamento e Expedição e o mínimo de cada pagamento ficam iguais. Comissão inalterada.
- Mudança de preço: o que falta é repartido pelas prestações em aberto, na proporção das percentagens; abaixo do pago o plano não muda.
- Migração `20261217000000_prestacoes_prestador`; script de produção `elolog-producao/24_prestacoes_prestador.sql`. Ecrãs num PR separado.
- Testes: novo `69_prestacoes_prestador.sql` (37).

## [Publicado na produção: migração 20261216990000 aplicada; site com o main] — 16/12/2026 · Comissão de 3 % sobre o valor retido num cancelamento
- Decisão do Siber (16/12, 22:46; nota C4 do Conselho ao PR 112): quando o prestador retém parte do que o cliente pagou, a ELOLog cobra 3 % do valor retido. Só em encomendas aceites com comissão congelada (as aceites sem regra continuam sem comissão).
- `cancelar_encomenda` acerta o livro de comissões (nova origem `cancelamento`): sem débito, lança 3 % do retido; já paga a 100 % (com débito da comissão normal), estorna a diferença até ficar 3 % do retido. Retido 0 = comissão 0. A resposta e a auditoria passam a trazer `comissao`.
- Numa encomenda cancelada, reembolsos concluídos e pagamentos tardios já não mexem na comissão (`comissao_lancar`).
- Ecrãs: o campo «Valor retido» avisa dos 3 % quando a encomenda tem comissão; o extrato de comissões mostra «Cancelamento: 3 % do valor retido» e «Acerto do cancelamento (estorno)».
- A percentagem é uma constante na função `private.comissao_cancelamento`; mudá-la exige nova migração.
- Migração `20261216990000_cancelar_comissao_retido`; script de produção `elolog-producao/23_cancelar_comissao_retido.sql`.
- Testes: novo `68_cancelar_comissao_retido.sql` (18).

## [Publicado na produção: migração 20261216980000 aplicada; site com o main] — 16/12/2026 · Reter valor ao cancelar: só administrador da empresa ou financeiro
- Decisão do Siber (16/12, 22:22; nota C2 do Conselho ao PR 112): em `cancelar_encomenda`, reter mais de 0 € exige o papel administrador da empresa ou financeiro. O operador continua a cancelar, mas só com devolução total. Na ficha, o campo «Valor retido» só aparece a esses papéis; aos outros, a janela explica que o valor fica todo como reembolso pendente.
- Migração `20261216980000_cancelar_reter_papel`; script de produção `elolog-producao/22_cancelar_reter_papel.sql`.
- Testes: `66` passa a 20 verificações (operador a reter é recusado; o administrador retém).

## [Publicado na produção: migração 20261216970000 aplicada; site com o main] — 16/12/2026 · AUD-023 (parte): encomenda cancelada não aceita pagamentos
- Nota C3 do Conselho ao PR 112. Não se cria pedido de pagamento online (gatilho `pedido_encomenda_cancelada`) nem um utilizador regista pagamentos de escritório ou terreno (gatilho `pagamento_encomenda_cancelada`) numa encomenda cancelada. Os reembolsos continuam.
- Se entrar dinheiro de um pedido feito antes do cancelamento (aviso da ifthenpay), o pagamento fica registado e o servidor cria um reembolso pendente do mesmo valor e avisa o financeiro e o administrador (gatilho `pagamento_depois_cancelar`).
- Migração `20261216970000_pagamentos_encomenda_cancelada`; script de produção `elolog-producao/21_pagamentos_encomenda_cancelada.sql`.
- Testes: novo `67_pagamentos_encomenda_cancelada.sql` (11).

## [Publicado na produção: migração 20261216960000 aplicada; site com o main] — 16/12/2026 · AUD-015 Cancelamento com consequências; D8
- **AUD-015 · Cancelar encomenda**: decisão do Siber (16/12, 21:44). Nova função `cancelar_encomenda(encomenda, motivo, retido, documentos)`, a única forma de cancelar (gatilho `encomenda_cancelar_so_funcao`). Quem cancela indica o motivo e quanto retém do que o cliente pagou (0 = devolução total); o resto fica como reembolso pendente (concluído em Pagamentos), os trabalhos de terreno em aberto são cancelados, os pedidos de pagamento pendentes expiram e o financeiro, o administrador da empresa e o cliente são avisados. Recusa enquanto houver numerário de terreno por confirmar. Mesmas transições e papéis de antes (`avancar_encomenda`).
- Ecrãs: na ficha da operação, «Cancelar encomenda» pede o motivo e, se houver pagamentos, o valor retido. Rejeitar na aprovação e mudar o estado para «Cancelada» no ecrã de estado passam pela nova função sem valor retido (para reter parte, cancelar na ficha).
- **D8 · AUD-060**: decisão do Siber (16/12, 21:42): «Recolha por atribuir» (`agendamento`) mantém-se como passo interno da etapa Recolha. Sem mudanças no código.
- Migração `20261216960000_cancelar_encomenda`; script de produção `elolog-producao/20_cancelar_encomenda.sql`.
- Testes: novo `66_cancelar_encomenda.sql` (19).

## [Publicado na produção: migração 20261216950000 aplicada; site com o main] — 16/12/2026 · AUD-034, AUD-035 e AUD-036
- **AUD-034 · Receção no armazém**: `encomenda_rececao_armazem` passa a exigir um armazém ativo da própria empresa quando ela tem armazéns ativos (antes aceitava nulo ou um armazém de outra empresa). Sem armazéns ativos continua a aceitar a receção sem armazém. O ecrã já pedia o armazém.
- **AUD-035 · Comissão com a regra desligada**: decisão do Siber (16/12, 21:18): uma encomenda aceite com a regra ativa paga a comissão congelada quando chega a 100 %, mesmo que a regra tenha sido desligada entretanto. Desligar só afeta encomendas aceites depois. Exceções por encomenda: «Alterar comissão» (só administradores, com motivo). Substitui a regra de 05/12 «desativar trava débitos novos» (INT-31). O texto do formulário de comissões passa a dizer «Ligar ou desligar conta só para as encomendas aceites a partir desse momento».
- **AUD-036 · Comissão só incluída**: `regras_comissao.apresentacao` só aceita `'incluida'` (decisão de 04/12). Na produção a única regra já é `'incluida'`.
- Migração `20261216950000_rececao_armazem_comissao_incluida`; script de produção `elolog-producao/19_rececao_armazem_comissao.sql`.
- Testes: novo `65_rececao_armazem_comissao.sql` (9); `28` passa a usar uma regra de rota «incluída» (16,50 € retidos, cliente paga 330 €); `42` caso 11 passa a verificar que «separada» é recusada; `46` INT-30b passa a esperar o débito de 6 € pela regra congelada desligada; `46` INT-31g passa a esperar o débito de 9,60 € pela regra congelada (num sub-bloco desfeito, para não mudar os totais de INT-34).

## [No main, só referência: o ficheiro não se corre; produção com as migrações até 20261216940000] — 16/12/2026 · Nota M1 do Conselho
- **M1**: `ferramentas/supabase/referencia/rpcs_admin_papeis_20261216910000.sql` guarda o corpo final das 13 funções de administração alteradas pela substituição dinâmica da `20261216910000` (só referência, não se corre). O `md5(prosrc)` de cada uma foi comparado com a produção a 16/12/2026 e é igual nas 13.
- Produção a 16/12/2026: scripts 16, 17 e 18 aplicados (histórico até `20261216940000`).

## [Publicado na produção: migração 20261216940000 aplicada; site com o main] — 16/12/2026 · Notas R8 e R9 do Conselho ao PR 107
- **R9 · Anular numerário que não chegou**: `anular_numerario_terreno(pagamento, motivo)` (admin da empresa e financeiro; motivo ≥ 8 caracteres; só pendente → anulado). No diálogo «Numerário do terreno por confirmar» há o botão «Anular (não chegou)».
- **R8 · Pagamentos só por funções do servidor**: sai a política `pag_financeiro_editar` e o `UPDATE` de `anon`/`authenticated` em `pagamentos` (a app não fazia UPDATE direto). Correções de referência e reconciliação deixam de poder ser feitas pela API. Migração `20261216940000_pagamentos_update_so_funcoes`.
- Testes: novo `64_numerario_terreno_anular.sql` (8); `54`, `57` e `59` passam a alterar pagamentos pela base de dados (o utilizador já não pode).

## [Publicado na produção: migração 20261216930000 aplicada; site com o main] — 16/12/2026 · Notas R7 e N5 do Conselho ao PR 106
- **R7 · Numerário de terreno por confirmar**: o máximo que se pode registar passa a ser «em falta − numerário de terreno pendente» (`registar_pagamento` e `registar_pagamento_terreno`), com a frase «Há X em numerário de terreno por confirmar…». Novas funções `numerario_terreno_pendente` e `confirmar_numerario_terreno` (admin da empresa e financeiro): o ecrã «Registar recebimento» propõe primeiro confirmar o numerário do terreno, como já faz com os reembolsos pendentes. Migração `20261216930000_numerario_terreno_confirmar`.
- **N5 · Preço 0 € no ecrã do cliente**: ao aceitar uma proposta sem preço, o cliente lê «Esta proposta não tem preço e não pode ser aceite. Peça ao prestador que indique o valor.»
- Testes: novo `63_numerario_terreno_confirmar.sql` (12); `62` passa a esperar 100 € no total registado pelo escritório (120 − 20 pendentes).

## [Publicado na produção: migrações 20261216800000, 20261216900000, 20261216910000, 20261216920000 aplicadas; site com o main] — 16/12/2026 · Notas N1–N4 do Conselho ao PR 105 e preço 0 €
- **N3 · AUD-005 (fim) · Pagamentos só por funções do servidor**: o numerário de terreno passa a `registar_pagamento_terreno` (mesmas regras das políticas que saem: escritório → pago, operador de terreno com a permissão `confirm_field_prepayment` → pendente; e ainda valor ≤ em falta, referência obrigatória fora do numerário, `FOR UPDATE`, chave de idempotência). Saem as políticas `pag_financeiro_criar` e `pag_terreno_criar` e o `INSERT` de `anon`/`authenticated` em `pagamentos`. Migração `20261216900000_pagamentos_so_por_funcoes`.
- **N2 · AUD-026 parte 2**: 13 funções de administração que escrevem seguem os papéis (só admin: preços abaixo do custo, subscrições, aprovação de empresas, espaço, pesos, tarifas, suplementos, veículos, viaturas; admin e operador: encomendas diretas e pedidos em nome do cliente). Só muda a verificação de quem pode. Migração `20261216910000_rpcs_admin_papeis`.
- **AUD-010 · Preço 0 €** (decisão do Siber 16/12 20:11): só a equipa da plataforma (admin ou operador) grava uma encomenda a 0 €; o prestador recebe «O preço tem de ser maior que 0 €. Só a ELOLog pode registar uma encomenda sem custo.» Migração `20261216920000_preco_zero_plataforma`.
- **N1 · CSP sem jsDelivr na app**: jsQR 1.4.0 copiado do npm para `app/comum/jsQR.js` (Apache-2.0, sem alterações; `jsQR-LICENSE.txt`); `https://cdn.jsdelivr.net` sai da CSP de `/app/*` e das páginas da app. O site público não muda (ADR-015). A auditoria ignora as bibliotecas de terceiros nas regras de tamanho e de português.
- **N4 · Texto**: na ficha e nos erros de avanço, «primeiro pagamento» passa a «primeiro pagamento confirmado pelo financeiro».
- **CR**: `20261216800000_funcoes_sem_cr_2` tira o CR que o SQL Editor deixou nas 13 funções do script 15 (como a 20261209800000).
- Testes: novo `62_terreno_admin_preco_zero.sql` (22); `54` e `58` passam a criar pagamentos pela base de dados (o utilizador já não pode); `49` COM-19 passa a esperar a recusa do preço 0 € criado pelo prestador.

## [Publicado na produção: migrações 20261216400000, 20261216500000, 20261216600000, 20261216700000 aplicadas; site com o main] — 16/12/2026 · Fase 2 (resto) e fase 3 da recuperação

### Fase 2
- **AUD-026 · Papéis da equipa ELOLog** (decisão do Siber, 16/12 17:26): admin altera tudo; operador altera clientes, pedidos de clientes, tickets, avisos e viagens; apoio só tickets e avisos. Planos, subscrições, faturas da plataforma, tarifas, classificação/avaliações de prestadores e conteúdo do site passam a ser só do admin. A leitura não muda. Função `private.e_admin_plataforma_papel(papéis)`; migração `20261216600000_papeis_plataforma`. As funções de administração (RPC) que escrevem passam a papéis num PR seguinte.
- **AUD-039 · Segurança do navegador**: CSP por cabeçalho em `/app/*` (`_headers`, igual à do `<meta>` + `frame-ancestors 'self'`), `Permissions-Policy` e `Cross-Origin-Opener-Policy`; o site público não muda. A biblioteca do Supabase passa a ser servida pela própria app (`app/comum/supabase.js`, supabase-js 2.45.4 do npm, licença MIT em `supabase-LICENSE.txt`; `usarCdn:false`).

### Fase 3
- **AUD-005 / R5 · Pagamentos manuais por função do servidor**: `registar_pagamento` e `registar_reembolso` com chave de idempotência (coluna `pagamentos.chave_idempotencia`, única por empresa), bloqueio da encomenda, limites (≤ em falta; ≤ pago líquido) e moeda da encomenda. **AUD-008** (decisão do Siber 16/12 17:40): pagamento online (Multibanco/MB WAY) só em euros; encomendas noutra moeda (STN) pagam-se por registo manual (gatilho `so_euros` em `pedidos_pagamento`). O ecrã do prestador passa a usá-las (uma chave por janela).
- **AUD-009 · Reembolsos pendentes**: `reembolsos_pendentes` e `concluir_reembolso`; ao abrir «Reembolsar», o ecrã propõe primeiro concluir um reembolso pendente criado pelo servidor.
- Ecrã de pagamentos: o «pago» e o «já devolvido» passam a descontar reembolsos e a ignorar reembolsos pendentes.
- **AUD-021 · DEMO**: encomendas `ELO_DEMO-…` deixam de entrar na fila de e-mails, na fila de webhooks e no livro de comissões (avisos na app continuam). Migração `20261216400000_demo_fora_emails_comissoes`.
- **AUD-016** (decisão do Siber 16/12 17:41): numa encomenda de terreno, o 1.º pagamento antes de Armazenamento só conta com o dinheiro confirmado (`pago`); numerário declarado e pendente já não desbloqueia. Migração `20261216700000_primeiro_pagamento_confirmado`.
- Migração `20261216500000_pagamentos_rpc`; testes SQL `60_demo_fora_emails_comissoes.sql` (9) e `61_pagamentos_rpc_papeis.sql` (22).

## [Publicado na produção: migração 20261216300000 aplicada; site com o main] — 16/12/2026 · Recomendações R4–R6 do Conselho (PR 103)
- **R4 · XSS** regra 9 de `ferramentas/auditoria.cjs` reescrita: em cada atributo `on…=` (sem falsos positivos em `content=` ou `data-…on…=`) cada `${…}` tem de ser `${jsArg(…)}` ou estar na lista explícita `ON_PERMITIDOS` (números, booleanos e código gerado pela app); texto entre plicas é sempre recusado. Corrigidos `tel:`/`mailto:` (`prestador/equipa-terreno-1.js`) e o grupo do menu (`prestador/menu-lateral.js`).
- **R6 · AUD-005 (resto)** gatilho `pagamento_pago_imutavel`: um pagamento `pago` já não muda de estado, valor, tipo, moeda, empresa nem encomenda (antes podia passar a `anulado`/`pendente` sem estorno da comissão); desfaz-se com um reembolso. Referência, reconciliação e `cliente_id` continuam editáveis. Migração `20261216300000_pagamento_pago_imutavel`; teste SQL `59_pagamento_pago_imutavel.sql` (10 verificações).
- **R5** (por fazer): chave de idempotência em vez da deteção de repetição em 2 minutos, quando os pagamentos manuais passarem a RPC (`registar_pagamento`/`registar_reembolso`, AUD-005).

## [Publicado na produção: migração 20261216200000 aplicada; site com o main] — 16/12/2026 · Condições do Conselho (PR 102) e fase 2 de segurança

### Condições do Conselho
- **R1 · XSS (AUD-001/003/004)** os restantes 193 valores entre plicas em atributos `on…=` (ids, faturas, páginas) passam a `${jsArg(…)}`; os geradores de código que vão parar a `onclick` (`prestador/fila.js` abrir, `painel.js`, `painel-quadro.js`, `auditoria-concluidos.js` abrirEnc) deixam de pôr texto escapado para HTML dentro de JavaScript. A regra 9 de `ferramentas/auditoria.cjs` passa a lista permitida (qualquer `'${` num `on…=` falha) e a regra 9b apanha código guardado em texto.
- **R2 · Nomes** gatilho `nome_seguro` em `clientes`, `funcionarios` e `empresas` responde «O nome não pode ter os caracteres < > ` nem mais de 200 caracteres.» (o CHECK fica como rede); `ELOLogServidor.mensagem` traduz também o nome técnico da regra.
- **R3 · Reembolsos** gatilho `pagamento_reembolso_limite`: reembolso concluído ≤ valor pago líquido, com `FOR UPDATE` na encomenda (pedidos simultâneos) e recusa do mesmo reembolso (valor + motivo) repetido em menos de 2 minutos. Vale para o ecrã e para a API.

### Fase 2 — segurança
- **AUD-007** gatilho `coerencia_empresa` em `pagamentos`, `documentos` e `trabalhos_terreno`: a encomenda tem de ser da mesma empresa.
- **AUD-011** política `comissoes_admin`: só o papel admin da equipa da plataforma cria ou altera regras de comissão; o resto da equipa continua a ler.
- **AUD-012** sem INSERT direto em `encomendas` (política `enc_empresa_criar` retirada, grant revogado); encomendas só pelas funções do servidor.
- Migração `20261216200000_seguranca_fase2`; teste SQL `58_seguranca_fase2.sql` (22 verificações); teste 46 (INT-29d) reembolsa o líquido (120) em vez de 500, que passa a ser recusado.
- **AUD-006** (MFA obrigatório para administradores da plataforma) é configuração da produção: os 2 administradores ativos já têm segundo fator verificado; ligar `exigir_mfa_admin` só com autorização.
- Produção a 16/12 (leitura): 0 linhas com empresa diferente da encomenda em pagamentos, documentos e trabalhos de terreno.

## [Publicado na produção: migração 20261216100000 aplicada; site com o main] — 16/12/2026 · Fases 0 e 1 da recuperação

### Fase 0 — rede de testes
- **AUD-018** `ferramentas/supabase/correr-testes-sql.py`: um ficheiro de teste com 0 verificações passa a falhar; um `ERROR` só é aceite quando é o relatório final de propósito (`raise exception 'RELATORIO …'`).
- **AUD-047** `ferramentas/auditoria.cjs` passa a correr no CI (job `auditoria`) e falha com qualquer problema. Regras novas: texto entre plicas em atributos `on…=` (XSS) e nomes de RPC que não existem em `supabase/migrations`.
- **AUD-017** Teste de fumo E2E `ferramentas/e2e/fumo.cjs` no CI (job `e2e`, Playwright 1.63.0, modo de demonstração, sem servidor): 4 perfis × 3 larguras (390/820/1280), cada opção do menu lateral sem erro de JavaScript nem deslocamento horizontal.
- **AUD-020** Teste SQL `57_isolamento_financeiro.sql` (16 verificações): prestadores não veem nem alteram pagamentos/encomendas uns dos outros; clientes só veem os seus; anónimo não lê nada.

### Fase 1 — P0
- **AUD-001 / AUD-041 / AUD-003 / AUD-004 (parcial)** XSS:
  - nova função global `jsArg(v)` (`app/comum/registo.js`): passa texto como literal JavaScript seguro dentro de `on…="f(…)"`;
  - 67 atributos `on…=` em 18 ficheiros deixam de usar `'${esc(…)}'` (o `&#39;` voltava a ser plica antes de o código correr);
  - lista de funcionários (`prestador/equipa-terreno-1.js`), detalhe da operação e propostas (`comum/operacoes-2.js`, `operacoes-3.js`) e destinatário (`cliente/apoio-acompanhamento.js`) passam a escapar o texto;
  - servidor: `clientes`, `funcionarios` e `empresas` recusam nomes com `<`, `>`, `` ` ``, caracteres de controlo ou mais de 200 caracteres (migração `20261216100000_reembolsos_nomes`). Plicas e aspas continuam permitidas.
- **AUD-002** Reembolsos: o ecrã «Registar reembolso» grava `estado 'pago'` (contrato de pagamentos); gatilho `pagamento_reembolso_estado` converte `reembolsado` → `pago` nas linhas `tipo 'reembolso'` (versões antigas em cache). Teste SQL `56_reembolsos_nomes.sql` (9 verificações).
- Produção a 16/12 (leitura): 0 reembolsos afetados; 0 nomes que violem a regra nova.
