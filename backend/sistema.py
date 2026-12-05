#!/usr/bin/env python3
"""Sección Sistema de la consola: red, idioma, sonido, Android, energía y «Acerca de».

Uso: python3 backend/sistema.py [--simular] <comando> [args]

Lecturas (JSON en stdout, código 0; o {"error": "..."} y código 1):
  red                       → {"wifi_habilitado", "wifi_disponible", "cable": {...}, "activa": {...}, "redes": [...]}
  idioma                    → {"consola": "es", "android": "es-AR", "idiomas": [...]}
  salidas-audio             → [{"id", "nombre", "predeterminada"}]
  android                   → {"instalado", "sesion", "contenedor", "apps": [{"id", "nombre"}]}
  acerca                    → {"version", "cpu", "ram", "gpu", "temperatura", "nucleo", "equipo"}

Acciones ({"ok": true} / {"ok": false, "error": ...}); con --simular solo dicen qué harían:
  red-conectar <ssid> [clave] / red-olvidar <ssid> / wifi on|off / red-buscar
  idioma-consola es|en / idioma-android <locale>
  salida-audio <id>
  android-iniciar / android-detener / android-interfaz
  energia suspender|reiniciar|apagar
Solo librería estándar.
"""
import json
import os
import re
import subprocess
import sys

from comun import RAIZ, dir_config, ejecutar, imprimir, leer_json

IDIOMAS = [
    {"id": "es", "nombre": "Español", "android": "es-AR"},
    {"id": "en", "nombre": "English", "android": "en-US"},
]


class ErrorSistema(Exception):
    pass


def correr(cmds, simular, desacoplar=False):
    """Ejecuta comandos que cambian el sistema (o los describe con --simular)."""
    if simular:
        return {"ok": True, "simulado": True, "comandos": [" ".join(c) for c in cmds]}
    for c in cmds:
        try:
            if desacoplar:
                subprocess.Popen(c, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL,
                                 stderr=subprocess.DEVNULL, start_new_session=True)
                continue
            r = subprocess.run(c, capture_output=True, text=True, timeout=40)
        except (OSError, subprocess.SubprocessError) as e:
            raise ErrorSistema(f"{c[0]}: {e}")
        if r.returncode != 0:
            raise ErrorSistema((r.stderr or r.stdout or f"{c[0]} falló").strip().splitlines()[-1])
    return {"ok": True}


# ---------------------------------------------------------------- red
def partir_nmcli(linea):
    """Separa una línea de «nmcli -t» respetando los «\\:» escapados."""
    campos, actual, i = [], "", 0
    while i < len(linea):
        if linea[i] == "\\" and i + 1 < len(linea):
            actual += linea[i + 1]
            i += 2
            continue
        if linea[i] == ":":
            campos.append(actual)
            actual = ""
        else:
            actual += linea[i]
        i += 1
    campos.append(actual)
    return campos


