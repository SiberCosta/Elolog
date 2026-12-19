#!/usr/bin/env python3
"""Elolog — corre os testes SQL (servidor/supabase/testes) numa base de TESTE já com a linha de base e supabase/seed.sql.
Uso: python3 ferramentas/supabase/correr-testes-sql.py postgresql://postgres:postgres@127.0.0.1:54322/postgres [--com-dados]
  1.ª fase (sem opção): testes que criam os próprios dados, numa base só com a linha de base e o seed.
  2.ª fase (--com-dados): depois de aplicar supabase/testes-dados.sql, os testes que precisam desses dados (COM_DADOS).
Nunca apontar para a produção: os testes criam dados (a maioria desfaz tudo no fim, mas não todos).
Falha (código 1) se algum teste der ✘ / FALHA / FALHOU / RELATORIO incompleto, 0 verificações, ou um ERROR que não seja o relatório final.
"""
import glob, os, re, subprocess, sys

URL = sys.argv[1] if len(sys.argv) > 1 else ''
COM = '--com-dados' in sys.argv[2:]
if not URL or 'supabase.co' in URL or 'pooler' in URL:
    sys.exit('Indique o endereço de uma base de TESTE local (nunca a produção).')
PASTA = os.path.join(os.path.dirname(__file__), '..', '..', 'servidor', 'supabase', 'testes')

