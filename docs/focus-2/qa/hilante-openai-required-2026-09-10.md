# Hilante: toda conversación pasa por OpenAI

Decisión del usuario del 10 de septiembre de 2026. Alcance: correcciones pendientes y envío conversacional, sin rediseño ni ampliación de auditoría.

## Causa y corrección

La inspección confirmó atajos en `FocusDataStore.sendNovaMessage`: confirmaciones/descartes por texto, parser temporal, geofence, consultas/aprendizaje de memoria y gramáticas simples podían terminar sin transporte. Se retiraron del envío y `NovaLocalRoutingPolicy.decide` siempre selecciona remoto. Las gramáticas legacy permanecen como utilidades/tests, sin ser una ruta conversacional. No se añadió fallback en caso de error. Las acciones manuales y comprobantes de persistencia siguen siendo locales.

Home y chat nativos comparten `NovaCaptureField` → `sendNovaMessage` → `NovaService` → `/api/focus-assistant`. Texto y dictado llegan por el mismo envío. En web ambos usan `src/services/hilanteClient.js`, historia compartida y una identidad de solicitud compartida entre superficies. Fallos de autenticación, presupuesto y transporte conservan el borrador. No se llaman modelos al escribir cada tecla.

La aprobación escrita ahora llama al modelo. `pendingReview` transmite ID, petición original y etiquetas del lote; el modelo devuelve una decisión. El contrato comprueba la autorización y vincula el ID; el cliente verifica el lote y sus snapshots y ejecuta sus action IDs originales una sola vez. No acepta nuevos objetivos/elementos disfrazados de confirmación. Los botones manuales de aprobación, navegación y Deshacer siguen sin IA. Refinar la propuesta mantiene su contrato anterior.

El comprobante web de `edit_task` ahora incluye el título persistido, como el nativo; así «mejor a las seis» puede anclarse a la misma tarea. Se preservaron las correcciones de fútbol, dictado, fecha, PM, título/aviso, duración opcional y dos horas, junto con las validaciones y presupuestos anteriores.

Para la pregunta de la captura no existe una traza del proveedor de aquella ejecución: no puede atribuirse concluyentemente al modelo. La corrección anterior documenta qué aceptaba el contrato y las regresiones reproducidas. Este cambio acredita la retirada de atajos observados en el código, no inventa una causa remota de esa captura.

## Evidencia y pruebas

Sin llamadas pagadas. Los IDs `resp_SIMULATED_ONLY`, modelos y tokens de fixtures son simulados, no evidencia de consumo real. No se encontraron en esta sesión autorización explícita y cuenta sintética suficientes para una prueba pagada.

`processing.provider` contiene únicamente ID de Responses, modelo devuelto y uso de tokens efectivamente presentes en la respuesta del proveedor; si falta evidencia queda null. Se guardan ID/modelo en la lista permitida de metadatos de uso, sin prompts, títulos, sesiones ni secretos. Se exponen duración y coste estimado del intento. Las estructuras se contrastaron con la [referencia oficial de Responses](https://developers.openai.com/api/reference/typescript/resources/beta/subresources/responses/methods/create). La selección del router sigue siendo un dato diferente de una llamada real.

- `npm run test:unit`: 622/622. `npm run build`: correcto.
- `node --test tests/nova-openai-required.test.js`: 7/7; incluye ocho mensajes/continuaciones con transporte inyectado, una llamada inicial por caso y cero adicionales en replay; aceptación vinculada, rechazo de autorización ambigua y snapshots cambiados.
- Chrome: nueve recorridos de `tests/e2e/nova.spec.js` con grep `OpenAI requerido|fútbol explícito|el recibo de Mi Día`, correctos. Fútbol directo y pregunta previa→sí, bar desde Home, dos horas, edición Agustina→18:00, propuesta→sí sin duplicados, cuota con borrador y continuidad entre superficies. Se comprobaron escrituras reales a localStorage e interfaz Home/Agenda. El bar se repitió a 393×852; Chrome móvil simulado, no WebKit. Todo tráfico externo bloqueado. Se añadió y pasó la regresión de JSON inválido que conserva el borrador y comunica el error.
- iOS: 79 pruebas de NovaExecution/ScheduledCommitment y 10 de HomeReply/ScheduledCommitment correctas, con solapamiento de tres. Pruebas nuevas: catorce mensajes, incluidos memoria/negación/clarificaciones, llegan al transporte simulado; no hay fallback offline; confirmación y propuesta cambiada; persistencia tras reconstruir el store.
- Dos `HilantePresentationUITests` correctas: fotogramas distintos del símbolo en Home e Hilante, cancelación y ausencia de éxito anticipado. Estado de espera sintético; no mide latencia OpenAI.
- Contenido aislado preparado para el commit: 86 pruebas JS focalizadas y 84 pruebas nativas correctas. Se excluyeron cambios ajenos de privacidad, sección Lo importante y documentación. Se integró únicamente el estado de consentimiento necesario para el envío unificado.
- La primera compilación de pruebas iOS falló por disco lleno. Se limpiaron cachés de esta misión y se repitió correctamente.

Modelos sin cambios: Luna `gpt-5.6-luna`, Terra `gpt-5.6-terra`, Sol `gpt-5.6-sol`, con los topes existentes y máximo dos intentos. Fixtures de los casos solicitados: Luna; reparación redundante conserva Luna. Coste real de esta verificación: US$0. Latencia y tokens reales del proveedor: pendientes, sin usar tiempos de mocks como estimación.

## Entrega y backend del iPhone

Build Debug 1.0 (38) compilada e instalada mediante devicectl en el iPhone disponible. La instalación usa el directorio de trabajo conservando los cambios locales previos; el commit se comprobó por separado. No App Store.

`FocusConfig.apiOrigin` es `https://www.usefocus.me`. Consulta remota de Vercel y GET de capacidades realizada el 10/09/2026:

- Deployment: `dpl_2egygbSqmTYbyeR97Bhhhmjzh2XZ`, READY, production.
- Commit declarado por ese deployment: `85817050747ea7d4fb14e3caa797c185950f8282`.
- GET `/api/ai-capabilities`: `focus-openai-v1`, proveedor `openai`; todavía sin `proposal_decisions` ni revisión expuesta.

El backend nuevo NO está desplegado. El preflight conserva el texto si intenta confirmar una propuesta contra el backend antiguo que no soporta decisiones vinculadas. La build instalada no acredita un despliegue. Quedan pendientes desplegar el commit y, con autorización/cuenta sintética/presupuesto acotado, verificar los cuatro casos con ID real, modelo devuelto, tokens, coste y latencia. No se ejecutaron benchmarks grandes.

Commit/push: este informe se incluye en el commit de la misión en `focus-os-dev`; el hash final se informa en la entrega.
