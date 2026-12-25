# Reglas para agentes IA en Focus

> **LEE PRIMERO `docs/COORDINACION.md`.** Claude y Codex trabajan sobre el mismo trabajo, en una sola rama (`main`) y con un tablero compartido de «En curso». Antes de editar: `git fetch origin && git pull --rebase origin main`, lee el tablero y reserva tus archivos. Si no lo haces, se pisan.

**Decisión 2026-09-10:** toda nueva petición conversacional válida, con sesión y consentimiento, desde Home o la pestaña del asistente (texto/dictado y continuaciones) pasa por OpenAI. No usar parser, aprendizaje de memoria ni respuestas locales como atajo. Las reglas locales solo validan/calculan; las acciones manuales siguen sin IA. Conservar borrador y explicar fallos de autorización/red/presupuesto; replay no repite llamadas. Confirmar por texto requiere interpretación del modelo y ejecución del lote revisado con sus IDs y snapshots originales. Evidencia real exige ID de Responses, modelo devuelto y tokens; una etiqueta de routing o un mock no basta.

> Versión 2026-05-26. Reglas nuevas arriba, protocolo Claude × Codex preservado abajo.

## 0. Estado actual del repo (lee esto primero)

| Item | Valor |
|---|---|
| **Rama estable** (producción Vercel `usefocus.me`) | `main` |
| **Rama de trabajo autorizada** | `main` (decisión del dueño, 2026-12-14). `focus-os-dev` y las ramas `codex/*` quedaron obsoletas: no trabajar en ellas |
| **Carpeta de trabajo principal** | `/Users/martinnunezdominguez/Developer/focus` |
| **Fuente de verdad iOS** | `/ios-native/Focus.xcodeproj` (Swift/SwiftUI nativo) |
| **Worktree con `mobile/.env` para builds Expo legacy** | `/Users/martinnunezdominguez/Developer/focus-expo-xcode-test` (checked-out en `main`) |
| **Remoto** | `origin = https://github.com/manunezdom-afk/focus.git` |

---

## 1. Antes de tocar código, siempre ejecutar

```bash
pwd
git status
git branch --show-current
git remote -v
```

Si cualquiera de esos comandos da un resultado inesperado: **detente y reporta** antes de seguir.

## 2. No trabajar si no estás en la carpeta correcta

Path requerido:

```
/Users/martinnunezdominguez/Developer/focus
```

Si estás en otro path (`focus-expo-xcode-test`, `.claude/worktrees/*`, `spark`, `kairos`, etc.): detente y pregunta al usuario.

## 3. Fuente de verdad iOS

```
/ios-native/
```

App iOS nativa Swift/SwiftUI. Bundle `me.usefocus.app`, Team `D8UM897B2T`, iOS 17.0+. Sin Pods ni SPM packages activos (fase pura SwiftUI). Plan: `IOS_NATIVE_MIGRATION.md`.

## 4. No trabajar en `/mobile/` ni `/ios/` salvo autorización explícita

- En `main` esas carpetas se llaman `legacy-expo/` y `legacy-capacitor-ios/` (solo referencia histórica).
- Si las ves como `/mobile/` o `/ios/` en tu working tree: estás en una rama vieja. No edites ahí.
- Todo trabajo mobile va en `/ios-native/`.

## 5. No crear ramas nuevas sin autorización explícita del usuario

- Default: trabajar en `main`.
- No crear ramas `claude/*`, `codex/*`, `feature/*`, `fix/*` ni equivalentes sin OK directo. Si una herramienta obliga a usar otra rama, pushear igual cada cambio también a `main`.

## 6. Antes de empezar cambios

```bash
git fetch origin
git pull --ff-only origin main   # estando en main
```

Si el fast-forward falla (tu copia local y `main` divergieron): **detente y avisa**, no hagas merge/rebase a ciegas.

## 7. Después de cambios relevantes

1. Mostrar archivos modificados: `git status`, `git diff --stat`.
2. Correr build/test si aplica al área tocada.
3. Stagear específicamente:
   ```bash
   git add path/al/archivo1 path/al/archivo2     # NUNCA git add -A ni git add .
   ```
