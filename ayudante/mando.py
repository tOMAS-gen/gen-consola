#!/usr/bin/env python3
"""Ayudante del mando para gen-consola.

Lee el mando (evdev crudo, sin dependencias) y escribe una línea JSON por
evento en stdout, según la sección 1 de docs/contratos.md:

    {"ev":"press","btn":"a"}
    {"ev":"release","btn":"a"}
    {"ev":"repeat","btn":"down"}
    {"ev":"connected","nombre":"8BitDo Ultimate 2C","bateria":80}
    {"ev":"disconnected"}

Uso:
    python3 ayudante/mando.py [--dispositivo <ruta>] [--teclado] [--crudo]
"""

import argparse
import array
import errno
import fcntl
import glob
import json
import os
import select
import struct
import sys
import time

# --- Formato de struct input_event (timeval + type + code + value) ---------
FORMATO_EVENTO = "llHHi"
TAM_EVENTO = struct.calcsize(FORMATO_EVENTO)

EV_SYN = 0x00
EV_KEY = 0x01
EV_ABS = 0x03

# --- Códigos de botones (linux/input-event-codes.h) -------------------------
BTN_SOUTH = 0x130
BTN_EAST = 0x131
BTN_C = 0x132
BTN_NORTH = 0x133   # en xpad: botón X del mando Xbox
BTN_WEST = 0x134    # en xpad: botón Y del mando Xbox
BTN_Z = 0x135
BTN_TL = 0x136
BTN_TR = 0x137
BTN_TL2 = 0x138
BTN_TR2 = 0x139
BTN_SELECT = 0x13A
BTN_START = 0x13B
BTN_MODE = 0x13C
BTN_THUMBL = 0x13D
BTN_THUMBR = 0x13E
BTN_DPAD_UP = 0x220
BTN_DPAD_DOWN = 0x221
BTN_DPAD_LEFT = 0x222
BTN_DPAD_RIGHT = 0x223
BTN_GRIPL = 0x224
BTN_GRIPR = 0x225
BTN_GRIPL2 = 0x226
BTN_GRIPR2 = 0x227
BTN_TRIGGER_HAPPY1 = 0x2C0
BTN_TRIGGER_HAPPY2 = 0x2C1
BTN_TRIGGER_HAPPY5 = 0x2C4
BTN_TRIGGER_HAPPY6 = 0x2C5

ABS_X = 0x00
ABS_Y = 0x01
ABS_Z = 0x02
ABS_RX = 0x03
ABS_RY = 0x04
ABS_RZ = 0x05
ABS_GAS = 0x09
ABS_BRAKE = 0x0A
ABS_HAT0X = 0x10
ABS_HAT0Y = 0x11

# Mapeo de teclas evdev -> nombre del contrato.
# Con el driver xpad (receptor 8BitDo en modo X-input) el botón X físico llega
# como 0x133 (BTN_X, alias BTN_NORTH) y el Y como 0x134 (BTN_Y, alias BTN_WEST).
# Verificado con el mando real (5/12/2026). No guiarse por los alias NORTH/WEST.
MAPA_BOTONES = {
    BTN_SOUTH: "a",
    BTN_EAST: "b",
    BTN_NORTH: "x",
    BTN_WEST: "y",
    BTN_TL: "lb",
    BTN_TR: "rb",
    BTN_TL2: "lt",
    BTN_TR2: "rt",
    BTN_SELECT: "select",
    BTN_START: "start",
    BTN_MODE: "home",
    BTN_THUMBL: "l3",
    BTN_THUMBR: "r3",
    BTN_DPAD_UP: "up",
    BTN_DPAD_DOWN: "down",
    BTN_DPAD_LEFT: "left",
    BTN_DPAD_RIGHT: "right",
    # Botones traseros: según driver/firmware pueden llegar por cualquiera
    # de estos códigos (ver README).
    BTN_GRIPL: "back_l",
    BTN_GRIPR: "back_r",
    BTN_GRIPL2: "back_l",
    BTN_GRIPR2: "back_r",
    BTN_TRIGGER_HAPPY1: "back_l",
    BTN_TRIGGER_HAPPY2: "back_r",
    BTN_TRIGGER_HAPPY5: "back_l",
    BTN_TRIGGER_HAPPY6: "back_r",
}

DIRECCIONES = ("up", "down", "left", "right")

# Umbrales (fracción del recorrido). Histéresis para evitar rebotes.
ZONA_MUERTA_PRESION = 0.55
ZONA_MUERTA_SUELTA = 0.35
GATILLO_PRESION = 0.50
GATILLO_SUELTA = 0.30

