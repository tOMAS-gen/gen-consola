#!/usr/bin/env python3
"""Acciones del modo consola (contrato sección 3).

Uso: python3 backend/accion.py [--simular] <comando> [args]
  abrir juego <id> | abrir app <origen> <id> | abrir archivo <ruta>
  cerrar | volumen <0..1|+0.05|-0.05> | silencio | pantalla <modo>
  instalar apk <ruta>   (arranca la sesión de Waydroid si hace falta; responde el paquete nuevo)
Responde {"ok": true} o {"ok": false, "error": "..."}.
Con --simular responde {"ok": true, "simulado": true, "comandos": [...]} sin ejecutar nada.
"""
import json
import os
import re
import shlex
import shutil
import subprocess
import sys
import time
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import datos  # noqa: E402
from comun import dir_config, ejecutar, imprimir, leer_json, preferencias, registrar_uso  # noqa: E402


class ErrorAccion(Exception):
    pass


# ---------------------------------------------------------------- lanzar
def en_tv(cmd, prefs, pantalla_completa=True):
    """Envuelve un comando para que Hyprland abra su ventana en la TV.
    GEN_CONSOLA=1 marca el proceso (y sus hijos) como de la consola: con el modo activo,
    modo/tv-ventanas.lua deja en la TV solo las ventanas con esa marca."""
    if not shutil.which("hyprctl"):
        return cmd
    # Hyprland 0.57+ con config en Lua: 'hyprctl dispatch exec "[reglas] ..."' ya no existe;
    # se usa hl.exec_cmd(cmd, reglas). El comando va entre corchetes largos de Lua.
    linea = "env GEN_CONSOLA=1 " + shlex.join(cmd)
    if "]==]" in linea:
        raise ErrorAccion("comando con ']==]': no se puede pasar a Hyprland")
    reglas = f'monitor = "{prefs["salida_tv"]}"' + (", fullscreen = true" if pantalla_completa else "")
    return ["hyprctl", "eval", f"hl.exec_cmd([==[{linea}]==], {{ {reglas} }})"]


def correr(cmds, simular, desacoplar=False):
    """Ejecuta (o simula) una lista de comandos. Devuelve la respuesta JSON."""
    if simular:
        return {"ok": True, "simulado": True, "comandos": cmds}
    for cmd in cmds:
        try:
            if desacoplar and cmd[0] != "hyprctl":
                subprocess.Popen(cmd, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL,
                                 stderr=subprocess.DEVNULL, start_new_session=True)
                continue
            r = subprocess.run(cmd, capture_output=True, text=True, timeout=10)
        except (OSError, subprocess.SubprocessError) as e:
            raise ErrorAccion(f"falló {cmd[0]}: {e}")
        salida = (r.stdout + r.stderr).strip()
        # hyprctl devuelve 0 aunque falle; responde "ok" si salió bien.
        if r.returncode != 0 or _hyprctl_fallo(cmd, salida):
            raise ErrorAccion(f"falló {shlex.join(cmd)}: {salida[:200]}")
    return {"ok": True}


def _hyprctl_fallo(cmd, salida):
    """hyprctl sale con 0 aunque falle: dispatch/keyword responden "ok";
    eval puede no imprimir nada, así que solo se toma como fallo un error explícito."""
    if cmd[0] != "hyprctl" or not salida or salida == "ok":
        return False
    if len(cmd) > 1 and cmd[1] == "eval":
        return bool(re.search(r"error|invalid|fail|not enough", salida, re.IGNORECASE))
    return True


def comando_navegador(url):
    if os.path.exists("/var/lib/flatpak/exports/bin/com.google.Chrome") or \
            os.path.exists(os.path.expanduser("~/.local/share/flatpak/exports/bin/com.google.Chrome")):
        return ["flatpak", "run", "com.google.Chrome", f"--app={url}", "--start-fullscreen"]
    for b in ("google-chrome", "google-chrome-stable", "chromium", "chromium-browser"):
        if shutil.which(b):
            return [b, f"--app={url}", "--start-fullscreen"]
    return ["xdg-open", url]


MARCA_LANZAMIENTO = ["hyprctl", "eval", "GEN_CONSOLA_LANZANDO = os.time()"]


