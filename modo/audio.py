#!/usr/bin/env python3
"""gen-consola · audio propio de la consola (sin tocar la salida por defecto del sistema).

  python3 modo/audio.py sink <patrón>     # imprime "id node.name" del sink de la TV (o nada)
  python3 modo/audio.py perfil <patrón>   # imprime "card_id perfil_índice" actual de la tarjeta de la TV
  python3 modo/audio.py rutear            # bucle: manda al sink "gen_consola" los streams de la consola

Mientras el modo está activo existe un sink virtual `gen_consola` («Consola (TV)»), creado por
modo.sh con pw-loopback, que reenvía a la salida HDMI de la TV. Su volumen es el de la consola
(LT/RT, menú Home, Sistema → Sonido) y no cambia el del resto del sistema.

`rutear` revisa cada segundo los streams de reproducción y manda a `gen_consola` (con
`pw-metadata <id> target.object gen_consola`, igual que pavucontrol) los que son de la consola:
procesos con GEN_CONSOLA=1 en el entorno (lo pone backend/accion.py al lanzar) o juegos de Steam
(SteamAppId/SteamGameId en el entorno). Cada stream se mueve una sola vez: si el usuario lo
cambia de salida a mano, se respeta. Sólo librería estándar.
"""
import json
import os
import subprocess
import sys
import time

SINK = "gen_consola"


def pw_dump():
    try:
        return json.loads(subprocess.run(["pw-dump"], capture_output=True, text=True,
                                         timeout=10).stdout or "[]")
    except (OSError, ValueError, subprocess.TimeoutExpired):
        return []


def props(o):
    return ((o.get("info") or {}).get("props") or {})


def sink_tv(objetos, patron):
    patron = patron.lower()
    for o in objetos:
        p = props(o)
        if p.get("media.class") != "Audio/Sink" or p.get("node.name") == SINK:
            continue
        texto = " ".join(str(p.get(k, "")) for k in ("node.name", "node.description", "node.nick")).lower()
        if patron in texto:
            return o["id"], p.get("node.name")
    return None, None


def perfil_tv(objetos, patron):
    """Tarjeta cuyo sink coincide con el patrón y su perfil activo."""
    sid, _ = sink_tv(objetos, patron)
    if sid is None:
        return None, None
    dev = next((props(o).get("device.id") for o in objetos if o["id"] == sid), None)
    for o in objetos:
        if o["id"] == dev:
            perfiles = ((o.get("info") or {}).get("params") or {}).get("Profile") or []
            if perfiles:
                return dev, perfiles[0].get("index")
    return None, None


def entorno(pid):
    try:
        with open(f"/proc/{pid}/environ", "rb") as f:
            return f.read().split(b"\0")
    except OSError:
        return []


def es_de_la_consola(pid):
    env = entorno(pid)
    return (b"GEN_CONSOLA=1" in env
            or any(v.startswith((b"SteamAppId=", b"SteamGameId=")) and not v.endswith(b"=0") for v in env))


def rutear():
    movidos = set()
    while True:
        objetos = pw_dump()
        if not any(props(o).get("node.name") == SINK for o in objetos):
            time.sleep(1)
            continue
        vivos = set()
        for o in objetos:
            p = props(o)
            if p.get("media.class") != "Stream/Output/Audio":
                continue
            vivos.add(o["id"])
            if o["id"] in movidos:
                continue
            pid = p.get("application.process.id") or p.get("pipewire.sec.pid")
            if pid and es_de_la_consola(pid):
                subprocess.run(["pw-metadata", str(o["id"]), "target.object", SINK],
                               capture_output=True)
                print("audio: stream %s (%s) → %s" % (o["id"], p.get("application.name"), SINK),
                      file=sys.stderr, flush=True)
            movidos.add(o["id"])   # se decide una sola vez por stream
        movidos &= vivos
        time.sleep(1)


def main(argv):
    if len(argv) >= 2 and argv[0] == "sink":
        sid, nombre = sink_tv(pw_dump(), argv[1])
        if sid is not None:
            print(sid, nombre)
    elif len(argv) >= 2 and argv[0] == "perfil":
        dev, idx = perfil_tv(pw_dump(), argv[1])
        if dev is not None:
            print(dev, idx)
    elif argv[:1] == ["rutear"]:
        try:
            rutear()
        except KeyboardInterrupt:
            pass
    else:
        print(__doc__, file=sys.stderr)
        return 2
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
