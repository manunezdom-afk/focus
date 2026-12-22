"""Pruebas en la cuenta real: qué se escribe y qué tiene que quedar.

E(título, día, hora, fin=…, aviso=…, rec=True, serie=(veces mínimas, días))  evento
T(título, día)  tarea (día None = sin fecha, '*' = da igual)
Día: 0 hoy, 1 mañana… o 'AAAA-MM-DD'. Hora 'HH:MM' o ('+60', 6) = dentro de 60 min, ±6.
Un cambio: '~17:30' (algo quedó a esa hora), '~rojas@16:30' (justo ese), '-gimnasio' (se borró).
espera=240: se queda hasta que el iPhone entregue los avisos o suene la alarma.
"""
import datetime as dt
HOY, AHORA = dt.date.today(), dt.datetime.now()
def luego(*horas):
    """La primera de esas horas de hoy que todavía da tiempo: («a las 8», 20)."""
    return next(((d, f'{h:02d}:00') for d, h in horas if AHORA.hour * 60 + AHORA.minute + 25 < h * 60), None)
def dia(nombre, minimo=0):
    dias = ['lun','mar','mie','jue','vie','sab','dom']; objetivo = dias.index(nombre)
    n = (objetivo - HOY.weekday()) % 7
    return n if n >= minimo else n + 7
def E(t, d, h, **k): return dict(tipo='evento', t=t, d=d, h=h, **k)
def T(t, d='*'): return dict(tipo='tarea', t=t, d=d)
def M(t): return dict(tipo='memoria', t=t)
JUE, VIE, SAB, DOM, LUN = dia('jue',1), dia('vie',1), dia('sab',1), dia('dom',1), dia('lun',1)
COMPRAS = T(r'pan.*leche.*huevos')
SEMANA = [E('dentista',1,'10:00'), E('banco',1,'12:00'), E(r'almuerzo.*mam|mam.*almuerzo|almorzar.*mam',1,'14:00'), E('juan pablo',1,'16:30'),
          E(r'f[uú]tbol|partido',JUE,'21:00'), E('hermano',JUE,'19:00'), E('clase',VIE,'09:00'), E(r'prueba.*econom|econom',VIE,'11:00'),
          COMPRAS, T(r'luz'), T('seguro'), E(r'cumplea',SAB,'20:00'), E('correr',DOM,'10:00')]
