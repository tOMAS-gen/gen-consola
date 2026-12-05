#!/usr/bin/env python3
"""Manejar con el mando las ventanas que no son de la consola en la TV (gen-consola).

Lanzadores de juegos, «Iniciando…» de Steam, diálogos de shaders, anticheat: ventanas pensadas
para mouse y teclado. modo/tv-ventanas.lua las pone en la TV con la etiqueta «gen-mando»; cuando
una de esas tiene el foco (y la consola está detrás, ~/.cache/gen-consola/pantalla = juego) este
ayudante se activa solo. Home + Y lo prende o apaga a mano para cualquier ventana de la TV.

Dos formas, se cambia con Y (y se ve en pantalla, lo dibuja la interfaz):
  teclas  cruceta/stick izq. arriba/abajo = Shift+Tab/Tab, izq/der = flechas, LB/RB = Shift+Tab/Tab,
          A = Enter, X = Espacio, B = Escape
  cursor  stick derecho (o izquierdo) mueve un mini cursor dentro de la ventana, A = clic,
          X = clic derecho, B = Escape, cruceta = flechas

Cómo, sin tocar el cursor del escritorio: las teclas y el cursor se mandan con XTest a XWayland
(libXtst por ctypes). Xwayland corre sin -enable-ei-portal, así que XTest queda adentro de X:
los clientes X (Steam, Proton/Wine) lo reciben y el cursor de Hyprland (el del mouse de Tomi en
el ViewSonic) no se mueve. Probado: `hyprctl cursorpos` no cambia. uinput (/dev/uinput es
escribible por ACL) y `movecursor` se descartaron: mueven el único cursor del asiento.
Límite: no sirve para ventanas Wayland nativas (se avisa con "compatible": false).

Además informa cuántas ventanas hay en la TV, para que la interfaz siga el ciclo de vida de lo
que abrió (se oculta cuando aparece algo y vuelve a Inicio cuando se cierra todo).

Salida (una línea JSON por cambio, como ayudante/mando.py):
  {"ev":"puntero","activo":true,"modo":"teclas"|"cursor","x":0.5,"y":0.5,"titulo":"...","compatible":true}
  {"ev":"tv","ventanas":1,"titulo":"...","clase":"..."}

Uso: python3 ayudante/puntero.py [--salida HDMI-A-1] [--seco]   (--seco: no manda nada a X)
"""
import argparse
import ctypes
import ctypes.util
import json
import os
import select
import socket
import subprocess
import sys
import time

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import mando  # noqa: E402

ZONA_MUERTA = 0.18
VELOCIDAD = 0.9          # fracción de la ventana por segundo con el stick a fondo
TICK = 1 / 60

TECLAS = {
    "teclas": {"up": "Shift+Tab", "down": "Tab", "left": "Left", "right": "Right",
               "lb": "Shift+Tab", "rb": "Tab", "a": "Return", "x": "space", "b": "Escape"},
    "cursor": {"up": "Up", "down": "Down", "left": "Left", "right": "Right",
               "lb": "Shift+Tab", "rb": "Tab", "a": "clic1", "x": "clic3", "b": "Escape"},
}


def emitir(obj, salida=None):
    mando.emitir(obj, salida)


def leer_pantalla():
    d = os.environ.get("GEN_CACHE") or os.path.join(
        os.environ.get("XDG_CACHE_HOME") or os.path.expanduser("~/.cache"), "gen-consola")
    try:
        with open(os.path.join(d, "pantalla")) as f:
            return f.read().strip()
    except OSError:
        return "juego"


