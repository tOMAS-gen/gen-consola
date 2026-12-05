# modo/ · activar y desactivar el Modo Entretenimiento

Implementa el **contrato 4** de `docs/contratos.md`.

| Archivo | Qué hace |
|---|---|
| `modo.sh` | `on` / `off` / `estado` / `alternar`, todos con `--simular` |
| `combo.py` | escucha el mando: **Home + Start** 1 s entra al modo, o sale si la consola está en Inicio |
| `audio.py` | sink propio de la consola: busca el de la TV, perfil de la tarjeta, `rutear` streams |
| `prueba_combo.py` | pruebas del detector de la combinación (`python3 modo/prueba_combo.py`) |

Requisitos (ya instalados en la PC): `bash`, `jq`, `hyprctl` (Hyprland 0.57+, config en Lua), `wpctl` + `pw-dump` (PipeWire/WirePlumber), `qs` (Quickshell), `setsid`, Python 3 (solo librería estándar). **No** hace falta `pactl` (no está instalado).

## modo.sh

```sh
modo/modo.sh estado              # JSON: activo, pids, audio y TV actuales, estado previo guardado
modo/modo.sh on  [--simular]
modo/modo.sh off [--simular]
modo/modo.sh alternar [--simular]   # on si está apagado, off si está prendido
```

Todas las salidas por stdout son JSON (`{"ok":true}`, `{"ok":true,"aviso":"ya-activo"}`, `{"error":"..."}`…). Los mensajes para humanos van a stderr. Con `--simular` las acciones se imprimen como `[simular] <comando>` y **no se escribe** el estado.

### on
1. **Guarda el estado previo** en `~/.cache/gen-consola/estado.json`: la salida de la TV tal como estaba (apagada, espejo, modo, posición, escala) y el `node.name` del sink de audio por defecto.
2. **Audio**: busca con `pw-dump` el sink HDMI cuya descripción/apodo contenga `SAMSUNG` (o, si no, cualquier HDMI) y lo pone por defecto con `wpctl set-default <id>`. Si ya era el de defecto, no hace nada.
3. **Aísla el cursor** de la TV (ver abajo).
4. **Lanza la interfaz** (`qs -p <repo>/shell`) con `setsid` en su propio grupo de procesos y guarda su PID. La interfaz lanza y lee su propio ayudante del mando (`shell/puente.sh mando`); `modo.sh` solo lanza otro si se pide con `GEN_AYUDANTE_CMD`. Si `shell/` o `ayudante/mando.py` todavía no existen, avisa y sigue. Los registros quedan en `~/.cache/gen-consola/{interfaz,ayudante}.log`.

### off
Cierra la interfaz y el ayudante (`kill -TERM` al grupo de procesos entero), vuelve a poner por defecto el sink guardado (lo busca por **nombre**, porque los id de PipeWire cambian) y deja la TV exactamente como estaba:
- estaba extendida → `hyprctl eval 'hl.monitor({... position = "1920x0" ...})'` con el modo/posición/escala guardados;
- estaba apagada → `hl.monitor({ output = "HDMI-A-1", disabled = true })`;
- estaba en espejo → `hyprctl reload` (el espejo lo arma la config de Super + P desde `~/.config/hypr/pantallas-modo`, que este script no toca).

Después borra `estado.json`. La existencia de ese archivo es lo que define "modo activo".

### TV fija en el escritorio 10, cursor y juegos
- `on` pone la TV en el **escritorio 10** (el de juegos de `hyprland.lua`, regla `juegos-escritorio`: los juegos abren ahí a pantalla completa) y `tv-ventanas.lua` la devuelve al 10 si algo la cambia (Super + número, Super + 0). `off` vuelve al escritorio que tenía la TV.
- Mientras dura el modo, `cursor.no_warps = true`: cuando un juego abre en la TV y toma el foco (lo necesita para leer el mando), el cursor del escritorio no salta a la TV. `off` restaura el valor previo.
- Con algo abierto en la TV la interfaz oculta su capa principal (`visible: false`): sobre el juego no queda ninguna capa de gen-consola salvo el menú Home o el indicador de volumen mientras se usan (verificado con `hyprctl layers` y un juego real).
- Ventanas de Steam, lanzadores y Android: ver «Qué ventana va a dónde» más abajo.

