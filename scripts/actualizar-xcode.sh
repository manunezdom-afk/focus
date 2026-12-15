#!/usr/bin/env bash
# Deja ESTA carpeta al día con `main` y abre en Xcode el proyecto de ESTA carpeta.
#
# Por qué existe: Xcode compila lo que hay en el disco del Mac, no lo que hay en
# GitHub. Si la carpeta no bajó `main` (o está en otra rama, o `git pull` falló
# por cambios sin guardar), el botón ▶ vuelve a instalar la versión vieja aunque
# `main` ya tenga los cambios.
#
# Uso (desde la raíz del repo):
#   npm run native:ios:update      baja main, comprueba y abre Xcode
#   npm run native:ios:check       lo mismo y además compila para avisar si no compila
#
# No borra nada: no usa reset --hard ni force. Los cambios sin commit se guardan
# y se vuelven a poner solos (autostash). Si algo choca, deja todo como estaba.

set -u

COMPILAR=0
ABRIR=1
for arg in "$@"; do
  case "$arg" in
    --compilar) COMPILAR=1 ;;
    --no-abrir) ABRIR=0 ;;
    *) echo "Opción desconocida: $arg"; exit 2 ;;
  esac
done

cd "$(dirname "$0")/.." || exit 1
RAIZ="$(pwd)"
PBXPROJ="ios-native/Focus.xcodeproj/project.pbxproj"

linea() { printf '%s\n' "------------------------------------------------------------"; }
fallo() {
  linea
  echo "NO SE ACTUALIZÓ. $1"
  echo "Tu carpeta quedó como estaba. Copia todo este texto y pégaselo a Claude o a Codex."
  linea
  exit 1
}
build_local() { grep -m1 'CURRENT_PROJECT_VERSION' "$PBXPROJ" 2>/dev/null | tr -dc '0-9'; }

linea
echo "Carpeta: $RAIZ"

git rev-parse --is-inside-work-tree >/dev/null 2>&1 || fallo "Esta carpeta no es el repositorio de Focus."
[ -f "$PBXPROJ" ] || fallo "No encuentro $PBXPROJ en esta carpeta."

GITDIR="$(git rev-parse --git-dir)"
if [ -d "$GITDIR/rebase-merge" ] || [ -d "$GITDIR/rebase-apply" ] || [ -f "$GITDIR/MERGE_HEAD" ]; then
  git status --short
  fallo "Hay un rebase o una mezcla a medias en esta carpeta."
fi

RAMA="$(git branch --show-current)"
ANTES="$(git rev-parse --short HEAD)"
echo "Rama: ${RAMA:-(ninguna)} · commit $ANTES · build $(build_local)"

echo "Bajando main de GitHub..."
git fetch -q origin main || fallo "No pude conectar con GitHub (revisa la conexión a internet)."

OTRAS="$(git worktree list 2>/dev/null | tail -n +2)"
if [ -n "$OTRAS" ]; then
  echo "Hay otras copias de Focus en este Mac (Xcode debe abrir la de ESTA carpeta, no estas):"
  echo "$OTRAS" | sed 's/^/  /'
fi

if [ "$RAMA" != "main" ]; then
  PROPIOS="$(git rev-list --count origin/main..HEAD)"
  echo "AVISO: la carpeta estaba en la rama «${RAMA:-ninguna}», no en main."
  if git checkout -q main 2>/dev/null; then
    echo "       Cambié a main."
    [ "$PROPIOS" != "0" ] && echo "       «$RAMA» tiene $PROPIOS commit(s) que no están en main. Siguen guardados en esa rama."
  elif [ -n "$RAMA" ] && [ "$PROPIOS" = "0" ]; then
    # main está ocupada por otra copia (git no deja la misma rama en dos carpetas)
    # o hay cambios sin guardar que impiden el cambio. Como esta rama no tiene
    # commits propios, se puede adelantar hasta main sin perder nada.
    echo "       No pude cambiar a main (suele estar abierta en otra copia). Adelanto «$RAMA» hasta main."
  else
    git checkout main 2>&1 | head -5
    fallo "No pude cambiar a main y «${RAMA:-esta copia}» tiene $PROPIOS commit(s) propios que no están en main."
  fi
