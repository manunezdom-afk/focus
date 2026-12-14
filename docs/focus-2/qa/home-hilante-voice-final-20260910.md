# Focus — Home, Hilante y voz · build 39

## Alcance y procedencia

Base verificada: `7e6e3b6`, posterior a `88acc31`. Rama de trabajo: `focus-os-dev`; checkpoint recuperable `codex/home-hilante-voice-checkpoint-20260910`. Se conservaron todos los cambios previos. Sin modificaciones propias de backend, OpenAI, routing, prompts, Supabase, permisos, consentimiento, facturación o contratos de acciones. Sin llamadas pagadas ni publicación en App Store.

La build se compila desde el árbol actual para conservar funciones recientes. Incluye las modificaciones **preexistentes y no incorporadas a este commit** en `NovaService.swift` (contexto de prioridades), `FocusDataStore.swift` (ejecución/consentimiento), `SharedComponents.swift` (consentimiento) y `AjustesView.swift` (privacidad). Los cambios propios del store se stagean por hunks; los ajenos se mantienen en el árbol.

## Decisiones y comportamiento

- Home: cabecera Hoy/fecha, siguiente actividad con su diseño y colores conservados, prioridades seleccionadas por el planner existente y composer fijo sobre pestañas/teclado. Una respuesta nueva sustituye visualmente el procesamiento. Día vacío: identidad de Hilante y dos accesos manuales, sin contenido inventado ni petición de IA. Carga, sincronización fallida y falta de acceso a calendario tienen presentación separada.
- Voz: símbolo de 116 pt, respiración orgánica con energía real suavizada por buffer, silencio más calmado y procesamiento que entrelaza los trazos. Captura se cierra al terminar; revisión nunca significa acción guardada. Hay edición, continuación, envío explícito, cancelación y recuperación ante interrupción. Con teclado, los controles permanecen anclados.
- Lectura: UITextView es la única fuente de texto durante edición; crece hasta un máximo adaptado a pantalla/tamaño de texto y luego desplaza internamente. Markdown nativo conserva énfasis, listas, párrafos y enlaces. Chat muestra comprobantes antes de la explicación completa.
- Resultados: los títulos y fecha/hora proceden de los eventos del comprobante de ejecución persistida, conservando el contrato `actionLabels: [String]`. Fechas explícitas evitan que el historial cambie de significado al día siguiente. Ediciones/completados usan el resumen del ejecutor solo sin acciones ignoradas; un duplicado en un lote mixto no se promueve como guardado. Se indica guardado en el iPhone; no se afirma sincronización remota ni aviso programado sin comprobante.
- Ocultar: swipe izquierdo, acción accesible y menú contextual. Solo modifica el recibo de presentación por cuenta/UUID. Historial, tareas, eventos y outbox permanecen intactos. La caducidad/contexto no retiran texto visible durante lectura; se resuelven al salir. Una cuenta nueva no hereda borradores ni callbacks de voz/consentimiento.
- Movimiento: sin espera artificial en producción. Timelines gráficos solo mientras el símbolo está montado, intersecta el viewport del scroll, la app está activa y escucha/procesa; Reduce Motion usa estados estáticos. El texto de espera prolongada mantiene su reloj de un segundo.

## Avisos existentes

El banner nativo ya presenta `reminderNotes[index]` y el contexto del evento. Home muestra la nota y la hora **configurada** a partir de los offsets guardados. El servicio solo maneja la apertura al tocar la notificación. No existe resolución o posposición independiente del aviso: no se agregaron «Ya la tengo» ni «En 10 min». Completar un recordatorio independiente sigue actuando sobre ese recordatorio; no completa un partido al atender una nota. Sin motor nuevo, permisos nuevos ni avisos proactivos nuevos.

## QA y evidencia

