# Coordinación Claude × Codex — un solo trabajo, una sola rama

Este archivo es el **tablero compartido**. Los dos asistentes (Claude Code y Codex) lo leen antes de empezar y lo actualizan al empezar y al terminar. Así trabajan sobre el mismo trabajo y no se pisan. El dueño decide las prioridades; los asistentes no las cambian por su cuenta.

Última actualización: 2026-12-21 · por Claude

## 1. La regla de oro

1. **Una sola rama: `main`.** Todo se pushea a `main` (`git push origin HEAD:main`). `main` se publica sola en producción (usefocus.me), y el dueño la baja con `git pull` para probar en Xcode.
2. **Una sola base: Focus 2.0** (Hilante, pestañas Hoy · Pendientes · Agenda, build ≥ 40). Si tu copia local no la tiene, para y avisa.
3. **Una sola carpeta de trabajo** en el Mac del dueño (`/Users/martinnunezdominguez/Developer/focus`). Claude trabaja en la nube sobre su propia copia del mismo repositorio; no comparten disco, solo `main`.
4. **Nadie trabaja en ramas aparte.** `focus-os-dev` y `codex/*` están obsoletas. Si una herramienta obliga a usar otra rama, se pushea cada cambio también a `main`.
5. **Antes de darle a ▶ en Xcode, el Mac baja `main`:** `npm run native:ios:update` (o `npm run native:ios:check`, que además avisa si no compila). Xcode compila el disco del Mac, no GitHub. El número que debe verse está en la app, en Ajustes → Acerca de Focus («build N»).

## 2. Protocolo de cada tarea (los dos, siempre igual)

1. **Sincronizar:** `git fetch origin` y `git pull --rebase origin main`. Si hay cambios locales sin commit, primero commitéalos o guárdalos (`git stash`); no los descartes.
2. **Leer este tablero.** Mira la sección 4 «En curso».
3. **Reservar:** añade tu línea en «En curso» (quién, qué, qué archivos o carpetas) y pushéala **de inmediato**, en un commit solo para eso. Si otro ya reservó esos archivos, **no los toques**: elige otra tarea o pregunta al dueño.
4. **Trabajar en lo reservado**, con commits pequeños. Después de cada commit: `git fetch origin && git pull --rebase origin main`, y `git push origin HEAD:main`.
5. **Cerrar:** mueve tu línea de «En curso» a «Hecho» con el hash del commit y pushéala.
6. **Stagear solo tus archivos** (`git add <archivo>`, nunca `git add .` ni `-A`). Nada de `--force` ni `reset --hard`.
7. **Si el rebase da conflicto:** parar, no resolver a ciegas, mostrar el conflicto al dueño. Nunca descartar los cambios del otro.

Si algo del tablero no coincide con lo que ves en `git log`, manda `git log`: el historial manda sobre este archivo.

## 3. Reparto por defecto (se puede cambiar, pero se anota aquí)

Para que casi nunca toquen lo mismo, cada uno tiene un terreno por defecto:

| Terreno | Quién | Por qué |
|---|---|---|
| Swift / SwiftUI que hay que compilar y probar (`ios-native/`) | **Codex**, en el Mac del dueño | Tiene Xcode: puede compilar y correr. Claude en la nube no puede compilar Swift |
| Servidor, tests, web, `supabase/`, documentos, fichas de App Store, auditorías | **Claude** | Corre `npm run test:unit` y trabaja sin Xcode |
| Un cambio de Swift hecho por Claude | Claude lo marca «sin compilar» en «En curso» y Codex lo compila en cuanto lo ve | Evita subir a `main` Swift que no se probó sin avisar |

Si uno necesita tocar el terreno del otro: reserva el archivo en «En curso» antes y avisa en la línea.

## 4. Tablero

### En curso

