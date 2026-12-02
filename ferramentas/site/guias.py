"""Gera as páginas-guia do site público (para quem pesquisa no Google como enviar para São Tomé e Príncipe).
Usa o cabeçalho, o menu e o rodapé de site/legal.html, para as páginas ficarem iguais ao resto do site.
O texto está em ferramentas/site/guias_texto.py. Sem preços nem prazos inventados: os valores reais vêm do simulador
e das saídas publicadas pelos prestadores. Uso: python3 ferramentas/site/guias.py"""
import html, json, pathlib, re, sys
sys.path.insert(0, str(pathlib.Path(__file__).parent))
from guias_texto import GUIAS
RAIZ = pathlib.Path(__file__).resolve().parents[2]
BASE = 'https://elolog.pt/site/'
modelo = (RAIZ / 'site/legal.html').read_text()
cabeca, resto = modelo.split('<body>', 1)
nav = re.search(r'<!-- NAVBAR.*?</nav>', resto, re.S).group(0)
rodape_ini = resto.index('<!-- FOOTER')
rodape = resto[rodape_ini:resto.index('</footer>', rodape_ini) + len('</footer>')]
scripts = resto[resto.index('</footer>') + len('</footer>'):].replace('<script src="scripts/legal-navegacao.js?v=186"></script>', '<script src="scripts/legal-navegacao.js?v=186"></script>')
e = lambda s: html.escape(s, quote=True)

def head(g):
    h = cabeca
    url = BASE + g['ficheiro']
    trocas = {
        r'<title>[^<]*</title>': f'<title>{e(g["titulo"])} | Elolog</title>',
        r'<meta name="description" content="[^"]*">': f'<meta name="description" content="{e(g["descricao"])}">',
        r'<link rel="canonical" href="[^"]*">': f'<link rel="canonical" href="{url}">',
        r'<meta property="og:title" content="[^"]*">': f'<meta property="og:title" content="{e(g["titulo"])} | Elolog">',
        r'<meta property="og:description" content="[^"]*">': f'<meta property="og:description" content="{e(g["descricao"])}">',
        r'<meta property="og:url" content="[^"]*">': f'<meta property="og:url" content="{url}">',
        r'<meta name="twitter:title" content="[^"]*">': f'<meta name="twitter:title" content="{e(g["titulo"])} | Elolog">',
        r'<meta name="twitter:description" content="[^"]*">': f'<meta name="twitter:description" content="{e(g["descricao"])}">',
    }
    for a, b in trocas.items():
        h, n = re.subn(a, b.replace('\\', '\\\\'), h)
        if n != 1: sys.exit(f'{g["ficheiro"]}: não encontrei {a}')
    ld = [{'@context': 'https://schema.org', '@type': 'FAQPage', 'mainEntity': [
              {'@type': 'Question', 'name': p, 'acceptedAnswer': {'@type': 'Answer', 'text': r}} for p, r in g['faq']]},
          {'@context': 'https://schema.org', '@type': 'BreadcrumbList', 'itemListElement': [
              {'@type': 'ListItem', 'position': 1, 'name': 'Início', 'item': BASE + 'inicio.html'},
              {'@type': 'ListItem', 'position': 2, 'name': g['titulo'], 'item': url}]}]
    h += '<link rel="stylesheet" href="estilos/guias.css?v=188">\n'
    h += ''.join(f'<script type="application/ld+json">{json.dumps(x, ensure_ascii=False)}</script>\n' for x in ld)
    return h

def corpo(g):
    ind = ''.join(f'<a href="#{s["id"]}">{e(s["titulo"])}</a>' for s in g['seccoes']) + '<a href="#perguntas">Perguntas frequentes</a>'
    secs = ''
    for s in g['seccoes']:
        secs += (f'<section class="simulator-section-card legal-bloco" id="{s["id"]}"><div class="section-card-title">'
                 f'<span class="section-icon"><i class="ic ic-{s.get("icone","file")}" aria-hidden="true"></i></span>'
                 f'<div><h2>{e(s["titulo"])}</h2></div></div>{s["html"]}</section>\n')
    faq = ''.join(f'<details class="guia-faq"><summary>{e(p)}</summary><p>{e(r)}</p></details>' for p, r in g['faq'])
    secs += (f'<section class="simulator-section-card legal-bloco" id="perguntas"><div class="section-card-title">'
             f'<span class="section-icon"><i class="ic ic-clipboard" aria-hidden="true"></i></span><div><h2>Perguntas frequentes</h2></div></div>{faq}</section>\n')
    outros = ''.join(f'<a class="legal-cartao" href="{o["ficheiro"]}"><strong>{e(o["curto"])}</strong><span>{e(o["descricao"][:90])}…</span></a>'
                     for o in GUIAS if o is not g)
    cta = ('<section class="simulator-section-card legal-bloco guia-cta"><h2>Simule o seu envio agora</h2>'
           '<p>Indique origem, destino e peso ou volume. Vê o preço e o prazo dos prestadores disponíveis, sem compromisso.</p>'
           '<div class="guia-cta-acoes"><a class="btn-primary" href="simulador.html">Simular envio</a>'
           '<a class="btn-secondary" href="https://wa.me/351934876092" target="_blank" rel="noopener">Falar por WhatsApp</a></div></section>\n'
           f'<section class="simulator-section-card legal-bloco"><h2>Outros guias</h2><div class="legal-acoes">{outros}</div></section>')
    return (f'<main class="legal-page guia-page" id="topo"><section class="simulator-hero legal-hero"><div class="simulator-hero-pattern" aria-hidden="true"></div>'
            f'<div class="simulator-hero-inner"><span class="simulator-kicker"><i></i> Guia</span><h1>{g["h1"]}</h1><p>{e(g["intro"])}</p>'
            f'<div class="simulator-hero-trust">{"".join(f"<span>{e(t)}</span>" for t in g["selos"])}</div>'
            f'<div class="guia-hero-acoes"><a class="btn-primary" href="simulador.html">Simular envio</a></div></div></section>'
            f'<div class="legal-shell"><nav class="legal-indice" aria-label="Nesta página"><strong>Nesta página</strong>{ind}</nav>'
            f'<div class="legal-conteudo">\n{secs}{cta}</div></div></main>')

def compactar(s):
    linhas = [l.strip() for l in re.sub(r'(</(?:section|p|ul|ol|details|div|nav|h2)>)', r'\1\n', s).split('\n') if l.strip()]
    out, cur = [], ''
    for l in linhas:
        if cur and len(cur) + len(l) > 900: out.append(cur); cur = l
        else: cur = (cur + ' ' + l) if cur else l
    return '\n'.join(out + [cur] if cur else out)

for g in GUIAS:
    pag = head(g) + '<body>\n' + nav + '\n' + compactar(corpo(g)) + '\n' + rodape + scripts
    (RAIZ / 'site' / g['ficheiro']).write_text(pag)
    print(g['ficheiro'], len(pag.splitlines()), 'linhas')