Fixtures explícitos DEBUG en la partición aislada `Focus/UITests`, con rótulos QA, sin cuenta real, transporte de IA, notificaciones ni widget. La secuencia de audio inyecta niveles **sintéticos** al mismo receptor del servicio; no demuestra audio físico. `--nova-preview-flow` usa una espera de cuatro segundos exclusiva de QA y ejecuta el comprobante local mediante validación/persistencia existentes. Producción no entra a esos caminos.

Artefactos de XCTest y logs completos: `/tmp/focus-design-final-20260910`.

Comandos principales:

```sh
xcodebuild -project ios-native/Focus.xcodeproj -scheme Focus -showdestinations
xcodebuild -project ios-native/Focus.xcodeproj -scheme Focus -destination 'platform=iOS Simulator,id=9D4A1CB5-E19C-4303-9F9B-15B5B820AB06' -derivedDataPath /tmp/focus-home-polish-build -parallel-testing-enabled NO -resultBundlePath /tmp/focus-design-final-20260910/unit-verified.xcresult -only-testing:FocusTests test
xcodebuild -project ios-native/Focus.xcodeproj -scheme Focus -destination 'platform=iOS,id=00008140-00161D6122E9801C' -derivedDataPath /tmp/focus-home-polish-device -allowProvisioningUpdates build
```

- `unit-verified.xcresult`: **131 tests aprobados, cero fallos**. Persistencia de descarte, aislamiento por cuenta, conservación de lectura, cancelación con borrador, comprobantes y ciclo de vida del micrófono. La geometría verifica movimiento distinto y Reduce Motion, no hardware físico.
- Las dos compilaciones preliminares detectaron referencias incompletas de integración de fixtures (`HilanteQABadge`, `NovaTimeFormatters`), corregidas antes del resultado válido anterior.
- `receipt-contrast-final.xcresult`: **133 tests unitarios aprobados**, incluida la regresión de completado + duplicado. Su prueba de contraste detectó el rótulo de QA y motivó aumentar su contraste; el bundle conjunto no fue exitoso.
- Interfaz: matriz Home vacía/un evento/prioridades/varias actividades, respuesta corta/larga/compacta/caducada, historial, una línea/multilínea/teclado, voz/revisión/edición/continuación/envío, procesamiento/error/cancelación, pestañas/background/relanzamiento, claro/oscuro y texto de accesibilidad máximo. Los recorridos usan fixtures; ejecutar UIKit/SwiftUI reales no convierte los datos/audio en físicos.
- `ui.xcresult`: 10/12 pasaron. Fallaron región táctil del micrófono e identificadores heredados de propuesta; corregidos. `ui-final.xcresult`: propuesta/error, carga/error sync y secuencia voz→resultado→swipe pasaron. Las iteraciones de auditoría encontraron truncamiento en accesos vacíos; se corrigieron y se retiró `ViewThatFits` tras descubrir visualmente que ocultaba los botones pese a pasar auditoría. `visual-final.xcresult`: auditoría de hit region/texto/etiquetas y texto máximo aprobadas, sin suprimir hallazgos.
- `reduce-motion-verified.xcresult`: ajuste **real del sistema** activado, comparación exacta de píxeles del símbolo en dos instantes con energía sintética aprobada. El primer intento falló al activar el ajuste; se activó por Computer Use y se agregó espera del valor antes de probar. El test exige Configuración > Accesibilidad > Movimiento abierto y restaura el valor que encuentra. Al terminar QA se restauró manualmente Reduce Motion a desactivado, comprobado en el árbol accesible.
- Computer Use en Simulator: inspección antes/después de Home, voz, propuesta, comprobante, teclado y continuación. Grabación real del simulador (~44 s): escuchar → pausa → preparar texto → revisar → continuar → revisar → enviar → procesamiento de QA → comprobante local. Audio marcado como simulado en pantalla. Los colores/diseño de las tarjetas de eventos se mantienen.

- `contrast-pass.xcresult`: **contraste aprobado** en Home y revisión de voz, en claro y oscuro, sin suprimir hallazgos. Se aumentó texto/fondo del rótulo QA; un intento intermedio del test usaba un identificador inexistente (`voice.send`), corregido a `voice.use`. No era un fallo del envío.