| Quién | Qué | Archivos o carpetas | Desde |
|---|---|---|---|
| Claude (en el Mac del dueño, con Xcode) | Pedido del dueño (12-21), lo que queda tras el build 50: **que Focus aprenda los hábitos de la persona** en el iPhone (build 51: lo que repite cada semana y se le propone cuando falta en la agenda, la anticipación con que suele pedir sus avisos, y preguntar el nombre al empezar) y, al final, una batería de 25 peticiones reales al asistente (pedida por el dueño; solo esas 25 gastan; no toca `api/_lib/`, `tests/` ni `scripts/` de IA, solo los ejecuta). Las pistas en contexto siguen aparcadas (no hay código). | `ios-native/Focus/Models/PersonalHabits.swift` (nuevo), `HilanteInitiative.swift`, `FocusDataStore.swift` (iniciativa y ajustes), `AppSettings.swift`, `AjustesView.swift`, `FirstStepsCard.swift` y su modelo, `OnboardingView.swift`, `MiDiaView.swift`, pruebas en `FocusTests`, `project.pbxproj` (build 51), `docs/focus-2/` (QA, README, RELEASE) y `public/privacidad.html` si cambia lo que se guarda o se comparte | 12-21 |
| Codex | Validar build 43 en el simulador con un Mac Intel de GitHub tras dos cancelaciones por capacidad ARM. | `.github/workflows/ios.yml` | 12-21 |
| Claude → Codex | Comprobaciones físicas de voz, Reducir movimiento, notificaciones y permisos del calendario. Xcode compiló los cambios de voz y de eliminación de eventos en el build 42. Pasaron los casos de dictado en claro y oscuro y Deshacer en Agenda con datos de prueba. | iPhone de prueba, sin archivos reservados | 12-15 |
| Codex | Hilante económico por tipo de petición y verificación en producción | `api/_lib/` de IA, `tests/` y `scripts/` de IA, `.env.example`, docs de costes y admisión de modelos en `supabase/migrations/` si hace falta | 12-15 |

### Hecho (últimos)

