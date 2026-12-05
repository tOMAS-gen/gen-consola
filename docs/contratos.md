# Contratos entre partes (no cambiar sin avisar)

El proyecto se arma en paralelo. Cada parte vive en su carpeta y se habla con las otras solo por estos contratos.

| Parte | Carpeta | Dueño |
|---|---|---|
| Interfaz QML | `shell/` | worker UI |
| Ayudante del mando | `ayudante/` | worker mando |
| Datos y lanzadores | `backend/` | worker datos |
| Activar/desactivar el modo | `modo/` | worker modo |

## 1. Mando → interfaz
`python3 ayudante/mando.py [--dispositivo <ruta>]` corre en primer plano y escribe **una línea JSON por evento** en stdout (flush inmediato):

```
{"ev":"press","btn":"a"}
{"ev":"release","btn":"a"}
{"ev":"repeat","btn":"down"}
{"ev":"connected","nombre":"8BitDo Ultimate 2C","bateria":80}
{"ev":"disconnected"}
```
Botones: `up down left right a b x y lb rb lt rt l3 r3 start select home back_l back_r`.
- El stick izquierdo y la cruceta generan `up/down/left/right` (con zona muerta); mantener genera `repeat` (primer repeat a ~400 ms, luego cada ~120 ms).
- `bateria` puede ser `null`.
- Si el mando se desconecta, el ayudante espera y se reconecta solo (busca en /dev/input/by-id `*-event-joystick`).
- `--teclado`: modo de prueba que lee teclas de stdin, opcional.

## 1b. Ventanas de la TV → interfaz
`python3 ayudante/puntero.py` (la interfaz lo lanza con `puente.sh puntero`) escribe una línea JSON por cambio:
```
{"ev":"tv","ventanas":1,"titulo":"Iniciando...","clase":"steam"}
{"ev":"puntero","activo":true,"modo":"teclas|cursor","x":0.5,"y":0.5,"titulo":"...","compatible":true}
```
- `tv`: ventanas en el escritorio de la TV (la interfaz se oculta si hay alguna y vuelve a Inicio cuando quedan 0).
- `puntero`: el mando está manejando una ventana ajena (teclas o cursor por XTest); `x`/`y` = fracción de la TV donde dibujar el mini cursor.
- Lee el mando por su cuenta (sin `EVIOCGRAB`), así que convive con `mando.py`.

## 2. Datos (interfaz → backend)
`python3 backend/datos.py <comando>` imprime **JSON en stdout** y sale con código 0 (o `{"error":"..."}` y código 1).
- `juegos` → `[{"id":"730","nombre":"Counter-Strike 2","origen":"steam","portada":"/ruta/o/null","heroe":"/ruta/o/null","ultima_vez":1733420000,"horas":42.0}]` ordenado por última vez.
- `apps` → `[{"id":"com.algo","nombre":"...","origen":"android|desktop|web","icono":"/ruta/o/null"}]`. Si Waydroid no está: las de Android se omiten y se agrega `{"aviso":"waydroid-no-instalado"}` como primer elemento. Las de Android son **solo las instaladas de verdad** (`waydroid app list`), sin las de sistema (`com.android.*`, `org.lineageos.*`…); `config/apps.json` solo les da nombre/ícono. Si la sesión de Waydroid está apagada se usa la última lista conocida, o se agrega `{"aviso":"waydroid-detenido"}` si no hay ninguna.
- `archivos <carpeta>` → `{"carpeta":"...","padre":"...","items":[{"nombre":"...","ruta":"...","tipo":"carpeta|video|audio|imagen|apk|otro","tamano":123,"modificado":1733420000}]}`.
- `recientes` → mezcla de juegos/apps/archivos usados, mismo formato con campo `tipo`.
- `sistema` → `{"pantalla":{"salida":"HDMI-A-1","modo":"2560x1440@60","modos":["..."]},"audio":{"volumen":0.4,"silencio":false,"salida":"..."},"mando":{"conectado":true,"bateria":80}}`.
- `fijados` → lee `config/fijados.json`.

## 3. Acciones (interfaz → backend)
`python3 backend/accion.py <comando> [args]` → JSON `{"ok":true}` o `{"ok":false,"error":"..."}`.
- `abrir juego <id>` / `abrir app <origen> <id>` / `abrir archivo <ruta>` (videos con mpv a pantalla completa en la TV).
- `cerrar` (cierra lo que esté abierto en primer plano en la TV).
- `volumen <0..1>` / `volumen +0.05` / `volumen -0.05` / `silencio`.
- `instalar apk <ruta>` → si la sesión de Waydroid no corre la arranca (`waydroid session start`, espera hasta ~60 s a que responda), corre `waydroid app install <ruta>` y responde `{"ok":true,"paquete":"org.algo","nombre":"..."}` comparando `waydroid app list` antes/después; si no aparece un paquete nuevo (ya estaba instalada) `{"ok":true,"paquete":null,"aviso":"sin-paquete-nuevo"}`. Errores: `waydroid-no-instalado`, `no es un APK`, `no existe el archivo`, el mensaje de Waydroid.
- `abrir app android <paquete>` también sirve para apps instaladas que no están en `config/apps.json`.
- `pantalla <modo>` (aplica con hyprctl a la salida de la TV; **no ejecutar en pruebas**, usar `--simular`).
- Todas aceptan `--simular`: imprimen lo que harían sin hacerlo.

## 3b. Sistema (interfaz → backend)
`python3 backend/sistema.py [--simular] <comando> [args]` (la interfaz lo llama con `puente.sh sistema …`; en pruebas siempre con `--simular`).
- Lecturas (JSON o `{"error":…}`): `red` → `{"wifi_disponible","wifi_habilitado","cable":{"conectado","nombre"},"activa":{"tipo":"cable|wifi","nombre"},"redes":[{"ssid","senal","segura","activa","conocida"}]}`; `idioma` → `{"consola":"es","android":"es-AR|null","idiomas":[{"id","nombre","android"}]}`; `salidas-audio` → `[{"id","nombre","predeterminada"}]`; `android` → `{"instalado","sesion":"RUNNING|STOPPED","contenedor","apps":[{"id","nombre"}]}`; `acerca` → `{"version","equipo","nucleo","cpu":{"modelo","uso","temperatura"},"gpu":{"uso","temperatura"},"ram":{"usada_gb","total_gb","porcentaje"}}`.
- Acciones (`{"ok":true}` / `{"ok":false,"error"}`): `red-conectar <ssid> [clave]`, `red-olvidar <ssid>`, `red-buscar`, `wifi on|off`, `idioma-consola es|en` (escribe `config/idioma.json`), `idioma-android <locale>` (`waydroid prop set persist.sys.locale`, se aplica al reiniciar Android), `salida-audio <id>` (`wpctl set-default`), `android-iniciar|android-detener|android-interfaz`, `energia suspender|reiniciar|apagar`.

## 4. Modo
`modo/modo.sh on|off|estado` — on: abre la interfaz en la TV, manda el audio a la salida HDMI, arranca el ayudante, aísla el cursor de la TV. off: lo revierte todo. `estado` imprime JSON. `--simular` imprime lo que haría.

## Configuración
`config/` (JSON): `fijados.json`, `apps.json` (lista curada: qué aparece), `preferencias.json` (salida de TV `HDMI-A-1`, carpetas de video).
