#!/usr/bin/env python3
"""Datos para la interfaz del modo consola (contrato sección 2).

Uso: python3 backend/datos.py juegos|apps|archivos <carpeta>|recientes|sistema|fijados
Imprime JSON en stdout; ante error imprime {"error": "..."} y sale con 1.
"""
import glob
import json
import os
import re
import shutil
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from comun import (  # noqa: E402
    buscar_ci, dir_config, dir_estado, ejecutar, imprimir, leer_json, leer_vdf,
    preferencias,
)

# ================================================================ Steam
# Herramientas que no son juegos (Proton, runtimes, redistribuibles).
IDS_HERRAMIENTAS = {"228980", "1070560", "1391110", "1628350", "1493710", "4183110"}
PATRON_HERRAMIENTA = re.compile(
    r"^proton\b|steam linux runtime|steamworks common|steamworks shared|"
    r"steamvr|proton easyanticheat|proton battleye|redistributable",
    re.IGNORECASE)


def raiz_steam(prefs=None):
    prefs = prefs or preferencias()
    candidatos = [prefs.get("steam"), "~/.local/share/Steam", "~/.steam/steam",
                  "~/.var/app/com.valvesoftware.Steam/data/Steam"]
    for c in candidatos:
        if c and (Path(c).expanduser() / "steamapps").is_dir():
            return Path(c).expanduser()
    return None


def es_herramienta(appid, nombre):
    return appid in IDS_HERRAMIENTAS or bool(PATRON_HERRAMIENTA.search(nombre or ""))


def bibliotecas(raiz):
    """Carpetas steamapps de todas las bibliotecas (libraryfolders.vdf)."""
    vdf = leer_vdf(raiz / "steamapps" / "libraryfolders.vdf")
    carpetas = [raiz / "steamapps"]
    for v in (buscar_ci(vdf, "libraryfolders") or {}).values():
        ruta = v.get("path") if isinstance(v, dict) else v
        if ruta:
            p = Path(ruta) / "steamapps"
            if p.is_dir() and p.resolve() not in [c.resolve() for c in carpetas]:
                carpetas.append(p)
    return carpetas


def uso_local(raiz):
    """{appid: (ultima_vez, minutos)} desde userdata/*/config/localconfig.vdf."""
    uso = {}
    for lc in glob.glob(str(raiz / "userdata" / "*" / "config" / "localconfig.vdf")):
        apps = buscar_ci(leer_vdf(lc), "UserLocalConfigStore", "Software", "Valve",
                         "Steam", "apps") or {}
        for appid, d in apps.items():
            if not isinstance(d, dict):
                continue
            ult = _entero(buscar_ci(d, "LastPlayed"))
            mins = _entero(buscar_ci(d, "Playtime"))
            prev = uso.get(appid, (0, 0))
            uso[appid] = (max(prev[0], ult), max(prev[1], mins))
    return uso


def _entero(v):
    try:
        return int(v)
    except (TypeError, ValueError):
        return 0


def imagen_steam(raiz, appid, *nombres):
    """Primera imagen encontrada de `nombres` en appcache/librarycache."""
    for n in nombres:
        r = _imagen_steam(raiz, appid, n)
        if r:
            return r
    return None


def _imagen_steam(raiz, appid, nombre):
    """Busca una imagen en appcache/librarycache (formato nuevo y viejo)."""
    cache = raiz / "appcache" / "librarycache"
    carpeta = cache / appid
    if carpeta.is_dir():
        directo = carpeta / nombre
        if directo.is_file():
            return str(directo)
        # Formato nuevo: subcarpetas con hash dentro de la carpeta del appid.
        for p in sorted(carpeta.rglob(nombre)):
            if p.is_file():
                return str(p)
    viejo = cache / f"{appid}_{nombre}"
    return str(viejo) if viejo.is_file() else None


def juegos():
    raiz = raiz_steam()
    if not raiz:
        return []
    uso = uso_local(raiz)
    vistos, lista = set(), []
    for sa in bibliotecas(raiz):
        for acf in sorted(sa.glob("appmanifest_*.acf")):
            st = buscar_ci(leer_vdf(acf), "AppState") or {}
            appid = str(buscar_ci(st, "appid") or acf.stem.split("_", 1)[1])
            nombre = buscar_ci(st, "name") or appid
            if appid in vistos or es_herramienta(appid, nombre):
                continue
            vistos.add(appid)
            ult_local, mins = uso.get(appid, (0, 0))
            lista.append({
                "id": appid,
                "nombre": nombre,
                "origen": "steam",
                "portada": imagen_steam(raiz, appid, "library_600x900.jpg", "library_capsule.jpg"),
                "heroe": imagen_steam(raiz, appid, "library_hero.jpg"),
                "ultima_vez": max(_entero(buscar_ci(st, "LastPlayed")), ult_local),
                "horas": round(mins / 60, 1),
            })
    lista.sort(key=lambda j: (-j["ultima_vez"], j["nombre"].lower()))
    return lista


