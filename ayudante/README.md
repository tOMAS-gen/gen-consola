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

- **Detección**: abre **todos** los `/dev/input/by-id/*-event-joystick` a la vez
  (8BitDo primero) y vuelve a buscar cada 1 s, así que sirve con dos receptores o
  dos mandos: un botón queda apretado mientras lo apriete alguno. `connected` sale
  con el primer mando y `disconnected` cuando no queda ninguno.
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
| X | `BTN_X` (= `BTN_NORTH`) 0x133 | `x` |
| Y | `BTN_Y` (= `BTN_WEST`) 0x134 | `y` |
| LB / RB | `BTN_TL` 0x136 / `BTN_TR` 0x137 | `lb` / `rb` |
| LT / RT | `ABS_Z` / `ABS_RZ` (o `BTN_TL2` 0x138 / `BTN_TR2` 0x139) | `lt` / `rt` |
| Select (⧉, vista) | `BTN_SELECT` 0x13a | `select` |
| Start (≡, menú) | `BTN_START` 0x13b | `start` |
| Home (logo) | `BTN_MODE` 0x13c | `home` |
| L3 / R3 | `BTN_THUMBL` 0x13d / `BTN_THUMBR` 0x13e | `l3` / `r3` |
| Cruceta | `ABS_HAT0X/Y` (o `BTN_DPAD_*` 0x220–0x223) | `up down left right` |
| Stick izquierdo | `ABS_X/ABS_Y` | `up down left right` |
| Traseros izq./der. | `BTN_GRIPL/R(2)` 0x224–0x227, `BTN_TRIGGER_HAPPY1/2` o `5/6` | `back_l` / `back_r` |

### Prueba con el mando real y Steam abierto (5/12/2026, integración)

Con `python3 ayudante/mando.py --crudo` y Tomi apretando cada botón: llegan A, B, X, Y,
LB, RB, LT, RT (analógicos), Select, Start, Home, L3 y la cruceta/stick. El X físico llega
como 0x133 (`BTN_X`) y el Y como 0x134 (`BTN_Y`), confirmado por Tomi en la consola. Steam abre el mismo
`event` sin `EVIOCGRAB` (se comprobó tomando y soltando el grab) y, con «Steam Input para
controles de Xbox» desactivado, no crea «Steam Virtual Gamepad»: la consola ve todo.
En la PC hay **dos** receptores 8BitDo (USB 1-8 y 1-9); antes solo se abría el primero por
orden alfabético, por eso a veces "no llegaba nada".

### Qué se verificó con el mando real (5/12/2026)

Al prenderse, el receptor pasa de `2dc8:301c "8BitDo IDLE"` (solo hidraw) a
`2dc8:310a` con el driver **xpad** (modo X-input):

```
N: Name="8BitDo Ultimate 2C Wireless Controller"
H: Handlers=event21 js1
B: KEY=7cdb000000000000 0 0 0 0
B: ABS=3003f
```

- `KEY=7cdb…` decodificado = 0x130, 0x131, 0x133, 0x134, 0x136, 0x137,
  0x13a, 0x13b, 0x13c, 0x13d, 0x13e: exactamente A B X Y LB RB Select Start
  Home L3 R3 de la tabla. **No declara** `BTN_TL2/TR2` (los gatillos son solo
  analógicos `ABS_Z/ABS_RZ`, 0..255 según absinfo) **ni ningún código para
  los botones traseros**.
- `ABS=3003f` = X, Y, Z, RX, RY, RZ, HAT0X, HAT0Y.
- **Visto en eventos reales**: cruceta (`ABS_HAT0X/Y` con valores -1/0/1,
  arriba = -1) y ambos sticks. `mando.py` abrió el dispositivo y emitió
  `{"ev":"connected","nombre":"8BitDo Ultimate 2C Wireless Controller","bateria":null}`.
- **No visto en eventos reales** (nadie los apretó durante las grabaciones):
  los botones. El código de cada uno sale del bitmap de capacidades y del
  mapeo estándar de xpad, así que es muy probable que esté bien, pero A/B/X/Y
  concretos quedan **sin verificar** (en particular el orden X=`BTN_NORTH`,
  Y=`BTN_WEST`). Para comprobarlo: `python3 ayudante/mando.py --crudo`.
- **Botones traseros**: con xpad el kernel no publica ningún código para
  ellos, así que en este modo `back_l`/`back_r` no se van a emitir salvo que se
  les asigne otro botón desde la app de 8BitDo (o el firmware los mande por
  otra interfaz). Los códigos de la tabla quedan como soporte para otros
  drivers. El receptor también crea una interfaz de teclado/ratón
  (`-if01-event-kbd`/`-mouse`) pero no tiene ACL para el usuario, así que no
  se lee.
- **Batería**: xpad no crea `power_supply` para este receptor
  (`/sys/class/power_supply` está vacío), así que `bateria` es `null`.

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