def lanzar_steam(url, simular):
    """Pasa una URL steam:// al Steam que corre (o lo arranca).

    Antes avisa a modo/tv-ventanas.lua que la consola está lanzando algo de Steam: durante 2 minutos
    las ventanas de Steam sin título conocido («Iniciando…» recién abierta, diálogos) van a la TV
    en vez de ocultarse. La marca es de mejor esfuerzo: si falla, se lanza igual."""
    cmd = ["steam", url]
    marca = [MARCA_LANZAMIENTO] if shutil.which("hyprctl") else []
    if simular:
        return correr(marca + [cmd], simular)
    for m in marca:
        try:
            subprocess.run(m, capture_output=True, timeout=5)
        except (OSError, subprocess.SubprocessError):
            pass
    return correr([cmd], simular, desacoplar=True)


def abrir_juego(appid, prefs, simular):
    if not re.fullmatch(r"\d+", appid):
        raise ErrorAccion(f"id de juego inválido: {appid}")
    res = lanzar_steam(f"steam://rungameid/{appid}", simular)
    if not simular:
        j = next((j for j in datos.juegos() if j["id"] == appid), {})
        registrar_uso("juego", id=appid, origen="steam", nombre=j.get("nombre", appid),
                      portada=j.get("portada"), heroe=j.get("heroe"))
    return res


def abrir_app(origen, app_id, prefs, simular):
    curadas = leer_json(dir_config() / "apps.json", [])
    entrada = next((a for a in curadas if a.get("origen") == origen and a.get("id") == app_id), None)
    if entrada is None and origen == "android" and re.fullmatch(r"[A-Za-z0-9_.]+", app_id):
        entrada = {"origen": "android", "id": app_id}  # instalada en Waydroid, aunque no esté curada
    if entrada is None:
        raise ErrorAccion(f"app no está en config/apps.json: {origen} {app_id}")
    if entrada.get("especial") == "bigpicture":
        # La ventana de Big Picture la crea el Steam que ya corre (no hereda reglas ni GEN_CONSOLA):
        # modo/tv-ventanas.lua la reconoce por el título y la pone en la TV a pantalla completa.
        res = lanzar_steam("steam://open/bigpicture", simular)
        if not simular:
            registrar_uso("app", id=app_id, origen=origen, nombre=entrada.get("nombre", app_id))
        return res
    if entrada.get("comando"):
        cmd = list(entrada["comando"])
    elif origen == "desktop":
        if not datos.buscar_desktop(app_id):
            raise ErrorAccion(f"no se encontró {app_id}.desktop")
        cmd = ["gtk-launch", app_id]
    elif origen == "web":
        if not entrada.get("url"):
            raise ErrorAccion(f"la app web {app_id} no tiene url")
        cmd = comando_navegador(entrada["url"])
    elif origen == "android":
        if not datos.waydroid_instalado():
            raise ErrorAccion("waydroid-no-instalado")
        cmd = ["waydroid", "app", "launch", app_id]
    else:
        raise ErrorAccion(f"origen desconocido: {origen}")
    res = correr([en_tv(cmd, prefs)], simular, desacoplar=True)
    if not simular:
        registrar_uso("app", id=app_id, origen=origen, nombre=entrada.get("nombre", app_id))
    return res


def abrir_archivo(ruta, prefs, simular):
    p = Path(ruta).expanduser().resolve()
    if not p.is_file():
        raise ErrorAccion(f"no existe el archivo: {ruta}")
    tipo = datos.tipo_archivo(p.name)
    if tipo in ("video", "audio") and shutil.which("mpv"):
        cmd = ["mpv", "--fs", f"--fs-screen-name={prefs['salida_tv']}", str(p)]
    elif tipo in ("video", "audio") and shutil.which("vlc"):
        cmd = ["vlc", "--fullscreen", str(p)]
    else:
        cmd = ["xdg-open", str(p)]
    res = correr([en_tv(cmd, prefs, pantalla_completa=tipo in ("video", "imagen"))],
                 simular, desacoplar=True)
    if not simular:
        registrar_uso("archivo", nombre=p.name, ruta=str(p), tipo_archivo=tipo)
    return res


