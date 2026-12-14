# Hilante P0 — español hablado y horarios relativos

Fecha: 2026-09-10. Alcance: contrato temporal/grounding; sin cambios de modelo, precios, router, esquema SQL ni diseño.

## Causa y traza real

La petición original del iPhone entró a producción a las 10:12:44 de Santiago. OpenAI Responses procesó la solicitud con `gpt-5.6-luna`, ruta `remote_ai`, motivo `everyday_request`, un intento. El contrato rechazó la acción con `missing_exact_time`: su lista de señales temporales no aceptaba cantidades seguidas de «más». Por eso no hubo acción ejecutable ni evento persistido.

Se verificaron el origen nativo `https://www.usefocus.me`, el runtime público `focus-openai-v1`, el registro de la petición original y los archivos efectivos del deployment. No era mock ni parser legacy. Los cuatro módulos desplegados coincidían con HEAD antes de esta corrección. El output crudo original no se conserva (`store: false`); una reproducción real instrumentada exclusivamente para una cuenta sintética confirmó que Luna entendía «Jugar fútbol», hoy, 12:13. Esa instrumentación nunca se promovió y su deployment se eliminó.

Otro caso producía correctamente «Irse», hoy, 11:13, pero el grounding de creación rechazaba esa forma frente a «me voy» (`unrequested_creation`). Se corrigió únicamente la equivalencia del título al crear, sin ampliar referencias de edición o borrado.

## Corrección

Evidencia temporal general para cantidades/unidades y aproximaciones del lenguaje hablado, anclada a `clientNow` y zona horaria. Mensaje original intacto; el modelo sigue decidiendo intención y título. Se conservan salida estricta, referencias, negaciones, idempotencia y validación de la hora calculada. Incluye continuidad conversacional y cambio de día. Cuando realmente falta hora se pregunta «¿A qué hora más o menos?», en lugar del error técnico genérico.

## Pruebas focalizadas

Backend Vercel/OpenAI/Supabase reales, cuentas y contenido sintéticos; hora controlada 10:13, `America/Santiago`, 2026-09-10. Todos los casos siguientes: Luna, un intento, acción correcta, evento realmente insertado y releído con RLS, replay idéntico. Recursos sintéticos eliminados al finalizar.

| Mensaje | Resultado local |
|---|---|
| Hoy día como dos horas más tengo que salir a jugar fútbol | Hoy 12:13 |
| en dos horas tengo fútbol | Hoy 12:13 |
| como en dos horas salgo a jugar | Hoy 12:13 |
| dos horas más y tengo que salir | Hoy 12:13 |
| en una hora más me voy | Hoy 11:13 |
| como media hora más tengo que salir | Hoy 10:43 |
| tipo en 20 minutos me voy | Hoy 10:33 |
| hoy más rato como a las 5 salgo | Hoy 17:00 |
| mañana como a las 8 tengo fútbol | 2026-09-11 20:00 |
| como dos horas más, tras preguntar por la hora de salir a jugar fútbol | Hoy 12:13; ruta simple_continuation |
| en cuarenta minutos tengo futbl | Hoy 10:53, Fútbol |

Los nueve casos originales usaron `everyday_request`; la continuación, `simple_continuation`. Terra y Sol no intervinieron. «Mañana a las 8» se interpretó como 20:00 en este contexto; no se establece una regla global de PM.

Comandos y resultados:

- `node --test tests/nova-relative-language.test.js tests/nova-contract.test.js tests/nova-live-regressions.test.js tests/nova-router.test.js tests/nova-runtime.test.js tests/nova-safety.test.js tests/nova-admission-replay.test.js`: 154/154.
- `xcodebuild test -project ios-native/Focus.xcodeproj -scheme Focus -destination 'platform=iOS Simulator,id=9D4A1CB5-E19C-4303-9F9B-15B5B820AB06' -derivedDataPath /tmp/focus-home-polish-build -only-testing:FocusTests -resultBundlePath /tmp/focus-p0-20260910/native-unit.xcresult`: 115/115. Incluye conversión nativa, guardado, recarga y prevención de duplicados.
- Build Debug dispositivo 1.0 (37): correcto.
- Prueba optativa `HilanteP0LiveUITests` añadida para enviar el caso desde la app normal, comprobar Home/Agenda y reiniciar. Pendiente de ejecución física: Xcode exige desbloquear el iPhone. No se certifica todavía la visualización física de este P0.

Presupuesto máximo de QA: US$1. Consumo/reserva observada total aproximada US$0,012, incluido un intento local con credencial antigua que falló antes de obtener respuesta y conservó US$0,005 de reserva; ese intento no se usa como evidencia del modelo. No se elevaron límites.

## Entrega

Código `85817050747ea7d4fb14e3caa797c185950f8282`, subido a `focus-os-dev`, aislado de cambios preexistentes mediante worktree limpio. Producción `www.usefocus.me` resuelve al deployment `dpl_2egygbSqmTYbyeR97Bhhhmjzh2XZ`, cuya metadata confirma ese SHA. Capabilities: `focus-openai-v1` / OpenAI.

Smoke público posterior a la promoción: Luna, `everyday_request`, hoy 12:13; persistencia real y replay correctos. El primer smoke encontró un timeout de 3 segundos en `focus_ai_admit`, antes de OpenAI y sin registro de petición; la repetición pasó. No se alteraron tiempos de seguridad ni límites para evitarlo. Consumo/reserva total observado: US$0,01184372.

Release 1.0 (37) compilada e instalada en el iPhone físico; `devicectl device info apps` confirma versión y build. El lanzamiento fue rechazado con `Locked`; Home/Agenda físicos siguen sin certificarse y la prueba optativa no pudo ejecutarse. Hace falta desbloquear el dispositivo para completarla. Sin publicación en App Store ni continuación del pulido visual.
