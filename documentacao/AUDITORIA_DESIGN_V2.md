# Elolog — Auditoria técnica e visual do design, 2.ª edição (etapa 1 do redesenho, dez. 2026)

Continua a [auditoria v56](AUDITORIA_DESIGN.md), que tratou a legibilidade, os rótulos e os botões sem ação. Esta mede a consistência visual para o sistema de design.

Base: código do ramo `design-system` (a partir do PR #30) e páginas reais da Administração em elolog.pt, vistas no browser com sessão iniciada.

## 1. Arquitetura atual

- **Uma aplicação para todos os perfis**: `app/area-cliente.html` carrega o mesmo HTML e escolhe a área pela classe do `body`
  (`modo-cliente`, `provider-user-mode`, `modo-admin`; terreno e funcionários do prestador por cima de `provider-user-mode`).
- **Perfis que já existem** (não é preciso criar nenhum, nem mexer em permissões):

  | Perfil do documento | Como existe hoje |
  |---|---|
  | Administração | `role = admin` (equipa Elolog) |
  | Prestadores logísticos | `role = prestador`, função `admin_empresa` |
  | Operadores | funcionário do prestador, função `operador`; terreno: `operador_terreno` / `field_operator` |
  | Armazéns | funcionário do prestador, função `armazem` |
  | Financeiro | funcionário do prestador, função `financeiro` |
  | Clientes | `role = cliente` |

  O que cada função vê já é decidido por `app/comum/acesso-por-funcao.js`. O redesenho não toca nessa lógica.
- **JS**: 191 ficheiros, juntos num pacote (`app/comum/pacote.js`) com hash. Sem framework; o HTML é gerado por funções.
- **CSS**: 79 ficheiros, 972 KB. **A área de cliente carrega 93 folhas de estilo** numa só página.

## 2. Problemas de consistência (medidos no código)

| Medida | Valor | Num sistema de design |
|---|---|---|
| Cores hexadecimais diferentes | 1 199 (+342 rgba) | ~30 |
| Raios de canto diferentes | 92 | 5 |
| Sombras diferentes | 301 | 3 |
| Tamanhos de letra diferentes | 135 | 8 |
| Pontos de quebra (`@media`) diferentes | 55 | 3 |
| `!important` | 3 925 | perto de 0 |
| Seletores reforçados (`html:not(#ec)`, `#sidebar#sidebar…`) | 413 + 172 | 0 |

Há **três conjuntos de variáveis** a competir: `identidade.css` (v56, `--e-*`, `--r-*`, `--t-*`, `--s-*`), `paleta.css`
(v108, `--elo-*`) e `cartoes/base.css` (v149, `--ec-*`), com valores diferentes para a mesma coisa (três azuis, três fios,
cantos de 10/14/18 contra 8/12). A maior parte dos estilos não usa nenhum deles.
Cada camada nova teve de ganhar à anterior com mais especificidade e `!important`, e é por isso que mudar um
componente obriga hoje a seletores como `#sidebar#sidebar#sidebar#sidebar`.

## 3. Componentes duplicados

- **Estados vazios**: mais de 20 variantes (`provider-order-empty`, `pa-vazio`, `em-vazio`, `sp-vazio`, `pf-vazio`, `fo-vazio`, `ed-vazio`, `pv-vazio`, `field-board-empty`, `employee-empty`, `finance-empty`…).
- **Etiquetas de estado**: mais de 12 (`pv-pill`, `pf-pill`, `admin-status-pill`, `estado-pill`, `cm-pill`, `tf-estado`, `work-status`, `field-status`, `finance-status`…).
- **Alertas**: `admin-alert`, `provider-alert`, `fo-alerta`, `pm-alerta`, `field-alert-strip`, `em-aviso`…
- **Janelas (modais)**: `modal-box`, `client-modal-card`, `provider-modal-*` com desenhos diferentes.
- **Tabelas**: tabelas verdadeiras (`pv-tab`, `pf-tabela`, `tf-tabela`) ao lado de «tabelas» feitas com grelhas de `div` (`*-table-head`, `*-list-head`).
- **Botões**: o essencial está bem (`btn-primary` 157×, `btn-secondary` 316×, `btn-danger`, `btn-success`), mas há alturas e raios diferentes conforme a área.
- **Carregamento**: não existe um estado de carregamento comum (sem esqueletos); cada ecrã mostra texto ou nada.

## 4. Visual (páginas reais)

- **Bom**: hierarquia dos títulos, linguagem clara, Centro de comando com tabela de acompanhamento, etiquetas de estado legíveis, botões de contorno em repouso.
- **A corrigir**:
  - Cartões dentro de cartões (painel → bloco cinzento → linha com moldura) em Clientes, Prestadores e Operações: três níveis de caixa para uma lista.
  - Cabeçalhos de tabela diferentes de ecrã para ecrã (com e sem ordenação, maiúsculas e minúsculas).
  - O menu lateral tem uma fotografia decorativa e um recorte de separador que obrigam a regras frágeis.
  - Faixa «Novidade» verde forte no topo de todas as páginas: compete com o conteúdo.
  - Espaçamentos irregulares (9, 11, 13, 15 px misturados com 8, 12, 16).

## 5. Responsividade

- 55 pontos de quebra diferentes (900, 760, 700, 650, 640, 620, 600, 560…): cada componente decidiu o seu.
- No telemóvel, o menu passa a gaveta. Os ecrãs são, na maior parte, a versão de computador encolhida.
  As exceções são o terreno (`field-mobile-action`) e o Centro de comando móvel (`centro-movel.js`).

## 6. Navegação

- Menu lateral com grupos e submenus por perfil (`provider-menu-*`), «O seu próximo passo» e instalação da aplicação.
- Pesquisa global no topo e notificações. A estrutura serve; o redesenho muda a aparência, não os destinos.

## 7. Decisões para as etapas seguintes

1. **Um sistema de design em variáveis** (`partilhado/estilos/sistema/`), que passa a ser a única fonte de cores, letra, espaço, raios e sombras.
2. **Uma camada de componentes do sistema**, carregada em último lugar, que dá o mesmo desenho às classes que já existem
   (`btn-*`, campos, tabelas, etiquetas, janelas, avisos, vazios). Assim o HTML e o JS não mudam e nada deixa de funcionar.
3. **Retirar depois o CSS antigo que fica coberto**, ecrã a ecrã, para baixar as 93 folhas de estilo e os `!important`.
4. **Três pontos de quebra**: telemóvel ≤ 640 px, tablet ≤ 1024 px, computador acima disso.
5. **Identidade por perfil só onde tem função**: a Administração com menu claro (consola interna da equipa Elolog); o prestador e as
   suas funções com menu azul-marinho, sem a fotografia decorativa; o cliente com a cor verde. A cor do perfil fica no indicador do menu.