PRIMER_REPEAT = 0.400
INTERVALO_REPEAT = 0.120

# Rangos por defecto si no se puede leer absinfo (valores típicos de xpad).
RANGOS_DEFECTO = {
    ABS_X: (-32768, 32767), ABS_Y: (-32768, 32767),
    ABS_RX: (-32768, 32767), ABS_RY: (-32768, 32767),
    ABS_Z: (0, 1023), ABS_RZ: (0, 1023),
    ABS_GAS: (0, 1023), ABS_BRAKE: (0, 1023),
    ABS_HAT0X: (-1, 1), ABS_HAT0Y: (-1, 1),
}

GATILLOS = {ABS_Z: "lt", ABS_BRAKE: "lt", ABS_RZ: "rt", ABS_GAS: "rt"}


def emitir(obj, salida=None):
    """Escribe una línea JSON con flush inmediato."""
    salida = salida or sys.stdout
    salida.write(json.dumps(obj, ensure_ascii=False, separators=(",", ":")) + "\n")
    salida.flush()


def decodificar(datos):
    """Convierte bytes crudos en una lista de (tipo, código, valor)."""
    eventos = []
    for i in range(0, len(datos) - TAM_EVENTO + 1, TAM_EVENTO):
        _s, _us, tipo, codigo, valor = struct.unpack_from(FORMATO_EVENTO, datos, i)
        eventos.append((tipo, codigo, valor))
    return eventos


def normalizar(valor, minimo, maximo, centrado=None):
    """Lleva un valor del eje a -1..1 (centrado) o a 0..1 (gatillos).

    Por defecto se considera centrado si el mínimo es negativo; los sticks
    se normalizan siempre centrados aunque su rango sea 0..255.
    """
    if maximo == minimo:
        return 0.0
    if centrado is None:
        centrado = minimo < 0
    if centrado:
        centro = (maximo + minimo) / 2.0
        mitad = (maximo - minimo) / 2.0
        return max(-1.0, min(1.0, (valor - centro) / mitad))
    return max(0.0, min(1.0, (valor - minimo) / float(maximo - minimo)))


class Procesador:
    """Traduce eventos evdev a eventos del contrato. No hace E/S."""

    def __init__(self, rangos=None, repetir=DIRECCIONES):
        self.rangos = dict(RANGOS_DEFECTO)
        if rangos:
            self.rangos.update(rangos)
        self.repetir = set(repetir)
        # Por cada botón lógico, conjunto de fuentes que lo mantienen.
        self.fuentes = {}
        self.proximo_repeat = {}
        self.estado_ejes = {}

    # -- estado lógico -----------------------------------------------------
    def _poner(self, btn, fuente, activo, ahora, salida):
        fuentes = self.fuentes.setdefault(btn, set())
        antes = bool(fuentes)
        if activo:
            fuentes.add(fuente)
        else:
            fuentes.discard(fuente)
        despues = bool(fuentes)
        if despues and not antes:
            salida.append({"ev": "press", "btn": btn})
            if btn in self.repetir:
                self.proximo_repeat[btn] = ahora + PRIMER_REPEAT
        elif antes and not despues:
            salida.append({"ev": "release", "btn": btn})
            self.proximo_repeat.pop(btn, None)

    def _eje_direccion(self, codigo, valor, neg, pos, ahora, salida,
                       presion=ZONA_MUERTA_PRESION, suelta=ZONA_MUERTA_SUELTA):
        mn, mx = self.rangos.get(codigo, (-32768, 32767))
        v = normalizar(valor, mn, mx, centrado=True)
        fuente = ("abs", codigo)
        cambios = []
        for btn, signo in ((neg, -1), (pos, 1)):
            activo = btn in self.fuentes and fuente in self.fuentes[btn]
            nuevo = v * signo > (suelta if activo else presion)
            if nuevo != activo:
                cambios.append((nuevo, btn))
        # Primero las sueltas y después las presiones (p. ej. derecha -> izquierda).
        for nuevo, btn in sorted(cambios):
            self._poner(btn, fuente, nuevo, ahora, salida)

    def procesar(self, tipo, codigo, valor, ahora):
        """Procesa un evento crudo; devuelve la lista de eventos a emitir."""
        salida = []
        if tipo == EV_KEY:
            btn = MAPA_BOTONES.get(codigo)
            if btn is None:
                return salida
            if valor == 2:   # autorepeat del kernel: lo ignoramos, repetimos nosotros
                return salida
            self._poner(btn, ("key", codigo), valor != 0, ahora, salida)
        elif tipo == EV_ABS:
            if codigo in (ABS_X, ABS_HAT0X):
                self._eje_direccion(codigo, valor, "left", "right", ahora, salida,
                                    *( (0.5, 0.5) if codigo == ABS_HAT0X else ()))
            elif codigo in (ABS_Y, ABS_HAT0Y):
                self._eje_direccion(codigo, valor, "up", "down", ahora, salida,
                                    *( (0.5, 0.5) if codigo == ABS_HAT0Y else ()))
            elif codigo in GATILLOS:
                btn = GATILLOS[codigo]
                mn, mx = self.rangos.get(codigo, (0, 1023))
                v = normalizar(valor, mn, mx)
                if mn < 0:      # algunos drivers dan -1..1 para gatillos
                    v = (v + 1) / 2
                fuente = ("abs", codigo)
                activo = btn in self.fuentes and fuente in self.fuentes[btn]
                nuevo = v > (GATILLO_SUELTA if activo else GATILLO_PRESION)
                if nuevo != activo:
                    self._poner(btn, fuente, nuevo, ahora, salida)
        return salida

    def tick(self, ahora):
        """Genera los repeat vencidos."""
        salida = []
        for btn in sorted(self.proximo_repeat):
            t = self.proximo_repeat[btn]
            if ahora >= t:
                salida.append({"ev": "repeat", "btn": btn})
                # Si el lector se atrasó, no acumulamos ráfagas de repeats.
                siguiente = t + INTERVALO_REPEAT
                if siguiente <= ahora:
                    siguiente = ahora + INTERVALO_REPEAT
                self.proximo_repeat[btn] = siguiente
        return salida

    def proximo_vencimiento(self):
        return min(self.proximo_repeat.values()) if self.proximo_repeat else None

    def soltar_todo(self):
        """Libera todo lo apretado (al desconectarse)."""
        salida = []
        for btn in sorted(self.fuentes):
            if self.fuentes[btn]:
                salida.append({"ev": "release", "btn": btn})
        self.fuentes.clear()
        self.proximo_repeat.clear()
        return salida