- `movement-final.xcresult`: auditoría de compositor y movimiento real en Home/Hilante aprobados después del ajuste para detener trabajo fuera del viewport. **15 casos UI distintos con al menos una ejecución aprobada** entre los bundles; no se afirma que todos los bundles intermedios pasaran. [Comandos exactos y resultados por ejecución](home-hilante-voice-final-20260910/validation.json).

### Evidencia conservada

| Superficie | Antes | Después |
|---|---|---|
| Home vacía | [Captura](home-hilante-voice-final-20260910/before/home-empty.png) | [Captura](home-hilante-voice-final-20260910/after/home-empty.png) |
| Voz | [Captura](home-hilante-voice-final-20260910/before/voice-listening.png) | [Revisión clara](home-hilante-voice-final-20260910/after/voice-review-light.png) · [Revisión oscura](home-hilante-voice-final-20260910/after/voice-review-dark.png) · [Continuación](home-hilante-voice-final-20260910/after/voice-continuation.png) |
| Home con actividades | — | [Oscuro, inspección final](home-hilante-voice-final-20260910/after/home-activities-dark.png) |
| Resultado persistido | — | [Comprobante y evento](home-hilante-voice-final-20260910/after/result.png) |
| Lectura y accesibilidad | — | [Composer con teclado](home-hilante-voice-final-20260910/after/composer-keyboard.png) · [Markdown](home-hilante-voice-final-20260910/after/hilante-markdown.png) · [Texto máximo](home-hilante-voice-final-20260910/after/voice-accessibility.png) · [Reduce Motion](home-hilante-voice-final-20260910/after/voice-reduce-motion.png) |

[Grabación de la secuencia QA](home-hilante-voice-final-20260910/voice-sequence-qa.mp4). Los fixtures y la grabación no realizan ninguna petición al proveedor ni demuestran entrega de avisos.

### Archivos principales

`MiDiaView.swift`, `NovaView.swift`, `VoiceDictationSheet.swift`, `HilantePresentation.swift`, `NovaLiveService.swift`; hunks de presentación/lectura/cancelación en `FocusDataStore.swift`. Pruebas en `HilantePresentationTests.swift` y `HilantePresentationUITests.swift`; build 39 en el proyecto Xcode.

## Compilación e instalación

`device-release39.log`: **BUILD SUCCEEDED**. Instalación confirmada por `devicectl device info apps`: **Focus 1.0 (39)** en iPhone 16, bundle `me.usefocus.app`, 10-09-2026 a las 19:54 (Chile). [Comprobante sanitizado](home-hilante-voice-final-20260910/installation.json) y [hashes del código compilado](home-hilante-voice-final-20260910/build-source.json). No se lanzó un fixture ni se reiniciaron datos de la app en el teléfono físico.

```sh
xcrun devicectl device install app --device 4F6149BC-79B3-5261-AB8F-A940C1E3CB60 /tmp/focus-home-polish-device/Build/Products/Debug-iphoneos/Focus.app
xcrun devicectl device info apps --device 4F6149BC-79B3-5261-AB8F-A940C1E3CB60 --bundle-id me.usefocus.app --json-output /tmp/focus-design-final-20260910/installed-release39.json
```

El commit que contiene este informe incluye únicamente los archivos propios y hunks seleccionados del store. El diff restante del store se comparó con el checkpoint previo: sus 22 líneas de cambios ajenos son idénticas. Se conserva el árbol con trabajo preexistente; no se ejecutaron despliegues de Vercel/Supabase.

## Límites

El usuario indicó que no podía usar el iPhone durante esta sesión y pidió dejar la build instalada. Por ello voz/transcripción física, percepción de haptics y escucha de VoiceOver en el dispositivo quedan pendientes. Las auditorías automáticas/árbol accesible no equivalen a esas pruebas. No se declara preparación para App Store.
