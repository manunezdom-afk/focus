# Focus 2.0

Focus convierte intenciones en pendientes, eventos y recordatorios, y ayuda a decidir el siguiente paso. Primera audiencia: estudiantes y jóvenes profesionales con muchas cosas en mente y poco tiempo para administrar un sistema.

**Bucle:** capturar → organizar → actuar → completar. El valor inicial es guardar una primera intención útil sin crear una cuenta ni elegir un sistema de productividad.

## Decisiones

| Tratamiento | Sistema | Motivo |
|---|---|---|
| Conservar | SwiftUI nativo, modelos, Keychain, EventKit de lectura, APIs y RLS existentes | Base útil; no se necesita migrar de framework ni base de datos. |
| Mejorar | Sync, autenticación, recordatorios, DTO de fechas, coste y telemetría | Se detectaron pérdida de ediciones offline, contaminación entre cuentas, refresco destructivo y observabilidad incompleta. |
| Reconstruir | Navegación, Hoy, Hilante/captura, formularios y onboarding | Las tareas estaban apagadas. Hoy y chat tenían ejecutores distintos. Editar un evento borraba metadatos. |
| Retirar del recorrido | Pager horizontal, segmentos Bandeja/Acciones/Chat, datos de ejemplo en listas reales, halos animados permanentes, tutoriales superpuestos, controles futuros | Aumentaban complejidad sin fortalecer el bucle. Los ejemplos solo ilustran el onboarding y nunca se guardan automáticamente. |
| Posponer | Kairos, Spark, expansión de ecosistema | Primero fiabilidad y utilidad individual. |

Navegación: **Hoy · Pendientes · Agenda · Hilante**. Ajustes se abre desde el encabezado. Hilante es una acción disponible en Hoy y una conversación de seguimiento; ambas comparten el mismo ejecutor. Una tarea no necesita hora. Un evento tiene un momento. Un aviso geográfico no se inventa si la app no puede ejecutarlo.

El rediseño visual de septiembre usa tipografía del sistema con Dynamic Type, fondos perla/tinta, luz azul e índigo estática y controles nativos. Bienvenida, Hoy y Hilante tienen una jerarquía más expresiva; tareas y agenda conservan superficies tranquilas. El correo aparece después de elegir el acceso a la cuenta. La apariencia sigue el sistema o la preferencia del usuario. Ningún retraso de splash ni animación permanente forma parte del flujo principal.

**Primera entrada (diciembre, build 48).** La bienvenida son cuatro pantallas breves que se pueden saltar: un ejemplo animado de captura, dónde queda cada cosa, una propuesta de ejemplo que se responde de un toque y la elección entre crear la cuenta o empezar sin ella. Los ejemplos están rotulados y nunca se guardan. Ningún permiso se pide ahí: calendario y avisos se piden desde la lista «Primeros pasos» de Hoy, que se tacha sola con el estado real y se puede ocultar. Quien escribe sin cuenta ya no recibe un error: una tarjeta ofrece crear la cuenta (el borrador vuelve al campo) o guardar el texto tal cual como pendiente, que es una acción manual, sin interpretación local. La bienvenida se repite desde Ajustes → Acerca de Focus → Cómo funciona Focus.

**Widgets y trato personal (diciembre, build 49).** Dos widgets: **Hoy** (lo que sigue y lo importante; pequeño, mediano, grande y pantalla de bloqueo) y **Pendientes** (los de hoy, que se marcan como hechos sin abrir la app). La app es la única que escribe el resumen que leen (`WidgetBridge`, grupo de aplicaciones; sin notas ni lugares) y la extensión solo deja una cola de pendientes marcados, que la app aplica y sincroniza al abrirse. El contenido cambia solo con la hora: cada widget recibe una entrada por cada instante en que algo cambia (empieza o termina una actividad, cambia el «en 20 min», vence un pendiente, pasa la medianoche). El orden de los pendientes es el de «Lo importante» de Hoy. Focus saluda por el nombre: el de pila de la cuenta o el que la persona escriba en Ajustes → Sobre ti, que se guarda solo en el iPhone; vacío significa no usar ninguno.

