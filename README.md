# gen-consola

Modo Entretenimiento: convierte la PC (Fedora + Hyprland) en una consola en la TV Samsung (HDMI-A-1), manejada con el mando 8BitDo.

- Interfaz: Quickshell / QML (config aparte de la barra), estilo base "B · Forja" (ver docs/bocetos.html).
- Secciones: Inicio, Juegos (Steam), Aplicaciones (Waydroid), Archivos (películas con mpv), Sistema.
- Botón Home del mando: menú de la plataforma encima de lo abierto.

| Carpeta | Qué hay | Detalle |
|---|---|---|
| `shell/` | interfaz (Quickshell/QML) | [shell/README.md](shell/README.md) |
| `ayudante/` | lector del mando (evdev → JSON) | [ayudante/README.md](ayudante/README.md) |
| `backend/` | datos (Steam, apps, archivos), acciones, sistema, instalar APK | [backend/README.md](backend/README.md) |
| `modo/` | `modo.sh on/off/estado`, combinación del mando, TV exclusiva | [modo/README.md](modo/README.md) |
| `config/` | preferencias (salida de la TV, carpetas de video…), apps, fijados | |
| `docs/` | contratos entre partes, bocetos y capturas | [docs/contratos.md](docs/contratos.md) |

## Instalar

Dependencias (Fedora):

```sh
sudo dnf install quickshell python3 mpv jq     # quickshell: el paquete de Fedora/COPR que ya usa la barra
sudo dnf install waydroid                      # opcional: apps Android (ver modo/README.md)
```

Además se usan, y ya vienen con el escritorio: `hyprctl` (Hyprland 0.57+ con config Lua), `wpctl` y
`pw-dump` (PipeWire/WirePlumber), `nmcli`, `setsid`. Python usa solo la librería estándar.

El mando (8BitDo Ultimate 2C con su receptor USB, driver `xpad`) no necesita nada: udev le da al usuario
acceso al `/dev/input/event*` del joystick.

Ajustes en `config/preferencias.json` (salida de la TV, carpetas de video, ruta de Steam).

### Steam y el botón Home (hacerlo una vez)

Steam lee el mismo mando (sin tomarlo en exclusiva: la consola ve todos los botones igual), y por
defecto **abre Steam Big Picture al apretar Home**. Para que Home solo abra el menú de la consola:

> Steam → Configuración → Control → desactivar **«El botón Guía se centra en Steam»** y
> **«Activar las secuencias del botón Guía»** (si no, Home + otro botón dispara atajos de Steam).
> Dejar **desactivado «Steam Input para controles de Xbox»**: si está activo, fuera de los juegos
> Steam usa su «disposición de escritorio» (botones que hacen de teclado/ratón y su teclado en
> pantalla), que se mezcla con la consola.

Steam guarda ese ajuste en su nube/cliente, no en un archivo que se pueda tocar de forma fiable desde
`modo.sh`, por eso queda como paso manual.

## Activar

- **Con el mando**: **Home + Start** mantenidos juntos 1 segundo. Desde el escritorio prende el modo; con el
  modo activo lo apaga **solo si la consola está en Inicio** (sin juego, película, app ni menú abiertos; con
  algo abierto se ignora y para salir está el menú Home). Home solo abre el menú. Lo escucha `modo/combo.py`, que
  tiene que estar corriendo siempre.
- **Con el teclado**: **Super + F12** (prende y apaga).
- **A mano**: `modo/modo.sh on` (o `alternar`).

Para tener las dos primeras, agregar a `~/.config/hypr/hyprland.lua` (después de `local mod = "SUPER"`,
ajustando la ruta del repo):

```lua
local GEN = "/ruta/al/repo/gen-consola"
hl.on("hyprland.start", function()
    hl.exec_cmd("python3 " .. GEN .. "/modo/combo.py")
end)
hl.bind(mod .. " + F12", hl.dsp.exec_cmd(GEN .. "/modo/modo.sh alternar"))
```

Al prender: guarda cómo estaban la TV y el audio, crea una salida de audio propia de la consola
(«Consola (TV)», que suena por la TV; la salida por defecto del sistema no cambia y LT/RT solo cambian el
volumen de la consola), aparta la TV en el layout
(el mouse no puede entrar), manda fuera de la TV toda ventana que no sea de la consola o un juego, y abre
la interfaz a pantalla completa en la TV.

## Volver atrás

- **Home + Start** (1 s, desde Inicio), **Super + F12**, «Salir del modo» en el menú Home, o `modo/modo.sh off`.
- `off` cierra la interfaz, vuelve a poner la salida de audio que había y deja la TV exactamente como
  estaba (extendida, apagada o en espejo).
- Si algo quedó raro: `modo/modo.sh estado` muestra el estado guardado; `hyprctl reload` vuelve a la
  config de monitores de Hyprland.

Para sacarlo del todo: borrar las líneas de `hyprland.lua` de arriba y `~/.cache/gen-consola/`.

## Probar sin tocar nada

```sh
CONSOLA_PRUEBA=1 qs -p shell                 # interfaz en la TV, acciones simuladas, sin tomar el teclado
qs -p shell ipc call consola seccion juegos  # manejarla desde la terminal
modo/modo.sh on --simular                    # ver qué haría el modo
python3 ayudante/mando.py --crudo            # ver qué manda el mando
```

Tests (sin dependencias):

```sh
python3 -m unittest discover -s backend/tests
python3 -m unittest discover -s ayudante
python3 modo/prueba_combo.py
```
