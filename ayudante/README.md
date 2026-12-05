# Ayudante del mando

`mando.py` lee el mando (8BitDo Ultimate 2C con receptor USB) directamente de
evdev, sin dependencias (solo librería estándar de Python), y escribe **una
línea JSON por evento** en stdout, según la sección 1 de `docs/contratos.md`.

```sh
python3 ayudante/mando.py                       # autodetecta el mando
python3 ayudante/mando.py --dispositivo /dev/input/by-id/...-event-joystick
python3 ayudante/mando.py --teclado             # prueba sin mando (teclas de stdin)
python3 ayudante/mando.py --crudo               # además, eventos crudos en stderr
```

Salida de ejemplo:

```
{"ev":"connected","nombre":"8BitDo Ultimate 2C Wireless Controller","bateria":null}
{"ev":"press","btn":"down"}
{"ev":"repeat","btn":"down"}
{"ev":"release","btn":"down"}
{"ev":"disconnected"}
```

## Comportamiento

- **Detección**: busca `/dev/input/by-id/*-event-joystick`, prefiriendo los que
  contienen `8BitDo`. Si no hay ninguno, reintenta cada 1 s.
- **Reconexión**: si el dispositivo desaparece (mando apagado, receptor
  desenchufado) emite `release` de todo lo apretado, luego `disconnected`, y
  vuelve a buscar solo. Al volver emite `connected`.
- **Nombre**: se lee con `EVIOCGNAME`. Rangos de ejes con `EVIOCGABS`
  (si falla, usa los rangos típicos de xpad).
- **Direcciones**: la cruceta (`ABS_HAT0X/Y` o `BTN_DPAD_*`) y el stick
  izquierdo (`ABS_X/Y`) generan `up/down/left/right`. Si ambos empujan la misma
  dirección se emite un solo press y el release llega cuando sueltan los dos.
- **Zona muerta del stick**: se aprieta al pasar el 55 % del recorrido y se
  suelta al volver por debajo del 35 % (histéresis, sin rebotes). El stick
  derecho se ignora.
- **Gatillos**: `lt/rt` salen tanto de `BTN_TL2/TR2` como de los ejes
  analógicos (`ABS_Z/ABS_RZ` o `ABS_BRAKE/ABS_GAS`); apretado > 50 %,
  suelto < 30 %, sin duplicar eventos.
- **Repetición**: solo para las direcciones (para no repetir `a` y abrir cosas
  dos veces). Primer `repeat` a 400 ms, luego cada 120 ms. El autorepeat del
  kernel (`value=2`) se ignora. Si el lector se atrasa no se acumulan ráfagas.
- **Batería**: busca un `power_supply/*/capacity` subiendo por el árbol sysfs
  del dispositivo y, si no, cualquier `power_supply` de alcance `Device` con
  nombre de mando. El receptor USB del 8BitDo **no informa batería** al kernel
  (ni con xpad ni con hid-generic), así que en la práctica sale `null`.
- **No toma exclusividad** (`EVIOCGRAB`): los juegos siguen viendo el mando.

## Mapeo de botones

| Botón del mando | Código evdev | Nombre JSON |
|---|---|---|
| A | `BTN_SOUTH` 0x130 | `a` |
| B | `BTN_EAST` 0x131 | `b` |
| X | `BTN_NORTH` 0x133 | `x` |
| Y | `BTN_WEST` 0x134 | `y` |
| LB / RB | `BTN_TL` 0x136 / `BTN_TR` 0x137 | `lb` / `rb` |
| LT / RT | `ABS_Z` / `ABS_RZ` (o `BTN_TL2` 0x138 / `BTN_TR2` 0x139) | `lt` / `rt` |
| Select (⧉, vista) | `BTN_SELECT` 0x13a | `select` |
| Start (≡, menú) | `BTN_START` 0x13b | `start` |
| Home (logo) | `BTN_MODE` 0x13c | `home` |
| L3 / R3 | `BTN_THUMBL` 0x13d / `BTN_THUMBR` 0x13e | `l3` / `r3` |
| Cruceta | `ABS_HAT0X/Y` (o `BTN_DPAD_*` 0x220–0x223) | `up down left right` |
| Stick izquierdo | `ABS_X/ABS_Y` | `up down left right` |
| Traseros izq./der. | `BTN_GRIPL/R(2)` 0x224–0x227, `BTN_TRIGGER_HAPPY1/2` o `5/6` | `back_l` / `back_r` |

VERIFICACION_MANDO_REAL

## Modo `--teclado`

Para probar la interfaz sin mando: cada tecla genera `press` + `release`.
`w a s d` o flechas → direcciones, `Enter`/`espacio`/`j` → `a`, `k`/Retroceso → `b`,
`u` → `x`, `i` → `y`, `q`/`e` → `lb`/`rb`, `1`/`3` → `lt`/`rt`, `h` → `home`,
`m` → `start`, `n` → `select`, `z`/`c` → `back_l`/`back_r`.

## Permisos

Los `/dev/input/event*` son `root:input 0660`. Los joysticks reciben una ACL
para el usuario de la sesión (udev `uaccess`), así que no hace falta estar en el
grupo `input`. Si no se puede abrir, el ayudante lo dice una vez por stderr y
reintenta.

## Tests

```sh
python3 -m unittest discover -s ayudante
```

Simulan eventos evdev crudos (empaquetados con `struct` igual que el kernel):
botones, cruceta, zona muerta e histéresis del stick, gatillos, tiempos de
repetición, soltar todo al desconectar, autodetección, batería en un sysfs
falso y el modo teclado.
