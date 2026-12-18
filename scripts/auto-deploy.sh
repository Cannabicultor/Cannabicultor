#!/bin/bash
# Despliegue automatico: si hay commits nuevos en origin/main, los trae y lanza el
# despliegue de cPanel (.cpanel.yml -> deploy.sh). Si no hay cambios, no hace nada.
# Pensado para un cron de cPanel, sin claves ni tokens fuera del servidor.
#
#   Cron sugerido (cada 5 minutos):
#   */5 * * * * /bin/bash $HOME/repositories/Cannabicultor/scripts/auto-deploy.sh >> $HOME/auto-deploy.log 2>&1
#   (ajusta la ruta a la que muestra cPanel > Git Version Control > Repository Path)
set -uo pipefail
export PATH="/usr/local/bin:/usr/bin:/bin:/usr/local/cpanel/bin:${PATH:-}"

REPO="$(cd "$(dirname "$0")/.." && pwd)"
BRANCH="${DEPLOY_BRANCH:-main}"
LOCK="$HOME/.auto-deploy.lock"
ts() { date -u +%FT%TZ; }

# Evita dos ejecuciones a la vez.
if ! mkdir "$LOCK" 2>/dev/null; then
  # Bloqueo huerfano de mas de 30 min: se limpia.
  if [ -n "$(find "$LOCK" -maxdepth 0 -mmin +30 2>/dev/null)" ]; then rmdir "$LOCK" 2>/dev/null; fi
  exit 0
fi
trap 'rmdir "$LOCK" 2>/dev/null' EXIT

cd "$REPO" || { echo "$(ts) · ERROR: no existe $REPO" >&2; exit 1; }

if ! git fetch -q origin "$BRANCH"; then
  echo "$(ts) · ERROR: git fetch ha fallado" >&2; exit 1
fi
LOCAL="$(git rev-parse HEAD)"
REMOTE="$(git rev-parse "origin/$BRANCH")"
[ "$LOCAL" = "$REMOTE" ] && exit 0

# Solo avance rapido: si el servidor tiene cambios propios, no se pisa nada y se avisa.
if ! git merge -q --ff-only "origin/$BRANCH"; then
  echo "$(ts) · ERROR: no se puede avanzar a $REMOTE (cambios locales en el servidor). Despliega a mano." >&2
  exit 1
fi

UAPI="$(command -v uapi || true)"
if [ -z "$UAPI" ]; then
  echo "$(ts) · ERROR: no se encontro uapi" >&2; exit 1
fi
if "$UAPI" VersionControlDeployment create repository_root="$REPO" >/dev/null; then
  echo "$(ts) · desplegado ${REMOTE:0:8}"
else
  echo "$(ts) · ERROR: uapi no pudo lanzar el despliegue de ${REMOTE:0:8}" >&2; exit 1
fi