# ================================================================ Apps
def dirs_datos():
    home = os.environ.get("XDG_DATA_HOME", str(Path.home() / ".local/share"))
    resto = os.environ.get("XDG_DATA_DIRS", "/usr/local/share:/usr/share").split(":")
    dirs = [home, str(Path.home() / ".local/share/flatpak/exports/share"),
            "/var/lib/flatpak/exports/share"] + resto
    vistos, salida = set(), []
    for d in dirs:
        if d and d not in vistos:
            vistos.add(d)
            salida.append(Path(d))
    return salida


def leer_desktop(ruta):
    """Lee la sección [Desktop Entry] de un .desktop."""
    datos, en_seccion = {}, False
    try:
        with open(ruta, encoding="utf-8", errors="replace") as f:
            for linea in f:
                linea = linea.strip()
                if linea.startswith("["):
                    en_seccion = linea == "[Desktop Entry]"
                elif en_seccion and "=" in linea and not linea.startswith("#"):
                    k, v = linea.split("=", 1)
                    datos.setdefault(k.strip(), v.strip())
    except OSError:
        return None
    return datos


def buscar_desktop(app_id):
    nombre = app_id if app_id.endswith(".desktop") else app_id + ".desktop"
    for d in dirs_datos():
        p = d / "applications" / nombre
        if p.is_file():
            return p
    return None


TAMANOS = ["scalable", "512x512", "256x256", "192x192", "128x128", "96x96",
           "64x64", "48x48", "32x32"]


def resolver_icono(icono):
    if not icono:
        return None
    if icono.startswith("/"):
        return icono if os.path.isfile(icono) else None
    bases = [Path.home() / ".icons"] + [d / "icons" for d in dirs_datos()]
    for tam in TAMANOS:
        for base in bases:
            for tema in ("hicolor", "Adwaita", "*"):
                for ext in ("svg", "png"):
                    hall = glob.glob(str(base / tema / tam / "apps" / f"{icono}.{ext}"))
                    if hall:
                        return hall[0]
    for d in dirs_datos():
        for ext in ("svg", "png", "xpm"):
            p = d / "pixmaps" / f"{icono}.{ext}"
            if p.is_file():
                return str(p)
    return None


def nombre_localizado(datos):
    lang = (os.environ.get("LANG") or "es").split(".")[0]
    for k in (f"Name[{lang}]", f"Name[{lang.split('_')[0]}]", "Name"):
        if datos.get(k):
            return datos[k]
    return None


def waydroid_instalado():
    return shutil.which("waydroid") is not None


# Paquetes de sistema de la imagen de Waydroid (LineageOS/AOSP): no se muestran en la consola.
PREFIJOS_SISTEMA_ANDROID = ("com.android.", "org.lineageos.", "android.", "com.google.android.inputmethod",
                            "org.chromium.webview", "com.waydroid.")


def es_app_de_sistema(paquete):
    return paquete.startswith(PREFIJOS_SISTEMA_ANDROID)


def parsear_waydroid_apps(texto):
    """Salida de 'waydroid app list' → [{"paquete", "nombre"}]."""
    apps, actual = [], {}
    for linea in (texto or "").splitlines():
        if linea.startswith("Name:"):
            actual = {"nombre": linea.split(":", 1)[1].strip()}
        elif linea.startswith("packageName:") and actual is not None:
            actual["paquete"] = linea.split(":", 1)[1].strip()
            apps.append(actual)
            actual = {}
    return apps


def waydroid_apps(timeout=15):
    """Apps instaladas en Waydroid o None si la sesión no responde.
    Guarda la última lista buena para mostrarla cuando la sesión está detenida."""
    cache = dir_estado() / "waydroid-apps.json"
    salida = ejecutar(["waydroid", "app", "list"], timeout=timeout)
    if salida is not None and "packageName:" in salida:
        lista = parsear_waydroid_apps(salida)
        try:
            cache.parent.mkdir(parents=True, exist_ok=True)
            cache.write_text(json.dumps(lista, ensure_ascii=False))
        except OSError:
            pass
        return lista, False
    guardada = leer_json(cache, None)
    return guardada, True


