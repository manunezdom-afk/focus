# Checklist de submission — Focus iOS nativo (v1.0)

Guía vigente para subir `ios-native/Focus.xcodeproj` al App Store. Reemplaza
a `app-store.md` (legacy Capacitor). La metadata lista para pegar (nombre,
subtítulo, descripción, palabras clave, etiquetas de privacidad, notas de
revisión) está en `app-store-metadata.md`.

Revisado contra el código el 13 de diciembre de 2026.

**Estado del código**

- La Fase A de compliance está en el código (commit `23846fd`): privacy
  manifest, eliminar cuenta dentro de la app, consentimiento de IA, enlaces
  legales, reporte de contenido, superficies "Próximamente" ocultas.
- **Los cambios de Swift de esta rama NO se han compilado todavía.** Se
  editaron sin Xcode. Antes de archivar hay que abrir el proyecto, compilar el
  scheme `Focus` (app + widget), corregir cualquier error y probar en un
  dispositivo. No archives a ciegas.
- `api/auth/delete-account.js` pasó de borrado lógico a **borrado definitivo**
  (`deleteUser(userId, false)`). Requiere desplegar el backend y hacer la
  limpieza única de la sección 2.

---

## 1. Solo el dueño puede hacer esto

Nada de esta sección se puede hacer desde el repositorio: necesita Xcode, la
cuenta de Apple Developer, App Store Connect, Supabase o Vercel.

### Xcode y firma

