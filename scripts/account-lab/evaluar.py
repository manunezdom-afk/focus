import json,re,sys,unicodedata,datetime as dt
from casos import C, HOY
def plano(x): return ''.join(c for c in unicodedata.normalize('NFD', x.lower()) if unicodedata.category(c) != 'Mn')
def cuadra(patron, titulo): return re.search(plano(patron), plano(titulo)) is not None
turnos, notas, extra = {}, {}, []
for linea in open(sys.argv[1], errors='replace'):
    i = linea.find('LAB {')
    if i < 0: continue
    d = json.loads(linea[i+4:])
    if 'turno' in d: turnos[(d['caso'], d['turno'])] = d
    elif 'caso' in d: notas.setdefault(d['caso'], []).append({k:v for k,v in d.items() if k != 'caso'})
    else: extra.append(d)
for d in extra: print('·', json.dumps(d, ensure_ascii=False)[:900])
def leer(l):
    p = [x.strip() for x in l.split(' | ')]
    clase, _, titulo = p[0].partition(' ')
    r = dict(l=l, clase=clase, t=titulo)
    if clase == '+evento':
        r['d'] = p[1][:10]; h = p[2].split('-'); r['h'] = h[0]; r['fin'] = h[1] if len(h) > 1 else None
        r['rec'], r['alarma'] = 'recordatorio' in p[3:], 'alarma' in p[3:]
        a = [x for x in p[3:] if x.startswith('avisa ')]; r['aviso'] = int(a[0].split()[1].split(',')[0]) if a else None
        s = [x for x in p[3:] if re.match(r'x\d+ hasta', x)]
        r['serie'] = (int(re.match(r'x(\d+)', s[0])[1]), json.loads(re.search(r'\[.*\]', s[0])[0])) if s else None
    if clase == '+tarea': r['d'] = p[1][:10]
    return r
def fecha(d): return d if isinstance(d, str) else (HOY + dt.timedelta(days=d)).isoformat()
def falla(e, r, d):
    m = []
    if e['tipo'] == 'evento':
        if e['d'] != '*' and r['d'] != fecha(e['d']): m.append(f"día {r['d']} ≠ {fecha(e['d'])}")
        if isinstance(e['h'], tuple):
            real = dt.datetime.fromisoformat(r['d'] + 'T' + r['h'])
            falta = (real - dt.datetime.now()).total_seconds() / 60
            if not -200 < falta - int(e['h'][0]) < e['h'][1]: m.append(f"en {falta:.0f} min")
        elif r['h'] != e['h']: m.append(f"hora {r['h']} ≠ {e['h']}")
        if e.get('fin') != r['fin']: m.append(f"fin {r['fin']} ≠ {e.get('fin')}")
        if e.get('aviso') and r['aviso'] != e['aviso']: m.append(f"aviso {r['aviso']}")
        if e.get('rec') and not r['rec']: m.append('no es recordatorio')
        if bool(e.get('alarma')) != r['alarma']: m.append('con alarma' if r['alarma'] else 'sin alarma')
        if e.get('serie'):
            if not r['serie']: m.append('no se repite')
        elif r['serie']: m.append(f"se repite {r['serie']}")
    elif e['tipo'] == 'tarea' and e['d'] != '*':
        if r['d'] != ('sin fecha' if e['d'] is None else fecha(e['d'])): m.append(f"día {r['d']}")
    return m
ok = mal = 0
for c in C:
    if not any(k[0] == c['id'] for k in turnos): continue
    problemas = []
    for n, espera in enumerate(c['es']):
        d = turnos.get((c['id'], n))
        if not d: problemas.append(f'turno {n} sin respuesta'); continue
        if d.get('error'): problemas.append('ERROR ' + d['error'])
        if not d['contesto']: problemas.append('no contestó')
        if espera is None: continue
        cambios = [leer(l) for l in d['cambios']]
        if espera and isinstance(espera[0], str):
            for x in espera:
                if x[0] == '-': bien = any(r['clase'] in ('-evento','-tarea') and cuadra(x[1:], r['t']) for r in cambios)
                else:
                    cual, _, queda = x[1:].rpartition('@')
                    bien = any(r['clase'][0] == '~' and cuadra(cual, r['t']) and queda in r['l'].split('->')[-1] for r in cambios)
                    if cual and sum(r['clase'][0] == '~' for r in cambios) != 1: problemas.append(f'turno {n}: cambió otra cosa')
                if not bien: problemas.append(f'turno {n}: falta {x}')
            continue
        libres = list(cambios)
        for e in espera:
            clases = {'evento':['+evento'],'tarea':['+tarea'],'memoria':['+memoria']}[e['tipo']]
            if any(cuadra(f, e['t']) for f in c.get('flexible', [])): clases = ['+evento','+tarea']
            pares = [r for r in libres if r['clase'] in clases and cuadra(e['t'], r['l'] if e['tipo'] == 'memoria' else r['t'])]
            if e.get('serie') and pares:
                veces = sum(r['serie'][0] for r in pares if r['serie']); dias = sorted({x for r in pares if r['serie'] for x in r['serie'][1]})
                if veces < e['serie'][0] or dias != e['serie'][1]: problemas.append(f"serie {veces} {dias}")
                if any(r['h'] != e['h'] for r in pares): problemas.append('hora de la serie')
                for r in pares: libres.remove(r)
                continue
            if not pares: problemas.append(f"falta «{e['t']}»"); continue
            r = min(pares, key=lambda r: len(falla(e, r, d)) if r['clase'] == '+' + e['tipo'] else 0)
            if r['clase'] == '+' + e['tipo'] and falla(e, r, d): problemas.append(f"{r['t']}: " + ', '.join(falla(e, r, d)))
            libres.remove(r)
        for r in libres:
            if any(cuadra(o['t'], r['t']) for o in c.get('opcional', [])) or (r['clase'] == '+memoria'): continue
            problemas.append('sobra ' + r['l'])
    if c.get('espera'):
        fin = next((x for x in notas.get(c['id'], []) if 'avisos_que_llegaron' in x), {})
        if not fin.get('avisos_esperados') and not any(x.get('alarmas') for x in notas.get(c['id'], [])): problemas.append('no puso ningún aviso')
        elif fin.get('avisos_que_llegaron') != fin.get('avisos_esperados'): problemas.append(f"llegaron {fin.get('avisos_que_llegaron')} de {fin.get('avisos_esperados')} avisos")
    ok, mal = ok + (not problemas), mal + bool(problemas)
    print(('OK  ' if not problemas else 'MAL ') + c['id'], ' // '.join(problemas))
    for n in range(9):
        d = turnos.get((c['id'], n))
        if not d: break
        for x in notas.get(c['id'], []) if n == 0 else []: print('     ·', json.dumps(x, ensure_ascii=False)[:700])
        print(f"   {d['segundos']}s «{d['dijo'][:110]}»")
        if d.get('propuesta'): print('     PROPUESTA', d['propuesta'], '(toca lo suyo!)' if d.get('toca_lo_suyo') else '')
        for l in d['cambios']: print('      ', l)
        for r in d['respuestas']: print('     >', r.replace('\n', ' / ')[:700])
print(f'{ok} bien, {mal} mal')
t = [d['segundos'] for d in turnos.values()]
if t: print(f'tiempo: {sum(t)/len(t):.1f} s promedio, {max(t)} s el más largo')
