# Elolog — Modelo híbrido C: propostas comparadas e tarifação de viaturas

Estado: desenho e implementação de dezembro de 2026 (migrações 00213–00215, testes 42–44).

## 1. O que já existia (auditoria, 2 dez. 2026)

| Peça | Onde | Como funciona hoje |
|---|---|---|
| Preço automático | `private.motor_preco_d` | Tarifa do prestador (ou geral) → base + suplementos + comissão → `preco_final` e `liquido_prestador`. Sem tarifa: «Solicite uma cotação personalizada» (não inventa preço) |
| Comparação | `precos_simulacao(p)` + `app/cliente/servidor.js` | Um cartão por prestador ativo: preço ou «Pedir cotação». O cliente escolhe um |
| Envio e resposta | `enviar_simulacao`, `aceitar_simulacao` | A simulação vai para o prestador escolhido; ele aceita ao preço calculado ou indica outro (vira proposta para o cliente aceitar) |
| Proposta → encomenda | `aceitar_proposta` | Congela o detalhe do preço (`preco_congelado`) e cria a encomenda em «aprovação» |
| Comissão | `regras_comissao`, `private.comissao_escolhida` | Regra mais específica (prestador, método, rota). **Não havia nenhuma regra: comissão 0** |
| Histórico de tarifas | `tarifas_historico` + `private.tarifa_registo` | Cada alteração fica registada; tarifa em vigor não muda de preço (nova versão) |
| «Veículos» | `tarifas_veiculos` | São as **viaturas de recolha** (saída + km). Não servem para transportar carros |
| Fiabilidade | `avaliacoes_prestador` | Nota, pontualidade, comunicação e cuidado dadas pelos clientes |

## 2. O que muda

### 2.1 Tarifação de viaturas transportadas (`tarifas_viaturas`, 00213)
Cada prestador cria as suas tarifas, com um destes métodos:

| Método | Preço base |
|---|---|
| `categoria` | preço fixo por categoria (mota, ligeiro, SUV, carrinha, pesado, outro) |
| `marca_modelo` | preço fixo para marca (e modelo, se indicado) — tem prioridade sobre a categoria |
| `volume_m3` | m³ declarados × preço por m³ |
| `dimensoes` | comprimento × largura × altura × preço por m³, só se a viatura couber nos máximos |
| `contentor` | preço por contentor (20', 40', 40' HC ou partilhado) |
| `cotacao` | sem preço automático: vai sempre para cotação manual |

Depois do preço base (respeitando mínimo e máximo): **taxas adicionais** (fixas ou %), **sobretaxa de viatura inoperacional** (fixa ou %), **seguro** (% do valor declarado, com mínimo) e **custos operacionais adicionais** (passam diretamente ao cliente).
Cada tarifa diz também **prazo (dias)**, **modalidade** (ex.: Ro-Ro, contentor, porta-a-porta), **serviços incluídos** e **exclusões**.

Escolha da tarifa, por prestador: marca+modelo → marca → categoria → dimensões → volume → contentor; rota e validade têm de bater. Falta um dado de que o método precisa (ex.: dimensões) → **cotação manual**, nunca um preço inventado. Se o prestador não tiver tarifa de viatura, mantém-se o motor que já existia (as tarifas «Veículo» antigas continuam a funcionar).

### 2.2 Modelo financeiro (00214)
`preco_detalhe` passa a separar sempre:
- `custo_prestador` = base + taxas + sobretaxa + suplementos (recolha, etc.);
- `seguro` e `custos_operacionais` (não pagam comissão: são repassados);
- `comissao` = % sobre o `custo_prestador`, **calculada uma única vez** (no motor ou quando o prestador indica outro preço) e depois **congelada**;
- `preco_final` (o que o cliente paga) e `valor_liquidar` (o que se paga ao prestador).

Comissão de referência: **8 %**, regra geral (`regras_comissao` sem prestador), «incluída» no preço. Regras por prestador sobrepõem-se, como já acontecia. *Aplicar exige autorização: muda o líquido do prestador ativo.*

### 2.3 Recomendação (00215)
`precos_comparar(p)` devolve todos os prestadores ativos com preço, prazo, modalidade, serviços, exclusões, fiabilidade e pontuação.
- Pesos configuráveis (administração): preço 40, fiabilidade 25, prazo 20, serviços 15 (somam 100).
- Preço: mais barato = 100; os outros em proporção. Prazo igual. Serviços: proporção ao que inclui mais. Fiabilidade: média das avaliações (mínimo 3); com menos, fica neutra (50) **e é dito ao cliente**.
- **A comissão nunca entra na conta.** O preço usado é o que o cliente paga.
- Só propostas **confirmadas** (preço automático completo) podem ser «Recomendado pela ELOLog». As de cotação aparecem como «Pendente de confirmação», sem pontuação.
- Nada é escondido: todas as propostas aparecem e qualquer uma pode ser escolhida.

### 2.4 Proteção comercial
- Tarifas de viatura em vigor não mudam de preço: nova versão; tudo em `tarifas_historico`.
- Simulações e propostas guardam o detalhe do preço (já existia; continua).
- Preço abaixo do custo total (custo do prestador + custos operacionais): só com **autorização registada** do administrador da empresa ou da Elolog (`precos_autorizacoes`), com motivo.

## 3. Permissões
| Perfil | Pode |
|---|---|
| Cliente | ver a comparação e escolher qualquer proposta |
| Prestador — administrador / financeiro | criar e versionar as suas tarifas de viatura; autorizar preço abaixo do custo |
| Prestador — operador | ver as tarifas; aceitar simulações (não autoriza preço abaixo do custo) |
| Administração Elolog | tudo; pesos da recomendação; comissão; suspender tarifas |

## 4. Testes (2 dez. 2026)

Migrações aplicadas e testadas **dentro de transações desfeitas** (nada ficou gravado):
- **42 — motor**: 15/15. Sem viatura = motor antigo (1 900 €); ligeiro 995 + seguro 150 + 40 = 1 185 € (comissão 79,60 € sobre 995, líquido 1 105,40 €); inoperacional +150 €; faltas → cotação; marca/modelo antes da categoria; dimensões 729 € e «excede medidas»; volume com mínimo; contentor; tarifa «cotação»; versão nova sem mexer na antiga; comissão «à parte».
- **43 — fluxo**: comparação com 2 prestadores (A 1 185 € recomendado com 74,5 pontos; B 800 € com 74,0); comissão de 30 % para A não muda a pontuação; pesos 70/10/10/10 → B recomendado; só cotações → nenhuma recomendada; envio com viatura (1 185 €, custo 1 035 €); operador abaixo do custo recusado, autorização do administrador → aceite; proposta acima → prazo e serviços na proposta → encomenda com viatura, preço congelado e comissão de 8 % (104 €) uma só vez; permissões (cliente e operador não criam tarifas, nem noutra empresa).
- **Interface** (Playwright, 1280 e 390 px): cartões com «Recomendado pela ELOLog», «Pendente de confirmação», prazo, modalidade, inclui/não inclui, detalhe do preço e «Porque recomendamos» (abrir o detalhe não escolhe a proposta); bloco da viatura só com «Veículo»; formulário de tarifas valida campos por método.

## 5. Publicação
- **3 dez. 2026**: aplicadas 00213, 00214, 00215, 00216 e a correção 00218 (autorização «AUTORIZO 213-216»).
- **00217 (comissão de 8 %) não aplicada**, por decisão do dono: a comissão continua a 0 % até ser criada em Administração › Regras de cobrança › Comissões.
- Verificação em produção (transação desfeita): a comparação sem viatura dá o mesmo preço que antes (1 900 €); «Veículo» sem tarifa de viatura usa a tarifa antiga (2 100 €); envio e aceitação de um pedido normal iguais ao que era.
- **Erro encontrado e corrigido nessa verificação (00218)**: quando o prestador não indicava prazo, juntar o aviso «Prazo não indicado» fazia falhar a comparação (`texto[] || 'texto'`). Os testes 42/43 não o apanharam porque todas as tarifas de teste tinham prazo. Corrigido antes de a interface usar a função.
- Interface: PR #29 (merge depois das migrações, que já estão aplicadas).
