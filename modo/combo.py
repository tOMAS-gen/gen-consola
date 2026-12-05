#!/usr/bin/env python3
"""gen-consola · combinación del mando para entrar y salir del Modo Entretenimiento.

Lee eventos del ayudante (contrato 1: una línea JSON por evento, p. ej.
{"ev":"press","btn":"home"}) y, cuando **Home + Start** se mantienen juntos ~1 s:
  - con el modo apagado → `modo/modo.sh on`;
  - con el modo activo → `modo/modo.sh off`, pero solo si la consola está en su pantalla
    principal (la interfaz escribe "inicio" en ~/.cache/gen-consola/pantalla). Con un juego,
    película, app, diálogo o el menú Home abiertos se ignora (para salir está el menú Home).
Home solo (sin Start) lo maneja la interfaz: abre el menú al soltarlo.

Uso:
  python3 modo/combo.py                 # lanza ayudante/mando.py y lo escucha
  python3 modo/combo.py --stdin         # lee los eventos de stdin (pruebas / tubería)
  python3 ayudante/mando.py | python3 modo/combo.py --stdin --reenviar | otro
  python3 modo/combo.py --stdin --simular < eventos.jsonl

--simular  pasa --simular a modo.sh (no cambia nada del sistema).
--reenviar copia cada línea leída a stdout, para poder ponerlo en medio de una tubería.
--seco     no ejecuta modo.sh: solo escribe en stderr que lo haría.

Sólo librería estándar.
"""
import argparse
import json
import os
import select
import subprocess
import sys
import time

AQUI = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(AQUI)
COMBO = frozenset({"home", "start"})
MANTENER = 1.0               # segundos que hay que mantener la combinación
ESPERA_ENTRE_DISPAROS = 2.0  # segundos: evita alternar dos veces seguidas
CACHE = os.path.join(os.environ.get("GEN_CACHE") or os.path.join(
    os.environ.get("XDG_CACHE_HOME") or os.path.expanduser("~/.cache"), "gen-consola"))


def log(*a):
    print("combo:", *a, file=sys.stderr, flush=True)


class Detector:
    """Lleva qué botones están apretados y avisa cuando se completa la combinación.

    Dispara una sola vez por pulsación: hay que soltar algún botón de la
    combinación antes de que pueda volver a disparar.
    """

    def __init__(self, combo=COMBO, espera=ESPERA_ENTRE_DISPAROS, reloj=time.monotonic,
                 mantener=MANTENER):
        self.combo = combo
        self.espera = espera
        self.reloj = reloj
        self.mantener = mantener
        self.apretados = set()
        self.armado = True
        self.ultimo = -1e9
        self.desde = None        # cuándo se completó la combinación (o None)

    def evento(self, ev):
        """Procesa un evento (dict). Devuelve True si hay que alternar el modo."""
        self._actualizar(ev)
        return self.tick()

    def tick(self):
        """True si la combinación lleva apretada `mantener` segundos (una vez por pulsación)."""
        if self.desde is None or not self.armado:
            return False
        ahora = self.reloj()
        if ahora - self.desde < self.mantener:
            return False
        self.armado = False
        if ahora - self.ultimo >= self.espera:
            self.ultimo = ahora
            return True
        return False

    def proximo(self):
        """Segundos hasta que tick() pueda disparar (None si no hay nada pendiente)."""
        if self.desde is None or not self.armado:
            return None
        return max(0.0, self.desde + self.mantener - self.reloj())

    def _actualizar(self, ev):
        tipo, btn = ev.get("ev"), ev.get("btn")
        if tipo == "press" and btn:
            self.apretados.add(btn)
        elif tipo == "release" and btn:
            self.apretados.discard(btn)
            if btn in self.combo:
                self.armado = True
        elif tipo in ("disconnected", "connected"):
            self.apretados.clear()
            self.armado = True
        # "repeat" no cambia nada: el botón sigue apretado.
        if self.combo <= self.apretados:
            if self.desde is None:
                self.desde = self.reloj()
        else:
            self.desde = None