# Sem exceções: cada teste afirma o comportamento pretendido. Linhas «PENDENTE» (dependem do ambiente) contam-se à parte.
CONHECIDAS = {}
# Testes que só imprimem um relatório: cada texto tem de aparecer (valores com os dados sintéticos de supabase/testes-dados.sql).
ESPERADO = {
    '95_sincronizacao_realtime.sql': ['RELATORIO ok=11 falhas=0'],
    '35_site_cores_calendario.sql': ['calendario_ativo=true calendario=1 1.º aviso=vermelho', 'cor inválida recusada=t'],
    '36_classificacoes.sql': ['fundo_inválido_recusado=true', 'site_vê_só_site=true', 'fundo=#13293D', 'sem_sessão_plataforma=0',
                              'avaliar_sem_sessão_recusado=true', 'nível_inválido_recusado=true', 'prestadores_com_media=1'],
    '37_titulos_logos.sql': ['cor_titulo_no_site=#A3271C cor_invalida_recusada=t logo_fora_recusado=t'],
    '38_reagendar_recolha.sql': ['terreno_recusado sem_motivo_recusado operador_reagendou estado=agendamento'],
    '39_fluxo_completo.sql': ['3 prestador aceita ao preço calculado → OK', '18 levantamento confirmado → entregue → OK', '21 cliente avalia o prestador → OK',
                              '22 rastreio público pelo código → OK'],
    '40_regras_preco_pagamento.sql': ['aviso ao prestador: O cliente aceitou o preço', 'sem pagamento: recusado', 'metade paga: recusado',
                                      'tudo pago: OK estado=expedicao'],
    '41_pagamento_prestacoes.sql': ['RELATORIO ok=9 falhas=0'],
    '42_viaturas_motor.sql': ['RELATORIO ok=16 falhas=0'],
    '43_viaturas_fluxo.sql': ['RELATORIO ok=17 falhas=0'],
    '44_pagamento_estado.sql': ['RELATORIO ok=12 falhas=0'],
    '45_pagamentos_excesso_recusa.sql': ['RELATORIO ok=11 falhas=0'],
    '46_comissoes.sql': ['RELATORIO ok=36 falhas=0'],
    '47_comissao_base.sql': ['RELATORIO ok=7 falhas=0'],
    '48_comissao_aceitacao.sql': ['RELATORIO ok=10 falhas=0'],
    '49_comissao_encomenda_prestador.sql': ['RELATORIO ok=8 falhas=0'],
    '50_comissao_alterar_preco.sql': ['RELATORIO ok=23 falhas=0'],
    '51_comissao_alterar_manual.sql': ['RELATORIO ok=20 falhas=0'],
    '52_conformidade_fase1.sql': ['RELATORIO ok=29 falhas=0'],
    '53_armazem_armazenamento.sql': ['RELATORIO ok=4 falhas=0'],
    '54_pagamentos_cliente.sql': ['RELATORIO ok=7 falhas=0'],
    '55_demo_sem_avisos.sql': ['RELATORIO ok=6 falhas=0'],
    '56_reembolsos_nomes.sql': ['RELATORIO ok=9 falhas=0'],
    '57_isolamento_financeiro.sql': ['RELATORIO ok=16 falhas=0'],
    '58_seguranca_fase2.sql': ['RELATORIO ok=22 falhas=0'],
    '59_pagamento_pago_imutavel.sql': ['RELATORIO ok=10 falhas=0'],
    '60_demo_fora_emails_comissoes.sql': ['RELATORIO ok=9 falhas=0'],
    '61_pagamentos_rpc_papeis.sql': ['RELATORIO ok=26 falhas=0'],
    '62_terreno_admin_preco_zero.sql': ['RELATORIO ok=22 falhas=0'],
    '63_numerario_terreno_confirmar.sql': ['RELATORIO ok=12 falhas=0'],
    '64_numerario_terreno_anular.sql': ['RELATORIO ok=8 falhas=0'],
    '65_rececao_armazem_comissao.sql': ['RELATORIO ok=9 falhas=0'],
    '66_cancelar_encomenda.sql': ['RELATORIO ok=20 falhas=0'],
    '67_pagamentos_encomenda_cancelada.sql': ['RELATORIO ok=11 falhas=0'],
    '68_cancelar_comissao_retido.sql': ['RELATORIO ok=18 falhas=0'],
    '69_prestacoes_prestador.sql': ['RELATORIO ok=37 falhas=0'],
    '70_prestacoes_ajustes.sql': ['RELATORIO ok=5 falhas=0'],
    '71_fatura_comissao_manual.sql': ['RELATORIO ok=17 falhas=0'],
    '72_anular_fatura_comissao.sql': ['RELATORIO ok=18 falhas=0'],
    '73_cancelamento_plataforma.sql': ['RELATORIO ok=29 falhas=0'],
    '74_pagamento_cancelada_aviso.sql': ['RELATORIO ok=5 falhas=0'],
    '75_fatura_comissao_paga.sql': ['RELATORIO ok=16 falhas=0'],
    '76_matriz_isolamento.sql': ['RELATORIO ok=16 falhas=0'],
    '77_cron_completo.sql': ['RELATORIO ok=13 falhas=0'],
    '78_provas_sem_apagar.sql': ['RELATORIO ok=14 falhas=0'],
    '79_tarifa_wm_contentor.sql': ['RELATORIO ok=16 falhas=0'],
    '80_encomendas_estados_finais.sql': ['RELATORIO ok=15 falhas=0'],
    '81_higiene_privilegios.sql': ['RELATORIO ok=8 falhas=0'],
    '82_encomendas_colunas_privadas.sql': ['RELATORIO ok=9 falhas=0'],
    '83_empresa_bloqueio_por_utilizador.sql': ['RELATORIO ok=6 falhas=0'],
    '84_reconciliacao_pagamentos.sql': ['RELATORIO ok=10 falhas=0'],
    '85_historico_cliente.sql': ['RELATORIO ok=6 falhas=0'],
    '86_repor_aplicacao_autenticacao.sql': ['RELATORIO ok=11 falhas=0'],
    '87_prestacoes_desde_escolha.sql': ['RELATORIO ok=7 falhas=0'],
    '88_admin_ocorrencias.sql': ['RELATORIO ok=9 falhas=0'],
    '89_prestadores_ficha.sql': ['RELATORIO ok=14 falhas=0'],
    '90_clientes_ficha.sql': ['RELATORIO ok=8 falhas=0'],
    '91_cliente_bloqueado.sql': ['RELATORIO ok=11 falhas=0'],
    '92_cms_publicacoes.sql': ['RELATORIO ok=10 falhas=0'],
    '93_ligacoes_imagens_seguras.sql': ['RELATORIO ok=4 falhas=0'],
    '94_recolha_localizada_servidor.sql': ['RELATORIO ok=7 falhas=0'],
    '96_crm_recuperacao.sql': ['RELATORIO ok=20 falhas=0'],
}
# Sem «begin» próprio (tabelas temporárias «on commit drop»): correm numa só transação (psql -1).
UMA_TRANSACAO = {'42_viaturas_motor.sql', '43_viaturas_fluxo.sql'}
PENDENTES = {}
# Erros que um teste provoca de propósito fora de um bloco que os apanhe (texto do erro); vazio = nenhum é aceite.
ERROS_ESPERADOS = {}
# Precisam dos dados sintéticos de supabase/testes-dados.sql (prestador aprovado com equipa, cliente, tarifa, encomenda, saída).
COM_DADOS = set(ESPERADO)
MAU = re.compile(r'✘|\bFALHOU\b|\|FALHA\||\bFALHA\b|→ ERRO\b')
REL = re.compile(r'RELATORIO\s+(\d+)/(\d+)')
OKF = re.compile(r'RELATORIO\s+ok=(\d+)\s+falhas=(\d+)')
BOM = re.compile(r'✔|\|OK\||\|ok\||^\d+\|(OK|ok)\||tudo OK|^OK\s')

