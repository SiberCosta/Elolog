#!/usr/bin/env python3
"""Ensaio de reposição da cópia de segurança (AUD-022).

Compara, tabela a tabela, o número de linhas de cada bloco COPY de data.sql (a cópia) com o número de linhas
na base descartável onde a cópia foi reposta. Não mostra dados: só nomes de tabelas e contagens.
Uso: ensaio-reposicao.py <ligação da base descartável> <pasta com data.sql>
Sai com erro se alguma tabela tiver contagem diferente, se a cópia não tiver tabelas ou se faltar public.encomendas.
"""
import os, re, subprocess, sys

def contar_copia(caminho):
    contagens, atual, n = {}, None, 0
    padrao = re.compile(r'^COPY\s+("?[\w$]+"?)\."?([\w$]+)"?\s.*FROM stdin;')
    with open(caminho, encoding='utf-8', errors='replace') as f:
        for linha in f:
            if atual is None:
                m = padrao.match(linha)
                if m:
                    atual, n = (m.group(1).strip('"'), m.group(2)), 0
            elif linha.rstrip('\n') == '\\.':
                contagens[atual] = contagens.get(atual, 0) + n
                atual = None
            else:
                n += 1
    return contagens

def contar_base(url, tabelas):
    sql = ' union all '.join(
        "select '%s.%s', count(*) from \"%s\".\"%s\"" % (s, t, s.replace('"', '""'), t.replace('"', '""')) for s, t in tabelas)
    saida = subprocess.run(['psql', url, '-X', '-A', '-t', '-F', '|', '-v', 'ON_ERROR_STOP=1', '-c', sql],
                           check=True, capture_output=True, text=True).stdout
    return {tuple(l.split('|')[0].split('.', 1)): int(l.split('|')[1]) for l in saida.splitlines() if l.strip()}

def main():
    url, pasta = sys.argv[1], sys.argv[2]
    copia = contar_copia(os.path.join(pasta, 'data.sql'))
    if not copia:
        print('::error::A cópia não tem tabelas com dados (data.sql sem blocos COPY).'); return 1
    base = contar_base(url, sorted(copia))
    diferentes = [(t, copia[t], base.get(t)) for t in sorted(copia) if base.get(t) != copia[t]]
    total = sum(copia.values())
    linhas = ['## Ensaio de reposição', '', f'Tabelas na cópia: {len(copia)} · linhas: {total} · diferenças: {len(diferentes)}', '',
              '| Tabela | Cópia | Reposta |', '|---|---:|---:|']
    linhas += [f'| {s}.{t} | {c} | {base.get((s, t))} |' for (s, t), c in sorted(copia.items()) if c or base.get((s, t))]
    resumo = os.environ.get('GITHUB_STEP_SUMMARY')
    if resumo:
        with open(resumo, 'a', encoding='utf-8') as f: f.write('\n'.join(linhas) + '\n')
    print('\n'.join(linhas))
    if ('public', 'encomendas') not in copia:
        print('::error::A cópia não tem public.encomendas.'); return 1
    for (s, t), c, b in diferentes:
        print(f'::error::{s}.{t}: cópia {c}, reposta {b}')
    return 1 if diferentes else 0

if __name__ == '__main__':
    sys.exit(main())