# ---------------------------------------------------------------- lógica (sin E/S)
class Puntero:
    """Estado del modo puntero. Recibe Hyprland y el mando; devuelve acciones y eventos."""

    def __init__(self, tv):
        self.tv = tv
        self.mon = None          # monitor de la TV (hyprctl monitors -j)
        self.xr = None           # rectángulo de la TV en coordenadas de X (xrandr)
        self.objetivo = None     # cliente de Hyprland a manejar
        self.activa = None       # cliente con el foco
        self.auto = False
        self.forzado = False
        self.apagados = set()    # direcciones donde Tomi apagó el modo automático
        self.modo = "teclas"
        self.fx = self.fy = 0.5
        self.home = False
        self.pantalla = "juego"
        self.n_tv = None
        self.lista_tv = []
        self._ultimo = None

    # -- Hyprland ------------------------------------------------------------
    def en_tv(self, c):
        ws = self.mon and (self.mon.get("activeWorkspace") or {}).get("id")
        return bool(c and self.mon and c.get("monitor") == self.mon.get("id")
                    and (c.get("workspace") or {}).get("id") == ws
                    and c.get("mapped", True) and not c.get("hidden"))

    def hypr(self, clientes, activa, monitores, xr=None):
        """Actualiza con hyprctl clients/activewindow/monitors. Devuelve eventos a emitir."""
        self.mon = next((m for m in monitores if m.get("name") == self.tv), None)
        if xr is not None:
            self.xr = xr
        self.activa = activa if activa and activa.get("address") else None
        en_tv = [c for c in clientes if self.en_tv(c)]
        en_tv.sort(key=lambda c: c.get("focusHistoryID", 99))
        self.lista_tv = en_tv
        eventos = []
        if len(en_tv) != self.n_tv:
            self.n_tv = len(en_tv)
            arriba = en_tv[0] if en_tv else {}
            eventos.append({"ev": "tv", "ventanas": len(en_tv), "titulo": arriba.get("title", ""),
                            "clase": arriba.get("class", "")})
        nuevo = None
        if self.activa and self.en_tv(self.activa):
            nuevo = self.activa
        elif self.forzado and en_tv:
            nuevo = en_tv[0]
        if (nuevo or {}).get("address") != (self.objetivo or {}).get("address"):
            self.fx = self.fy = 0.5
            self.modo = "teclas"
            if not nuevo:
                self.forzado = False
        self.objetivo = nuevo
        self.auto = bool(nuevo and any(str(t).startswith("gen-mando") for t in nuevo.get("tags", [])))
        return eventos + self.estado()

    @property
    def activo(self):
        if not self.objetivo or self.pantalla not in ("juego", ""):
            return False
        return self.forzado or (self.auto and self.objetivo["address"] not in self.apagados)

    def coords(self):
        """(x, y) del cursor: fracción de la TV para la interfaz y píxeles de X para XTest."""
        o, m = self.objetivo, self.mon
        if not o or not m:
            return None
        escala = m.get("scale") or 1
        ancho, alto = m["width"] / escala, m["height"] / escala
        lx = o["at"][0] - m["x"] + self.fx * o["size"][0]
        ly = o["at"][1] - m["y"] + self.fy * o["size"][1]
        tv = (max(0.0, min(1.0, lx / ancho)), max(0.0, min(1.0, ly / alto)))
        xr = self.xr or {"x": m["x"], "y": m["y"], "w": ancho, "h": alto}
        x = (round(xr["x"] + lx * xr["w"] / ancho), round(xr["y"] + ly * xr["h"] / alto))
        return tv, x

    def estado(self):
        c = self.coords() if self.activo else None
        e = {"ev": "puntero", "activo": self.activo, "modo": self.modo,
             "x": round(c[0][0], 4) if c else 0.5, "y": round(c[0][1], 4) if c else 0.5,
             "titulo": (self.objetivo or {}).get("title", "") if self.activo else "",
             "compatible": bool((self.objetivo or {}).get("xwayland", True))}
        if e == self._ultimo:
            return []
        self._ultimo = e
        return [e]

    # -- mando ---------------------------------------------------------------
    def boton(self, ev, pantalla=None):
        """Evento del contrato 1 → (acciones, eventos). Acciones: ("foco", dir), ("tecla", k),
        ("clic", n), ("mover", x, y)."""
        if pantalla is not None:
            self.pantalla = pantalla
        tipo, btn = ev.get("ev"), ev.get("btn")
        if tipo == "disconnected":
            self.home = False
            return [], []
        if btn == "home" and tipo in ("press", "release"):
            self.home = tipo == "press"
            return [], []
        if tipo == "press" and btn == "y" and self.home:
            if self.activo:
                self.forzado = False
                if self.objetivo:
                    self.apagados.add(self.objetivo["address"])
            elif self.objetivo or self.lista_tv:
                self.forzado = True
                self.objetivo = self.objetivo or self.lista_tv[0]
                self.apagados.discard(self.objetivo["address"])
            return [], self.estado()
        if not self.activo or self.home:
            return [], []
        if tipo == "press" and btn == "y":
            self.modo = "cursor" if self.modo == "teclas" else "teclas"
            acciones = []
            if self.modo == "cursor":
                acciones = self._asegurar_foco() + [("mover",) + self.coords()[1]]
            return acciones, self.estado()
        if tipo == "press" or (tipo == "repeat" and btn in ("up", "down", "left", "right")):
            k = TECLAS[self.modo].get(btn)
            if not k:
                return [], []
            acciones = self._asegurar_foco()
            if k.startswith("clic"):
                acciones += [("mover",) + self.coords()[1], ("clic", int(k[4:]))]
            else:
                acciones.append(("tecla", k))
            return acciones, []
        return [], []

    def stick(self, sx, sy, dt):
        """Stick (-1..1) durante dt segundos → (acciones, eventos)."""
        if not self.activo or self.modo != "cursor":
            return [], []

        def curva(v):
            a = abs(v)
            if a < ZONA_MUERTA:
                return 0.0
            return (1 if v > 0 else -1) * ((a - ZONA_MUERTA) / (1 - ZONA_MUERTA)) ** 2
        vx, vy = curva(sx), curva(sy)
        if not vx and not vy:
            return [], []
        o = self.objetivo
        # misma velocidad en píxeles en los dos ejes aunque la ventana no sea cuadrada
        lado = max(1, min(o["size"]))
        self.fx = max(0.0, min(1.0, self.fx + vx * VELOCIDAD * dt * lado / max(1, o["size"][0])))
        self.fy = max(0.0, min(1.0, self.fy + vy * VELOCIDAD * dt * lado / max(1, o["size"][1])))
        return [("mover",) + self.coords()[1]], self.estado()

    def _asegurar_foco(self):
        if self.objetivo and (self.activa or {}).get("address") != self.objetivo["address"]:
            return [("foco", self.objetivo["address"])]
        return []