### Audio propio de la consola
`on` **no cambia la salida por defecto**. Crea con `pw-loopback` un sink `gen_consola` («Consola (TV)») que reenvía a la salida HDMI de la Samsung, y lanza `python3 modo/audio.py rutear`, que cada segundo manda a ese sink (`pw-metadata <id> target.object gen_consola`) los streams de procesos con `GEN_CONSOLA=1` (todo lo que lanza `backend/accion.py`: mpv, apps) y de juegos de Steam (`SteamAppId`/`SteamGameId` en el entorno). El volumen de la consola (LT/RT, menú Home, Sistema → Sonido) es el de `gen_consola` (`backend/datos.py sink_tv` lo prefiere); el del escritorio no se toca. `off` cierra ambos.

La tarjeta HDMI de la GPU tiene **un solo perfil activo** (Samsung o ViewSonic). Mover la TV la reconecta y WirePlumber a veces pasa al perfil del ViewSonic (el sink de la Samsung desaparece): `on` y `off` guardan y vuelven a poner el perfil (`wpctl set-profile`).

Límite: el audio de Waydroid sale de su propio proceso (no lanzado por la consola) y va por la salida por defecto.

### Variables de ajuste
| Variable | Por defecto |
|---|---|
| `GEN_SALIDA_TV` | `config/preferencias.json` (`salida_tv`) o `HDMI-A-1` |
| `GEN_AUDIO_TV` | `SAMSUNG` (texto a buscar en el sink HDMI) |
| `GEN_INTERFAZ_CMD` | `qs -p <repo>/shell` |
| `GEN_AYUDANTE_CMD` | vacío = no lanzarlo (la interfaz ya tiene el suyo) |
| `GEN_TV_X`, `GEN_TV_Y` | `10000`, `0` (posición "aislada") |
| `GEN_CACHE` | `~/.cache/gen-consola` |

## Aislar el cursor de la TV: la forma elegida

**Elegida: mover la TV a una posición del layout que no toque a ningún otro monitor** (`position = "10000x0"`), en caliente con `hyprctl eval 'hl.monitor({...})'` (en Hyprland 0.57 con config Lua, `hyprctl keyword monitor` ya no es el camino; `eval` ejecuta Lua en la config viva).

Hyprland solo deja pasar el puntero de un monitor a otro cuando sus bordes se tocan; con un hueco en el medio, el mouse del escritorio queda encerrado en DP-1 y la TV queda solo para el mando. No hace falta plugin ni recompilar nada, y se revierte con otra línea igual.

Alternativas descartadas:
- **Plugin** (p. ej. bloquear el cursor por monitor): no hay uno mantenido para 0.57 con API Lua y obliga a compilar con `hyprpm` en cada actualización.
- **Esconder el cursor** (`cursor.inactive_timeout`, `cursor.invisible`): oculta pero no impide que el mouse "se vaya" a la TV y le robe el foco.
- **Desactivar el mouse** mientras dura el modo: deja inutilizable el escritorio principal mientras se juega.

Límites conocidos:
- Si algo **mueve el foco** a la TV (Super + Tab, Super + número con un escritorio de la TV, `cursor.warp_on_monitor_change`, o abrir una ventana ahí), el cursor salta a la TV y queda encerrado **ahí** hasta que el foco vuelva a DP-1 (Super + número de un escritorio de DP-1).
- Un `hyprctl reload` (Super + Shift + R, o cambiar el modo con Super + P) vuelve a poner la TV en `1920x0` mientras el modo sigue activo. `modo.sh off` igual la deja bien.
- Si al hacer `on` la TV estaba apagada o en espejo, se la prende como pantalla aparte en `preferred` / escala `auto`.
- La interfaz (`qs`) tiene que abrir su ventana/capa en la salida `HDMI-A-1` y pedir el foco del teclado ella misma; eso es de `shell/`.