# --- ioctl ------------------------------------------------------------------
def _ioc(direccion, tipo, nr, tam):
    return (direccion << 30) | (tam << 16) | (ord(tipo) << 8) | nr


def eviocgname(fd):
    buf = array.array("B", [0] * 256)
    try:
        fcntl.ioctl(fd, _ioc(2, "E", 0x06, 256), buf, True)
    except OSError:
        return None
    return buf.tobytes().split(b"\0", 1)[0].decode("utf-8", "replace") or None


def eviocgabs(fd, eje):
    """Devuelve (min, max) del eje o None."""
    buf = array.array("i", [0] * 6)
    try:
        fcntl.ioctl(fd, _ioc(2, "E", 0x40 + eje, 24), buf, True)
    except OSError:
        return None
    _valor, mn, mx = buf[0], buf[1], buf[2]
    return (mn, mx) if mx > mn else None


# --- Descubrimiento y batería ----------------------------------------------
def buscar_dispositivo(directorio="/dev/input/by-id"):
    """Busca el joystick: primero 8BitDo, después cualquier *-event-joystick."""
    candidatos = sorted(glob.glob(os.path.join(directorio, "*-event-joystick")))
    preferidos = [c for c in candidatos if "8bitdo" in os.path.basename(c).lower()]
    for c in preferidos + [c for c in candidatos if c not in preferidos]:
        if os.path.exists(c):
            return c
    return None


def leer_bateria(ruta_evento, raiz_sys="/sys"):
    """Intenta leer la batería (0-100) del mando; None si no se puede."""
    try:
        real = os.path.realpath(ruta_evento)
        nombre = os.path.basename(real)
        base = os.path.realpath(os.path.join(raiz_sys, "class/input", nombre, "device"))
    except OSError:
        return None
    # Subimos por el árbol del dispositivo buscando un power_supply.
    actual = base
    for _ in range(6):
        for cap in glob.glob(os.path.join(actual, "power_supply", "*", "capacity")):
            try:
                with open(cap) as f:
                    return int(f.read().strip())
            except (OSError, ValueError):
                pass
        padre = os.path.dirname(actual)
        if padre == actual or not padre.startswith(os.path.join(raiz_sys, "devices")):
            break
        actual = padre
    # Plan B: cualquier power_supply de alcance "Device" con nombre de mando.
    for d in glob.glob(os.path.join(raiz_sys, "class/power_supply", "*")):
        try:
            with open(os.path.join(d, "scope")) as f:
                if f.read().strip() != "Device":
                    continue
        except OSError:
            continue
        nombre_ps = os.path.basename(d).lower()
        modelo = ""
        try:
            with open(os.path.join(d, "model_name")) as f:
                modelo = f.read().lower()
        except OSError:
            pass
        if any(k in nombre_ps + modelo for k in ("8bitdo", "xpad", "gamepad", "controller", "2dc8")):
            try:
                with open(os.path.join(d, "capacity")) as f:
                    return int(f.read().strip())
            except (OSError, ValueError):
                pass
    return None