# ---------------------------------------------------------------- XTest (ctypes)
class XTest:
    """Teclas y cursor falsos dentro de XWayland (no mueven el cursor de Hyprland)."""

    def __init__(self):
        x11 = ctypes.CDLL(ctypes.util.find_library("X11") or "libX11.so.6")
        xtst = ctypes.CDLL(ctypes.util.find_library("Xtst") or "libXtst.so.6")
        x11.XOpenDisplay.restype = ctypes.c_void_p
        x11.XOpenDisplay.argtypes = [ctypes.c_char_p]
        x11.XFlush.argtypes = [ctypes.c_void_p]
        x11.XStringToKeysym.restype = ctypes.c_ulong
        x11.XStringToKeysym.argtypes = [ctypes.c_char_p]
        x11.XKeysymToKeycode.restype = ctypes.c_ubyte
        x11.XKeysymToKeycode.argtypes = [ctypes.c_void_p, ctypes.c_ulong]
        xtst.XTestFakeMotionEvent.argtypes = [ctypes.c_void_p, ctypes.c_int, ctypes.c_int,
                                              ctypes.c_int, ctypes.c_ulong]
        xtst.XTestFakeButtonEvent.argtypes = [ctypes.c_void_p, ctypes.c_uint, ctypes.c_int,
                                              ctypes.c_ulong]
        xtst.XTestFakeKeyEvent.argtypes = [ctypes.c_void_p, ctypes.c_uint, ctypes.c_int,
                                           ctypes.c_ulong]
        self.x11, self.xtst = x11, xtst
        self.d = x11.XOpenDisplay(None)
        if not self.d:
            raise OSError("no se pudo abrir el display de X (¿XWayland corriendo? DISPLAY=%s)"
                          % os.environ.get("DISPLAY"))

    def mover(self, x, y):
        self.xtst.XTestFakeMotionEvent(self.d, -1, int(x), int(y), 0)
        self.x11.XFlush(self.d)

    def clic(self, n):
        self.xtst.XTestFakeButtonEvent(self.d, n, 1, 0)
        self.xtst.XTestFakeButtonEvent(self.d, n, 0, 0)
        self.x11.XFlush(self.d)

    def tecla(self, combo):
        codigos = []
        for nombre in combo.split("+"):
            nombre = {"Shift": "Shift_L", "Ctrl": "Control_L", "Alt": "Alt_L"}.get(nombre, nombre)
            ks = self.x11.XStringToKeysym(nombre.encode())
            kc = self.x11.XKeysymToKeycode(self.d, ks) if ks else 0
            if not kc:
                raise ValueError("tecla desconocida: " + nombre)
            codigos.append(kc)
        for kc in codigos:
            self.xtst.XTestFakeKeyEvent(self.d, kc, 1, 0)
        for kc in reversed(codigos):
            self.xtst.XTestFakeKeyEvent(self.d, kc, 0, 0)
        self.x11.XFlush(self.d)