total_falhas, linhas = 0, []
for f in sorted(glob.glob(os.path.join(PASTA, '[0-9]*.sql'))):
    nome = os.path.basename(f)
    if (nome in COM_DADOS) != COM: continue
    if nome in PENDENTES:
        linhas.append(f'PENDENTE  {nome}: {PENDENTES[nome]}'); continue
    r = subprocess.run(['psql', URL, '-X', '-A'] + (['-1'] if nome in UMA_TRANSACAO else []) + ['-f', f], capture_output=True, text=True)
    saida = (r.stdout or '') + '\n' + (r.stderr or '')
    maus = [l.strip() for l in saida.splitlines() if MAU.search(l) and not any(k in l for k in CONHECIDAS.get(nome, []))]
    for a, b in REL.findall(saida):
        if a != b: maus.append(f'RELATORIO {a}/{b}')
    for a, b in OKF.findall(saida):
        if b != '0': maus.append(f'RELATORIO ok={a} falhas={b}')
    esperado = ESPERADO.get(nome, [])
    maus += [f'falta «{t}»' for t in esperado if t not in saida]
    bons = len([l for l in saida.splitlines() if BOM.search(l)]) + sum(int(a) for a, _ in REL.findall(saida)) + sum(int(a) for a, _ in OKF.findall(saida)) + len(esperado)
    pend = [l.strip() for l in saida.splitlines() if l.strip().startswith('PENDENTE')]
    erros = [l.strip() for l in saida.splitlines() if 'ERROR:' in l]
    erro_sem_relatorio = erros and bons == 0
    # Cada ficheiro tem de provar alguma coisa: 0 verificações é falha (antes contava como OK).
    if bons == 0: maus.append('0 verificações (o teste não afirmou nada)')
    # Um ERROR só é aceite quando é o relatório final de propósito («raise exception 'RELATORIO …'», que também desfaz os dados).
    # (a mensagem pode continuar nas linhas seguintes: lê-se o bloco do erro até à próxima linha «psql:»/CONTEXT)
    ls = saida.splitlines(); blocos = []
    for i, l in enumerate(ls):
        if 'ERROR:' in l:
            b = [l]
            for m in ls[i + 1:]:
                if m.startswith(('psql:', 'CONTEXT:', 'LINE ', 'HINT:', 'DETAIL:')) or 'ERROR:' in m: break
                b.append(m)
            blocos.append(' '.join(b))
    PROPOSITO = ('RELATORIO', 'o erro é propositado')
    maus += [f'erro inesperado: {e[:300]}' for e in blocos if not any(k in e for k in PROPOSITO) and not any(k in e for k in ERROS_ESPERADOS.get(nome, []))][:5]
    if maus or erro_sem_relatorio:
        total_falhas += 1
        # Mostra também as linhas do relatório e os erros (ex.: contagem diferente da esperada, ou erro antes do relatório).
        extra = [l.strip() for l in saida.splitlines() if 'FALHA' in l or 'RELATORIO' in l or 'ERROR' in l]
        linhas.append(f'FALHA     {nome}: ' + ' | '.join((maus + [e for e in extra if e not in maus])[:12])[:1500])
    else:
        linhas.append(f'OK        {nome}: {bons} verificações' + (f' ({len(pend)} pendente(s) de ambiente: ' + '; '.join(pend) + ')' if pend else ''))
print('\n'.join(linhas))
print(f"\n{'2.ª fase (com dados sintéticos)' if COM else '1.ª fase (sem dados)'}: {sum(l.startswith('OK') for l in linhas)} ficheiros OK, {total_falhas} com falhas, {len(PENDENTES)} pendentes.")
sys.exit(1 if total_falhas else 0)