| Cuándo | Quién | Qué | Commit |
|---|---|---|---|
| 12-21 | Claude | **Avisos personalizados que hablan en frases (pedido del dueño). iOS build 50.** Los avisos ya no muestran el título pelado: arriba va cuánto falta («En 10 minutos», «Ya es hora», «Vence en 30 minutos») y debajo una frase armada en el iPhone, sin IA («Recuerda que a las 15:00 tienes que ir a buscar a tu hermano.»), más una línea según el tipo de actividad y el estilo elegido para el asistente, o la nota de ese aviso, y el lugar (`NotificationCopy`, `SpokenTitle`). Avisos nuevos de pendientes con fecha y hora (30 minutos antes) y resumen de la mañana optativo y silencioso (Ajustes → Notificaciones). Botones en la notificación: posponer 10 minutos o 1 hora y «Listo»/«Hecho» sin abrir la app (misma cola del grupo de aplicaciones que los widgets). Se corrigió un rótulo de Hoy que todavía decía el nombre anterior del asistente. Verificado en el Mac: 251 pruebas unitarias (incluidas las dos con la cola real de avisos), las 5 de interfaz del gate, compilación Release y los cuatro avisos de muestra vistos en la pantalla de bloqueo del simulador (`--alert-preview`). Instalado en el iPhone del dueño. **Sin comprobar:** los botones de la notificación en pantalla (en el simulador no se abrió la vista ampliada), la entrega con la app cerrada y el resumen de la mañana a su hora real. `public/privacidad.html` no cambió: todo son notificaciones locales. | `a122ec2` |
| 12-21 | Claude | **Widgets nuevos y saludo por el nombre (pedido del dueño). iOS build 49.** Widget «Hoy» (pequeño, mediano, grande y pantalla de bloqueo: lo que sigue con «en 20 min» o «Ahora», agenda con el color de cada tipo de actividad y lo importante) y widget nuevo «Pendientes» (los de hoy; se marcan como hechos sin abrir la app, con 8 segundos para deshacer, y la app lo aplica y sincroniza al abrirse). El «+» abre Focus listo para escribir. El contenido cambia solo con la hora (una entrada por cada instante en que algo cambia). La app es la única que escribe el resumen (`WidgetBridge`, grupo de aplicaciones, sin notas ni lugares) y con `--ui-testing` o XCTest no lo toca. Focus saluda por el nombre en Hoy y en los widgets: el de pila de la cuenta o el de Ajustes → Sobre ti, guardado solo en el iPhone. Galería de QA `--widget-preview` (Debug). **Toqué `public/privacidad.html`** (párrafo del widget y fecha) porque ahora el resumen local incluye próximos días, pendientes y el nombre de saludo. 222 pruebas unitarias (24 nuevas) y las 5 de interfaz en «Focus 2.0 QA»; Release compila; widget real probado en la pantalla de inicio del simulador (leer datos, marcar, «+»). Sin probar: pantalla de bloqueo, StandBy y modo tintado en un iPhone real, letra muy grande. El widget «Pendientes» hay que agregarlo a mano. | `cea906a` |
| 12-21 | Claude | **Nueva primera entrada a la app (pedido del dueño). iOS build 48.** Bienvenida de cuatro pantallas que se pueden saltar (ejemplo animado de captura, dónde queda cada cosa, propuesta de muestra que se responde de un toque, elección de cuenta); ahí no se pide ningún permiso. Lista «Primeros pasos» en Hoy (guardar lo primero, traer el calendario, activar los avisos y, sin cuenta, crearla): se tacha con el estado real y se puede ocultar. Escribir sin cuenta ya no da un error con «Reintentar»: una tarjeta ofrece crear la cuenta (el borrador vuelve al campo) o guardar el texto tal cual como pendiente, sin interpretación local. La pestaña Focus, sin cuenta, invita a crearla. Ajustes → Acerca de Focus → «Cómo funciona Focus» repite la bienvenida. Archivos: `OnboardingView.swift`, `MiDiaView.swift`, `NovaView.swift`, `AjustesView.swift`, `LoginView.swift`, `FocusApp.swift`, `FocusDataStore.swift` (`novaAccountGateText`, `carriedDraft`) y los nuevos `Models/FirstSteps.swift`, `Views/FirstStepsCard.swift` y `FocusTests/FirstRunTests.swift`; no toqué `ContentView.swift`, `TareasView.swift` ni `CalendarioView.swift`, que había reservado. Banderas de prueba `--first-steps` y `--first-steps=account` (en `docs/focus-2/QA.md`). Simulador «Focus 2.0 QA»: 198 unitarias sin fallos y 25 de 26 de interfaz, incluidas las 5 de `scripts/test-ios.sh`. Falla `HomeCommitmentUITests/testExactDepartureCreatesAgendaAndSurvivesRelaunch`: espera un resultado de captura sin sesión, y el código anterior cortaba ese envío en el mismo punto (lo leí en el código; no la corrí sobre el commit anterior). De la fila de `aad8aac`: `testCaptureCreatesTaskWithoutRequiringTimeAndSharesHistory` se reemplazó por `testCaptureWithoutAccountOffersSignInOrSavingAsTask` y `testNovaKeyboardNavigationAndEmptySend` pasa desde este build. Sin hacer: pistas en contexto (gestos, voz) y revisión con letra muy grande o pantalla pequeña. Sin probar: un inicio de sesión real, los botones de permisos de «Primeros pasos» y la versión final de la invitación de la pestaña Focus (el dueño pidió subir sin más pruebas en el simulador). | `2d8735f` |
| 12-21 | Claude | **El asistente ya no se llama Hilante: es Focus**, sin nombre aparte y con la marca orbital redonda (decisión del dueño). iOS build 47: nombre visible, pestaña «Focus» con el ícono `OrbitalMark`, `FocusOrbits` en `FocusMark` y en la presencia del chat, sección «Asistente» en Ajustes. Los mensajes de límite y de caída dicen «el asistente». Servidor: `ASSISTANT_NAME = 'Focus'`, frase de identidad del prompt y mensajes de cuota (toqué `assistantBrand.js`, `novaPrompt.js`, `novaRuntime.js`, `usageLimits.js` y `api/focus-assistant.js`, dentro de lo reservado por Codex, solo en esas cadenas). Web, manifiesto y páginas legales con el mismo criterio. Regla de marca en `CLAUDE.md`, `AGENTS.md` y `docs/focus-2/ASSISTANT_NAME.md`; los identificadores `Hilante*` y `nova*` se conservan. Pasaron 180 unitarias de iOS, las 5 de interfaz de `scripts/test-ios.sh`, 677 de Node y `vite build`. Sin correr: e2e de Playwright (actualizadas a las etiquetas nuevas; Playwright no está instalado en el Mac). Fuera de la tanda de control fallan `testCaptureCreatesTaskWithoutRequiringTimeAndSharesHistory` y `testNovaKeyboardNavigationAndEmptySend` al enviar un mensaje, antes de tocar nada renombrado; quedó resuelto en el build 48 (fila de arriba). | `aad8aac` |
| 12-21 | Claude | **Toqué `api/_lib/` de IA, reservado por Codex, a pedido directo del dueño por un error grave en producción.** Tras dos «sí» seguidos Hilante perdía la petición y respondía «No alcancé a preparar el cambio». Cambios acotados en `novaContract.js` (`clarificationThread`, `openCaptureRequest`, `affirmsOpenRequest`, `beforeSavedEvent`, `offeredClock`; `activeIntentText` y `confirmedPendingOffer` los usan), `novaTemporalEvidence.js` (`beforeOffsets`) y dos frases en `novaPrompt.js`. Pruebas nuevas en `tests/nova-clarification-thread.test.js`; 677 en `npm run test:unit`. Sin llamadas al modelo de pago: falta confirmarlo con una conversación real. Codex: haz `git pull --rebase` antes de seguir en esos archivos. | `6cf63c2` |
| 12-21 | Claude | iOS build 46. Hilante saluda a cualquier hora (mañana, tarde, noche con lo de mañana), propone un aviso de un toque para actividades de hoy sin aviso, ya no aplica un «sí» a su propuesta si la conversación siguió con otra pregunta y no escribe encima de una pregunta abierta. 180 pruebas unitarias en el simulador «Focus 2.0 QA». | `98f11e9` |
| 12-21 | Claude | iOS build 45. Abrir el micrófono sin tirón: la sesión de audio y el motor se encienden y se cierran en una cola propia (`NovaLiveService`), la hoja de voz nace con su tamaño de escucha y reserva el espacio del texto, y el reconocedor se crea una sola vez. 177 pruebas unitarias en el simulador «Focus 2.0 QA» y las de interfaz habituales. Hallazgo aparte, sin tocar: `testVoiceReviewEditingCancelAndSend` (no aparece `capture.result` tras «Enviar») y `testContrastOfHomeAndVoiceInBothAppearances` (contraste de la etiqueta «Voz») fallan también sobre `edfde45`; no están en `scripts/test-ios.sh`. | `2541009` |
| 12-21 | Claude | iOS build 44. Hilante toma la iniciativa: escribe primero y deja una propuesta de un toque en Hoy (agendar un pendiente en un espacio libre, pasar atrasados a hoy, cierre del día), calculado en el iPhone y sin IA; se apaga en Ajustes. Color por tipo de actividad: el ícono genérico del servidor ya no guarda todo como «Reunión», el título decide el tipo, lo ya guardado se corrige una vez y «Personal» conserva el café. 173 pruebas unitarias en simulador local; la única que falla ahí (`testSwipeDeletionUndoAndRelaunchHaveOneDurableIdentity`) pasa en un simulador limpio: el simulador «iPhone 17» del Mac tiene una sesión guardada. | `edfde45` |
| 12-21 | Codex | Web con Hoy, Pendientes y Agenda, iconos locales, guardado de invitados separado por perfil, corrección de horas y fechas, reintentos y pruebas de navegador. | `3d1b821`, `b72cb40`, `54c95ee`, `2ea2c1a`, `d471fcf`, `f15f75b` |
| 12-21 | Codex | Hilante conserva el borrador y la propuesta previa si el ajuste supera el límite. Control de salud y aviso diario de precios, con 14 días de gracia interna y los mismos topes de gasto. | `d787ccd`, `0b660dd` |
| 12-21 | Codex | iOS 1.0 build 43. Deshacer en Hoy y Agenda, horarios en la zona elegida, acceso especial de revisión, reporte de respuestas, retirada del SDK de Google, ficha provisional y pruebas en Xcode. | `8c22b75`, `c72ac9e`, `7d358f9`, `337f446`, `022d104` |
| 12-18 | Claude | Edit vertical de Focus en `marketing/edit/`: se hizo por un malentendido y el dueño pidió quitarlo. La carpeta ya no está en `main` (queda en el historial, commit `9546180`). No tocó la app ni el sitio. | retirado |
| 12-15 | Claude | `main` ya tenía el build 41; lo que no llegaba era la carpeta del Mac. Comando único `npm run native:ios:update` (y `native:ios:check`, que además compila) que deja esa carpeta al día con `main` sin borrar nada y abre Xcode en ella. Probado en copias de prueba con ocho casos; la parte de `xcodebuild` y `open` **falta probarla en el Mac**. | `scripts/actualizar-xcode.sh` |
| 12-15 | Claude | Tráiler de Focus de 55 s (animación, música y script de render) en `marketing/trailer/`. No toca la app ni el sitio. El video no se guarda en git: se genera con `node render.cjs`. | `9040664` |
| 12-15 | Claude | Oficina virtual: chat con los empleados (pregunta al momento o encargo a Claude Code; protocolo en `marketing/oficina/README.md`) y colores, tipografía y pestañas de Focus. No toca la app. | `38769a6` |
| 12-15 | Claude | Los eventos del calendario del iPhone se eliminan de Focus como cualquier otro, con Deshacer; el Calendario no se toca. Sustituye el aviso que mandaba a la app Calendario. Lógica y pruebas verificadas con Swift 6.1 en Linux; **falta compilar en Xcode**. | `456563f` |
| 12-15 | Claude | Dictado: la marca quieta de «Te escucho» pasa a ser la marca orbital viva, que responde al nivel real de la voz. Modelo, dibujo y vista verificados con Swift 6.1 en Linux contra las firmas de SwiftUI; **falta compilar y ver en el iPhone**. | `c600348` |
| 12-15 | Claude | Oficina virtual de Focus en `marketing/oficina/`: página animada con los agentes como empleados y los datos de este tablero. No toca la app ni el build web. | `0c7b6a7` |
| 12-15 | Codex | El título de «Mañana» se ajusta a varias líneas. Verificados el texto completo y el acceso a Agenda en iPhone SE simulado con iOS 26.5 y Xcode 26.6. | `f32eb87` |
| 12-15 | Codex | Supabase reactivado y operativo. Auth, eventos y tareas responden HTTP 200. Con sesión inválida, producción vuelve a responder 401. Esquema y permisos de 019–022 verificados en lectura. Las tres columnas de 019 están presentes aunque falta su número en el historial. | Operación de servicio |
| 12-15 | Claude | Hoy: aviso de sincronización discreto y con la causa real, sin eventos duplicados, «Mañana» con la hora local. | `fab9081` |
| 12-14 | Claude | Vuelta a Focus 2.0 (build 40) como base de `main`; servidor 2.0 publicado | `14d0a8b`, `05b76b8` |
| 12-14 | Claude | Regla única: todo a `main` (CLAUDE.md y AGENTS.md) | `c495b98` |
| 12-14 | Claude | El cron de avisos ya no expone ids ni títulos en logs públicos | `84356f6` |