# ---------------------------------------------------------------- Hyprland
def hyprctl_json(*args):
    try:
        r = subprocess.run(["hyprctl", "-j", *args], capture_output=True, text=True, timeout=3)
        return json.loads(r.stdout or "null")
    except (OSError, subprocess.SubprocessError, ValueError):
        return None


def x_de_la_tv(tv):
    """Rectángulo de la salida en coordenadas de X (XWayland lo publica por RandR)."""
    try:
        r = subprocess.run(["xrandr", "--listmonitors"], capture_output=True, text=True, timeout=3)
    except (OSError, subprocess.SubprocessError):
        return None
    for linea in r.stdout.splitlines():
        partes = linea.split()
        if len(partes) >= 4 and partes[-1] == tv:
            geo = partes[2]   # 2560/1110x1440/620+1920+0
            try:
                tam, x, y = geo.split("+")[0], geo.split("+")[1], geo.split("+")[2]
                w, h = tam.split("x")
                return {"x": int(x), "y": int(y), "w": int(w.split("/")[0]), "h": int(h.split("/")[0])}
            except (IndexError, ValueError):
                return None
    return None


def abrir_socket2():
    sig = os.environ.get("HYPRLAND_INSTANCE_SIGNATURE")
    base = os.environ.get("XDG_RUNTIME_DIR", "/run/user/%d" % os.getuid())
    if not sig:
        return None
    s = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
    try:
        s.connect(os.path.join(base, "hypr", sig, ".socket2.sock"))
    except OSError:
        s.close()
        return None
    s.setblocking(False)
    return s


def enfocar(direccion):
    subprocess.run(["hyprctl", "eval", "hl.dispatch(hl.dsp.focus({ window = 'address:%s' }))"
                    % direccion], capture_output=True, timeout=3)


# ---------------------------------------------------------------- bucle
def ejecutar(acciones, x, seco):
    for a in acciones:
        if seco:
            sys.stderr.write("puntero: %s\n" % (a,))
            continue
        try:
            if a[0] == "foco":
                enfocar(a[1])
                time.sleep(0.05)
            elif x is None:
                continue
            elif a[0] == "tecla":
                x.tecla(a[1])
            elif a[0] == "clic":
                x.clic(a[1])
            elif a[0] == "mover":
                x.mover(a[1], a[2])
        except (OSError, ValueError, subprocess.SubprocessError) as e:
            sys.stderr.write("puntero: %s falló: %s\n" % (a[0], e))


