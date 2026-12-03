# Elolog — encontra regras CSS cujas classes ou ids não aparecem em nenhum HTML ou JS (prefixos dinâmicos tidos em conta). Uso: python3 ferramentas/css-morto.py
import re,glob,os,sys
code=''
for f in glob.glob('**/*.js',recursive=True)+glob.glob('**/*.html',recursive=True):
    if 'node_modules' in f or f.endswith('pacote.js') or f.startswith('documentacao/'): continue
    code+=open(f,errors='ignore').read()
dyn=set(m for m in re.findall(r'([a-z][a-z0-9-]*-)\$\{',code))|set(re.findall(r'["\'`]([a-z][a-z0-9-]*-)["\'`]\s*\+',code))|set(re.findall(r'([a-z][a-z0-9-]*-)["\'`]\s*\+',code))  # prefixos dinâmicos
def usada(c):
    if c in code: return True
    return any(c.startswith(p) for p in dyn)
def split_top(t):
    out=[];d=0;cur=''
    for ch in t:
        if ch=='(':d+=1
        elif ch==')':d-=1
        if ch==',' and d==0: out.append(cur);cur=''
        else: cur+=ch
    out.append(cur);return out
tot=0;mort=0;por={};regras={}
for f in sorted(glob.glob('app/**/*.css',recursive=True)+glob.glob('partilhado/**/*.css',recursive=True)):
    s=open(f).read(); s2=re.sub(r'/\*.*?\*/','',s,flags=re.S)
    for m in re.finditer(r'([^{}@]+)\{([^{}]*)\}',s2):
        sels=[x.strip() for x in split_top(m.group(1)) if x.strip()]
        if not sels or any(x.startswith(('from','to')) or re.match(r'^\d',x) for x in sels): continue
        tot+=len(m.group(0))
        def viva(sel):
            if ":is(" in sel or ":where(" in sel or ":has(" in sel: return True
            cls=re.findall(r'\.([a-zA-Z][\w-]*)',re.sub(r':not\([^)]*\)','',sel))
            ids=re.findall(r'#([a-zA-Z][\w-]*)',re.sub(r':not\([^)]*\)','',sel))
            return all(usada(c) for c in cls) and all(i in code for i in ids)
        if not any(viva(x) for x in sels):
            mort+=len(m.group(0)); por[f]=por.get(f,0)+len(m.group(0)); regras.setdefault(f,[]).append(m.group(0))
print('total',tot,'morto',mort)
for f,v in sorted(por.items(),key=lambda x:-x[1])[:15]: print(v,f)

import json;json.dump(regras,open('/tmp/elolog-css-morto.json','w'),ensure_ascii=False)