4. Commit descriptivo: `git commit -m "tipo(scope): descripción"`.
5. Push a `main`:
   ```bash
   git push origin HEAD:main
   ```

## 8. Nunca dejar cambios importantes solo en local sin avisar

Si terminás una sesión con commits sin push o cambios sin commit: avisar al usuario explícitamente antes de cerrar.

## Todo cambio va a `main`, de inmediato (pedido del dueño, 2026-12-13 y 2026-12-14)

No acumular trabajo sin subir. Cada arreglo, o grupo pequeño y coherente de cambios, se commitea y se pushea **de inmediato a `main`** (`git push origin HEAD:main`), para que el dueño haga `git pull` en `main` y lo pruebe en Xcode en cualquier momento. Ningún cambio se queda solo en una rama aparte: si la sesión trabaja en otra rama, pushea a la vez a esa rama y a `main`. Una sesión nunca debe terminar (ni quedar esperando) con cambios locales sin push.

Como `main` se publica solo en producción (usefocus.me), antes de pushear algo que dependa de una migración nueva de Supabase hay que aplicarla primero y avisar al dueño.

## Base correcta: Focus 2.0 (lección del 2026-12-14)

La app vigente es **Focus 2.0**: asistente integrado (en el código, `Hilante*` y `nova*`), pestañas Hoy · Tareas · Agenda · Focus, build ≥ 40. Antes de trabajar, comprobar que la rama base la contiene (`grep CURRENT_PROJECT_VERSION ios-native/Focus.xcodeproj/project.pbxproj` debe dar 40 o más y el código de `ios-native` debe mencionar Hilante, por ejemplo `HilanteInitiative.swift`). Si no, detenerse y avisar: el 13-14 de diciembre se trabajó sobre el `main` de agosto y, al pushear, Vercel publicó esa versión vieja en usefocus.me.

## 9. Nunca mezclar Focus iOS con Focus web si son carpetas distintas

- `/src/`, `/public/`, `/api/`, `/supabase/`, `vercel.json` → web (Vercel)
- `/ios-native/` → iOS nativo Swift
- Commits independientes por dominio cuando se pueda.

## 10. Si hay conflicto entre ramas o carpetas, detenerse y explicar antes de tocar

Aplica a:
- Conflictos de merge/rebase.
- Ramas duplicadas (`codex/...`, `feature/...`, `claude/...` vs `focus-os-dev` vs `main`).
- Carpetas duplicadas (`ios/` vs `ios-native/`, `mobile/` vs `legacy-expo/`).
- Worktrees no esperados (cualquier path bajo `.claude/worktrees/` o fuera de `/Users/martinnunezdominguez/Developer/focus`).

---

# Reglas heredadas del protocolo Claude × Codex (preservadas)

## Antes de editar (versión completa de rebase)

1. `git fetch origin main`
2. `git rebase origin/main` (si la rama actual no es `main`)
3. Solo entonces leer/editar.

Si rebase tira conflictos: parar, mostrar el conflicto al usuario, resolverlo con su input. **Nunca** descartar los cambios del otro asistente como atajo (`git checkout --theirs`/`--ours` ciego, `git reset --hard`, etc.).

## Reglas firmes de git

- **PROHIBIDO `git push --force`/`-f` a `main`.** Borra los commits del otro asistente sin aviso.
- **PROHIBIDO `git reset --hard`** sin verificar `git status` y `git log` primero.
- **PROHIBIDO** stagear archivos que no tocaste en esta sesión. Si aparecen modificados de otro lado, dejarlos.
- `.claude/settings.local.json` y similares: nunca commitear, son locales.
- Cambios riesgosos (deps, schema DB, refactor grande): también van a `main` (decisión del dueño, 2026-12-14), pero antes de pushear avisar al dueño qué cambian y correr los tests.

## Vercel + caches