**Verificación del 21 de diciembre.** Pasaron 673 pruebas unitarias de JavaScript, la compilación web y [54 pruebas en Chrome y 54 en WebKit móvil](https://github.com/manunezdom-afk/focus/actions/runs/50830182506). Vercel confirmó el despliegue de `f15f75b`. Las pruebas de Hilante usaron respuestas simuladas. Las claves antiguas de eventos y tareas sin propietario no se asignan automáticamente a un invitado o una cuenta.

**iOS.** En el build 42 pasaron 156 pruebas unitarias y se omitieron dos que requieren autorización de notificaciones. Pasaron cuatro pruebas de interfaz. La prueba de deslizamiento en Hoy falló al mostrar el botón Eliminar. El [build 43](https://github.com/manunezdom-afk/focus/actions/runs/50829416864) corrige la simulación del gesto y evita capturas durante el plazo para deshacer. El código de la aplicación es el mismo que en el 42.

**Verificación del 15 de diciembre.** En la base `f68e5a6` pasaron 148 pruebas unitarias y 5 de interfaz. La bienvenida pasó al repetirla por separado. Tras el ajuste de «Mañana» se repitieron las 148 unitarias, la prueba de carga y error de sincronización y una prueba local adicional de texto largo y navegación. Todas pasaron. Falta validar una sincronización con una sesión real del iPhone. Las pruebas de la app usaron datos sintéticos, sin llamadas de pago a la IA.

### Siguiente (orden de prioridad; el dueño lo cambia)

1. Verificar en iPhone la sincronización con una cuenta real, la voz, los avisos, los permisos y el acceso a OpenAI con consentimiento. Verificar el control diario de producción con `CRON_SECRET`.
2. [x] Integrar en `main` los cambios pendientes de revisión de Apple, salud y navegación (`276e8c1`, `0c45966`, `17d1e80`). El acceso de revisión está implementado. La cuenta real sigue sin provisionar.
3. Revisar la [ficha de App Store y las instrucciones de acceso](focus-2/RELEASE.md), confirmar privacidad y edad y tomar capturas del iPhone. Ejecutar la preparación de la cuenta en el entorno privado de Supabase antes de la entrega.
4. **Archive, Validate y TestFlight** del build candidato (lo hace el dueño o un agente con computer use en su Mac).
5. **Después de la primera versión:** recordatorios en tareas, Siri y App Intents, escribir en el calendario del iPhone (ver sección 5 del plan).

### Preguntas abiertas para el dueño

- ¿Traemos a la 2.0 lo hecho el 13-14 de diciembre sobre la versión vieja (widgets «Nova lee tu día», racha, pedido de calificación, orbe vivo, ícono «Orbe nocturno»)? Está en el historial de `main`, no en el código vigente. Hoy **no** está en la app.
- Nombre en la tienda (`Focus: agenda con Hilante` u otro), acceso del revisor, países, precio (ver sección 7 del plan).

## 5. Si tu copia local no coincide con `main` (por ejemplo, Codex)

Si trabajaste sobre `focus-os-dev`, `codex/consejos-hilante-20261201` u otra rama, o tienes cambios sin commit:

1. **No hagas `reset --hard` ni `checkout` que descarte nada.**
2. Muestra al dueño `git status`, `git branch --show-current`, `git log --oneline -8` y `git stash list`.
3. Guarda una copia de seguridad: `git branch respaldo-$(date +%Y%m%d-%H%M)`.
4. Commitea tus cambios en tu rama local, con archivos específicos.
5. `git fetch origin` y, estando en tu rama, `git merge origin/main`. El historial de `main` ya contiene el de `codex/consejos-hilante-20261201`, así que si no tienes más commits propios es un avance simple. Si hay conflictos, para y muéstraselos al dueño.
6. Cuando compile y los tests pasen, `git push origin HEAD:main`.
