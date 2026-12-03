# Elolog — Sistema de design (etapa 2 do redesenho, v200)

Ficheiros em `partilhado/estilos/sistema/`, por esta ordem e **depois** de todas as folhas antigas:

| Ficheiro | O quê |
|---|---|
| `tokens.css` | Cores, letra, espaço, cantos, sombras, alturas, movimento. Faz as variáveis antigas (`--e-*`, `--elo-*`, `--ec-*`, `--r-*`, `--t-*`, `--s-*`) apontarem para o sistema. |
| `base.css` | Letra, títulos, ligações, foco do teclado, cartões com borda e sem sombra. |
| `controlos.css` | Botões, campos, mensagens de campo, menus de opções; alvos de 44 px no telemóvel. |
| `dados.css` | Tabelas, etiquetas de estado, indicadores. |
| `retorno.css` | Janelas, avisos, notificações, estados vazios, carregamento (esqueleto, roda, zona ocupada) e mensagens. |

Página de referência com todos os componentes: `documentacao/sistema-design.html`.

## Decisões

- **Cor com significado.** Neutros para a estrutura. Azul Elolog `#1F5F8B` para ação e seleção. Verde só para «concluído» e para a área do cliente. Âmbar para «precisa de atenção» e vermelho para erro.
  Todos os pares de texto e fundo cumprem o contraste AA: o texto secundário `#5B6E7D` dá 5,3:1 sobre branco e as etiquetas ficam entre 5,6 e 6,0:1.
- **Letra Work Sans**, com 8 tamanhos (12 · 13 · 14 · 16 · 18 · 22 · 28 · 36). O texto corrido é de 14 px e os números das tabelas e indicadores têm algarismos da mesma largura.
- **Espaço em múltiplos de 4.**
- **Cantos contidos**: 4 px para etiquetas, 6 px para botões e campos, 8 px para cartões e tabelas, 12 px só para janelas.
- **Sombras só no que flutua**: menus, avisos e janelas. Os cartões têm borda e não têm sombra.
- **Botões em contorno em repouso** (regra da casa), preenchidos ao passar o rato. Altura de 38 px no computador e 44 px no telemóvel.
- **Campos** com 38 px de altura (44 px no telemóvel), letra de 16 px no telemóvel para o iPhone não aumentar a página, anel de foco azul e erro a vermelho com mensagem por baixo.
- **Tabelas** com o cabeçalho numa faixa neutra e rótulos normais (sem maiúsculas), linhas separadas por fios e realce ao passar o rato. No telemóvel passam a cartões.
- **Perfis**: a cor do perfil (`--ds-perfil`) só aparece no indicador do menu e no selo do utilizador. Cliente a verde, prestador a azul, administração a azul-escuro.
- **Três pontos de quebra**: telemóvel até 640 px, tablet até 1024 px e computador acima disso.

## Como usar em código novo

- Usar as variáveis `--ds-*`, nunca valores soltos.
- Para estados há `.ds-etiqueta` com as variantes `.ok`, `.aviso`, `.erro` e `.info`. Para mensagens em bloco há `.ds-mensagem` com as mesmas variantes.
- Enquanto os dados chegam: `.ds-esqueleto` nos blocos, `.ds-roda` nos botões e `aria-busy="true"` na zona ocupada.

## O que falta (etapas seguintes)

3. Carregar o sistema na aplicação e no site, verificar ecrã a ecrã e retirar o CSS antigo que fica coberto.
4–6. Redesenho dos ecrãs: administração, operação (prestador e as suas funções) e cliente, por esta ordem.
7. Telemóvel e tablet. 8–9. Testes de fluxo completos e correções.
