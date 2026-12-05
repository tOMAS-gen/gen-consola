#!/usr/bin/env bash
# gen-consola · Modo Entretenimiento (contrato 4 de docs/contratos.md)
#
#   modo/modo.sh on|off|estado|alternar [--simular]
#
# on:     guarda el estado previo en ~/.cache/gen-consola/estado.json, manda el audio
#         por defecto a la salida HDMI de la TV, aísla el cursor de la TV (la aleja del
#         monitor principal para que no sean contiguos), lanza la interfaz y el ayudante.
#         Además marca la TV como "solo de la consola": crea ~/.cache/gen-consola/activo
#         (con la salida de la TV adentro; la barra de ~/.config/quickshell lo observa para
#         no mostrar nada en la TV) y activa modo/tv-ventanas.lua en Hyprland (las ventanas
#         que no lanzó la consola se van al otro monitor).
# off:    revierte exactamente lo guardado y cierra lo que lanzó (borra el archivo activo
#         y duerme el gancho de Hyprland).
# estado: imprime JSON.
# alternar: on si está apagado, off si está encendido (lo usa modo/combo.py).
# --simular: imprime lo que haría (con "[simular]") sin tocar nada ni escribir el estado.
#
# Variables para ajustar sin tocar el código:
#   GEN_SALIDA_TV       salida de la TV (por defecto: config/preferencias.json o HDMI-A-1)
#   GEN_AUDIO_TV        texto a buscar en el nombre/descripción del sink HDMI (por defecto SAMSUNG)
#   GEN_INTERFAZ_CMD    comando de la interfaz (por defecto: qs -p <repo>/shell)
#   GEN_AYUDANTE_CMD    comando de un ayudante aparte (por defecto: vacío = no lanzarlo, porque la
#                       interfaz ya lanza el suyo con shell/puente.sh mando y lo lee ella misma)
#   GEN_TV_X, GEN_TV_Y  posición "aislada" de la TV en el layout (por defecto 10000 x 0)
#   GEN_CACHE           carpeta de estado (por defecto ~/.cache/gen-consola)
set -u

REPO="$(cd "$(dirname "$(readlink -f "$0")")/.." && pwd)"
CACHE="${GEN_CACHE:-$HOME/.cache/gen-consola}"
ESTADO="$CACHE/estado.json"
ACTIVO="$CACHE/activo"   # señal para el escritorio: existe mientras el modo está activo
SIMULAR=0
ACCION=""

for a in "$@"; do
    case "$a" in
        --simular) SIMULAR=1 ;;
        on|off|estado|alternar) ACCION="$a" ;;
        -h|--help) sed -n '2,29p' "$0"; exit 0 ;;
        *) echo "{\"error\":\"argumento desconocido: $a\"}"; exit 1 ;;
    esac
done
[ -n "$ACCION" ] || { echo '{"error":"uso: modo.sh on|off|estado|alternar [--simular]"}'; exit 1; }

command -v jq >/dev/null || { echo '{"error":"falta jq"}'; exit 1; }

# --- Configuración -------------------------------------------------------------
PREFS="$REPO/config/preferencias.json"
SALIDA_TV="${GEN_SALIDA_TV:-}"
if [ -z "$SALIDA_TV" ] && [ -f "$PREFS" ]; then
    SALIDA_TV="$(jq -r '.salida_tv // .salida // .pantalla.salida // empty' "$PREFS" 2>/dev/null)"
fi
SALIDA_TV="${SALIDA_TV:-HDMI-A-1}"
AUDIO_TV="${GEN_AUDIO_TV:-SAMSUNG}"
TV_X="${GEN_TV_X:-10000}"
TV_Y="${GEN_TV_Y:-0}"
INTERFAZ_CMD="${GEN_INTERFAZ_CMD-qs -p $REPO/shell}"
AYUDANTE_CMD="${GEN_AYUDANTE_CMD-}"

log() { echo "modo: $*" >&2; }