def apps():
    curadas = leer_json(dir_config() / "apps.json", [])
    lista = []
    hay_waydroid = waydroid_instalado()
    if not hay_waydroid:
        lista.append({"aviso": "waydroid-no-instalado"})
    android_curadas = {}
    for a in curadas:
        origen, app_id = a.get("origen"), a.get("id")
        if origen == "android":
            android_curadas[app_id] = a  # solo da nombre/ícono; se muestra si está instalada
            continue
        if not app_id:
            continue
        if origen == "desktop":
            ruta = buscar_desktop(app_id)
            if not ruta:
                continue  # no instalada: no se muestra
            d = leer_desktop(ruta) or {}
            lista.append({"id": app_id, "nombre": a.get("nombre") or nombre_localizado(d) or app_id,
                          "origen": "desktop",
                          "icono": resolver_icono(a.get("icono") or d.get("Icon"))})
        elif origen == "web":
            lista.append({"id": app_id, "nombre": a.get("nombre") or app_id, "origen": "web",
                          "icono": resolver_icono(a.get("icono"))})
    if hay_waydroid:
        instaladas, _ = waydroid_apps()
        if instaladas is None:
            lista.insert(0, {"aviso": "waydroid-detenido"})
            instaladas = []
        for app in instaladas:
            paquete = app.get("paquete")
            if not paquete or es_app_de_sistema(paquete):
                continue
            c = android_curadas.get(paquete, {})
            icono = c.get("icono") or str(Path.home() / ".local/share/waydroid/data/icons"
                                          / f"{paquete}.png")
            lista.append({"id": paquete, "nombre": c.get("nombre") or app.get("nombre") or paquete,
                          "origen": "android", "icono": resolver_icono(icono)})
    return lista


# ================================================================ Archivos
EXTENSIONES = {
    "apk": {"apk"},
    "video": {"mp4", "mkv", "avi", "mov", "webm", "m4v", "wmv", "flv", "mpg", "mpeg", "ts", "m2ts"},
    "audio": {"mp3", "flac", "ogg", "opus", "wav", "m4a", "aac", "wma"},
    "imagen": {"jpg", "jpeg", "png", "gif", "webp", "bmp", "svg", "avif", "heic"},
}


def tipo_archivo(nombre):
    ext = nombre.rsplit(".", 1)[-1].lower() if "." in nombre else ""
    for tipo, exts in EXTENSIONES.items():
        if ext in exts:
            return tipo
    return "otro"


def archivos(carpeta):
    c = Path(carpeta).expanduser().resolve()
    if not c.is_dir():
        raise ValueError(f"no es una carpeta: {carpeta}")
    items = []
    with os.scandir(c) as it:
        for e in it:
            if e.name.startswith("."):
                continue
            try:
                es_dir = e.is_dir()
                st = e.stat()
            except OSError:
                continue  # enlaces rotos, sin permiso
            items.append({
                "nombre": e.name,
                "ruta": str(c / e.name),
                "tipo": "carpeta" if es_dir else tipo_archivo(e.name),
                "tamano": 0 if es_dir else st.st_size,
                "modificado": int(st.st_mtime),
            })
    items.sort(key=lambda i: (i["tipo"] != "carpeta", i["nombre"].lower()))
    padre = str(c.parent) if c.parent != c else None
    return {"carpeta": str(c), "padre": padre, "items": items}


# ================================================================ Recientes
def recientes(limite=20):
    lista = []
    for j in juegos():
        if j["ultima_vez"] > 0:
            lista.append(dict(j, tipo="juego"))
    usados = leer_json(dir_estado() / "recientes.json", [])
    ids_juegos = {j["id"] for j in lista}
    for e in usados if isinstance(usados, list) else []:
        if not isinstance(e, dict) or "tipo" not in e:
            continue
        if e["tipo"] == "juego" and e.get("id") in ids_juegos:
            continue  # Steam ya lo informa con más datos
        if e["tipo"] == "archivo" and e.get("ruta") and not os.path.exists(e["ruta"]):
            continue
        lista.append(e)
    lista.sort(key=lambda e: -e.get("ultima_vez", 0))
    return lista[:limite]


