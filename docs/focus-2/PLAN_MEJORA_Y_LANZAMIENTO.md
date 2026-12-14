# Plan para mejorar Focus y publicarlo en el App Store

13 de diciembre de 2026. Base revisada: la app instalada en el iPhone (versión 1.0, build 40, rama `codex/consejos-hilante-20261201`), el backend que corre hoy en `www.usefocus.me` y los requisitos vigentes de Apple. Las cifras del App Store salen de la API pública de búsqueda de Apple consultada hoy.

## Resumen

1. **Hilante no funciona en producción desde el 1 de diciembre.** El backend desplegado considera vencidos los precios de todos los modelos y rechaza cada pedido. El arreglo ya está en el build 40, pero nunca se desplegó.
2. **`main` no es lo que corre en producción.** Producción salió a mano desde `focus-os-dev` (commit `c688892`, 10 de septiembre). Un push a `main` podría devolver la web y la API a la versión de agosto.
3. **Faltan seis cosas para pasar la revisión de Apple:** una cuenta de acceso para el revisor, el botón para reportar respuestas de la IA (se perdió en la reconstrucción), el nombre en App Store Connect, capturas nuevas, etiquetas de privacidad al día y un archivo Release firmado.
4. **"Focus" solo no sirve como nombre en la tienda.** En EE. UU. hay 48 apps que empiezan con "Focus", varias con miles de reseñas, y casi todas son temporizadores. "Hilante" no lo usa ninguna app.
5. **La oportunidad está en el español.** Las apps de agenda con IA en español tienen pocas reseñas (Zapia 312, Toki 57, MiiraDay 0 en Chile). Structured, la referencia, tiene 4.977.

---

## 1. Cómo está hoy

| Pieza | Estado | Evidencia |
|---|---|---|
| App iPhone | 1.0 (40), instalada desde Xcode. **No está publicada**: no aparece en las tiendas de Chile, EE. UU., México ni España. | `project.pbxproj`; búsqueda por bundle `me.usefocus.app` |
| Web + API en producción | Commit `c688892` (10-sep), runtime `focus-openai-v1` | `GET /api/ai-capabilities` → `revision` |
| Rama `main` | `fc09049` (11-ago). Tres meses atrás y **no** es producción | `git log` |
| Hilante en producción | **Caído desde el 1-dic** (ver sección 2) | Simulación con el código desplegado |
| Pruebas | 627 pruebas Node pasan; 191 pruebas iOS definidas (XCTest + UI) | `npm run test:unit`; `FocusTests`, `FocusUITests` |
| Producto | Hoy · Pendientes · Agenda · Hilante; captura por texto y voz (dictado en el iPhone); widget; lectura del calendario del iPhone; consejos proactivos (build 40); modo sin cuenta | `MainTabView.swift`, `RELEASE.md` |

---

## 2. Para que funcione (prioridad 0, esta semana)

### 2.1 Reactivar Hilante

En el código desplegado (`api/_lib/aiPricing.js` de `c688892`), `PRICING_REVIEW_UNTIL = 2026-12-01`. Después de esa fecha, `getModelPricing(..., { requireCurrent: true })` devuelve `null` para Luna, Terra, Sol y Haiku. `novaRuntime` filtra todas las rutas y responde `unavailable`. Simulado con el código exacto de producción:

| Fecha | Luna | Terra | Sol | Haiku (fotos) |
|---|---|---|---|---|
| 30-nov | OK | OK | bloqueado | OK |
| 13-dic | **bloqueado** | **bloqueado** | **bloqueado** | **bloqueado** |

El build 40 (`37358be`) extiende la revisión hasta el 1 de marzo de 2027.

**Qué hacer:** desplegar ese backend y confirmar que `/api/ai-capabilities` devuelve `revision` = el commit desplegado. El PR #19 deja `main` igual al build 40; si Vercel despliega `main`, mergearlo lo resuelve.

### 2.2 Evitar que vuelva a pasar el 1 de marzo

