# 06 · Frontend

Auditoria técnica integral de 17/12/2026 (só leitura). Aplicação: `app/area-cliente.html?acesso=cliente|prestador|administracao`, JS clássico (ADR-020), pacote único `app/comum/pacote.js` (2,09 MB, 230 ficheiros de origem), sistema de design próprio (Work Sans, azul #1F5F8B, verde #1F7A5C; `documentacao/SISTEMA_DESIGN.md`). O site público está fora de âmbito (ADR-015).

## 1. Evidência usada

| Fonte | O que cobre | Resultado |
|---|---|---|
| CI `e2e` (`ferramentas/e2e/fumo.cjs`, Playwright) | 4 perfis × 3 larguras (390/820/1280): cada opção do menu abre sem erro de JS nem deslocamento horizontal; `jsArg` não executa nomes maliciosos | OK no commit `14bb894` |
| Revisão de botões de 17/12 (PR 127) | ~1 560 botões clicados nos 4 perfis em modo de demonstração | 0 erros JS, 0 botões sem reação; 9 botões admin sem servidor → 2 ligados, 7 escondidos em sessão real |
| `ferramentas/auditoria.cjs` (CI) | sintaxe, ficheiros em falta, limite de linhas, XSS em `on…=`, nomes de RPC, CSP | 0 problemas |
| Leitura de código | renderizadores, escape, estado global | ver §3 |

**Limite principal:** todos os testes automáticos de interface correm em **modo de demonstração** (dados locais). Nenhum teste automático percorre os ecrãs em **sessão real** contra uma base de testes (AUD-017, AUD-075).

## 2. Avaliação por tema

| Tema | Estado | Notas |
|---|---|---|
| Ecrãs | Completo no modo de demonstração; em sessão real todos os ecrãs de administração estão ligados ao servidor ou escondidos (PR 127) | 7 funções admin escondidas aguardam servidor (criar/eliminar prestador, nota de crédito, faturas licenciadas — ADR-013) |
| Formulários | validação no navegador + servidor (mensagens traduzidas por `ELOLogServidor.mensagem`) | 113 `alert(` ainda usados (AUD-057) |
| Navegação | menu lateral por permissão; separadores por papel | — |
| Dashboards | painel da administração com dados reais; números de exemplo só em sessão de demonstração (AUD-049 mitigado) | — |
| Responsividade | 0 deslocamento horizontal a 390/820/1280 (E2E); toques de 40 px no telemóvel (PR 86) | 1 324 `!important`, 15+ pontos de quebra (AUD-056) |
| Estados de carregamento | indicadores nas listas ligadas ao servidor; «Atualizado às…» | não auditado ecrã a ecrã |
| Mensagens de erro | erros do servidor traduzidos para português claro; testes SQL verificam textos | inglês parcial (dicionário no DOM, AUD-057) |
| Experiência mobile | PWA com service worker; acessibilidade básica (PR 86) | AUD-055: `SHELL` pré-carrega 167 scripts já dentro do pacote (~2 MB duplicados) e não inclui `pacote.js` |
| Acessibilidade | 61 `:focus-visible`; 18 `outline:none` | auditoria WCAG completa não feita |

## 3. Problemas

| ID | Gr. | Estado | Descrição curta |
|---|---|---|---|
| AUD-004 | P1 | Parcial | escape aplicado; falta prova E2E em sessão real com texto malicioso (notas, destinatário, mensagem da proposta) |
| AUD-017 | P1 | Parcial | sem E2E em sessão real |
| AUD-037 | P2 | Aberto | `Storage.prototype.getItem/setItem` substituídos globalmente (`so-servidor-leituras.js:10`, `administracao/extras-servidor.js:50`) |
| AUD-038 | P2 | Aberto | 56 funções globais reatribuídas; `startApp` embrulhado 14× |
| AUD-039 | P2 | Parcial | CSP com `'unsafe-inline'` (necessário enquanto houver `onclick` inline) e `cdnjs` sem SRI |
| AUD-040 | P2 | Aberto | `?demo=1` ativa a demonstração no domínio real; `dados-demo.js` (senhas e PIN das contas fictícias locais) no pacote e no service worker |
| AUD-072 | P2 | Aberto | declaração de carga com QR desenhado aleatoriamente e valor em EUR fixo |
| AUD-051…059 | P3 | Aberto/parcial | código morto, `esc` duplicados, `document.write`, CSS, i18n, `noopener` (5) |
| AUD-068 | P3 | Parcial | escape nos PDFs: manifestos e declarações verificados; restantes não |

## 4. Identidade visual

Mantida: tokens e regra da casa dos botões (contorno em repouso, cheio ao passar o rato) respeitados; nenhuma recomendação desta auditoria muda cores, tipografia ou estrutura. As correções propostas são de comportamento (escape, estados, QR real) e não de aspeto.

## 5. Recomendações

1. Job E2E em **sessão real** contra a base descartável do CI (a mesma de `testes-sql`), com os 5 papéis e o cliente, incluindo nomes e notas maliciosos.
2. Retirar `dados-demo.js` do pacote de produção e aceitar `?demo=1` só em `file:`, `localhost` e pré-visualizações.
3. Substituir os monkey-patches por uma função `lerLocal()` explícita (passo 1 de AUD-038).
4. Corrigir o `SHELL` do service worker para `pacote.js` + CSS + páginas.
5. Auditoria WCAG 2.2 AA por ecrã (não feita aqui).
