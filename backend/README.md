# backend/ — datos y acciones

Solo librería estándar de Python 3. Implementa las secciones 2 y 3 de `docs/contratos.md`.

```sh
python3 backend/datos.py juegos|apps|archivos <carpeta>|recientes|sistema|fijados
python3 backend/accion.py [--simular] abrir juego <id> | abrir app <origen> <id> | abrir archivo <ruta>
python3 backend/accion.py [--simular] cerrar | volumen <0..1|+0.05|-0.05> | silencio | pantalla <modo>
python3 -m unittest discover -s backend/tests -v
```

## Detalles
- **Steam**: `libraryfolders.vdf` + `appmanifest_*.acf` de todas las bibliotecas (parser VDF propio en `comun.py`).
  Horas y última vez: `userdata/*/config/localconfig.vdf` (Playtime en minutos), se toma el máximo con `LastPlayed` del manifiesto.
  Portada: `librarycache/<id>/library_600x900.jpg` o, en el formato nuevo con subcarpetas hash, `library_capsule.jpg`;
  también el formato viejo `librarycache/<id>_library_600x900.jpg`. Héroe: `library_hero.jpg` con la misma búsqueda.
  Se excluyen Proton, Steam Linux Runtime, Steamworks Common y similares (por id y por nombre).
- **Apps**: escritorio/web solo las de `config/apps.json`. Android: las instaladas en Waydroid (`waydroid app list`), sin las de sistema; la última lista buena queda en `~/.local/state/gen-consola/waydroid-apps.json` para cuando la sesión está apagada.
- **APK**: `accion.py instalar apk <ruta>` arranca la sesión de Waydroid si hace falta, instala y detecta el paquete nuevo (probado con F-Droid de f-droid.org: `org.fdroid.fdroid`). `desktop`: nombre e icono del `.desktop` (incluye flatpak); si no está instalada no aparece.
  `web`: se abre con Chrome flatpak `--app=<url> --start-fullscreen` (o chromium / xdg-open). `android`: `waydroid app launch`.
  Una entrada puede traer `"comando": [...]` para lanzarla de otra forma.
- **En la TV**: las apps y archivos se lanzan con `hyprctl eval 'hl.exec_cmd([==[env GEN_CONSOLA=1 ...]==], { monitor = "HDMI-A-1", fullscreen = true })'` (Hyprland 0.57+ con config Lua; `GEN_CONSOLA=1` las marca como de la consola para `modo/tv-ventanas.lua`).
  `cerrar` cierra la ventana con foco más reciente del workspace activo de la TV.
- **Audio**: el sink de la TV se busca en `pw-dump` por el texto `audio_tv` de `preferencias.json` (por defecto `hdmi`);
  `volumen` usa `wpctl set-volume -l 1.0 <id> ...` (nunca cambia el sink por defecto).
- **pantalla**: valida que el modo esté en la lista de la TV y conserva posición y escala actuales; aplica con `hyprctl eval 'hl.monitor({...})'` (Hyprland 0.57+ con config Lua), igual que `modo/modo.sh`.
- **recientes**: juegos de Steam con `ultima_vez` + lo que se abrió con `accion.py` (sin `--simular`),
  guardado en `$XDG_STATE_HOME/gen-consola/recientes.json` (`~/.local/state/gen-consola/`).
- Campos extra respecto al contrato (aditivos): `sistema.pantalla.conectada`, `sistema.audio.id`,
  en `--simular` `simulado` y `comandos`, en `cerrar` `ventana`.
- Variables para pruebas: `GEN_CONSOLA_CONFIG` (carpeta config), `GEN_CONSOLA_ESTADO` (carpeta de estado).

## Falta / dependencias no instaladas
- `mpv` no está instalado: los videos caen a `vlc` o `xdg-open`. Instalar: `sudo dnf install mpv`.
- Si `waydroid` no está instalado, las apps Android se omiten con el aviso `waydroid-no-instalado` (en esta PC ya está instalado e inicializado).
- Batería del mando: se lee de `/sys/class/power_supply` (hid-*/8BitDo) si el driver la expone; si no, `null`.