def red():
    dispositivos = []
    for l in (ejecutar(["nmcli", "-t", "-f", "DEVICE,TYPE,STATE,CONNECTION", "device"]) or "").splitlines():
        c = partir_nmcli(l)
        if len(c) >= 4 and c[1] in ("ethernet", "wifi") and "unmanaged" not in c[2]:
            dispositivos.append({"dispositivo": c[0], "tipo": c[1], "estado": c[2], "conexion": c[3]})
    cable = next((d for d in dispositivos if d["tipo"] == "ethernet" and d["estado"] == "connected"),
                 next((d for d in dispositivos if d["tipo"] == "ethernet"), None))
    wifi = next((d for d in dispositivos if d["tipo"] == "wifi"), None)
    radio = (ejecutar(["nmcli", "radio", "wifi"]) or "").strip()
    conocidas = set()
    for l in (ejecutar(["nmcli", "-t", "-f", "NAME,TYPE", "connection", "show"]) or "").splitlines():
        c = partir_nmcli(l)
        if len(c) >= 2 and c[1] == "802-11-wireless":
            conocidas.add(c[0])
    redes = {}
    if radio == "enabled":
        for l in (ejecutar(["nmcli", "-t", "-f", "IN-USE,SSID,SIGNAL,SECURITY", "device", "wifi", "list",
                            "--rescan", "no"]) or "").splitlines():
            c = partir_nmcli(l)
            if len(c) < 4 or not c[1]:
                continue
            senal = int(c[2]) if c[2].isdigit() else 0
            previa = redes.get(c[1])
            if previa and previa["senal"] >= senal and not c[0].strip():
                continue
            redes[c[1]] = {"ssid": c[1], "senal": senal, "segura": c[3] not in ("", "--"),
                           "seguridad": c[3], "activa": c[0].strip() == "*", "conocida": c[1] in conocidas}
    lista = sorted(redes.values(), key=lambda r: (not r["activa"], not r["conocida"], -r["senal"]))
    activa = None
    if cable and cable["estado"] == "connected":
        activa = {"tipo": "cable", "nombre": cable["conexion"], "dispositivo": cable["dispositivo"]}
    elif wifi and wifi["estado"] == "connected":
        activa = {"tipo": "wifi", "nombre": wifi["conexion"], "dispositivo": wifi["dispositivo"]}
    return {
        "wifi_disponible": wifi is not None,
        "wifi_habilitado": radio == "enabled",
        "wifi_estado": wifi["estado"] if wifi else None,
        "cable": {"conectado": bool(cable and cable["estado"] == "connected"),
                  "dispositivo": cable["dispositivo"] if cable else None,
                  "nombre": cable["conexion"] if cable else None},
        "activa": activa,
        "redes": lista,
    }


def red_conectar(ssid, clave, simular):
    if not ssid:
        raise ErrorSistema("falta el nombre de la red")
    cmd = ["nmcli", "device", "wifi", "connect", ssid]
    if clave:
        cmd += ["password", clave]
    res = correr([cmd], simular)
    if simular and clave:  # no mostrar la contraseña en los avisos
        res["comandos"] = [c.replace(clave, "••••") for c in res["comandos"]]
    return res


def red_olvidar(ssid, simular):
    if not ssid:
        raise ErrorSistema("falta el nombre de la red")
    return correr([["nmcli", "connection", "delete", "id", ssid]], simular)


def wifi(estado, simular):
    if estado not in ("on", "off"):
        raise ErrorSistema("wifi on|off")
    return correr([["nmcli", "radio", "wifi", estado]], simular)


# ---------------------------------------------------------------- idioma
def archivo_idioma():
    return dir_config() / "idioma.json"


def idioma():
    consola = leer_json(archivo_idioma(), {}).get("consola", "es")
    android = (ejecutar(["waydroid", "prop", "get", "persist.sys.locale"], timeout=8) or "").strip()
    return {"consola": consola, "android": android or None, "idiomas": IDIOMAS}


def idioma_consola(codigo, simular):
    if codigo not in [i["id"] for i in IDIOMAS]:
        raise ErrorSistema(f"idioma desconocido: {codigo}")
    if simular:
        return {"ok": True, "simulado": True, "comandos": [f"escribir {archivo_idioma().name}: consola={codigo}"]}
    ruta = archivo_idioma()
    ruta.parent.mkdir(parents=True, exist_ok=True)
    datos = leer_json(ruta, {})
    datos["consola"] = codigo
    ruta.write_text(json.dumps(datos, ensure_ascii=False, indent=1) + "\n", encoding="utf-8")
    return {"ok": True}


def idioma_android(locale, simular):
    """Waydroid 1.6: «waydroid prop set» guarda la propiedad en waydroid_base.prop (persiste) y
    se aplica al reiniciar la sesión; además se pide en caliente con «settings» si la sesión corre."""
    if not re.fullmatch(r"[a-z]{2}(-[A-Z]{2})?", locale or ""):
        raise ErrorSistema(f"locale inválido: {locale}")
    return correr([["waydroid", "prop", "set", "persist.sys.locale", locale]], simular)