def bucle(tv, seco=False, salida=None):
    p = Puntero(tv)
    x = None
    if not seco:
        try:
            x = XTest()
        except OSError as e:
            sys.stderr.write("puntero: sin XTest (%s): solo se informa el estado\n" % e)
    sock, pendiente_hypr, buf = None, True, b""
    abiertos, proxima_busqueda, ejes = {}, 0.0, {}
    ultimo_tick = time.monotonic()
    proximo_hypr = 0.0

    def salir(eventos):
        for e in eventos:
            emitir(e, salida)

    while True:
        ahora = time.monotonic()
        if sock is None and ahora >= proxima_busqueda:
            sock = abrir_socket2()
            pendiente_hypr = True
        if ahora >= proxima_busqueda:
            proxima_busqueda = ahora + 1.0
            for ruta in mando.buscar_dispositivos():
                real = os.path.realpath(ruta)
                if real not in abiertos:
                    try:
                        abiertos[real] = mando._abrir_mando(real)
                    except OSError:
                        pass
        if pendiente_hypr and ahora >= proximo_hypr:
            pendiente_hypr = False
            proximo_hypr = ahora + 0.15
            clientes = hyprctl_json("clients") or []
            activa = hyprctl_json("activewindow") or {}
            monitores = hyprctl_json("monitors") or []
            p.pantalla = leer_pantalla()
            salir(p.hypr(clientes, activa, monitores, x_de_la_tv(tv) if x else None))

        moviendo = p.activo and p.modo == "cursor" and any(abs(v) > mando.ZONA_MUERTA_SUELTA / 2 for v in ejes.values())
        espera = 1.0
        if pendiente_hypr:
            espera = max(0.0, proximo_hypr - ahora)
        if moviendo:
            espera = min(espera, TICK)
        for m in abiertos.values():
            venc = m["proc"].proximo_vencimiento()
            if venc is not None:
                espera = min(espera, max(0.0, venc - ahora))
        fds = {m["fd"]: real for real, m in abiertos.items()}
        lista = list(fds) + ([sock] if sock else [])
        listos = select.select(lista, [], [], espera)[0] if lista else (time.sleep(espera) or [])
        ahora = time.monotonic()
        for f in listos:
            if f is sock:
                try:
                    datos = sock.recv(65536)
                except BlockingIOError:
                    continue
                except OSError:
                    datos = b""
                if not datos:
                    sock.close()
                    sock = None
                    continue
                buf += datos
                *lineas, buf = buf.split(b"\n")
                for linea in lineas:
                    nombre = linea.split(b">>")[0]
                    if nombre in (b"activewindowv2", b"openwindow", b"closewindow", b"movewindowv2",
                                  b"workspacev2", b"focusedmonv2", b"windowtitlev2", b"changefloatingmode",
                                  b"fullscreen", b"monitoraddedv2", b"monitorremovedv2"):
                        pendiente_hypr = True
                continue
            real = fds[f]
            m = abiertos[real]
            try:
                datos = os.read(f, mando.TAM_EVENTO * 64)
                if not datos:
                    raise OSError("fin de archivo")
            except BlockingIOError:
                continue
            except OSError:
                os.close(f)
                del abiertos[real]
                ejes.clear()
                acc, ev = p.boton({"ev": "disconnected"})
                continue
            datos = m["pendiente"] + datos
            corte = len(datos) - len(datos) % mando.TAM_EVENTO
            m["pendiente"] = datos[corte:]
            for tipo, codigo, valor in mando.decodificar(datos[:corte]):
                if tipo == mando.EV_ABS and codigo in (mando.ABS_RX, mando.ABS_RY, mando.ABS_X, mando.ABS_Y):
                    mn, mx = m["proc"].rangos.get(codigo, (-32768, 32767))
                    ejes[(real, codigo)] = mando.normalizar(valor, mn, mx, centrado=True)
                for ev in m["proc"].procesar(tipo, codigo, valor, ahora):
                    pantalla = leer_pantalla() if ev.get("ev") == "press" else None
                    # en modo cursor el stick izquierdo mueve el cursor, no manda flechas
                    if (p.activo and p.modo == "cursor" and ev.get("btn") in ("up", "down", "left", "right")
                            and m["proc"].fuentes.get(ev["btn"]) and
                            all(f[0] == "abs" and f[1] in (mando.ABS_X, mando.ABS_Y)
                                for f in m["proc"].fuentes[ev["btn"]])):
                        continue
                    acc, evs = p.boton(ev, pantalla)
                    ejecutar(acc, x, seco)
                    salir(evs)
        for m in abiertos.values():
            for ev in m["proc"].tick(ahora):
                acc, evs = p.boton(ev)
                ejecutar(acc, x, seco)
                salir(evs)
        dt, ultimo_tick = ahora - ultimo_tick, ahora
        if p.activo and p.modo == "cursor":
            def eje(cod):
                vals = [v for (r, c), v in ejes.items() if c == cod]
                return max(vals, key=abs) if vals else 0.0
            sx = eje(mando.ABS_RX) if abs(eje(mando.ABS_RX)) >= abs(eje(mando.ABS_X)) else eje(mando.ABS_X)
            sy = eje(mando.ABS_RY) if abs(eje(mando.ABS_RY)) >= abs(eje(mando.ABS_Y)) else eje(mando.ABS_Y)
            acc, evs = p.stick(sx, sy, min(dt, 0.1))
            ejecutar(acc, x, seco)
            salir(evs)


def main(argv=None):
    a = argparse.ArgumentParser(description="Modo puntero del mando para ventanas en la TV")
    a.add_argument("--salida", default=os.environ.get("GEN_SALIDA_TV"),
                   help="salida de la TV (por defecto config/preferencias.json o HDMI-A-1)")
    a.add_argument("--seco", action="store_true", help="no manda nada a X, solo lo anota en stderr")
    args = a.parse_args(argv)
    tv = args.salida
    if not tv:
        try:
            with open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "config",
                                   "preferencias.json")) as f:
                tv = json.load(f).get("salida_tv")
        except (OSError, ValueError):
            pass
    mando.morir_con_el_padre()
    try:
        bucle(tv or "HDMI-A-1", seco=args.seco)
    except (KeyboardInterrupt, BrokenPipeError):
        pass
    return 0


if __name__ == "__main__":
    sys.exit(main())