**Avisos personalizados (diciembre, build 50).** Los avisos ya no muestran el título pelado de la actividad: hablan con una frase completa que se arma en el iPhone, sin IA (`NotificationCopy` y `SpokenTitle`). Arriba va cuánto falta («En 10 minutos», «Ya es hora», «Vence en 30 minutos») y debajo la frase: «Recuerda que a las 15:00 tienes que ir a buscar a tu hermano.» Un título que empieza con un infinitivo, con una orden en «tú» o con «tengo que…» se dice como obligación; uno que empieza con un sustantivo habitual de una agenda, como algo que se tiene («tienes reunión con Ana»); cualquier otro se cita tal cual. Después va una línea propia del tipo de actividad y del estilo elegido en Ajustes → Asistente (o, en su lugar, la nota que la persona escribió para ese aviso) y el lugar. Con el estilo cercano el aviso empieza por el nombre. Hay tres clases: actividades y recordatorios (los avisos que la persona eligió al crearlos), pendientes con fecha y hora (uno solo, 30 minutos antes de vencer) y el resumen de la mañana, que es optativo, silencioso y llega a la hora elegida en Ajustes. Desde la notificación se puede posponer 10 minutos o 1 hora y marcar «Listo» o «Hecho» sin abrir la app: la marca queda en la misma cola del grupo de aplicaciones que usan los widgets, y la app la aplica y sincroniza al abrirse. Todo sale del iPhone: son notificaciones locales y no se envía nada nuevo al servidor.

**Mensajes del día (diciembre, build 54).** Focus le escribe a la persona hasta tres veces al día, como lo haría alguien que la conoce: cómo le fue en algo, una idea para un rato libre, un dato de lo que le gusta o una pregunta para conocerla mejor. El iPhone elige los momentos (`DayNotePlanner`: media mañana, tarde, noche y 15 minutos después de algo que pasa una sola vez; nunca durante una actividad ni encima de otro aviso) y una sola llamada a la IA redacta hoy y mañana (`mode: 'day-notes'` en `api/focus-assistant.js`, `api/_lib/dayNotes.js`), con una segunda en el día solo si la persona contó algo nuevo. Cada mensaje llega como aviso local y queda en la conversación, donde se le puede contestar («dale» agenda la idea). El servidor descarta lo que no debe verse en la pantalla de bloqueo (salud, dinero, cifras, enlaces, acciones que no hizo, horas pasadas u ocupadas) y la app retira el mensaje si su actividad se mueve o se borra. Está apagado hasta que la persona lo acepta en Hoy o en Ajustes → Mensajes del día. No gasta los 30 mensajes diarios, pero sí entra en el tope total de IA (unos US$0,001 por persona al día) y se salta cuando queda menos del 10 % del presupuesto.

**Focus aprende tus costumbres (diciembre, build 51).** Focus mira la agenda de las últimas seis semanas en el iPhone, sin IA (`PersonalHabits`), y reconoce lo que la persona repite: el mismo título, el mismo día de la semana y más o menos a la misma hora (90 minutos de margen) en al menos tres semanas distintas, la última hace no más de dos. Solo cuentan las actividades creadas en Focus que no se cancelaron. Cuando un día falta una de esas costumbres, Focus lo propone como cualquier otra iniciativa, en Hoy y en la conversación: «Los lunes sueles entrenar a las 20:00 y hoy no está en tu agenda. ¿Lo agendo?». Lo propone si faltan al menos 20 minutos y, desde las 19:00, también lo de mañana; al aceptar se crea con el título, la hora, la duración, el tipo y los avisos de siempre. Si la persona dijo que no la noche anterior, al día siguiente no se insiste; si no respondió, se vuelve a proponer. También aprende con cuánta anticipación suele pedir sus avisos (cuando hay al menos cuatro y uno domina) y usa esa anticipación, en vez de los 30 minutos fijos, al proponer un aviso; y, la primera vez que se activa el resumen de la mañana, sugiere la hora: media hora antes de lo primero que suele tener en el día. Todo está a la vista en Ajustes → Tus costumbres, con un interruptor para dejar de proponerlas. La lista de «Primeros pasos» pregunta el nombre («Dile a Focus cómo llamarte») a quien no tiene uno en su cuenta; se puede responder «Prefiero que no use mi nombre». Nada de esto sale del iPhone ni se guarda aparte: se recalcula con la agenda cada vez.

