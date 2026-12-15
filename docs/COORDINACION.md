# Coordinación Claude × Codex — un solo trabajo, una sola rama

Este archivo es el **tablero compartido**. Los dos asistentes (Claude Code y Codex) lo leen antes de empezar y lo actualizan al empezar y al terminar. Así trabajan sobre el mismo trabajo y no se pisan. El dueño decide las prioridades; los asistentes no las cambian por su cuenta.

Última actualización: 2026-12-15 · por Codex

## 1. La regla de oro

1. **Una sola rama: `main`.** Todo se pushea a `main` (`git push origin HEAD:main`). `main` se publica sola en producción (usefocus.me), y el dueño la baja con `git pull` para probar en Xcode.
2. **Una sola base: Focus 2.0** (Hilante, pestañas Hoy · Pendientes · Agenda, build ≥ 40). Si tu copia local no la tiene, para y avisa.
3. **Una sola carpeta de trabajo** en el Mac del dueño (`/Users/martinnunezdominguez/Developer/focus`). Claude trabaja en la nube sobre su propia copia del mismo repositorio; no comparten disco, solo `main`.
4. **Nadie trabaja en ramas aparte.** `focus-os-dev` y `codex/*` están obsoletas. Si una herramienta obliga a usar otra rama, se pushea cada cambio también a `main`.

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
| Codex | Comprobar el build 40, corregir el título largo de «Mañana» y verificar Supabase | `ios-native/Focus/Views/MiDiaView.swift` y `docs/COORDINACION.md` | 12-15 |

### Hecho (últimos)

| Cuándo | Quién | Qué | Commit |
|---|---|---|---|
| 12-15 | Claude | Hoy: aviso de sincronización discreto y con la causa real, sin eventos duplicados, «Mañana» con la hora local. **Swift sin compilar: Codex, compílalo** | `fab9081` |
| 12-14 | Claude | Vuelta a Focus 2.0 (build 40) como base de `main`; servidor 2.0 publicado | `14d0a8b`, `05b76b8` |
| 12-14 | Claude | Regla única: todo a `main` (CLAUDE.md y AGENTS.md) | `c495b98` |
| 12-14 | Claude | El cron de avisos ya no expone ids ni títulos en logs públicos | `84356f6` |

### Siguiente (orden de prioridad; el dueño lo cambia)

1. **Dueño:** compilar `main` en Xcode y confirmar que se ve como el build 40 (Hilante, Hoy · Pendientes · Agenda, ícono orbital).
2. **Requisitos de Apple ya hechos en otra rama** (`claude/vibrant-euler-xjzaij`, se integra con `main` sin conflictos): cuenta del revisor sin código por correo, «Reportar respuesta» de Hilante, quitar GoogleSignIn (`276e8c1`); periodo de gracia de 14 días en precios de IA, `/api/health` y chequeo diario (`0c45966`); nombres Hoy · Pendientes · Agenda en la web (`17d1e80`). **Hay que compilar el Swift antes de dejarlo en `main`.** Orden sugerido: Claude trae lo del servidor y la web; Codex trae y compila lo de iOS.
3. **Ficha de App Store para la 2.0:** nombre, subtítulo, descripción, privacidad, edad, notas de revisión y capturas. La fuente vigente es `docs/focus-2/RELEASE.md` y `docs/focus-2/PLAN_MEJORA_Y_LANZAMIENTO.md`. Los documentos `docs/app-store-*.md` son de la versión vieja.
4. **Archive, Validate y TestFlight** del build candidato (lo hace el dueño o un agente con computer use en su Mac).
5. **Después de la primera versión:** recordatorios en tareas, Siri y App Intents, escribir en el calendario del iPhone (ver sección 5 del plan).

### Preguntas abiertas para el dueño

- **Urgente (12-15): el proyecto Supabase `hvwqeemtfoyvfmongwzo` no responde** (su dirección no existe en DNS; usefocus.me devuelve `auth_unavailable`). Es lo que pasa cuando Supabase pausa un proyecto. Hay que entrar a supabase.com/dashboard → proyecto Focus → «Restore project». Sin eso no hay sincronización, ni inicio de sesión, ni Hilante con IA. Después, comprobar que las migraciones 019 a 022 estén aplicadas.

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