# Ejecuta (o muestra, con --simular) un comando.
hacer() {
    if [ "$SIMULAR" = 1 ]; then
        local x; printf '[simular]'
        for x in "$@"; do
            case "$x" in *[!A-Za-z0-9_./:@=+-]*) printf " '%s'" "$x" ;; *) printf ' %s' "$x" ;; esac
        done; printf '\n'
    else
        "$@"
    fi
}

# Señal "la TV es de la consola": archivo activo + gancho de Hyprland (modo/tv-ventanas.lua).
tv_exclusiva_on() {
    if [ "$SIMULAR" = 1 ]; then
        echo "[simular] escribiría '$SALIDA_TV' en $ACTIVO"
    else
        printf '%s\n' "$SALIDA_TV" > "$ACTIVO"
    fi
    if [ "$SIMULAR" = 1 ]; then
        echo "[simular] hyprctl eval 'GEN_CONSOLA_TV = \"$SALIDA_TV\"' + modo/tv-clasificar.lua + modo/tv-ventanas.lua"
    else
        hyprctl eval "GEN_CONSOLA_TV = \"$SALIDA_TV\"
$(cat "$REPO/modo/tv-clasificar.lua" "$REPO/modo/tv-ventanas.lua")
hl.config({ cursor = { no_warps = true } })
GEN_CONSOLA_FIJAR()" >/dev/null
    fi
}
tv_exclusiva_off() {
    # Devuelve las ventanas de Steam ocultas (special:gen-steam) y duerme los ganchos
    hacer hyprctl eval 'GEN_CONSOLA_TV = nil; if GEN_CONSOLA_APAGAR then GEN_CONSOLA_APAGAR() end'
    local nw="${2:-false}"; [ "$nw" = true ] || nw=false
    # Volver al escritorio que tenía la TV (y el foco a donde estaba)
    local ws="${1:-}"
    if [ -n "$ws" ] && [ "$ws" != null ] && [ "$ws" != 10 ]; then
        hacer hyprctl eval "local f = hl.get_active_monitor(); hl.dispatch(hl.dsp.focus({ monitor = \"$SALIDA_TV\" })); hl.dispatch(hl.dsp.focus({ workspace = $ws, on_current_monitor = true })); if f and f.name ~= \"$SALIDA_TV\" then hl.dispatch(hl.dsp.focus({ monitor = f.name })) end"
    fi
    # Recién ahora (después de los cambios de foco) vuelve el warp del cursor como estaba
    hacer hyprctl eval "hl.config({ cursor = { no_warps = $nw } })"
    if [ "$SIMULAR" = 1 ]; then echo "[simular] borraría $ACTIVO"; else rm -f "$ACTIVO"; fi
}

# --- Lectura del sistema (siempre real: leer está bien) --------------------------
monitor_tv_json() {
    # Estado actual de la salida de la TV ("all" incluye las apagadas); null si no existe.
    hyprctl monitors all -j 2>/dev/null | jq -c --arg s "$SALIDA_TV" \
        '(map(select(.name==$s)) | .[0]) // null
         | if . == null then null else
           {nombre:.name, desactivado:.disabled, espejo:.mirrorOf, ancho:.width, alto:.height,
            hz:.refreshRate, x:.x, y:.y, escala:.scale, transform:.transform} end'
}

sink_por_defecto() {
    # node.name del sink de audio por defecto ("" si no se puede leer).
    wpctl inspect @DEFAULT_AUDIO_SINK@ 2>/dev/null | sed -n 's/^[ *]*node\.name = "\(.*\)"/\1/p' | head -1
}