# --- Bucles principales -----------------------------------------------------
def buscar_dispositivos(directorio="/dev/input/by-id"):
    """Todos los joysticks (*-event-joystick), los 8BitDo primero, sin repetir el
    mismo /dev/input/eventN. Puede haber más de un mando (p. ej. dos receptores)."""
    candidatos = sorted(glob.glob(os.path.join(directorio, "*-event-joystick")))
    preferidos = [c for c in candidatos if "8bitdo" in os.path.basename(c).lower()]
    vistos, rutas = set(), []
    for c in preferidos + [c for c in candidatos if c not in preferidos]:
        real = os.path.realpath(c)
        if os.path.exists(real) and real not in vistos:
            vistos.add(real)
            rutas.append(c)
    return rutas


class Mezclador:
    """Junta los eventos de varios mandos en una sola secuencia del contrato.

    Un botón está apretado mientras lo tenga apretado algún mando: press cuando
    el primero lo aprieta, release cuando lo suelta el último. connected sale con
    el primer mando y disconnected cuando no queda ninguno."""

    def __init__(self):
        self.mandos = 0
        self.cuenta = {}

    def conectar(self, nombre, bateria):
        self.mandos += 1
        if self.mandos == 1:
            return [{"ev": "connected", "nombre": nombre, "bateria": bateria}]
        return []

    def desconectar(self, sueltas):
        salida = [e for ev in sueltas for e in self.filtrar(ev)]
        self.mandos = max(0, self.mandos - 1)
        if self.mandos == 0:
            self.cuenta.clear()
            salida.append({"ev": "disconnected"})
        return salida

    def filtrar(self, ev):
        btn, tipo = ev.get("btn"), ev.get("ev")
        n = self.cuenta.get(btn, 0)
        if tipo == "press":
            self.cuenta[btn] = n + 1
            return [ev] if n == 0 else []
        if tipo == "release":
            if n <= 0:
                return []
            self.cuenta[btn] = n - 1
            return [ev] if n == 1 else []
        return [ev]


def _abrir_mando(ruta):
    fd = os.open(ruta, os.O_RDONLY | os.O_NONBLOCK)
    rangos = {}
    for eje in RANGOS_DEFECTO:
        r = eviocgabs(fd, eje)
        if r:
            rangos[eje] = r
    return {"fd": fd, "proc": Procesador(rangos), "pendiente": b"",
            "nombre": eviocgname(fd) or os.path.basename(ruta)}