# ---------------------------------------------------------------- sonido
def salidas_audio(crudo=None):
    if crudo is None:
        crudo = ejecutar(["pw-dump"])
    try:
        objetos = json.loads(crudo) if crudo else []
    except ValueError:
        objetos = []
    predeterminada = None
    for o in objetos:
        if o.get("type") == "PipeWire:Interface:Metadata" and (o.get("props") or {}).get("metadata.name") == "default":
            for m in o.get("metadata") or []:
                if m.get("key") == "default.audio.sink":
                    v = m.get("value")
                    predeterminada = (v or {}).get("name") if isinstance(v, dict) else None
    salidas = []
    for o in objetos:
        props = (o.get("info") or {}).get("props") or {}
        if props.get("media.class") != "Audio/Sink":
            continue
        nombre = props.get("node.name", "")
        salidas.append({"id": o["id"], "nombre": props.get("node.description") or nombre,
                        "nodo": nombre, "predeterminada": nombre == predeterminada})
    return salidas


def salida_audio(sid, simular):
    if not str(sid).isdigit():
        raise ErrorSistema(f"id de salida inválido: {sid}")
    return correr([["wpctl", "set-default", str(sid)]], simular)


# ---------------------------------------------------------------- android
def android():
    if not ejecutar(["sh", "-c", "command -v waydroid"]):
        return {"instalado": False, "sesion": None, "contenedor": None, "apps": []}
    estado = {}
    for l in (ejecutar(["waydroid", "status"], timeout=8) or "").splitlines():
        if ":" in l:
            k, v = l.split(":", 1)
            estado[k.strip().lower()] = v.strip()
    sesion = estado.get("session", "STOPPED")
    apps = []
    if sesion == "RUNNING":
        apps = parsear_apps_waydroid(ejecutar(["waydroid", "app", "list"], timeout=10) or "")
    return {"instalado": True, "sesion": sesion, "contenedor": estado.get("container"), "apps": apps}


def parsear_apps_waydroid(texto):
    apps, nombre = [], None
    for l in texto.splitlines():
        if l.startswith("Name:"):
            nombre = l.split(":", 1)[1].strip()
        elif l.startswith("packageName:") and nombre is not None:
            apps.append({"id": l.split(":", 1)[1].strip(), "nombre": nombre})
            nombre = None
    return sorted(apps, key=lambda a: a["nombre"].lower())


def android_accion(cual, simular):
    cmds = {"android-iniciar": ["waydroid", "session", "start"],
            "android-detener": ["waydroid", "session", "stop"],
            "android-interfaz": ["waydroid", "show-full-ui"]}
    return correr([cmds[cual]], simular, desacoplar=cual != "android-detener")


# ---------------------------------------------------------------- energía
def energia(cual, simular):
    cmds = {"suspender": ["systemctl", "suspend"], "reiniciar": ["systemctl", "reboot"],
            "apagar": ["systemctl", "poweroff"]}
    if cual not in cmds:
        raise ErrorSistema("energia suspender|reiniciar|apagar")
    return correr([cmds[cual]], simular)


# ---------------------------------------------------------------- acerca de
def leer(ruta, defecto=""):
    try:
        with open(ruta, encoding="utf-8") as f:
            return f.read()
    except OSError:
        return defecto


def tiempos_cpu(texto):
    linea = next((l for l in texto.splitlines() if l.startswith("cpu ")), "")
    nums = [int(x) for x in linea.split()[1:]]
    if len(nums) < 5:
        return None
    return sum(nums), nums[3] + nums[4]  # total, ocioso (idle + iowait)


def uso_cpu(antes, despues):
    if not antes or not despues or despues[0] == antes[0]:
        return None
    return round(100 * (1 - (despues[1] - antes[1]) / (despues[0] - antes[0])))


def ram(texto):
    v = {}
    for l in texto.splitlines():
        p = l.split()
        if len(p) >= 2:
            v[p[0].rstrip(":")] = int(p[1])
    total, libre = v.get("MemTotal"), v.get("MemAvailable")
    if not total or libre is None:
        return None
    return {"usada_gb": round((total - libre) / 1048576, 1), "total_gb": round(total / 1048576, 1),
            "porcentaje": round(100 * (total - libre) / total)}