- Solo `main` → producción. Ramas no deployan (salvo preview).
- `scripts/stamp-sw-version.mjs` corre en cada `vite build` y bumpa el `VERSION` del service worker con el commit SHA → caches viejos del SW se invalidan automáticamente.
- Los íconos de `public/icons/` (favicon, apple-touch-icon, icon-192/512, maskable) **no se dibujan a mano**: se derivan del AppIcon de iOS con `npm run build:icons`. Cuando cambien: bumpar el query string `?v=N` en `index.html`, `public/manifest.json`, `public/*.html` (privacidad, soporte, términos) y `src/components` (BootSplash, TopAppBar, InstallGate) para forzar cache-bust del browser HTTP.
- iOS instalado en home screen NUNCA refresca su icono. El usuario debe desinstalar (long-press → eliminar) y reinstalar desde Safari → Compartir → Añadir a pantalla de inicio.

## Estructura del repo

| Carpeta | Qué es | Tocar |
|---|---|---|
| `/src`, `/public`, `/api`, `vercel.json` | App web + APIs Vercel → producción `usefocus.me` | Con cuidado |
| `/index.html`, `/src/universo`, `/public/universo` | **Presentación 3D de Focus → `usefocus.me/`** (three.js, sin React; ver `marketing/universo-web/README.md`) | Con cuidado |
| `/supabase` | Migraciones + schema DB | Solo con migraciones nuevas |
| `/ios-native` | **App iOS nativa Swift/SwiftUI — fuente de verdad mobile** | Aquí va el trabajo mobile |
| `/legacy-capacitor-ios` | Viejo wrapper Capacitor iOS (archivado) | No tocar |
| `/legacy-expo` | Vieja app Expo/React Native (archivada) | No tocar |

### `/` es la presentación, `/app` es la app web (2026-12-22)

- La app web (React) vive en **`usefocus.me/app`** (`app.html` → `src/main.jsx`). La raíz (`index.html` → `src/universo/main.js`) es la presentación de Focus.
- Todo enlace nuevo a la app (avisos, correos, redirecciones de inicio de sesión, atajos del manifiesto) apunta a `/app`, con sus parámetros: `/app?view=tasks`.
- Lo viejo que todavía apunta a `/` no se rompe: el script `#reenvio` de `index.html` y el service worker lo mandan a `/app`. `tests/web-universo.test.js` lo cuida; no quitar esos reenvíos.

## Mobile builds — iOS Nativo (Swift/SwiftUI)

Abrir en Xcode:
```bash
npm run native:ios:open
# o:
open ios-native/Focus.xcodeproj
```

Build desde terminal (simulador):
```bash
xcodebuild -scheme Focus \
  -destination "platform=iOS Simulator,name=iPhone 17,OS=26.4.1" \
  -configuration Debug build
```

## Que los cambios lleguen al build de Xcode (2026-12-15)

Xcode compila lo que hay en el disco del Mac, no lo que hay en GitHub. Que algo esté en `main` no basta: la carpeta del Mac tiene que bajarlo antes de darle a ▶. El 15 de diciembre `main` tenía el build 41 y el dueño seguía viendo el build viejo por eso.

- **En el Mac, antes de ▶:** `npm run native:ios:update`. Baja `main` sin borrar nada (guarda y repone los cambios sin commit), cambia a `main` si la carpeta estaba en otra rama, comprueba que no falte ningún commit, dice el número de build y abre en Xcode el proyecto de esa carpeta.
- **Si se actualizó y la app sigue igual:** `npm run native:ios:check` hace lo mismo y además compila; si no compila, lista los errores. Un build que falla deja instalada la app anterior.
- **Cómo saber qué build corre:** en la app, Ajustes → Acerca de Focus muestra «1.0 · build N». Debe coincidir con `CURRENT_PROJECT_VERSION`.
- **Cada tanda de cambios de iOS que se sube a `main` sube también `CURRENT_PROJECT_VERSION`** (los cuatro valores del `project.pbxproj`), y el asistente le dice al dueño qué número debe ver. Sin eso no hay forma de distinguir el build nuevo del viejo.
- **Cada build que se reparte cuenta qué cambió, con un ejemplo animado que se toca (pedidos del dueño, 2026-12-24 y 2026-12-25).** Agrega su entrada al principio de `WhatsNew.releases` (`ios-native/Focus/Models/WhatsNew.swift`): título y detalle cortos, en las palabras de la persona, nada técnico. Apenas se abre Focus ya actualizado sale una página por novedad, y después quedan en Ajustes › Novedades. **Quien se saltó versiones las ve todas, sin tope, no solo las últimas.** Una función nueva lleva su propia escena en `ios-native/Focus/Views/NewsScenes.swift`: se mueve al llegar, responde al tocarla, no guarda nada y queda quieta con Reducir movimiento. Sin escena, `NewsScene` no compila. Si falta la entrada, `testEveryBuildTellsWhatChanged` falla; `NewsUITests` recorre las páginas y toca cada ejemplo.
- **Codex (o cualquier agente en el Mac):** correr `npm run native:ios:update` al empezar y cada vez que el dueño diga que no ve los cambios.

