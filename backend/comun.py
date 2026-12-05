"""Utilidades compartidas por datos.py y accion.py (solo librería estándar)."""
import json
import os
import subprocess
import time
from pathlib import Path

RAIZ = Path(__file__).resolve().parent.parent

# Rutas sobreescribibles por variables de entorno (las usan los tests).
def dir_config():
    return Path(os.environ.get("GEN_CONSOLA_CONFIG", RAIZ / "config"))


def dir_estado():
    base = os.environ.get("XDG_STATE_HOME", str(Path.home() / ".local/state"))
    return Path(os.environ.get("GEN_CONSOLA_ESTADO", Path(base) / "gen-consola"))


def leer_json(ruta, defecto):
    try:
        with open(ruta, encoding="utf-8") as f:
            return json.load(f)
    except (OSError, ValueError):
        return defecto


def preferencias():
    p = {
        "salida_tv": "HDMI-A-1",
        "audio_tv": "hdmi",
        "carpetas_video": ["~/Videos"],
        "carpeta_inicio": "~",
        "steam": None,
    }
    p.update(leer_json(dir_config() / "preferencias.json", {}))
    return p


def imprimir(obj, codigo=0):
    print(json.dumps(obj, ensure_ascii=False))
    raise SystemExit(codigo)


def ejecutar(cmd, timeout=5):
    """Corre un comando de solo lectura y devuelve stdout o None si falla."""
    try:
        r = subprocess.run(cmd, capture_output=True, text=True, timeout=timeout)
    except (OSError, subprocess.SubprocessError):
        return None
    return r.stdout if r.returncode == 0 else None


# ---------------------------------------------------------------- VDF
def parsear_vdf(texto):
    """Parser mínimo del formato KeyValues de Valve (texto).

    Devuelve dicts anidados; las claves se guardan tal cual. Soporta
    comentarios //, escapes \\" y \\\\, y valores condicionales [$X] (se ignoran).
    """
    tokens = _tokens_vdf(texto)
    raiz = {}
    pila = [raiz]
    clave = None
    for t in tokens:
        if t == "{":
            nuevo = {}
            if clave is not None:
                pila[-1][clave] = nuevo
            pila.append(nuevo)
            clave = None
        elif t == "}":
            if len(pila) > 1:
                pila.pop()
            clave = None
        elif clave is None:
            clave = t
        else:
            pila[-1][clave] = t
            clave = None
    return raiz


def _tokens_vdf(texto):
    i, n = 0, len(texto)
    while i < n:
        c = texto[i]
        if c.isspace():
            i += 1
        elif c == "/" and texto.startswith("//", i):
            j = texto.find("\n", i)
            i = n if j < 0 else j + 1
        elif c in "{}":
            yield c
            i += 1
        elif c == "[":  # condicional tipo [$WIN32]: se descarta
            j = texto.find("]", i)
            i = n if j < 0 else j + 1
        elif c == '"':
            i += 1
            partes = []
            while i < n and texto[i] != '"':
                if texto[i] == "\\" and i + 1 < n:
                    sig = texto[i + 1]
                    partes.append({"n": "\n", "t": "\t"}.get(sig, sig))
                    i += 2
                else:
                    partes.append(texto[i])
                    i += 1
            i += 1
            yield "".join(partes)
        else:
            j = i
            while j < n and not texto[j].isspace() and texto[j] not in '{}"':
                j += 1
            yield texto[i:j]
            i = j


def leer_vdf(ruta):
    try:
        with open(ruta, encoding="utf-8", errors="replace") as f:
            return parsear_vdf(f.read())
    except OSError:
        return {}


def buscar_ci(d, *claves):
    """Navega un dict VDF ignorando mayúsculas/minúsculas en las claves."""
    for k in claves:
        if not isinstance(d, dict):
            return None
        kl = k.lower()
        d = next((v for kk, v in d.items() if kk.lower() == kl), None)
    return d


# ---------------------------------------------------------------- recientes
def registrar_uso(tipo, **datos):
    """Guarda un uso en el historial (recientes.json en el dir de estado)."""
    ruta = dir_estado() / "recientes.json"
    lista = leer_json(ruta, [])
    if not isinstance(lista, list):
        lista = []
    entrada = dict(datos, tipo=tipo, ultima_vez=int(time.time()))
    clave = (tipo, entrada.get("id") or entrada.get("ruta"))
    lista = [e for e in lista if (e.get("tipo"), e.get("id") or e.get("ruta")) != clave]
    lista.insert(0, entrada)
    try:
        ruta.parent.mkdir(parents=True, exist_ok=True)
        with open(ruta, "w", encoding="utf-8") as f:
            json.dump(lista[:50], f, ensure_ascii=False, indent=1)
    except OSError:
        pass