# ================================================================ Sistema
def formato_modo(ancho, alto, hz):
    return f"{ancho}x{alto}@{round(float(hz))}"


def pantalla(prefs):
    salida = prefs["salida_tv"]
    res = {"salida": salida, "conectada": False, "modo": None, "modos": []}
    crudo = ejecutar(["hyprctl", "-j", "monitors", "all"])
    try:
        monitores = json.loads(crudo) if crudo else []
    except ValueError:
        monitores = []
    for m in monitores:
        if m.get("name") != salida:
            continue
        res["conectada"] = not m.get("disabled", False)
        res["modo"] = formato_modo(m["width"], m["height"], m["refreshRate"])
        modos = []
        for am in m.get("availableModes", []):
            mm = re.match(r"(\d+)x(\d+)@([\d.]+)", am)
            if mm:
                f = formato_modo(*mm.groups())
                if f not in modos:
                    modos.append(f)
        res["modos"] = modos
    return res


def sink_tv(prefs):
    """(id, descripción) del sink de PipeWire de la TV, o (None, None)."""
    crudo = ejecutar(["pw-dump"])
    try:
        objetos = json.loads(crudo) if crudo else []
    except ValueError:
        objetos = []
    # Con el modo activo la consola tiene su propio sink (modo/audio.py): su volumen es el de la
    # consola y no toca el del resto del sistema.
    for o in objetos:
        props = (o.get("info") or {}).get("props") or {}
        if props.get("media.class") == "Audio/Sink" and props.get("node.name") == "gen_consola":
            return o["id"], props.get("node.description") or "Consola (TV)"
    patron = prefs.get("audio_tv", "hdmi").lower()
    for o in objetos:
        props = (o.get("info") or {}).get("props") or {}
        if props.get("media.class") != "Audio/Sink":
            continue
        texto = f'{props.get("node.name", "")} {props.get("node.description", "")}'.lower()
        if patron in texto:
            return o["id"], props.get("node.description") or props.get("node.name")
    return None, None


def parsear_volumen(texto):
    m = re.search(r"Volume:\s*([\d.]+)", texto or "")
    if not m:
        return None, None
    return float(m.group(1)), "[MUTED]" in texto


def audio(prefs):
    sid, desc = sink_tv(prefs)
    if sid is None:
        return {"volumen": None, "silencio": None, "salida": None}
    vol, mudo = parsear_volumen(ejecutar(["wpctl", "get-volume", str(sid)]))
    return {"volumen": vol, "silencio": mudo, "salida": desc, "id": sid}


def mando():
    conectado = bool(glob.glob("/dev/input/by-id/*8BitDo*-event-joystick")
                     or glob.glob("/dev/input/by-id/*-event-joystick"))
    bateria = None
    for ps in glob.glob("/sys/class/power_supply/*"):
        nombre = os.path.basename(ps).lower()
        modelo = ""
        try:
            modelo = Path(ps, "model_name").read_text().lower()
        except OSError:
            pass
        if "8bitdo" in modelo or nombre.startswith("hid-"):
            try:
                bateria = int(Path(ps, "capacity").read_text().strip())
                break
            except (OSError, ValueError):
                pass
    return {"conectado": conectado, "bateria": bateria}


def sistema():
    prefs = preferencias()
    return {"pantalla": pantalla(prefs), "audio": audio(prefs), "mando": mando()}


def fijados():
    return leer_json(dir_config() / "fijados.json", [])


# ================================================================ main
def main(argv):
    if not argv:
        imprimir({"error": "uso: datos.py juegos|apps|archivos <carpeta>|recientes|sistema|fijados"}, 1)
    cmd = argv[0]
    try:
        if cmd == "juegos":
            imprimir(juegos())
        elif cmd == "apps":
            imprimir(apps())
        elif cmd == "archivos":
            imprimir(archivos(argv[1] if len(argv) > 1 else preferencias()["carpeta_inicio"]))
        elif cmd == "recientes":
            imprimir(recientes())
        elif cmd == "sistema":
            imprimir(sistema())
        elif cmd == "fijados":
            imprimir(fijados())
        else:
            imprimir({"error": f"comando desconocido: {cmd}"}, 1)
    except SystemExit:
        raise
    except Exception as e:  # noqa: BLE001 — siempre responder JSON
        imprimir({"error": str(e)}, 1)


if __name__ == "__main__":
    main(sys.argv[1:])