# ---------------------------------------------------------------- cerrar
def ventana_en_tv(prefs):
    """Dirección de la ventana con foco más reciente en el workspace de la TV."""
    try:
        monitores = json.loads(ejecutar(["hyprctl", "-j", "monitors"]) or "[]")
        clientes = json.loads(ejecutar(["hyprctl", "-j", "clients"]) or "[]")
    except ValueError:
        return None
    tv = next((m for m in monitores if m.get("name") == prefs["salida_tv"]), None)
    if not tv:
        return None
    ws = tv["activeWorkspace"]["id"]
    candidatas = [c for c in clientes
                  if c.get("workspace", {}).get("id") == ws and c.get("mapped", True)]
    candidatas.sort(key=lambda c: c.get("focusHistoryID", 99))
    return candidatas[0] if candidatas else None


def cerrar(prefs, simular):
    v = ventana_en_tv(prefs)
    if not v:
        raise ErrorAccion("no hay nada abierto en la TV")
    lua = f"hl.dispatch(hl.dsp.window.close({{ window = 'address:{v['address']}' }}))"
    res = correr([["hyprctl", "eval", lua]], simular)
    res["ventana"] = {"clase": v.get("class"), "titulo": v.get("title")}
    return res


# ---------------------------------------------------------------- audio
def valor_volumen(arg):
    m = re.fullmatch(r"([+-]?)(\d*\.?\d+)", arg or "")
    if not m:
        raise ErrorAccion(f"volumen inválido: {arg}")
    signo, num = m.group(1), float(m.group(2))
    if not signo and not 0 <= num <= 1:
        raise ErrorAccion("el volumen absoluto va de 0 a 1")
    if signo:
        return f"{num:g}{signo}"  # formato wpctl: 0.05+ / 0.05-
    return f"{num:g}"


def volumen(arg, prefs, simular):
    valor = valor_volumen(arg)
    sid, _ = datos.sink_tv(prefs)
    if sid is None:
        raise ErrorAccion("no se encontró la salida de audio de la TV")
    return correr([["wpctl", "set-volume", "-l", "1.0", str(sid), valor]], simular)


def silencio(prefs, simular):
    sid, _ = datos.sink_tv(prefs)
    if sid is None:
        raise ErrorAccion("no se encontró la salida de audio de la TV")
    return correr([["wpctl", "set-mute", str(sid), "toggle"]], simular)


# ---------------------------------------------------------------- pantalla
def pantalla(modo, prefs, simular):
    info = datos.pantalla(prefs)
    if not info["conectada"]:
        raise ErrorAccion(f"la salida {prefs['salida_tv']} no está conectada")
    if modo not in info["modos"]:
        raise ErrorAccion(f"modo no soportado por la TV: {modo}")
    try:
        mon = next(m for m in json.loads(ejecutar(["hyprctl", "-j", "monitors"]) or "[]")
                   if m.get("name") == prefs["salida_tv"])
        pos, escala = f"{mon['x']}x{mon['y']}", str(mon["scale"])
    except (StopIteration, ValueError, KeyError):
        pos, escala = "auto", "1"
    # Hyprland 0.57+ con config en Lua: 'hyprctl keyword monitor' no aplica;
    # se usa la misma línea que modo/modo.sh (lua_monitor).
    lua = (f'hl.monitor({{ output = "{prefs["salida_tv"]}", mode = "{modo}", '
           f'position = "{pos}", scale = "{escala}" }})')
    return correr([["hyprctl", "eval", lua]], simular)


# ---------------------------------------------------------------- instalar APK
ESPERA_SESION = 60     # segundos máximos esperando que la sesión de Waydroid responda
ESPERA_PAQUETE = 30    # segundos máximos esperando que aparezca el paquete instalado


def paquetes_waydroid(timeout=15):
    """Conjunto de paquetes instalados, o None si la sesión no responde."""
    salida = ejecutar(["waydroid", "app", "list"], timeout=timeout)
    if salida is None or "packageName:" not in salida:
        return None
    return {a["paquete"]: a["nombre"] for a in datos.parsear_waydroid_apps(salida)}


def sesion_waydroid_corre():
    salida = ejecutar(["waydroid", "status"], timeout=10) or ""
    return bool(re.search(r"Session:\s*RUNNING", salida))


