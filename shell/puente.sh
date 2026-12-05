#!/usr/bin/env bash
# Punto único de acceso de la interfaz al resto del proyecto (ver docs/contratos.md).
# La interfaz NUNCA llama a backend/ ni a ayudante/ directamente: siempre pasa por acá.
#
#   puente.sh datos <comando> [args]     → backend/datos.py   (contrato 2)
#   puente.sh accion <comando> [args]    → backend/accion.py  (contrato 3)
#   puente.sh mando                      → ayudante/mando.py  (contrato 1)
#   puente.sh puntero                    → ayudante/puntero.py (mando → ventanas ajenas en la TV,
#                                          y cuántas ventanas hay en la TV)
#   puente.sh sistema <comando> [args]   → backend/sistema.py (red, idioma, Android, energía…)
#
# Si la parte real todavía no existe, o si CONSOLA_SIMULADO=1, responde con shell/simulado/*.json
# (datos), {"ok":true,"simulado":true} (acciones) o no emite nada (mando: queda el teclado).
# Con CONSOLA_PRUEBA=1 las acciones reales se llaman con --simular.
set -u
SHELL_DIR="$(cd "$(dirname "$0")" && pwd)"
REPO="${CONSOLA_REPO:-$(dirname "$SHELL_DIR")}"
SIM="$SHELL_DIR/simulado"
tipo="${1:-}"; shift || true

simulado() { [ "${CONSOLA_SIMULADO:-0}" = "1" ] || [ ! -f "$1" ]; }

case "$tipo" in
  datos)
    if simulado "$REPO/backend/datos.py"; then
      cmd="${1:-}"
      if [ -f "$SIM/$cmd.json" ]; then cat "$SIM/$cmd.json"
      else echo "{\"error\":\"sin datos simulados para '$cmd'\"}"; exit 1; fi
    else
      exec python3 "$REPO/backend/datos.py" "$@"
    fi ;;
  accion)
    if simulado "$REPO/backend/accion.py"; then
      echo "{\"ok\":true,\"simulado\":true,\"accion\":\"$*\"}"
    elif [ "${CONSOLA_PRUEBA:-0}" = "1" ]; then
      exec python3 "$REPO/backend/accion.py" "$@" --simular
    else
      exec python3 "$REPO/backend/accion.py" "$@"
    fi ;;
  sistema)
    # Lecturas y acciones de la sección Sistema; en pruebas siempre con --simular (las lecturas lo ignoran).
    if simulado "$REPO/backend/sistema.py"; then
      cmd="${1:-}"
      if [ -f "$SIM/sistema-$cmd.json" ]; then cat "$SIM/sistema-$cmd.json"
      else echo "{\"ok\":true,\"simulado\":true,\"accion\":\"$cmd\"}"; fi
    elif [ "${CONSOLA_PRUEBA:-0}" = "1" ]; then
      exec python3 "$REPO/backend/sistema.py" "$@" --simular
    else
      exec python3 "$REPO/backend/sistema.py" "$@"
    fi ;;
  mando)
    # Corre mientras viva la interfaz ($PPID): si Quickshell muere, no quedan procesos huérfanos.
    if simulado "$REPO/ayudante/mando.py"; then
      echo '{"ev":"disconnected"}'
      while kill -0 "$PPID" 2>/dev/null; do sleep 3; done
    else
      python3 -u "$REPO/ayudante/mando.py" "$@" & hijo=$!
      trap 'kill $hijo 2>/dev/null' EXIT TERM INT
      while kill -0 "$PPID" 2>/dev/null && kill -0 "$hijo" 2>/dev/null; do sleep 2; done
      kill "$hijo" 2>/dev/null; wait "$hijo" 2>/dev/null
    fi ;;
  puntero)
    # Igual que el mando: vive mientras viva la interfaz. En pruebas/simulado no se lanza
    # (manda teclas y clics a XWayland).
    if simulado "$REPO/ayudante/puntero.py" || [ "${CONSOLA_PRUEBA:-0}" = "1" ]; then
      while kill -0 "$PPID" 2>/dev/null; do sleep 3; done
    else
      python3 -u "$REPO/ayudante/puntero.py" "$@" & hijo=$!
      trap 'kill $hijo 2>/dev/null' EXIT TERM INT
      while kill -0 "$PPID" 2>/dev/null && kill -0 "$hijo" 2>/dev/null; do sleep 2; done
      kill "$hijo" 2>/dev/null; wait "$hijo" 2>/dev/null
    fi ;;
  *) echo "uso: puente.sh datos|accion|sistema|mando|puntero …" >&2; exit 2 ;;
esac