## combo.py: Home + Start (1 s)

Con el modo apagado ejecuta `modo.sh on`. Con el modo activo ejecuta `modo.sh off` solo si `~/.cache/gen-consola/pantalla` dice `inicio` (o no existe: la interfaz se cayó); si no, la ignora. Home solo lo maneja la interfaz (menú al soltar).

```sh
python3 modo/combo.py                        # lanza ayudante/mando.py y lo escucha (lo relanza si se cae)
python3 modo/combo.py --stdin --simular < eventos.jsonl   # prueba sin mando
python3 ayudante/mando.py | python3 modo/combo.py --stdin --reenviar | <otro consumidor>
```

Dispara `modo.sh alternar` una vez por pulsación: hay que soltar algún botón de la combinación para que vuelva a disparar, y hay 2 s de espera mínima entre disparos. `connected`/`disconnected` limpian los botones apretados. `--seco` solo avisa por stderr; `--simular` le pasa `--simular` a `modo.sh`.

Tiene que estar corriendo **siempre** (también con el modo apagado, para poder prenderlo), así que va en el arranque de Hyprland (abajo). Eso implica que hay dos lectores del mando a la vez cuando el modo está activo (el de combo y el que lanza `modo.sh on`): con evdev es normal **siempre que `mando.py` no haga `EVIOCGRAB`**. Si lo hiciera, la alternativa es lanzar la interfaz con `GEN_AYUDANTE_CMD=""` y que la interfaz consuma la salida reenviada por `combo.py --reenviar`.

### Pruebas hechas (todas sin tocar el sistema)
- `python3 modo/prueba_combo.py` → 7 pruebas OK (orden de botones, falta uno, repeat, soltar y volver, espera, desconexión, eventos raros).
- Tubería simulada: eventos JSON → `combo.py --stdin --simular --reenviar` → dispara `modo.sh alternar --simular`, reenvía las 8 líneas e ignora una línea que no es JSON.
- `modo.sh estado`, `on --simular`, y `off --simular` con estados guardados de prueba (`GEN_CACHE` apuntando a una carpeta temporal) para los tres casos: TV extendida, apagada y en espejo; sink previo existente y ya inexistente.

## Agregarlo a `~/.config/hypr/hyprland.lua` (NO aplicado)

Ajustá `GEN` a donde esté el repo. Va **después** de `local mod = "SUPER"`:

```lua
------------------------------------------------------------------
-- gen-consola: Modo Entretenimiento en la TV
------------------------------------------------------------------
local GEN = "/ruta/al/repo/gen-consola"

-- Escucha el mando siempre: Home + Start (1 s) entra/sale del modo
hl.on("hyprland.start", function()
    hl.exec_cmd("python3 " .. GEN .. "/modo/combo.py")
end)

-- Desde el teclado: Super + F12 alterna el modo
hl.bind(mod .. " + F12", hl.dsp.exec_cmd(GEN .. "/modo/modo.sh alternar"))
```

Opcional, para que la TV quede aislada aunque se recargue la config mientras el modo está activo, en la sección de monitores (después del `if modoPantallas ...`):

```lua
if io.open(os.getenv("HOME") .. "/.cache/gen-consola/estado.json", "r") then
    hl.monitor({ output = "HDMI-A-1", mode = "2560x1440@59.95", position = "10000x0", scale = 1.333333 })
end
```

## Instalar Waydroid en Fedora (para las apps Android)

No está instalado. Requiere `sudo`, así que no se hizo:

```sh
sudo dnf install waydroid                 # está en los repos oficiales de Fedora
sudo systemctl enable --now waydroid-container
sudo waydroid init                        # imagen LineageOS sin Google
# o con Google Play:  sudo waydroid init -s GAPPS -f
waydroid session start &                  # como usuario, dentro de Hyprland
waydroid show-full-ui                     # o: waydroid app launch <paquete>
```