Apagar la IA cuando vence una fecha de revisión de precios protege el presupuesto, pero corta el servicio sin aviso. Propuesta:

- Al vencer, seguir con el último precio conocido durante un periodo de gracia (por ejemplo, 14 días) y avisar (log de error + correo).
- Agregar una prueba que falle 30 días antes del vencimiento, para que el problema aparezca en el código antes que en producción.
- Mantener el corte duro solo si se supera el presupuesto (`AI_DAILY_BUDGET_USD` / `AI_MONTHLY_BUDGET_USD`).

### 2.3 Un solo camino a producción

Hoy hay dos reglas que se contradicen: `CLAUDE.md` dice "push a `main` = producción" y `AGENTS.md` dice "trabajar en `focus-os-dev`". Producción salió con `vercel --prod` desde otra rama. Recomendación:

- `main` = lo que está en producción, siempre. Se despliega solo desde `main`.
- Se trabaja en ramas, que entran a `main` por PR.
- Actualizar `CLAUDE.md` y `AGENTS.md` con la misma regla.

### 2.4 Monitoreo mínimo

Un chequeo diario (cron de Vercel o GitHub Actions) que llame a `/api/ai-capabilities` y a un endpoint de salud. El endpoint de salud debe validar precios vigentes, claves configuradas y presupuesto disponible sin llamar al modelo, para no generar costo. Si falla, que llegue un correo. Con esto, el apagón del 1-dic se habría detectado el mismo día.

---

## 3. Lo que falta para el App Store

