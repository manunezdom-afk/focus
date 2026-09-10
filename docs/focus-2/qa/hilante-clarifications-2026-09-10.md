# Hilante: compromisos y aclaraciones — 10 de septiembre de 2026

Alcance: casos del encargo, sin auditar otras áreas de Focus. Datos sintéticos; ninguna llamada pagada ni conversación enviada al proveedor real.

## Causas comprobadas

- El contrato aceptaba la pregunta de fútbol con `actions=[]`. La reparación del router solo reconocía algunas preguntas de hora, no esa paráfrasis. La frase original usa la ruta semántica de iOS y el cliente muestra el texto recibido. Sin la traza de aquella captura no se puede atribuir su origen histórico al modelo, al contrato o a una versión desplegada concreta.
- `pónmela` no satisfacía el detector de edición: una acción de edición correcta podía terminar en `missing_edit_intent`. La tarea también podía quedar fuera del límite de 50 antes de seleccionar contexto. La continuación de edición de tareas no conservaba el contexto como sí lo hacía la creación.
- La frase del bar con `acuérdame` podía entrar en la gramática local de compromisos. Se deriva al intérprete semántico. El validador rechaza instrucciones de aviso filtradas al título/subtítulo y contradicciones de AM/PM explícito.
- El símbolo anterior permaneció idéntico entre dos capturas separadas del simulador, en la región del indicador de Home. La animación basada en estado al aparecer se sustituyó por dibujo dependiente del tiempo, limitado a procesamiento activo, primer plano y Reduce Motion desactivado.

## Corrección y regla de producto

Un compromiso afirmativo con hora explícita y fecha resuelta debe producir una acción validada. La regla existente de HOY se limita a una hora futura y cede ante la fecha de una conversación activa. Una hora vencida sin fecha pregunta únicamente el día. Fechas no resueltas, dudas, negaciones, borrados y planes conservan sus controles.

`nueve P.M.`, `9 pm` y `21:00` aportan la misma evidencia. Una paráfrasis o revisión redundante se rechaza como interpretación incompleta: se permite el segundo intento ya reservado en Luna, con instrucción de reparación. No se fabrica una acción ni se convierte el texto en un recibo. Si ambos intentos fallan, no se anuncia éxito. No se cambiaron límites, modelos, precios ni plazos de red.

La edición busca una tarea real, preserva fecha, identidad y campos no pedidos; la corrección siguiente se vincula al recibo reciente y al estado actual. Los clientes ordenan tareas relevantes antes del límite. Los avisos conservan la política existente; no se inventa antelación.

## Verificación

| Ejecución | Resultado y límite |
|---|---|
| `npm run test:unit` | 615/615 en el árbol de trabajo. Incluye contrato, reloj, negación, contexto, reintentos, admisión y replay. |
| Árbol aislado del commit: `node --test tests/nova-unnecessary-clarification.test.js tests/nova-runtime.test.js tests/nova-live-regressions.test.js tests/nova-contract.test.js tests/nova-router.test.js` | 127/127. Transporte OpenAI y contabilidad simulados; Luna→Luna, mismo request ID, dos intentos máximo y respuesta final persistida antes de devolver la acción. |
| `FOCUS_PLAYWRIGHT_CHANNEL=chrome npx playwright test tests/e2e/nova.spec.js --project=chromium-desktop --grep 'fútbol explícito'` | 2/2. Guardado local real y navegación a Calendario/Mi Día, directo y tras «sí». Backend interpretado simulado. El modo web invitado no restaura su colección al recargar; la prueba usa navegación interna y verifica el almacenamiento. |
| `npm run build` | Correcto. |
| `FocusTests/NovaExecutionTests`: fútbol, edición/continuación y bar | 3/3. Persistencia local real, reinicio y replay sin duplicar. Transporte sintético. |
| `FocusUITests/HilantePresentationUITests`: movimiento y cancelación | 2/2. Comparación de fotogramas del símbolo en Home/Hilante; cancelación elimina el indicador, sin éxito anticipado. No se observó una transición visual de error remoto real. |
| Suite iOS amplia | 119 pruebas; 2 aserciones fallaron en el test preexistente y sin commitear de «Lo importante» (espera 12, la proyección devuelve 3). No se modificó ese caso ajeno a la misión. |

Comando iOS base: `xcodebuild -project ios-native/Focus.xcodeproj -scheme Focus -destination 'platform=iOS Simulator,id=9D4A1CB5-E19C-4303-9F9B-15B5B820AB06' -derivedDataPath /tmp/hilante-clarification-build test`, limitado mediante `-only-testing` a los métodos de cada fila. Se usó `COMPILER_INDEX_STORE_ENABLE=NO` en UI tras liberar únicamente caché creada por esta misión. WebKit no se pudo instalar por falta de espacio; no se presenta como prueba pasada.

## Entrega y pendientes

- iPhone 16 disponible: build Debug **1.0 (37)** compilada e instalada mediante `devicectl`; incluye el árbol de trabajo preservando los cambios previos. Sin App Store.
- Producción consultada por API de Vercel: deployment `dpl_2egygbSqmTYbyeR97Bhhhmjzh2XZ`, READY, revisión `85817050747ea7d4fb14e3caa797c185950f8282`. El endpoint público anuncia `focus-openai-v1` / `openai`; esto no prueba una llamada real a Luna.
- Publicación del backend pendiente. Instalar iOS no cambia Vercel. El commit separa esta misión de los cambios previos de consentimiento, privacidad y «Lo importante»; no se publicó el árbol sucio completo.
- Proveedor real pendiente: no hay en este encargo una autorización concreta de cuenta sintética y gasto para llamadas pagadas. No se atribuyen a producción los resultados simulados.