## Mobile builds legacy — Expo (archivado, solo si se necesita como referencia)

```
~/Developer/focus-expo-xcode-test/mobile/
```

Tiene `node_modules` y `mobile/.env` con keys de Supabase. No correr builds Expo desde otros worktrees.

## Marca (vigente desde 2026-09)

- **El asistente no tiene nombre propio: es Focus** (decisión del dueño, 2026-12-21; antes Hilante y, antes, Nova; ver `docs/focus-2/ASSISTANT_NAME.md`). En lo visible habla y se le habla como Focus («Focus te propone», «Escribe a Focus», pestaña «Focus»). Cuando un texto distingue la conversación con IA del resto de la app (límites, caídas, textos legales) se dice «el asistente», para que no parezca que toda la app falla. No escribir «Hilante» ni «Nova» en nada que vea el usuario.
- Los identificadores técnicos `nova*` y `Hilante*` (APIs, tablas, archivos, tipos, claves de storage, banderas de prueba) se conservan por compatibilidad con datos e historial: no renombrarlos ni mostrarlos al usuario.
- La marca del asistente es la misma de Focus: la **marca orbital redonda**, dos órbitas cruzadas en azul y lavanda (`FocusOrbits` y `FocusMark` en `ios-native/Focus/Shared/Theme.swift`, `HilanteLivingMark` en el chat, `OrbitalMark` en Assets para la pestaña). No usar rombos ni cuadrados para el asistente.
- El ícono es la marca **orbital** azul/lavanda sobre tinta. Fuente de verdad única: `ios-native/Focus/Assets.xcassets/AppIcon.appiconset/AppIcon.png` (imagen generada, no hay SVG; ver `docs/focus-2/APP_ICON.md`). La marca dentro de la app iOS es `FocusMark` en `ios-native/Focus/Shared/Theme.swift`.

## Idioma de copy

Toda copy visible al usuario va en **español neutral** (forma "tú"), nunca voseo argentino. Aplica a títulos, mensajes, empty states, errores, copy del asistente, notificaciones push y system prompts.

**Prohibido:** vos, tenés, sos, querés, podés, movelas, dormí, disfrutá, metés, agendá, tocás, abrís, hacelo, fijate, escribí, pensá, andá, mirá, decime, ponete.

**Usar en su lugar:** tú/te, tienes, eres, quieres, puedes, muévelas, duerme, disfruta, métela, agenda, tocas, abres, hazlo, fíjate, escribe, piensa, ve, mira, dime, ponte.

Antes de commitear copy nueva, hacer grep por: `vos|tenés|sos|querés|podés|movelas|dormí|disfrutá`. Comentarios internos del código (no visibles al usuario) pueden ir en cualquier dialecto.

## Memoria entre asistentes

- `CLAUDE.md` lo lee Claude Code automáticamente al inicio de cada sesión.
- `AGENTS.md` (este archivo) es referencia para Codex, Antigravity y otros agentes que sigan esa convención.
- Si actualizas uno, actualizá el otro.
- Ver también `SAFE_WORKFLOW.md` para el checklist práctico paso a paso.