- [ ] Compilar el scheme `Focus` en Debug y en Release (ver "Estado del
      código"). Corregir errores antes de seguir.
- [ ] Subir `CURRENT_PROJECT_VERSION` (hoy `25`) en **los dos targets** (app y
      `FocusWidgetExtension`) si ese número ya se subió alguna vez. La versión
      de marketing es `1.0`.
- [ ] Confirmar en Signing & Capabilities del target `Focus`: **Push
      Notifications** y **App Groups** (`group.me.usefocus.app`). En el target
      del widget: **App Groups** con el mismo grupo. El App ID
      `me.usefocus.app` y `me.usefocus.app.FocusWidget` deben tener esas
      capacidades activas en el portal de Apple Developer.
- [ ] Product → Archive (Release, team `D8UM897B2T`) → **Validate App** en el
      Organizer antes de distribuir.
- [ ] Confirmar que el build exportado para App Store lleva
      `aps-environment = production`. El archivo
      `ios-native/Focus/Focus.entitlements` dice `development`; con firma
      automática, el perfil de distribución debería firmarlo como
      `production`, pero hay que comprobarlo en el build exportado (por
      ejemplo: `codesign -d --entitlements :- Focus.app`). Si no coincide, las
      notificaciones remotas fallan en producción.
- [ ] Comprobar que el archive incluye `PrivacyInfo.xcprivacy` dentro de
      `Focus.app`.
- [ ] `ITSAppUsesNonExemptEncryption = false` ya está en `Info.plist`: la
      subida no debería preguntar por cifrado.

### Pruebas en dispositivo real

- [ ] iPhone con **iOS 17.x** (versión mínima) y iPhone con la **última
      versión de iOS**.
- [ ] iPhone de pantalla pequeña (4,7") para la hoja de consentimiento de IA y
      el login con teclado abierto.
- [ ] **iPad en modo compatibilidad.** La app es solo iPhone
      (`TARGETED_DEVICE_FAMILY = 1`), pero Apple puede revisarla en un iPad:
      debe abrir, permitir entrar sin cuenta e iniciar sesión sin bloquearse.
- [ ] Recorrido completo de la sección 9.

### Backend y base de datos

- [ ] Desplegar `main` en Vercel con el `delete-account` de borrado
      definitivo antes de enviar a revisión.
- [ ] Ejecutar la limpieza única de la sección 2.
- [ ] Decidir `BETA_UNLIMITED` (sección 10).
- [ ] Verificar que las variables de APNs del servidor apuntan a producción
      si se van a usar notificaciones remotas.

### App Store Connect

- [ ] Crear la app con Bundle ID `me.usefocus.app` y rellenar la ficha con
      `app-store-metadata.md`.
- [ ] Responder **App Privacy** (sección 5) y la **clasificación por edad**
      (sección 4).
- [ ] Declarar el **estado de comerciante en la UE (DSA)** (sección 7).
- [ ] Subir las **capturas** de 6,9" y 6,5" (sección 8).
- [ ] Crear la **cuenta de revisión** y pegar las notas (sección 6).
- [ ] Datos de contacto para App Review, precio (gratis) y países.

---

## 2. Limpieza única tras el cambio a borrado definitivo

Antes, "Eliminar cuenta" hacía un borrado lógico: la fila de `auth.users`
quedaba con `deleted_at` y los datos del usuario no se borraban. Las cuentas
eliminadas con la versión anterior siguen en la base de datos.

- [ ] En Supabase, listar esas cuentas:
      `select id, deleted_at from auth.users where deleted_at is not null;`
- [ ] Borrarlas de forma definitiva (desde el panel de Authentication o con
      `auth.admin.deleteUser(id, false)` por cada una). El borrado de
      `auth.users` arrastra por `ON DELETE CASCADE` las tablas del usuario.
- [ ] Comprobar que no quedan filas de esos usuarios, por ejemplo en
      `focus_events`, `events`, `user_memories` y `native_push_tokens`.
- [ ] Revisar la tabla `device_pairings`: es la única con
      `ON DELETE SET NULL` en vez de `CASCADE` y guarda `email` y
      `token_hash` (migración `002_device_pairings.sql`). El
      `delete-account` nuevo ya borra sus filas antes de eliminar al usuario,
      pero las de cuentas eliminadas con la versión anterior pueden seguir
      ahí. Ningún endpoint actual escribe en ella: si tiene filas, bórralas.

---

## 3. App Store Connect — creación de la app

- [ ] Bundle ID `me.usefocus.app`, categoría **Productividad**. Idioma
      principal y categoría secundaria: ver `app-store-metadata.md` §2.
- [ ] URLs: soporte `https://www.usefocus.me/soporte` · privacidad
      `https://www.usefocus.me/privacidad` · marketing
      `https://www.usefocus.me` (opcional).
- [ ] Las páginas `/soporte`, `/privacidad` y `/terminos` se actualizaron el
      13 de diciembre de 2026 para describir la app de iPhone. **Deben estar
      desplegadas en producción antes de enviar** (comprobar que la fecha
      visible es esa).
- [ ] EULA: el estándar de Apple o enlazar
      `https://www.usefocus.me/terminos`.

## 4. Clasificación por edad

Respuestas y razonamiento completos en `app-store-metadata.md` §8. Resumen:

| Tema | Respuesta |
|---|---|
| Violencia, contenido sexual, apuestas, drogas | No |
| Asistente de IA / chatbot | **Sí** (Nova) |
| Filtro o moderación del contenido de la IA | **No hay filtro propio.** Solo "Reportar respuesta" |
| Contenido de usuarios visible para otras personas | No |
| Acceso web sin restricciones | No |

Sugerido: **13+ como mínimo — POR CONFIRMAR (dueño).** La versión anterior
de este documento decía que el backend restringe a Nova a "organización
personal" mediante su instrucción de sistema. **No es cierto:** la instrucción
admite conversación abierta, consejo y preguntas generales. No lo declares
ante Apple.

## 5. App Privacy (etiquetas)

Tabla completa en `app-store-metadata.md` §10. Debe coincidir con
`ios-native/Focus/PrivacyInfo.xcprivacy`.

| Dato | Recopilado | Vinculado | Seguimiento | Propósito | En el manifiesto |
|---|---|---|---|---|---|
| Correo electrónico | Sí | Sí | No | Funcionalidad | Sí |
| ID de usuario | Sí | Sí | No | Funcionalidad | Sí |
| Otro contenido del usuario (eventos, recordatorios, mensajes a Nova, memorias) | Sí | Sí | No | Funcionalidad | Sí |
| ID de dispositivo (token de APNs) | POR CONFIRMAR (dueño) | Sí | No | Funcionalidad | **No** |
| Interacción con el producto (contadores de uso de IA) | POR CONFIRMAR (dueño) | Sí | No | Funcionalidad | **No** |

- [ ] Decidir las dos filas pendientes. Si se declaran, añadirlas también a
      `PrivacyInfo.xcprivacy`.
- [ ] Seguimiento: **ninguno** (no hay ATT).
- [ ] No declarar ubicación, audio, contactos, fotos ni diagnósticos: la app
      de iPhone no los recopila (justificación en la metadata).

## 6. Notas de revisión y cuenta de revisión — CRÍTICO

- [ ] Pegar en "Notes" el texto en inglés de `app-store-metadata.md` §13. Es
      la única versión vigente: no reutilices notas antiguas.
- [ ] **Cuenta de revisión — POR CONFIRMAR (dueño).** El login es por código
      enviado al correo y el código no tiene ningún acceso especial para
      revisores. Hay que dar a Apple un correo de revisión y la forma de
      obtener el código (opciones en la metadata §13). Sin esto el revisor no
      puede probar la IA en vivo, el consentimiento ni la eliminación de
      cuenta, y es motivo habitual de rechazo.
- [ ] Sustituir los dos marcadores `[[…]]` de las notas antes de pegar.
- [ ] Comprobar que los nombres de los botones del build coinciden con las
      notas: "Continuar sin cuenta" (login), "Probar sin cuenta"
      (onboarding), "Sin cuenta" y "Restablecer datos de ejemplo" (Ajustes).
      Si el build todavía dice "modo demo", corrige el build o las notas.

Correcciones respecto a las notas anteriores (no las repitas):

- El dictado **no** es "siempre en el dispositivo". Usa el reconocimiento de
  voz de Apple: en el dispositivo cuando el equipo lo admite y, si no, en los
  servidores de Apple. Lo que sí es siempre cierto: el audio nunca llega a
  Focus ni a los proveedores de IA.
- No digas que la IA está restringida por instrucción de sistema a temas de
  organización personal (ver sección 4).
- Sin cuenta se usa "Continuar sin cuenta", no "modo demo".
- Para probar la IA en vivo hace falta la cuenta de revisión; no basta con
  "crea una cuenta con cualquier correo".

## 7. UE / DSA (si distribuyes en la UE, España incluida)

- [ ] App Store Connect → Business → declarar **estado de comerciante
      (trader)** y verificar dirección, teléfono y correo: se publican en la
      ficha de la UE. Sin esta declaración la app no se puede distribuir en
      la UE.
- [ ] Si prefieres no publicar datos personales todavía: excluir los países
      de la UE de la disponibilidad y añadirlos después.

## 8. Capturas (solo iPhone)

- [ ] 6,9" y 6,5", entre 3 y 10 por tamaño. Lista de pantallas y títulos en
      `app-store-metadata.md` §11.
- [ ] Apariencia clara, en español, sin tareas, sin superficies
      "Próximamente".

## 9. Recorrido antes de "Submit for Review"

- [ ] Sin cuenta: "Continuar sin cuenta" → datos de ejemplo → crear un evento
      escribiendo en Mi día → aparece en Calendario.
- [ ] Login con correo + código de 6 dígitos; "Reenviar código" disponible tras 30 s.
- [ ] Consentimiento de IA: con sesión, primer mensaje a Nova → aparece
      "Nova usa IA externa" → "Aceptar y continuar" → respuesta real.
      Repetir con "Ahora no": no se envía nada y el texto vuelve al campo.
- [ ] Ajustes → Nova → "IA externa" → "Retirar permiso" → el siguiente
      mensaje vuelve a pedir permiso.
- [ ] Dictado: permisos de micrófono y de reconocimiento de voz → el texto
      aparece en la barra → se revisa y se envía.
- [ ] Recordatorio: crear uno a 2 minutos → llega la notificación local con
      la app cerrada.
- [ ] Ajustes → Calendario del iPhone → "Mostrar eventos del iPhone" →
      permiso → los eventos aparecen en Mi día y Calendario, sin poder
      editarlos. Denegar el permiso → mensaje claro.
- [ ] Widgets "Mi Día" (pequeño, mediano, grande y pantalla de bloqueo) y
      "Nova" muestran el día real y sus botones abren la pantalla correcta.
- [ ] Eliminar cuenta con una cuenta desechable: Ajustes → Privacidad →
      "Eliminar cuenta" → escribir ELIMINAR → vuelve al login → comprobar en
      Supabase que la fila de `auth.users` y sus `focus_events` ya no existen
      → iniciar sesión otra vez con ese correo empieza de cero.
- [ ] Ajustes → Privacidad → "Política de privacidad" y "Términos de
      Servicio" abren Safari; Ajustes → Acerca de → "Ayuda y soporte" abre
      `https://www.usefocus.me/soporte`.
- [ ] Nova → Chat → mantener pulsada una respuesta → "Reportar respuesta"
      abre Mail. En un dispositivo sin cuenta de Mail configurada, comprobar
      qué ocurre (no debe quedar sin respuesta).
- [ ] Ninguna pantalla muestra tareas, "Próximamente", inicio con Google ni
      mensajes técnicos.

## 10. Decisiones de lanzamiento pendientes — POR CONFIRMAR (dueño)

- **`BETA_UNLIMITED` (Vercel).** Sigue sin decidirse. Con `true`, el backend
  no aplica los límites diarios de IA por usuario (`api/_lib/usageLimits.js`).
  Opciones: dejarlo activo durante la revisión para que el revisor no tope
  con cuotas y apagarlo al publicar, o lanzar ya con límites. Los Términos
  publicados dicen que hay límites diarios: si se lanza con `true`, es un
  estado temporal.
- **Paquete `GoogleSignIn-iOS`.** Está enlazado al binario (SPM 7.1.0) aunque
  el botón de Google está desactivado, y `Info.plist` registra su URL scheme.
  Decidir si se quita antes de archivar. No activar
  `isGoogleSignInEnabled` sin añadir Iniciar sesión con Apple (directriz 4.8).
- **Texto de permiso de voz.** `NSSpeechRecognitionUsageDescription` menciona
  "tareas", que no existen en la v1.0. Corregir en `Info.plist`.
- **Moderación de Nova.** Lanzar con conversación abierta y sin filtro propio
  (y la clasificación por edad que resulte) o restringir antes el backend.
- **Notificaciones remotas.** La app registra el token de APNs, pero
  `api/cron-notifications.js` lee la tabla `events` de la versión web, no
  `focus_events`. Los recordatorios de la app nativa dependen hoy solo de las
  notificaciones locales.
- **Eventos borrados.** Al borrar un evento, la app lo marca con `deleted_at`
  en `focus_events` (borrado lógico) y no hay tarea que purgue esas filas;
  solo desaparecen al eliminar la cuenta. La política de privacidad lo dice
  así. Decidir si se añade una purga periódica.
- **Web y app nativa no comparten datos.** La web usa `events`/`tasks` y la
  app `focus_events`. La página de soporte lo explica; decidir si se unifica.

## 11. Pendientes conocidos que no bloquean esta submission

- Iniciar sesión con Apple: no es obligatorio mientras el único método sea el
  código por correo (sistema propio).
- Accesibilidad / Dynamic Type: mínima. No suele bloquear una primera
  aprobación.
- Exportación de datos dentro de la app (portabilidad): hoy se atiende por
  correo. El SQL de `PRIVACY_AUDIT.md` §7 todavía no incluye
  `focus_events`/`focus_tasks`.