def bucle_dispositivo(ruta_fija=None, crudo=False, salida=None):
    """Lee todos los mandos a la vez (o solo ruta_fija) y vuelve a buscar cada 1 s."""
    salida = salida or sys.stdout
    errores = {}
    abiertos = {}          # ruta real -> estado del mando
    mezcla = Mezclador()
    proxima_busqueda = 0.0

    def cerrar(real):
        m = abiertos.pop(real)
        try:
            os.close(m["fd"])
        except OSError:
            pass
        for ev in mezcla.desconectar(m["proc"].soltar_todo()):
            emitir(ev, salida)

    while True:
        ahora = time.monotonic()
        if ahora >= proxima_busqueda:
            proxima_busqueda = ahora + 1.0
            for ruta in ([ruta_fija] if ruta_fija else buscar_dispositivos()):
                real = os.path.realpath(ruta)
                if real in abiertos:
                    continue
                try:
                    m = _abrir_mando(real)
                except OSError as e:
                    if errores.get(real) != str(e):
                        sys.stderr.write("mando: no puedo abrir %s: %s\n" % (ruta, e))
                        errores[real] = str(e)
                    continue
                errores.pop(real, None)
                abiertos[real] = m
                for ev in mezcla.conectar(m["nombre"], leer_bateria(ruta)):
                    emitir(ev, salida)
        espera = max(0.0, proxima_busqueda - time.monotonic())
        for m in abiertos.values():
            venc = m["proc"].proximo_vencimiento()
            if venc is not None:
                espera = min(espera, max(0.0, venc - time.monotonic()))
        fds = {m["fd"]: real for real, m in abiertos.items()}
        listos = select.select(list(fds), [], [], espera)[0] if fds else time.sleep(espera) or []
        ahora = time.monotonic()
        for fd in listos:
            real = fds[fd]
            m = abiertos[real]
            try:
                datos = os.read(fd, TAM_EVENTO * 64)
                if datos == b"":
                    raise OSError(errno.ENODEV, "fin de archivo")
            except BlockingIOError:
                continue
            except OSError:
                cerrar(real)
                continue
            datos = m["pendiente"] + datos
            corte = len(datos) - len(datos) % TAM_EVENTO
            m["pendiente"] = datos[corte:]
            for tipo, codigo, valor in decodificar(datos[:corte]):
                if crudo and tipo != EV_SYN:
                    sys.stderr.write("crudo %s tipo=%d codigo=0x%03x valor=%d\n"
                                     % (os.path.basename(real), tipo, codigo, valor))
                for ev in m["proc"].procesar(tipo, codigo, valor, ahora):
                    for e in mezcla.filtrar(ev):
                        emitir(e, salida)
        for m in abiertos.values():
            for ev in m["proc"].tick(ahora):
                emitir(ev, salida)


TECLAS_PRUEBA = {
    "w": "up", "s": "down", "a": "left", "d": "right",
    "\x1b[A": "up", "\x1b[B": "down", "\x1b[D": "left", "\x1b[C": "right",
    "\r": "a", "\n": "a", " ": "a", "j": "a", "k": "b", "u": "x", "i": "y",
    "q": "lb", "e": "rb", "1": "lt", "3": "rt", "h": "home", "\x7f": "b",
    "m": "start", "n": "select", "z": "back_l", "c": "back_r",
}


def bucle_teclado(entrada=None, salida=None):
    """Modo de prueba: cada tecla genera press+release."""
    entrada = entrada or sys.stdin
    salida = salida or sys.stdout
    emitir({"ev": "connected", "nombre": "teclado", "bateria": None}, salida)
    try:
        es_tty = os.isatty(entrada.fileno())
    except (AttributeError, OSError, ValueError):
        es_tty = False
    viejo = None
    if es_tty:
        import termios
        import tty
        viejo = termios.tcgetattr(entrada.fileno())
        tty.setcbreak(entrada.fileno())
    try:
        while True:
            c = entrada.read(1)
            if not c:
                break
            if c == "\x1b":
                c += entrada.read(2)
            btn = TECLAS_PRUEBA.get(c)
            if btn:
                emitir({"ev": "press", "btn": btn}, salida)
                emitir({"ev": "release", "btn": btn}, salida)
    finally:
        if viejo is not None:
            import termios
            termios.tcsetattr(entrada.fileno(), termios.TCSADRAIN, viejo)
    emitir({"ev": "disconnected"}, salida)


def morir_con_el_padre():
    """Pide al kernel SIGTERM si muere el proceso padre (PR_SET_PDEATHSIG).

    Si Quickshell mata a puente.sh con SIGKILL, su trap no corre y el ayudante
    quedaba huérfano leyendo el mando. Solo Linux; si falla, se ignora."""
    try:
        import ctypes
        import signal
        libc = ctypes.CDLL(None, use_errno=True)
        libc.prctl(1, signal.SIGTERM, 0, 0, 0)  # 1 = PR_SET_PDEATHSIG
        if os.getppid() == 1:  # el padre ya había muerto antes del prctl
            sys.exit(0)
    except (OSError, AttributeError):
        pass


def main(argv=None):
    p = argparse.ArgumentParser(description="Ayudante del mando (JSON por línea en stdout)")
    p.add_argument("--dispositivo", help="ruta del event device (por defecto: autodetección)")
    p.add_argument("--teclado", action="store_true", help="modo de prueba leyendo teclas de stdin")
    p.add_argument("--crudo", action="store_true", help="muestra los eventos crudos en stderr")
    args = p.parse_args(argv)
    morir_con_el_padre()
    try:
        if args.teclado:
            bucle_teclado()
        else:
            bucle_dispositivo(args.dispositivo, crudo=args.crudo)
    except (KeyboardInterrupt, BrokenPipeError):
        pass
    return 0


if __name__ == "__main__":
    sys.exit(main())