sinks_json() {
    pw-dump 2>/dev/null | jq -c '[.[] | select(.info.props."media.class"=="Audio/Sink")
        | {id:.id, nombre:.info.props."node.name", descripcion:(.info.props."node.description" // ""),
           apodo:(.info.props."node.nick" // "")}]'
}

sink_tv() {
    # node.name del sink HDMI de la TV: primero HDMI que mencione $AUDIO_TV, si no cualquier HDMI.
    sinks_json | jq -r --arg t "$AUDIO_TV" '
        (map(select((.nombre|test("hdmi";"i")) and ((.descripcion+" "+.apodo)|contains($t))))
         + map(select(.nombre|test("hdmi";"i")))) | .[0].nombre // empty'
}

id_de_sink() {
    sinks_json | jq -r --arg n "$1" 'map(select(.nombre==$n)) | .[0].id // empty'
}

vivo() { [ -n "${1:-}" ] && [ "$1" != null ] && kill -0 "$1" 2>/dev/null; }

# Arma la línea Lua para hyprctl eval (Hyprland 0.57+ con config en Lua).
lua_monitor() { # salida modo posicion escala
    printf 'hl.monitor({ output = "%s", mode = "%s", position = "%s", scale = "%s" })' "$1" "$2" "$3" "$4"
}

# Lanza un comando en segundo plano, separado de esta terminal; imprime su PID.
lanzar() { # nombre comando...
    local nombre="$1"; shift
    if [ "$SIMULAR" = 1 ]; then
        printf '[simular] setsid -f sh -c %q > %q 2>&1\n' "$*" "$CACHE/$nombre.log" >&2
        echo null
        return
    fi
    setsid sh -c "$*" >"$CACHE/$nombre.log" 2>&1 < /dev/null 9>&- &
    echo $!
}

# Vuelve a poner el perfil "card índice" de la tarjeta de audio de la TV si cambió
# (mover/encender la TV reconecta el HDMI). Espera hasta 3 s a que aparezca el sink.
asegurar_perfil() {
    local guardado="${1:-}" actual i
    [ -n "$guardado" ] || return 0
    [ "$SIMULAR" = 1 ] && { hacer wpctl set-profile $guardado; return 0; }
    for i in 1 2 3 4 5 6; do
        sleep 0.5
        actual="$(python3 "$REPO/modo/audio.py" perfil "$AUDIO_TV" 2>/dev/null)"
        [ "$actual" = "$guardado" ] && return 0
        [ $i = 2 ] && { log "la tarjeta cambió de perfil; vuelvo a $guardado"; wpctl set-profile $guardado; }
    done
    log "no pude volver al perfil de audio $guardado"
}

# --- estado --------------------------------------------------------------------
cmd_estado() {
    local guardado='null' activo=false pi='null' pa='null'
    if [ -f "$ESTADO" ]; then
        guardado="$(cat "$ESTADO")"
        activo=true
        pi="$(jq -r '.procesos.interfaz // "null"' "$ESTADO")"
        pa="$(jq -r '.procesos.ayudante // "null"' "$ESTADO")"
    fi
    local vi=false va=false
    vivo "$pi" && vi=true
    vivo "$pa" && va=true
    jq -n --argjson activo "$activo" --argjson g "$guardado" \
          --argjson tv "$(monitor_tv_json)" --arg audio "$(sink_por_defecto)" \
          --argjson vi "$vi" --argjson va "$va" --arg salida "$SALIDA_TV" \
          --arg interfaz "$INTERFAZ_CMD" --arg ayudante "$AYUDANTE_CMD" \
          --arg marca "$ACTIVO" --argjson hay_marca "$([ -f "$ACTIVO" ] && echo true || echo false)" \
          '{activo:$activo, salida_tv:$salida, desde:($g.desde // null),
            tv_exclusiva:{archivo:$marca, existe:$hay_marca},
            procesos:{interfaz:{pid:($g.procesos.interfaz // null), vivo:$vi},
                      ayudante:{pid:($g.procesos.ayudante // null), vivo:$va}},
            actual:{audio_por_defecto:$audio, tv:$tv},
            previo:($g.previo // null),
            comandos:{interfaz:$interfaz, ayudante:$ayudante}}'
}

# IPC por PID: una instancia de prueba u otra configuración no recibe la transición.
ipc_transicion() {
    local pid="$1"; shift
    timeout 0.5s qs ipc --pid "$pid" call transicion "$@"
}

esperar_cortina() {
    local pid="$1" fase="$2" limite=$((SECONDS + 3))
    while ((SECONDS < limite)); do
        vivo "$pid" || return 1
        if [ "$fase" = cubierta ]; then
            # QML ya puede contestar antes de que Hyprland haya presentado la capa.
            if hyprctl layers -j | jq -e --arg s "$SALIDA_TV" --argjson p "$pid" \
                'any(.[$s].levels["3"][]?; .namespace == "gen-consola" and .pid == $p and .alpha >= 1)' >/dev/null; then
                sleep 0.05
                return 0
            fi
        elif [ "$(ipc_transicion "$pid" fase 2>/dev/null)" = "$fase" ]; then
            return 0
        fi
        sleep 0.05
    done
    return 1
}

# --- on ------------------------------------------------------------------------
cmd_on() {
    if [ -f "$ESTADO" ] && [ "$SIMULAR" = 0 ]; then
        log "ya está activo (borrá $ESTADO si quedó colgado)"
        echo '{"ok":true,"aviso":"ya-activo"}'
        return 0
    fi
    [ "$SIMULAR" = 1 ] || mkdir -p "$CACHE"

    # 1. Estado previo
    local tv audio_prev audio_tv
    tv="$(monitor_tv_json)"
    audio_prev="$(sink_por_defecto)"
    audio_tv="$(sink_tv)"
    if [ "$tv" = null ] || [ -z "$tv" ]; then
        echo "{\"ok\":false,\"error\":\"no encuentro la salida $SALIDA_TV en hyprctl monitors all\"}"
        return 1
    fi
    local perfil_prev
    perfil_prev="$(python3 "$REPO/modo/audio.py" perfil "$AUDIO_TV" 2>/dev/null)"
    local previo
    local ws_prev nw_prev
    nw_prev="$(hyprctl getoption cursor:no_warps 2>/dev/null | sed -n 's/^bool: //p' | head -1)"
    ws_prev="$(hyprctl monitors -j | jq -r --arg s "$SALIDA_TV" '.[]|select(.name==$s)|.activeWorkspace.id // empty')"
    previo="$(jq -nc --argjson tv "$tv" --arg a "$audio_prev" --arg p "$perfil_prev" --arg w "$ws_prev" --arg nw "${nw_prev:-false}" \
        '{tv:$tv, audio_por_defecto:$a, audio_perfil:$p, tv_escritorio:$w, no_warps:$nw}')"
    [ "$SIMULAR" = 1 ] && echo "[simular] estado previo a guardar en $ESTADO: $previo"

    # 2. Audio: NO se cambia la salida por defecto del sistema. La consola tiene su propio
    #    sink virtual (gen_consola, ver paso 5 y modo/audio.py) que reenvía a la TV.

    # 3. Aislar el cursor: TV en una posición lejana, no contigua a ningún otro monitor.
    #    Si la TV estaba apagada o en espejo, esto mismo la enciende como pantalla aparte.
    local modo escala activar_monitor=false pid_i=null pid_a=null
    modo="$(jq -r '"\(.ancho)x\(.alto)@\(.hz*100|round/100)"' <<<"$tv")"
    escala="$(jq -r '.escala' <<<"$tv")"
    if [ "$(jq -r '.desactivado or (.espejo != "none")' <<<"$tv")" = true ]; then
        modo="preferred"; escala="auto"
        activar_monitor=true
    fi
    local monitor
    monitor="$(lua_monitor "$SALIDA_TV" "$modo" "${TV_X}x${TV_Y}" "$escala")"
    # La capa se puede mostrar antes de mover una TV que ya está extendida.
    if [ "$activar_monitor" = true ]; then hacer hyprctl eval "$monitor"; fi
    if [ "${GEN_INTERFAZ_CMD+x}" != x ] && [ -d "$REPO/shell" ]; then
        local salida_q shell_q
        printf -v salida_q '%q' "$SALIDA_TV"
        printf -v shell_q '%q' "$REPO/shell"
        pid_i="$(lanzar interfaz "exec env CONSOLA_TRANSICION=1 CONSOLA_PANTALLA=$salida_q qs -p $shell_q")"
        if [ "$SIMULAR" = 0 ] && ! esperar_cortina "$pid_i" cubierta; then
            log "la cortina no llegó a cubrir $SALIDA_TV"
        fi
    fi
    if [ "$activar_monitor" = false ]; then hacer hyprctl eval "$monitor"; fi

    # El escritorio cambia detrás de la cortina que ya está opaca.
    tv_exclusiva_on
    if [ "${GEN_INTERFAZ_CMD+x}" != x ]; then
        if [ "$SIMULAR" = 1 ]; then
            echo "[simular] IPC transicion entrar"
        elif vivo "$pid_i"; then
            ipc_transicion "$pid_i" entrar >/dev/null || log "no pude iniciar la animación de entrada"
        fi
    fi

    # 3b. Mover la TV reconecta el HDMI y WirePlumber puede pasar la tarjeta al perfil de
    #     otro monitor (la tarjeta HDMI tiene un solo perfil activo): volver al que había.
    asegurar_perfil "$perfil_prev"
    [ "$SIMULAR" = 1 ] || audio_tv="$(sink_tv)"

    # 5. Interfaz personalizada y ayudante
    if [ "${GEN_INTERFAZ_CMD+x}" = x ]; then
        [ -n "$INTERFAZ_CMD" ] && pid_i="$(lanzar interfaz "$INTERFAZ_CMD")"
    elif [ ! -d "$REPO/shell" ]; then
        log "todavía no existe $REPO/shell: no lanzo la interfaz (comando: $INTERFAZ_CMD)"
    fi
    if [ -n "$AYUDANTE_CMD" ]; then
        if [ -f "$REPO/ayudante/mando.py" ] || [ "${GEN_AYUDANTE_CMD+x}" = x ]; then
            pid_a="$(lanzar ayudante "$AYUDANTE_CMD")"
        else
            log "todavía no existe $REPO/ayudante/mando.py: no lanzo el ayudante"
        fi
    fi

    # 5b. Audio propio de la consola: sink virtual → TV, y enrutador de streams
    local pid_au=null pid_ru=null
    if [ -n "$audio_tv" ] && command -v pw-loopback >/dev/null; then
        pid_au="$(lanzar audio pw-loopback -n gen_consola \
            --capture-props="'media.class=Audio/Sink node.name=gen_consola node.description=\"Consola (TV)\"'" \
            --playback-props="'target.object=$audio_tv node.dont-reconnect=true stream.dont-remix=true'")"
        pid_ru="$(lanzar ruteo python3 "$REPO/modo/audio.py" rutear)"
    else
        log "sin sink de la TV ('$AUDIO_TV') o sin pw-loopback: la consola suena por la salida por defecto"
    fi

    # 6. Guardar
    local todo
    todo="$(jq -nc --argjson p "$previo" --argjson pi "$pid_i" --argjson pa "$pid_a" \
        --argjson pau "$pid_au" --argjson pru "$pid_ru" \
        --arg s "$SALIDA_TV" --argjson desde "$(date +%s)" \
        '{desde:$desde, salida_tv:$s, previo:$p, procesos:{interfaz:$pi, ayudante:$pa, audio:$pau, ruteo:$pru}}')"
    if [ "$SIMULAR" = 1 ]; then
        echo "[simular] escribiría $ESTADO"
    else
        printf '%s\n' "$todo" > "$ESTADO"
    fi
    echo '{"ok":true}'
}

# --- off -----------------------------------------------------------------------
cmd_off() {
    if [ ! -f "$ESTADO" ]; then
        log "no está activo (no hay $ESTADO)"
        [ -f "$ACTIVO" ] && tv_exclusiva_off   # marca colgada de un on que no terminó
        echo '{"ok":true,"aviso":"no-activo"}'
        return 0
    fi
    local g; g="$(cat "$ESTADO")"

    # 1. La interfaz se funde a la cortina y la mantiene hasta restaurar la TV.
    local pid_i cortina_lista=false
    pid_i="$(jq -r '.procesos.interfaz // empty' <<<"$g")"
    if vivo "$pid_i" && [ "${GEN_INTERFAZ_CMD+x}" != x ]; then
        if [ "$SIMULAR" = 1 ]; then
            hacer qs ipc --pid "$pid_i" call transicion salir
        elif ipc_transicion "$pid_i" salir >/dev/null 2>&1; then
            if esperar_cortina "$pid_i" cerrada; then
                cortina_lista=true
            else
                log "la cortina no confirmó el fin de la animación de salida"
            fi
        fi
    fi

    # 2. Cerrar ayudante y audio (al grupo de procesos entero: setsid lo hizo líder).
    local n pid
    for n in ayudante ruteo audio; do
        pid="$(jq -r ".procesos.$n // empty" <<<"$g")"
        if vivo "$pid"; then
            hacer kill -TERM -- "-$pid"
        fi
    done

    # 3. La TV vuelve a ser del escritorio
    local ws_prev
    ws_prev="$(jq -r '.previo.tv_escritorio // empty' <<<"$g")"
    tv_exclusiva_off "$ws_prev" "$(jq -r '.previo.no_warps // "false"' <<<"$g")"

    # 4. Monitor de la TV: volver a lo que había
    local tv s
    tv="$(jq -c '.previo.tv' <<<"$g")"
    s="$(jq -r '.nombre' <<<"$tv")"
    if [ "$(jq -r '.desactivado' <<<"$tv")" = true ]; then
        hacer hyprctl eval "hl.monitor({ output = \"$s\", disabled = true })"
    elif [ "$(jq -r '.espejo' <<<"$tv")" != none ]; then
        # El espejo lo arma la config (Super + P): recargarla lo deja igual que antes.
        hacer hyprctl reload
    else
        hacer hyprctl eval "$(lua_monitor "$s" \
            "$(jq -r '"\(.ancho)x\(.alto)@\(.hz*100|round/100)"' <<<"$tv")" \
            "$(jq -r '"\(.x)x\(.y)"' <<<"$tv")" "$(jq -r '.escala' <<<"$tv")")"
        # Con la TV extendida, el slide del escritorio anterior se completa detrás del negro.
        if [ "$cortina_lista" = true ] && [ -n "$ws_prev" ] && [ "$ws_prev" != null ] && [ "$ws_prev" != 10 ]; then
            local duracion
            duracion="$(hyprctl animations -j | jq -r '
                [.[0][] | select(.overridden and
                    (.name | IN("global", "workspaces", "workspacesIn", "workspacesOut")))]
                | INDEX(.name) as $a
                | [$a.workspacesIn // $a.workspaces // $a.global, $a.workspacesOut // $a.workspaces // $a.global]
                | map(select(.enabled) | .speed / 10) | (max // 0) + 0.05')"
            sleep "${duracion:-0.25}"
        fi
    fi
    if vivo "$pid_i"; then hacer kill -TERM -- "-$pid_i"; fi

    # 5. Audio: perfil de la tarjeta y sink por defecto como estaban (buscado por nombre: los id de PipeWire cambian)
    local a_prev id_prev
    asegurar_perfil "$(jq -r '.previo.audio_perfil // empty' <<<"$g")"
    a_prev="$(jq -r '.previo.audio_por_defecto // empty' <<<"$g")"
    if [ -n "$a_prev" ] && [ "$a_prev" != "$(sink_por_defecto)" ]; then
        id_prev="$(id_de_sink "$a_prev")"
        if [ -n "$id_prev" ]; then hacer wpctl set-default "$id_prev"
        else log "el sink previo $a_prev ya no existe; el audio queda como está"; fi
    fi

    if [ "$SIMULAR" = 1 ]; then echo "[simular] borraría $ESTADO"; else rm -f "$ESTADO" "$CACHE/pantalla"; fi
    echo '{"ok":true}'
}

# Las transiciones dejan estado visible durante varios cuadros. Serializar on/off evita
# que dos atajos compitan por la misma cortina o guarden un estado previo a medio restaurar.
if [ "$SIMULAR" = 0 ] && [ "$ACCION" != estado ]; then
    mkdir -p "$CACHE" && exec 9>"$CACHE/modo.lock" && flock 9 || {
        echo '{"ok":false,"error":"no pude bloquear la transición del modo"}'
        exit 1
    }
fi

case "$ACCION" in
    estado) cmd_estado ;;
    on) cmd_on ;;
    off) cmd_off ;;
    alternar) if [ -f "$ESTADO" ]; then cmd_off; else cmd_on; fi ;;
esac