def accion_a_ejecutar(cache=CACHE):
    """"on", "off" o None (ignorar) según el estado del modo y la pantalla de la consola."""
    if not os.path.exists(os.path.join(cache, "estado.json")):
        return "on"
    try:
        with open(os.path.join(cache, "pantalla")) as f:
            pantalla = f.read().strip()
    except OSError:
        return "off"     # sin interfaz que informe (se cayó): dejar salir
    return "off" if pantalla == "inicio" else None


def alternar(args):
    que = accion_a_ejecutar()
    if que is None:
        log("combinación ignorada: la consola no está en Inicio (usá el menú Home para salir)")
        return
    cmd = [os.path.join(AQUI, "modo.sh"), que]
    if args.simular:
        cmd.append("--simular")
    if args.seco:
        log("alternaría:", " ".join(cmd))
        return
    log("ejecuto:", " ".join(cmd))
    # Sin esperar a que termine (on/off tarda un poco); la salida va a stderr.
    subprocess.Popen(cmd, stdout=sys.stderr, stderr=sys.stderr, start_new_session=True)


def leer_con_espera(archivo, det):
    """Líneas de `archivo`; None cuando vence el tiempo de mantener la combinación."""
    fd = archivo.fileno()
    buf = b""
    while True:
        espera = det.proximo()
        listos = select.select([fd], [], [], espera)[0]
        if not listos:
            yield None
            continue
        datos = os.read(fd, 4096)
        if not datos:
            if buf:
                yield buf.decode("utf-8", "replace")
            return
        buf += datos
        while b"\n" in buf:
            linea, buf = buf.split(b"\n", 1)
            yield linea.decode("utf-8", "replace") + "\n"


def lineas(args, det):
    """Genera líneas del ayudante: de stdin o lanzándolo (y relanzándolo si se cae)."""
    if args.stdin:
        yield from leer_con_espera(sys.stdin, det)
        return
    cmd = [sys.executable, os.path.join(REPO, "ayudante", "mando.py")]
    if args.dispositivo:
        cmd += ["--dispositivo", args.dispositivo]
    while True:
        if not os.path.exists(cmd[1]):
            log("no existe", cmd[1], "- reintento en 5 s")
            time.sleep(5)
            continue
        log("lanzo:", " ".join(cmd))
        p = subprocess.Popen(cmd, stdout=subprocess.PIPE)
        try:
            yield from leer_con_espera(p.stdout, det)
        finally:
            p.terminate()
        log("el ayudante terminó (código %s); lo relanzo en 2 s" % p.wait())
        time.sleep(2)


def main():
    ap = argparse.ArgumentParser(description="Home + Start (1 s) entra o sale del Modo Entretenimiento")
    ap.add_argument("--stdin", action="store_true", help="leer eventos de stdin")
    ap.add_argument("--dispositivo", help="se pasa a ayudante/mando.py")
    ap.add_argument("--simular", action="store_true", help="modo.sh alternar --simular")
    ap.add_argument("--seco", action="store_true", help="no ejecutar modo.sh, solo avisar")
    ap.add_argument("--reenviar", action="store_true", help="copiar los eventos a stdout")
    args = ap.parse_args()

    det = Detector()
    try:
        for linea in lineas(args, det):
            if linea is None:          # pasó el tiempo sin eventos: ¿se cumplió el segundo?
                if det.tick():
                    alternar(args)
                continue
            if args.reenviar:
                sys.stdout.write(linea)
                sys.stdout.flush()
            linea = linea.strip()
            if not linea:
                continue
            try:
                ev = json.loads(linea)
            except ValueError:
                log("línea que no es JSON, la ignoro:", linea[:80])
                continue
            if isinstance(ev, dict) and det.evento(ev):
                alternar(args)
    except KeyboardInterrupt:
        pass


if __name__ == "__main__":
    main()