Notas:
- El kernel de Fedora (`7.3.6-300.fc45`) trae binder en Rust (`CONFIG_ANDROID_BINDER_IPC_RUST=y`, dispositivos `binder,hwbinder,vndbinder`); Waydroid monta `binderfs` solo al arrancar el contenedor. No hace falta módulo externo.
- GPU AMD: funciona con Mesa sin configuración extra.
- Ventanas sueltas por app en vez de una pantalla completa: `waydroid prop set persist.waydroid.multi_windows true` y reiniciar la sesión.
- Para Google Play hay que registrar el Android ID en <https://www.google.com/android/uncertified> (`sudo waydroid shell -- sh -c "sqlite3 /data/data/*/*/gservices.db 'select * from main where name = \"android_id\";'"`).
- Mientras Waydroid no esté, `backend/datos.py apps` agrega `{"aviso":"waydroid-no-instalado"}` (contrato 2).

## La TV es solo de la consola

Mientras el modo está activo:

- `~/.cache/gen-consola/activo` existe (adentro, la salida de la TV). La barra de `~/.config/quickshell`
  lo observa (`Estado.salidaTv`, `Estado.pantallas`, `Estado.pantallaFoco`): sin barra ni Capa en la TV,
  y notificaciones, emergentes, OSD, búsqueda, atajos, Proyectar y menús siempre en otra pantalla.
- `modo/tv-clasificar.lua` + `modo/tv-ventanas.lua` se cargan con `hyprctl eval` (sin tocar
  `hyprland.lua`). Cada ventana que abre durante el modo va a su lugar (abajo). `off` llama a
  `GEN_CONSOLA_APAGAR()`: devuelve las ventanas de Steam ocultas y duerme los ganchos; desaparecen
  del todo con el próximo `hyprctl reload`. Volver a cargar los archivos no duplica ganchos (se
  guardan en `GEN_CONSOLA_SUBS` y se reemplazan).

### Qué ventana va a dónde

`GEN_CONSOLA_CLASIFICAR` (en `tv-clasificar.lua`, funciones puras) mira la clase, el título y el entorno
del proceso (`/proc/<pid>/environ`: `GEN_CONSOLA=1` = la lanzó la consola; `SteamGameId`/`SteamAppId` =
es parte de un juego de Steam, aunque sea el lanzador de Rockstar bajo Proton):

| Ventana | Destino |
|---|---|
| Juego (`steam_app_*`, `cs2`, `gamescope`, o con `SteamGameId`) | TV, escritorio 10, pantalla completa, foco |
| Waydroid (`waydroid.*` y la interfaz completa `Waydroid`) | TV, escritorio 10, pantalla completa, foco |
| Steam «Big Picture» (título) | TV, escritorio 10, pantalla completa, foco |
| Steam «Iniciando…», shaders de Vulkan, «… de todos modos», «Steam - Error», opciones de lanzamiento, Cloud | TV, flotante, centrada, foco, etiqueta `gen-mando` |
| Lanzador o anticheat del juego (título: Launcher, Rockstar, EA, Ubisoft, Battle.net, EasyAntiCheat, BattlEye, Setup…; o ventana flotante del juego) | igual que la anterior |
| Steam flotante con título «Steam», vacío o desconocido (los diálogos de Steam flotan; así salió el de shaders de REANIMAL, que no se reconocía) | TV, como «Iniciando…» |
| Steam: principal («Steam»), «Lista de amigos», chats (no flotantes) | `special:gen-steam` (oculto), sin foco; vuelven a su escritorio con `off` |
| Ventana sin clase al mapear (XWayland la pone después) | se reconoce por el proceso (`/proc/<pid>/comm` = `steam`/`steamwebhelper`) y se vuelve a mirar a los 0,5 s y 1,5 s |
| Steam sin título conocido en los 2 min después de que la consola lanzó algo (`GEN_CONSOLA_LANZANDO`, lo pone `backend/accion.py`) | TV, como «Iniciando…» |
| Lanzada por la consola (`GEN_CONSOLA=1`: mpv, apps web, apps de escritorio) | queda donde la abrió `accion.py` (la TV) |
| Cualquier otra que abra en la TV | al escritorio activo del otro monitor, sin foco |

