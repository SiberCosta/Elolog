#!/usr/bin/env python3
"""Elolog — corre os testes SQL (servidor/supabase/testes) numa base de TESTE já com a linha de base e supabase/seed.sql.
Uso: python3 ferramentas/supabase/correr-testes-sql.py postgresql://postgres:postgres@127.0.0.1:54322/postgres
Nunca apontar para a produção: os testes criam dados (a maioria desfaz tudo no fim, mas não todos).
Falha (código 1) se algum teste der ✘ / FALHA / FALHOU / RELATORIO incompleto, ou um erro sem relatório.
"""
import glob, os, re, subprocess, sys

URL = sys.argv[1] if len(sys.argv) > 1 else ''
if not URL or 'supabase.co' in URL or 'pooler' in URL:
    sys.exit('Indique o endereço de uma base de TESTE local (nunca a produção).')
PASTA = os.path.join(os.path.dirname(__file__), '..', '..', 'servidor', 'supabase', 'testes')

# Falhas conhecidas e explicadas (não contam): o teste tem uma expectativa antiga ou depende do que só a produção tem.
CONHECIDAS = {
    '01_instalacao.sql': ['anon só executa validar_empresa'],  # site_conteudo e rastrear_encomenda são públicos de propósito (site)
    '05_producao.sql': ['tarefas agendadas existem'],          # a base de teste não agenda tarefas (pg_cron) de propósito
    '29_regras_cobranca.sql': ['prestador sem armazém: usa o km indicado'],  # desde a v168 (00201) sem armazém a recolha fica fora do preço
    '31_fase1.sql': ['o público continua a executar só validar_empresa'],    # como no 01: site_conteudo e rastrear_encomenda são públicos
}
# Precisam de dados de teste próprios (empresa, encomenda, prestador disponível) ou testam funções retiradas: ainda não automatizados.
PENDENTES = {
    '21_funis.sql': 'painel_funis foi retirado (v104)',
    '24_regras_operacao.sql': 'precisa de encomenda com pagamento',
    '34_site_publico.sql': 'precisa de saídas e prestadores do site',
    '35_site_cores_calendario.sql': 'só relatório informativo',
    '36_classificacoes.sql': 'precisa de prestador existente',
    '37_titulos_logos.sql': 'só relatório informativo',
    '38_reagendar_recolha.sql': 'precisa de encomenda existente',
    '39_fluxo_completo.sql': 'precisa de prestador e tarifas',
    '40_regras_preco_pagamento.sql': 'precisa de prestador disponível',
    '41_pagamento_prestacoes.sql': 'precisa de encomenda de teste',
    '42_viaturas_motor.sql': 'precisa de preparação t42',
    '43_viaturas_fluxo.sql': 'precisa de preparação t43',
}
MAU = re.compile(r'✘|\bFALHOU\b|\|FALHA\||\bFALHA\b')
REL = re.compile(r'RELATORIO\s+(\d+)/(\d+)')
BOM = re.compile(r'✔|\|OK\||\|ok\||^\d+\|(OK|ok)\||tudo OK|^OK\s')

total_falhas, linhas = 0, []
for f in sorted(glob.glob(os.path.join(PASTA, '[0-9]*.sql'))):
    nome = os.path.basename(f)
    if nome in PENDENTES:
        linhas.append(f'PENDENTE  {nome}: {PENDENTES[nome]}'); continue
    r = subprocess.run(['psql', URL, '-X', '-A', '-f', f], capture_output=True, text=True)
    saida = (r.stdout or '') + '\n' + (r.stderr or '')
    maus = [l.strip() for l in saida.splitlines() if MAU.search(l) and not any(k in l for k in CONHECIDAS.get(nome, []))]
    for a, b in REL.findall(saida):
        if a != b: maus.append(f'RELATORIO {a}/{b}')
    bons = len([l for l in saida.splitlines() if BOM.search(l)]) + sum(int(a) for a, _ in REL.findall(saida))
    erros = [l.strip() for l in saida.splitlines() if 'ERROR:' in l]
    erro_sem_relatorio = erros and bons == 0
    if maus or erro_sem_relatorio:
        total_falhas += 1
        linhas.append(f'FALHA     {nome}: ' + ' | '.join((maus or erros)[:5])[:400])
    else:
        linhas.append(f'OK        {nome}: {bons} verificações')
print('\n'.join(linhas))
print(f"\n{sum(l.startswith('OK') for l in linhas)} ficheiros OK, {total_falhas} com falhas, {len(PENDENTES)} pendentes.")
sys.exit(1 if total_falhas else 0)