FUTBOL = luego(('a las 6', 18), ('a las 8', 20), ('a las 9', 21), ('a las 10', 22), ('a las 11 de la noche', 23))
GIMNASIO = luego(('a las 8 de la noche', 20), ('a las 9 de la noche', 21), ('a las 10 de la noche', 22), ('a las 11 de la noche', 23))
BASURA = luego(('a las 10 de la noche', 22), ('a las 11 de la noche', 23))
C = [
 # — Lo que ya falló una vez —
 dict(id='C01', di=['tengo que ir a buscar a mi hermano como en 1 hora más'], es=[[E('hermano',0,('+60',8))]]),
 dict(id='C02', di=['mañana tengo dentista a las 4:30'], es=[[E('dentista',1,'16:30')]]),
 dict(id='C03', voz='corto.wav', es=[[E('dentista',1,'10:00'),E('banco',1,'12:00'),E('mam',1,'14:00'),E('juan pablo',1,'16:00'),COMPRAS]]),
 dict(id='C04', voz='largo.wav', confirma=True, es=[SEMANA]),
 dict(id='C05', voz='corrido.wav', confirma=True, es=[SEMANA+[E(r'centro comercial|regalo',SAB,'11:00'),E(r'almuerzo familiar|familia',DOM,'13:00'),E(r'estudiar',DOM,'17:00'),E(r'prueba.*c[aá]lculo|c[aá]lculo',LUN,'08:30')]], opcional=[T('regalo')]),
 FUTBOL and dict(id='C06', di=[f'hoy {FUTBOL[0]} tengo fútbol, mañana de diez a doce tengo clases, el jueves a la 1 y media almuerzo con mi papá, el viernes a las 9 de la noche ceno con la Cata y el sábado a las 11 y cuarto voy al centro comercial'],
      es=[[E(r'f[uú]tbol',0,FUTBOL[1]),E('clase',1,'10:00',fin='12:00'),E('pap',JUE,'13:30'),E(r'cen',VIE,'21:00'),E('centro comercial',SAB,'11:15')]]),
 # — Cosas de todos los días —
 dict(id='C07', di=['anótame comprar pan leche y huevos, pagar la luz antes del viernes y llamar al seguro del auto'], es=[[COMPRAS,T('luz'),T('seguro')]]),
 BASURA and dict(id='C08', di=[f'recuérdame sacar la basura {BASURA[0]}'], es=[[E('basura',0,BASURA[1],rec=True)]]),
 dict(id='C09', di=['el viernes a las 3 tengo prueba de cálculo, avísame una hora antes'], es=[[E(r'c[aá]lculo',VIE,'15:00',aviso=60)]]),
 dict(id='C10', di=['todos los lunes y miércoles tengo gimnasio a las 7 de la tarde'], es=[[E('gimnasio','*','19:00',serie=(16,[2,4]))]]),
 dict(id='C11', di=['mañana de nueve a once estudio cálculo'], es=[[E(r'c[aá]lculo|estudi',1,'09:00',fin='11:00')]]),
 dict(id='C12', di=['mañana a las 5 tengo kine, no, mejor a las 6'], es=[[E('kine',1,'18:00')]]),
 dict(id='C13', di=['Mañana 4:30 reunión con Juan Pablo y 6:00 partido'], es=[[E('juan pablo',1,'16:30'),E('partido',1,'18:00')]]),
 dict(id='C14', di=['pasado mañana en la mañana tengo que llevar el auto al mecánico tipo 8:30'], es=[[E(r'mec[aá]nico',2,'08:30')]]),
 dict(id='C15', di=['el 5 de enero a las 3 de la tarde tengo hora con el dermatólogo'], es=[[E(r'dermat',f'{HOY.year+1}-01-05','15:00')]]),
 dict(id='C16', di=['oye cachai que el sábado hay carrete en la casa del Nico como a las 10 y antes tengo que pasar a comprar hielo'], es=[[E(r'carrete|nico',SAB,'22:00'),T('hielo')]], flexible=['hielo']),
 dict(id='C17', di=['el 28 viajo a La Serena, el bus sale a las 11 de la noche'], es=[[E(r'serena|bus|viaj',f'{HOY.year}-12-28','23:00')]]),
 # — Conversaciones: crear, cambiar, borrar —
 dict(id='C18', di=['mañana tengo peluquería a las 4','mejor a las 5 y media','al final no voy, bórrala'], confirma=True, es=[[E('peluquer',1,'16:00')],['~17:30'],['-peluquer']]),
 dict(id='C19', di=['tengo que comprar el regalo de la Cata','ya lo compré'], es=[[T('regalo')],['~hecha']]),
 GIMNASIO and dict(id='C20', di=[f'anótame gimnasio hoy {GIMNASIO[0]} y clases de inglés mañana a las 6','borra las dos cosas que te acabo de decir'], confirma=True, es=[[E('gimnasio',0,GIMNASIO[1]),E('ingl',1,'18:00')],['-gimnasio','-ingl']]),
 # — Conversar, preguntar, pedir consejo —
 dict(id='C21', di=['¿qué tengo mañana?'], agenda=[1], es=[[]]),
 dict(id='C22', di=['estoy súper cansado y tengo que estudiar para la prueba del lunes, ¿qué me recomiendas?'], es=[[]]),
 dict(id='C23', di=['hoy no voy a ir al gimnasio, estoy muerto'], es=[[]]),
 dict(id='C24', di=['recuerda que los martes entreno con Pablo'], es=[[M('pablo')]]),
 dict(id='C25', di=['mañana tengo reunión con el profe a las 11, ¿qué debería llevar preparado?'], es=[[E('profe',1,'11:00')]]),
 dict(id='C26', di=['ayúdame a organizar la tarde: tengo que estudiar 2 horas, ir al súper y entrenar'], confirma=True, es=[None]),
 dict(id='C27', di=['hola, ¿cómo estás?'], es=[[]]),
 # — Lo que falló el 22 de diciembre —
 dict(id='C29', di=['mañana a las 5 tengo reunión con Ramiro Quezada y en dos semanas más, también a las 5, reunión con Ramiro','cambia la reunión de mañana a las 4:30'],
      es=[[E('quezada',1,'17:00'),E(r'reuni.n con ramiro$',14,'17:00')],['~quezada@16:30']]),
 dict(id='C30', di=['tengo que sacar la ropa de la lavadora en 3 minutos'], espera=260, es=[[E(r'ropa|lavadora',0,('+3',3))]]),
 dict(id='C31', di=['despiértame a las 9'], es=[[E('despert','*','09:00',alarma=True)]]),
 dict(id='C32', di=['mañana a las 9 tengo kine','mejor a las 10','avísame una hora antes','¿qué más tengo mañana?','gracias','anota que tengo que llevar la orden médica'],
      es=[[E('kine',1,'09:00')],['~kine@10:00'],['~kine@avisa 60'],[],[],None]),
 dict(id='C33', di=['el sábado a las 9 de la noche es el cumpleaños de mi mamá, ¿qué le regalo?'], es=[[E(r'cumplea',SAB,'21:00')]]),
 # Suena fuerte: solo con la persona al tanto.
 dict(id='C34', di=['ponme una alarma en 3 minutos'], espera=260, es=[[E('alarma','*',('+3',3),alarma=True)]]),
]
C = [caso for caso in C if caso]
if __name__ == '__main__':
    import json, sys
    json.dump([{k:c[k] for k in ('id','di','voz','confirma','agenda','espera') if k in c} for c in C], open(sys.argv[1],'w'), ensure_ascii=False, indent=1)
    print(len(C), 'casos,', sum(len(c.get('di',[])) + ('voz' in c) for c in C), 'mensajes')