Desde diciembre el asistente no tiene nombre propio: es Focus (antes Hilante y, antes, Nova). La [decisión y su investigación](ASSISTANT_NAME.md) documentan el cambio, los candidatos y los límites de la comprobación. Los nombres técnicos `nova` y `Hilante` se conservan para mantener compatibilidad con datos, APIs e historial existentes.

## Arquitectura

- SwiftUI → `FocusDataStore` (MainActor) → almacenamiento local y outbox → `SupabaseSyncService`.
- Sesiones en Keychain. Datos y cola aislados por cuenta. Las respuestas en vuelo no pueden mutar otra sesión.
- Captura → `sendNovaMessage` → interpretación local o backend → validación del contrato → propuesta/ejecución → resultado construido con cambios reales.
- Los proveedores de IA se ejecutan en el servidor. No hay claves privadas en iOS. El consentimiento se solicita antes de transmitir mensajes/contexto.
- El dictado exige reconocimiento en el dispositivo; si no está disponible, permite continuar escribiendo.
- Telemetría de producto: contadores locales de un conjunto cerrado, sin títulos, mensajes, identificadores ni transmisión. El backend conserva mediciones técnicas de consumo.

## Entorno y verificación

Xcode 26.6, iOS mínimo 17, runtime QA iOS 26.4.1. Proyecto: `ios-native/Focus.xcodeproj`, scheme Focus. Dependencias SPM existentes: GoogleSignIn/AppAuth. Backend: Node, `npm run test:unit`. No se requieren nuevos paquetes para la reconstrucción.

Se usa un simulador separado llamado **Focus 2.0 QA**, sin cuentas reales. Los targets XCTest/UITest y evidencia visual viven junto al proyecto. El registro de pruebas distingue pruebas automatizadas, inspección visual y recorridos que requieren cuentas/servicios reales.

Resultados y comandos reproducibles: [QA.md](QA.md). Condiciones para distribución: [RELEASE.md](RELEASE.md). Reconstrucción actual, benchmark y activación de IA: [AI_REBUILD.md](AI_REBUILD.md). El [pipeline anterior](../../NOVA_PIPELINE.md) conserva el contexto histórico.

**Base verificada:** `fc09049`; compilación Debug correcta y 223 pruebas JavaScript aprobadas antes de modificar. `focus-os-dev` avanzó desde `7ff1d3d` a `fc09049` sin merge/rebase ni pérdida de cambios. Cachés y carpetas legacy preexistentes no forman parte de los commits de reconstrucción.

No se despliega ni se publica en App Store en esta ejecución. La disponibilidad de un servicio remoto y la revisión de App Store no se infieren de que compile.

Checkpoints locales: `ac59589` (contratos/costos Nova), `62e2cdf` (eliminación de cuenta y política), `93563cc` (reconstrucción iOS y pruebas). Las mejoras del servidor y la política todavía no están en producción. Cachés locales preexistentes y carpetas legacy se conservaron fuera de estos commits.

Investigación del rediseño visual: [asistentes — Gemini, Claude y Perplexity](VISUAL_RESEARCH_ASSISTANTS.md), [productividad — Things, Todoist, Structured y Notion Calendar](VISUAL_RESEARCH_PRODUCTIVITY.md). Validación del cambio de diseño: [VISUAL_QA.md](VISUAL_QA.md).

Revisión del cerebro y fixtures de Hilante: [AI_NATIVE_QA.md](AI_NATIVE_QA.md). Distingue XCTest aprobado, validación pendiente y recorridos de UI.