| Requisito de Apple | Estado en Focus | Qué hacer |
|---|---|---|
| Compilar con Xcode 26 / SDK iOS 26 (obligatorio desde el 28-abr-2026) | El proyecto usa Xcode 26.6 | Archivar Release firmado con el equipo `D8UM897B2T` y subir a TestFlight |
| **2.1 Acceso completo para el revisor** | El login es solo con código enviado al correo; el revisor no puede recibirlo. El modo sin cuenta no usa Hilante | Crear una cuenta de revisión que entre sin correo (contraseña solo para esa cuenta) con datos de ejemplo cargados |
| **1.2 Reportar contenido de IA** (incluye "apps de creación de contenido con IA") | "Reportar respuesta" existía en `main` (`NovaChatComponents.swift`) y **se perdió** en la reconstrucción. Las notas de revisión del checklist lo prometen | Volver a agregarlo con una pulsación larga en cada respuesta de Hilante, que abra un correo a soporte |
| 5.1.2(i) Datos enviados a IA de terceros: avisar y pedir permiso | Hay una hoja de consentimiento que nombra a OpenAI (`novaAIConsent.v3`) | Revisar que la política, la hoja y la ficha digan lo mismo: OpenAI para el chat; Anthropic solo para fotos en la web |
| 5.1.1(v) Eliminar la cuenta desde la app | Existe en Ajustes (hay que escribir ELIMINAR) | Probarlo con una cuenta real antes de enviar |
| 4.8 Servicios de inicio de sesión | Solo correo → no exige Sign in with Apple | Quitar la dependencia GoogleSignIn, que sigue enlazada (11 referencias en `project.pbxproj`) sin usarse. Si algún día se muestra "Continuar con Google", hay que agregar Sign in with Apple |
| Clasificación por edad (cuestionario nuevo de 2026) | Tiene chat con IA | Responder el cuestionario; se espera 13+ |
| Etiquetas de privacidad | El checklist de agosto omite **Device ID** (token push) y **Product Interaction** (uso de IA), que `RELEASE.md` sí identifica | Declarar en App Store Connect lo mismo que `PrivacyInfo.xcprivacy` |
| Notas para el revisor | El texto del checklist dice "DeepSeek" y promete "Report response" | Reescribirlas: OpenAI, dictado en el iPhone, cuenta de revisión, cómo reportar |
| Capturas (6,9": 1320×2868) | Solo hay capturas de QA; algunas todavía muestran la pestaña "Nova" | Hacer 5–6 capturas del build final: Hoy, Hilante resolviendo un pedido, Pendientes, Agenda semana, modo oscuro, widget |
| Push en producción | `aps-environment=development` en el código fuente | La firma de distribución lo cambia a `production`; verificar que el backend use APNs de producción |

Las leyes de verificación de edad de algunos estados de EE. UU. (Texas, Utah, Louisiana) cambiaron en 2026. Para una app de productividad 13+ no encontré una obligación concreta, pero conviene revisarlo al completar el cuestionario.

---

## 4. Nombres

### 4.1 Nombre en la tienda

- En EE. UU., 48 de los 191 resultados de "focus" empiezan con "Focus". Varios tienen entre 1.500 y 31.800 reseñas (Focus Keeper, Focus To-Do, Focus Friend) y casi todos son temporizadores o pomodoro. Quien busca "focus" quiere otra cosa.
- App Store Connect exige un nombre único. Un "Focus" solo es muy difícil de conseguir.
- En inglés, "Focus" también es el nombre de una función de iOS (los modos de concentración).
- "Hilante" no aparece como nombre de ninguna app en Chile, EE. UU., España ni México (13-dic).

**Recomendación para la versión 1.0:**

| Campo | Propuesta | Largo |
|---|---|---|
| Nombre | `Focus: agenda con Hilante` | 25/30 |
| Subtítulo | `Tareas y recordatorios por voz` | 30/30 |
| Palabras clave | `planificador,calendario,pendientes,organizar,rutina,estudio,semana,asistente,ia,productividad` | 93/100 |

Se mantiene la marca Focus (dominio, ícono y web) y se suma "Hilante", que es único y fácil de buscar. Las palabras del nombre no se repiten en el subtítulo ni en las palabras clave, porque repetirlas desperdicia espacio. El nombre se puede cambiar en cada versión. Si los usuarios recuerdan más "Hilante" que "Focus", se evalúa llamar Hilante a la app en la 1.1.

### 4.2 Nombres dentro del producto

| Dónde | Hoy | Cambiar a |
|---|---|---|
| Navegación web | Mi Día · Calendario · Tareas · Ajustes | Hoy · Pendientes · Agenda · Hilante (igual que en iOS) |
| Atajos del manifest web | Mi día · Calendario · Tareas | Hoy · Agenda · Pendientes |
| Widget de iOS | "Mi Día" | "Hoy" |
| Bienvenida web | "Focus es tu día, con una IA a tu lado" | El mismo mensaje que en iOS: "Menos ruido. Más espacio para ti." |
| Código interno `nova*` | Se mantiene | **No renombrar**: hay datos, APIs e historial que dependen de esos nombres |
| Código muerto | `FocusLogoMark`, `NovaSparkMark` y `FocusBrandRow` (marcas viejas sin uso) | Borrarlos |

---

## 5. Mejoras de producto

Público definido en `README.md`: estudiantes y jóvenes profesionales con muchas cosas en mente. El ciclo es capturar → organizar → actuar → completar. Las mejoras van en orden de impacto:

1. **Que Hilante nunca falle en silencio.** Además de la sección 2: si la IA no está disponible, guardar lo escrito como pendiente y procesarlo después, para que no se pierda.
2. **Recordatorios en las tareas.** Hoy una tarea con fecha no avisa (`RELEASE.md`: "una fecha límite de tarea no programa automáticamente un aviso"). Es lo primero que espera un usuario de una agenda. Hay que agregar un aviso opcional al poner hora a una tarea.
3. **Siri, Atajos y el botón de Acción (App Intents).** "Oye Siri, dile a Hilante…" y un control en el Centro de Control y en la pantalla bloqueada para capturar en un toque. Es la ventaja de ser una app nativa frente a la competencia web.
4. **Medir el primer minuto.** Cuánto tarda alguien desde que abre la app hasta guardar su primer pendiente. Usar la telemetría local que ya existe y fijar una meta de menos de 60 segundos.
5. **Escribir en el calendario del iPhone.** Hoy solo se lee. Muchos usuarios quieren que lo que crea Hilante aparezca también en Calendario. Va para la 1.1, porque requiere un permiso nuevo.
6. **Consejos proactivos (build 40).** Medir si los usuarios los abren o los desactivan antes de agregar más.

**Sin prisa:** Kairos, Spark, Google/Outlook e importación de fotos en iOS. `README.md` ya los pospone, y no conviene anunciarlos en la ficha.

### Monetización

- **1.0 gratis con límites.** Los planes `free` y `early_access` ya existen en `USAGE_LIMITS.md`, y sin compras dentro de la app la revisión es más simple.
- **1.1 con suscripción "Plus".** Hacerla con StoreKit 2 (la regla 3.1.1 obliga a usar compras dentro de la app para desbloquear funciones en iOS), y definir el precio con el costo real por usuario activo (`npm run ai:cost-report`).

---

## 6. Hoja de ruta

| Cuándo | Qué | Resultado |
|---|---|---|
| **Semana 1** | Desplegar el backend del build 40 (PR #19); periodo de gracia en precios; chequeo diario; regla única `main` = producción | Hilante funciona y no vuelve a caerse sin aviso |
| **Semanas 2–3** | Reportar respuesta; cuenta de revisión; quitar GoogleSignIn; alinear nombres de la web; crear la app en App Store Connect con el nombre de la sección 4; privacidad, edad, notas y capturas | Build candidato en TestFlight |
| **Semana 3** | TestFlight externo con 10–20 personas del público objetivo (revisión beta de Apple incluida) | Errores reales y primeras opiniones |
| **Semana 4** | Enviar a revisión. Si rechazan, responder en el Centro de Resoluciones citando la regla | Focus publicado |
| **1.1 (enero–febrero)** | Recordatorios en tareas; Siri y App Intents; escribir en Calendario; suscripción Plus | Retención y primeros ingresos |

---

## 7. Decisiones pendientes (Martín)

1. **Nombre en la tienda:** ¿`Focus: agenda con Hilante` u otro?
2. **PR #19:** ¿mergear a `main` para que producción quede igual al build 40?
3. **Acceso del revisor:** ¿cuenta con contraseña solo para revisión?
4. **Países:** ¿lanzar en español en toda Latinoamérica y España desde el día 1?
5. **Precio:** ¿la 1.0 sale gratis con límites?

---

## Fuentes

- Apple, [App Review Guidelines](https://developer.apple.com/app-store/review/guidelines/) (última actualización 16-oct-2026): 1.2, 2.1, 3.1.1, 4.2, 4.8, 5.1.1(v), 5.1.2(i).
- Apple, [Updated App Review Guidelines](https://developer.apple.com/news/?id=ey6d8onl) (IA de terceros en 5.1.2(i)).
- Apple, [SDK minimum requirements](https://developer.apple.com/news/upcoming-requirements/?id=04282026a) (Xcode 26 desde el 28-abr-2026).
- Apple, [Screenshot specifications](https://developer.apple.com/help/app-store-connect/reference/app-information/screenshot-specifications).
- Edad: [ppc.land — Declared Age Range](https://ppc.land/declared-age-range/), [AppleInsider](https://appleinsider.com/articles/26/02/24/app-store-age-verification-tools-upgraded-to-comply-with-emerging-laws), [Biometric Update](https://www.biometricupdate.com/202602/apple-updates-declared-age-range-api-for-national-state-level-age-assurance-laws).
- Competencia (comparativas, varias escritas por los mismos proveedores): [Flourish](https://www.flourishdaily.io/blog/best-daily-planner-apps-2026), [MyTimeo](https://mytimeo.com/blog/best-ai-planner-apps/), [Composed](https://staycomposed.app/best/ai-planner-apps/).
- Búsquedas en la API pública del App Store (`itunes.apple.com/search`), 13-dic-2026: "focus" (US/CL/ES/MX), "hilante", "agenda tareas ia", "planificador diario", "asistente agenda" (CL).