fi

if ! git pull -q --no-stat --rebase --autostash origin main; then
  CHOCAN="$(git diff --name-only --diff-filter=U)"
  if [ -d "$GITDIR/rebase-merge" ] || [ -d "$GITDIR/rebase-apply" ]; then
    git rebase --abort
  fi
  [ -n "$CHOCAN" ] && { echo "Archivos que chocan:"; echo "$CHOCAN"; }
  fallo "Los cambios de esta carpeta chocan con los de main."
fi

CHOCAN="$(git diff --name-only --diff-filter=U)"
if [ -n "$CHOCAN" ]; then
  echo "Archivos que chocan:"; echo "$CHOCAN"
  linea
  echo "main SÍ se bajó, pero tus cambios sin guardar chocan con él en los archivos de arriba."
  echo "Tus cambios siguen a salvo en «git stash list». Copia este texto y pégaselo a Claude o a Codex."
  linea
  exit 1
fi

FALTAN="$(git rev-list --count HEAD..origin/main)"
[ "$FALTAN" = "0" ] || fallo "Aún faltan $FALTAN commit(s) de main."

SIN_SUBIR="$(git rev-list --count origin/main..HEAD)"
SIN_COMMIT="$(git status --porcelain | wc -l | tr -d ' ')"
BUILD="$(build_local)"

linea
echo "AL DÍA CON MAIN."
if [ "$ANTES" = "$(git rev-parse --short HEAD)" ]; then
  echo "  Ya estaba al día: no había nada nuevo que bajar."
else
  echo "  Bajado: $ANTES → $(git rev-parse --short HEAD)"
fi
echo "  Último cambio: $(git log -1 --format='%s (%cd)' --date=format:'%d-%m %H:%M')"
echo "  Build: $BUILD   ← en la app: Ajustes → Acerca de Focus debe decir «build $BUILD»"
[ "$SIN_SUBIR" != "0" ] && echo "  Nota: hay $SIN_SUBIR commit(s) de esta carpeta sin subir a main."
[ "$SIN_COMMIT" != "0" ] && echo "  Nota: hay $SIN_COMMIT archivo(s) con cambios sin commit (se conservaron)."
linea

RESULTADO=0
if [ "$COMPILAR" = "1" ]; then
  if command -v xcodebuild >/dev/null 2>&1; then
    DERIVED="ios-native/build/check"
    LOG="$DERIVED/ultimo-build.log"
    mkdir -p "$DERIVED"
    echo "Compilando para comprobar (tarda unos minutos)..."
    if xcodebuild -project ios-native/Focus.xcodeproj -scheme Focus -configuration Debug \
         -destination 'generic/platform=iOS Simulator' -derivedDataPath "$DERIVED" \
         CODE_SIGNING_ALLOWED=NO build >"$LOG" 2>&1; then
      echo "COMPILA BIEN. Ya puedes darle a ▶ en Xcode."
    else
      RESULTADO=1
      echo "NO COMPILA. Por eso Xcode no instala la versión nueva. Errores:"
      grep -E '(error:|BUILD FAILED)' "$LOG" | sort -u | head -40
      echo "Registro completo: $RAIZ/$LOG"
      echo "Copia estos errores y pégaselos a Claude o a Codex."
    fi
    linea
  else
    echo "No encuentro xcodebuild: salto la compilación de prueba."
  fi
fi

if [ "$ABRIR" = "1" ] && [ "$(uname)" = "Darwin" ]; then
  open ios-native/Focus.xcodeproj
  echo "Xcode abierto en: $RAIZ/ios-native/Focus.xcodeproj"
  echo "Si tenías otra ventana de Focus abierta en Xcode desde otra carpeta, ciérrala."
  echo "Luego: Product → Clean Build Folder (⇧⌘K) y ▶."
fi

exit $RESULTADO
