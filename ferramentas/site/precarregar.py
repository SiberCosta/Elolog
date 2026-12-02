#!/usr/bin/env python3
"""Elolog — pede logo no início de cada página os ficheiros que o navegador só descobriria tarde.

Os <script> normais no fim da página (e os que vêm depois de outro script) eram pedidos um a seguir ao outro:
cada um esperava pelo anterior (até 15 «ondas» na área de cliente). Um <link rel="preload"> no <head> faz o
navegador pedi-los todos ao mesmo tempo, logo no início. A ordem de execução não muda: continua a ser a dos <script>.

Uso (na raiz do projeto):  python3 ferramentas/site/precarregar.py              → atualiza as páginas
                           python3 ferramentas/site/precarregar.py --verificar  → só confirma (sai com 1 se faltar)
Corra-o depois de juntar ou tirar um <script> ou um estilo de uma página.
"""
import re, sys, pathlib

RAIZ = pathlib.Path(__file__).resolve().parents[2]
PAGINAS = ["site/inicio.html", "site/simulador.html", "site/legal.html", "site/seguimento.html", "site/validar.html",
           "site/enviar-para-sao-tome.html", "site/custo-envio-sao-tome.html", "site/navios-lisboa-sao-tome.html",
           "app/area-cliente.html"]
INICIO, FIM = "<!-- precarregar:inicio (gerado por ferramentas/site/precarregar.py) -->", "<!-- precarregar:fim -->"
BLOCO = re.compile(re.escape(INICIO) + r".*?" + re.escape(FIM) + r"\n?", re.S)


def bloco(html, pagina):
    sem = BLOCO.sub("", html)
    primeiro_script = sem.find("<script")
    vistos, linhas = set(), []

    def junta(tipo, href):
        if href.startswith(("http:", "https:", "//", "data:")) or href in vistos:
            return
        vistos.add(href)
        linhas.append(f'<link rel="preload" as="{tipo}" href="{href}">')

    # estilos que só aparecem depois de um <script> (o navegador espera pelo script antes de os ver)
    for m in re.finditer(r'<link rel="stylesheet" href="([^"]+)"', sem):
        if primeiro_script != -1 and m.start() > primeiro_script:
            junta("style", m.group(1))
    # scripts normais (sem async/defer): são os que bloqueiam e se pedem um a um
    for m in re.finditer(r"<script([^>]*)\ssrc=\"([^\"]+)\"([^>]*)>", sem):
        atributos = m.group(1) + m.group(3)
        if "async" in atributos or "defer" in atributos or "module" in atributos:
            continue
        junta("script", m.group(2))
    if pagina == "app/area-cliente.html":  # o pacote é escrito por pagina-3.js, não aparece no HTML
        ref = re.search(r"comum/pacote\.js\?h=[0-9a-f]+", (RAIZ / "app/comum/pagina-3.js").read_text(encoding="utf-8"))
        if ref:
            junta("script", ref.group(0))
    if not linhas:
        return sem
    texto = INICIO + "\n" + "\n".join(linhas) + "\n" + FIM + "\n"
    # logo antes do 1.º estilo: o mais cedo possível, depois da política de segurança (CSP) e do <title>
    pos = sem.find('<link rel="stylesheet"')
    if pos == -1:
        pos = sem.find("</head>")
    inicio_linha = sem.rfind("\n", 0, pos) + 1
    return sem[:inicio_linha] + texto + sem[inicio_linha:]


def main():
    verificar = "--verificar" in sys.argv
    faltam = []
    for pagina in PAGINAS:
        caminho = RAIZ / pagina
        html = caminho.read_text(encoding="utf-8")
        novo = bloco(html, pagina)
        if novo != html:
            faltam.append(pagina)
            if not verificar:
                caminho.write_text(novo, encoding="utf-8")
    if verificar and faltam:
        print("Pré-carregamento desatualizado em:", ", ".join(faltam), "→ corra  python3 ferramentas/site/precarregar.py")
        sys.exit(1)
    print(("Atualizadas: " + ", ".join(faltam)) if faltam and not verificar else "Pré-carregamento em dia")


if __name__ == "__main__":
    main()