def temperatura(sensores):
    """Temperatura más representativa del procesador desde «sensors -j» (°C) o None."""
    preferidos = ("k10temp", "coretemp", "zenpower", "cpu_thermal")
    for chip, datos in sorted(sensores.items(), key=lambda kv: not kv[0].startswith(preferidos)):
        if not chip.startswith(preferidos):
            continue
        for _, campos in datos.items():
            if isinstance(campos, dict):
                for k, val in campos.items():
                    if k.startswith("temp") and k.endswith("_input"):
                        return round(val)
    return None


def gpu():
    import glob
    for d in sorted(glob.glob("/sys/class/drm/card[0-9]/device")):
        uso = leer(os.path.join(d, "gpu_busy_percent")).strip()
        if uso.isdigit():
            temp = None
            for t in glob.glob(os.path.join(d, "hwmon/hwmon*/temp1_input")):
                if leer(t).strip().isdigit():
                    temp = round(int(leer(t)) / 1000)
            return {"uso": int(uso), "temperatura": temp}
    return None


def version():
    v = (ejecutar(["git", "-C", str(RAIZ), "describe", "--tags", "--always"]) or "").strip()
    return v or "desarrollo"


def acerca():
    import time
    antes = tiempos_cpu(leer("/proc/stat"))
    time.sleep(0.25)
    despues = tiempos_cpu(leer("/proc/stat"))
    try:
        sensores = json.loads(ejecutar(["sensors", "-j"]) or "{}")
    except ValueError:
        sensores = {}
    modelo = next((l.split(":", 1)[1].strip() for l in leer("/proc/cpuinfo").splitlines()
                   if l.startswith("model name")), None)
    return {
        "version": version(),
        "equipo": os.uname().nodename,
        "nucleo": os.uname().release,
        "cpu": {"modelo": modelo, "uso": uso_cpu(antes, despues), "temperatura": temperatura(sensores)},
        "gpu": gpu(),
        "ram": ram(leer("/proc/meminfo")),
    }


# ---------------------------------------------------------------- main
LECTURAS = {"red": red, "idioma": idioma, "salidas-audio": salidas_audio, "android": android, "acerca": acerca}


def ejecutar_comando(args, simular):
    if not args:
        raise ErrorSistema("falta el comando")
    cmd, resto = args[0], args[1:]
    if cmd in LECTURAS:
        return LECTURAS[cmd]()
    if cmd == "red-conectar":
        return red_conectar(resto[0] if resto else "", resto[1] if len(resto) > 1 else "", simular)
    if cmd == "red-olvidar":
        return red_olvidar(resto[0] if resto else "", simular)
    if cmd == "red-buscar":
        return correr([["nmcli", "device", "wifi", "rescan"]], simular)
    if cmd == "wifi":
        return wifi(resto[0] if resto else "", simular)
    if cmd == "idioma-consola":
        return idioma_consola(resto[0] if resto else "", simular)
    if cmd == "idioma-android":
        return idioma_android(resto[0] if resto else "", simular)
    if cmd == "salida-audio":
        return salida_audio(resto[0] if resto else "", simular)
    if cmd in ("android-iniciar", "android-detener", "android-interfaz"):
        return android_accion(cmd, simular)
    if cmd == "energia":
        return energia(resto[0] if resto else "", simular)
    raise ErrorSistema(f"comando desconocido: {cmd}")


def main(argv):
    simular = "--simular" in argv
    args = [a for a in argv if a != "--simular"]
    try:
        imprimir(ejecutar_comando(args, simular))
    except ErrorSistema as e:
        if args and args[0] in LECTURAS:
            imprimir({"error": str(e)}, 1)
        imprimir({"ok": False, "error": str(e)}, 1)


if __name__ == "__main__":
    main(sys.argv[1:])