Si Steam logra activar una ventana oculta (Hyprland abriría `special:gen-steam` en el ViewSonic), se
reclasifica (un diálogo va a la TV) y el escritorio especial se cierra.

**Registro**: cada ventana que abre, cambia de título o de clase durante el modo queda en
`~/.cache/gen-consola/ventanas.log` (clase, clase inicial, título, flotante, proceso, destino); se
recorta solo a 512 KB. Sirve para agregar títulos nuevos de Steam o de lanzadores.

Steam abre ventanas sin título y se lo pone después: con los eventos `window.title` y `window.class` se vuelve a
clasificar (solo cambios que tienen sentido: oculta → TV, «Iniciando…» → oculta si pasa a «Steam»,
juego → lanzador). Una regla dinámica `gen-consola-steam` (`suppress_event = activate`) evita que
Steam se robe el foco mientras dura el modo. Los títulos salen de
`~/.local/share/Steam/steamui/localization/steamui_latam-json.js` (Steam en español latino).

Pruebas: `python3 modo/prueba_ventanas.py` (usa el Lua de Hyprland con `hyprctl eval` en un entorno
aislado; no despacha nada).

### El mando en ventanas que no son de la consola (`ayudante/puntero.py`)

Lo lanza la interfaz (`shell/puente.sh puntero`). Se activa solo cuando la ventana con foco en la TV tiene
la etiqueta `gen-mando` y la consola está detrás; **Home + Y** lo prende o apaga a mano en cualquier
ventana de la TV. **Y** cambia entre las dos formas (la interfaz lo muestra abajo al centro,
`shell/componentes/PunteroMando.qml`):

| | Teclas (por defecto) | Cursor |
|---|---|---|
| Cruceta / stick izq. | arriba/abajo = Shift+Tab / Tab, izq/der = flechas | flechas (el stick izq. mueve el cursor) |
| Stick derecho | — | mueve un mini cursor dentro de la ventana |
| A | Enter | clic |
| X | Espacio | clic derecho |
| B | Escape | Escape |
| LB / RB | Shift+Tab / Tab | Shift+Tab / Tab |

**Por qué XTest y no uinput ni `movecursor`**: Hyprland tiene un solo cursor; un mouse virtual por
uinput (`/dev/uinput` es escribible por ACL, no hacía falta root) o `hl.dsp.cursor.move` mueven ese
cursor, el del mouse de Tomi. En cambio Xwayland corre sin `-enable-ei-portal`, así que los eventos de
XTest (libXtst por ctypes) quedan adentro de X: los reciben las ventanas X (Steam, Proton/Wine, los
lanzadores) y el cursor de Hyprland no se mueve (verificado: `hyprctl cursorpos` no cambia). El cursor
de X no se dibuja (rootless), por eso la interfaz dibuja el mini cursor. Límite: ventanas Wayland
nativas no reciben nada (la píldora lo avisa). Si la ventana no tiene el foco, el ayudante se lo da
antes de mandar una tecla (con `cursor.no_warps` el cursor no salta).

### La consola sigue lo que abrió

El mismo ayudante informa cuántas ventanas hay en el escritorio de la TV. La interfaz se corre cuando
aparece algo (aunque lo haya abierto otro, p. ej. un diálogo de Steam) y, cuando la TV queda vacía 5 s
(cerrado con el menú, desde el juego o a mano desde el escritorio), vuelve a Inicio. Si lo lanzado no
abre ninguna ventana en 2 min, también vuelve.
