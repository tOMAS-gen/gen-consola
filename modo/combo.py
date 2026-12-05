#!/usr/bin/env python3
"""gen-consola · combinación del mando para alternar el Modo Entretenimiento.

Lee eventos del ayudante (contrato 1: una línea JSON por evento, p. ej.
{"ev":"press","btn":"select"}) y, cuando Select + Start + L3 están apretados a la
vez, ejecuta `modo/modo.sh alternar`.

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
import subprocess
import sys
import time

AQUI = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(AQUI)
COMBO = frozenset({"select", "start", "l3"})
ESPERA_ENTRE_DISPAROS = 2.0  # segundos: evita alternar dos veces seguidas


def log(*a):
    print("combo:", *a, file=sys.stderr, flush=True)


class Detector:
    """Lleva qué botones están apretados y avisa cuando se completa la combinación.

    Dispara una sola vez por pulsación: hay que soltar algún botón de la
    combinación antes de que pueda volver a disparar.
    """

    def __init__(self, combo=COMBO, espera=ESPERA_ENTRE_DISPAROS, reloj=time.monotonic):
        self.combo = combo
        self.espera = espera
        self.reloj = reloj
        self.apretados = set()
        self.armado = True
        self.ultimo = -1e9

    def evento(self, ev):
        """Procesa un evento (dict). Devuelve True si hay que alternar el modo."""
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
        if self.armado and self.combo <= self.apretados:
            self.armado = False
            ahora = self.reloj()
            if ahora - self.ultimo >= self.espera:
                self.ultimo = ahora
                return True
        return False


def alternar(args):
    cmd = [os.path.join(AQUI, "modo.sh"), "alternar"]
    if args.simular:
        cmd.append("--simular")
    if args.seco:
        log("alternaría:", " ".join(cmd))
        return
    log("ejecuto:", " ".join(cmd))
    # Sin esperar a que termine (on/off tarda un poco); la salida va a stderr.
    subprocess.Popen(cmd, stdout=sys.stderr, stderr=sys.stderr, start_new_session=True)


def lineas(args):
    """Genera líneas del ayudante: de stdin o lanzándolo (y relanzándolo si se cae)."""
    if args.stdin:
        yield from sys.stdin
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
        p = subprocess.Popen(cmd, stdout=subprocess.PIPE, text=True, bufsize=1)
        try:
            yield from p.stdout
        finally:
            p.terminate()
        log("el ayudante terminó (código %s); lo relanzo en 2 s" % p.wait())
        time.sleep(2)


def main():
    ap = argparse.ArgumentParser(description="Select+Start+L3 alterna el Modo Entretenimiento")
    ap.add_argument("--stdin", action="store_true", help="leer eventos de stdin")
    ap.add_argument("--dispositivo", help="se pasa a ayudante/mando.py")
    ap.add_argument("--simular", action="store_true", help="modo.sh alternar --simular")
    ap.add_argument("--seco", action="store_true", help="no ejecutar modo.sh, solo avisar")
    ap.add_argument("--reenviar", action="store_true", help="copiar los eventos a stdout")
    args = ap.parse_args()

    det = Detector()
    try:
        for linea in lineas(args):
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
