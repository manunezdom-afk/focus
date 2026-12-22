import sys,re,unicodedata,difflib
def w(t):
    t=unicodedata.normalize('NFD',t.lower()); t=''.join(c for c in t if unicodedata.category(c)!='Mn')
    n={'una':'1','un':'1','dos':'2','tres':'3','cuatro':'4','cinco':'5','seis':'6','siete':'7','ocho':'8','nueve':'9','diez':'10','once':'11','doce':'12'}
    return [n.get(x,x) for x in re.findall(r'[a-z0-9]+',t)]
guion,salida=sys.argv[1:3]
s=open(salida,errors='replace').read()
r=re.search(r'RESULTADO (.*?)(?:\nThe app|\n\s*\d+\.\d\d |\Z)',s,re.S)
r=r.group(1) if r else ''
a,b=w(re.sub(r"\[\[.*?\]\]"," ",open(guion).read())),w(r)
m=difflib.SequenceMatcher(None,a,b,autojunk=False)
ok=sum(x.size for x in m.get_matching_blocks())
falta=[' '.join(a[i1:i2])+(' → '+' '.join(b[j1:j2]) if j2>j1 else ' (falta)') for t,i1,i2,j1,j2 in m.get_opcodes() if t!='equal' and i2>i1]
print(f"{salida}: {ok}/{len(a)} palabras iguales ({100*ok/len(a):.0f}%), {len(b)} escritas, borrados={s.count('SE BORRÓ')}, errores={s.count('ERROR')}")
if falta: print('   distintas:', '; '.join(falta[:14]))