def asegurar_sesion(espera=None, pausa=2.0):
    """Arranca 'waydroid session start' en segundo plano si no corre y espera a que responda."""
    espera = ESPERA_SESION if espera is None else espera
    antes = paquetes_waydroid()
    if antes is not None:
        return antes
    if not sesion_waydroid_corre():
        try:
            subprocess.Popen(["waydroid", "session", "start"], stdin=subprocess.DEVNULL,
                             stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
                             start_new_session=True)
        except OSError as e:
            raise ErrorAccion(f"no se pudo iniciar Waydroid: {e}")
    limite = time.monotonic() + espera
    while time.monotonic() < limite:
        time.sleep(pausa)
        antes = paquetes_waydroid()
        if antes is not None:
            return antes
    raise ErrorAccion(f"la sesión de Waydroid no respondió en {espera} s")


def instalar_apk(ruta, simular, espera_paquete=None, pausa=1.5):
    espera_paquete = ESPERA_PAQUETE if espera_paquete is None else espera_paquete
    p = Path(ruta).expanduser().resolve()
    if not p.is_file():
        raise ErrorAccion(f"no existe el archivo: {ruta}")
    if p.suffix.lower() != ".apk":
        raise ErrorAccion(f"no es un APK: {p.name}")
    if not datos.waydroid_instalado():
        raise ErrorAccion("waydroid-no-instalado")
    if simular:
        cmds = [["waydroid", "app", "install", str(p)]]
        if not sesion_waydroid_corre():
            cmds.insert(0, ["waydroid", "session", "start"])
        return {"ok": True, "simulado": True, "comandos": cmds, "paquete": None}
    antes = asegurar_sesion()
    try:
        r = subprocess.run(["waydroid", "app", "install", str(p)], capture_output=True,
                           text=True, timeout=180)
    except (OSError, subprocess.SubprocessError) as e:
        raise ErrorAccion(f"falló waydroid app install: {e}")
    salida = (r.stdout + r.stderr).strip()
    if r.returncode != 0 or re.search(r"\bfail|error|exception", salida, re.IGNORECASE):
        raise ErrorAccion(f"no se pudo instalar: {salida[:200] or 'error de waydroid'}")
    # El paquete tarda un poco en aparecer en la lista: comparar antes/después.
    limite = time.monotonic() + espera_paquete
    while True:
        despues = paquetes_waydroid() or {}
        nuevos = [k for k in despues if k not in antes]
        if nuevos or time.monotonic() >= limite:
            break
        time.sleep(pausa)
    if not nuevos:
        # Ya estaba instalada (actualización) o no tiene ícono de lanzador.
        return {"ok": True, "paquete": None, "aviso": "sin-paquete-nuevo"}
    paquete = nuevos[0]
    registrar_uso("app", id=paquete, origen="android", nombre=despues.get(paquete, paquete))
    return {"ok": True, "paquete": paquete, "nombre": despues.get(paquete, paquete)}


# ---------------------------------------------------------------- main
def ejecutar_accion(args, simular):
    prefs = preferencias()
    if not args:
        raise ErrorAccion("falta el comando")
    cmd, resto = args[0], args[1:]
    if cmd == "abrir":
        if len(resto) >= 2 and resto[0] == "juego":
            return abrir_juego(resto[1], prefs, simular)
        if len(resto) >= 3 and resto[0] == "app":
            return abrir_app(resto[1], resto[2], prefs, simular)
        if len(resto) >= 2 and resto[0] == "archivo":
            return abrir_archivo(" ".join(resto[1:]), prefs, simular)
        raise ErrorAccion("uso: abrir juego <id> | abrir app <origen> <id> | abrir archivo <ruta>")
    if cmd == "cerrar":
        return cerrar(prefs, simular)
    if cmd == "volumen" and len(resto) == 1:
        return volumen(resto[0], prefs, simular)
    if cmd == "silencio":
        return silencio(prefs, simular)
    if cmd == "instalar" and len(resto) >= 2 and resto[0] == "apk":
        return instalar_apk(" ".join(resto[1:]), simular)
    if cmd == "pantalla" and len(resto) == 1:
        return pantalla(resto[0], prefs, simular)
    raise ErrorAccion(f"comando desconocido o argumentos inválidos: {' '.join(args)}")


def main(argv):
    simular = "--simular" in argv
    args = [a for a in argv if a != "--simular"]
    try:
        imprimir(ejecutar_accion(args, simular))
    except ErrorAccion as e:
        imprimir({"ok": False, "error": str(e)}, 1)
    except Exception as e:  # noqa: BLE001 — siempre responder JSON
        imprimir({"ok": False, "error": f"inesperado: {e}"}, 1)


if __name__ == "__main__":
    main(sys.argv[1:])
