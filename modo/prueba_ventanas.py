#!/usr/bin/env python3
"""Pruebas de modo/tv-clasificar.lua: a dónde va cada ventana durante el modo.

    python3 modo/prueba_ventanas.py

No hay intérprete de Lua suelto en la PC: se usa el de Hyprland (`hyprctl eval`), cargando
el archivo en un entorno aislado (sus globales no tocan la config viva) y sin despachar nada.
Si no hay Hyprland corriendo, las pruebas se saltean.
"""
import json
import os
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path

AQUI = Path(__file__).resolve().parent
CLASIFICAR = AQUI / "tv-clasificar.lua"
VENTANAS = AQUI / "tv-ventanas.lua"

# (class, title, entorno, lanzando, floating) → destino esperado (None = "otra")
CASOS = [
    # Waydroid: apps sueltas y la interfaz completa
    (("waydroid.org.fdroid.fdroid", "F-Droid", {}, False, False), "android"),
    (("Waydroid", "Waydroid", {}, False, False), "android"),
    # Steam: lo que se ve en la TV al lanzar
    (("steam", "Iniciando...", {}, False, False), "lanzador"),
    (("steam", "Launching...", {}, False, False), "lanzador"),
    (("steam", "Procesando sombreadores Vulkan (40%)", {}, False, False), "lanzador"),
    (("steam", "Iniciar Counter-Strike 2 de todos modos", {}, False, False), "lanzador"),
    (("steam", "Steam - Error", {}, False, False), "lanzador"),
    (("steam", "Steam Big Picture Mode", {}, False, False), "bigpicture"),
    (("steam", "Modo Big Picture de Steam", {}, False, False), "bigpicture"),
    # Steam: lo que no se ve nunca (aunque Steam lo haya abierto la consola: GEN_CONSOLA=1)
    (("steam", "Steam", {"consola": True}, True, False), "steam"),
    (("steam", "Lista de amigos", {}, True, False), "steam"),
    (("steam", "Friends List", {}, False, False), "steam"),
    (("steam", "Juan dice...", {}, True, False), "steam"),
    (("steam", "Juan + 2 chats", {}, True, False), "steam"),
    # Steam sin título reconocible: a la TV solo justo después de lanzar desde la consola
    (("steam", "", {}, True, False), "lanzador"),
    (("steam", "", {}, False, False), "steam"),
    (("steam", "Juan", {}, False, False), "steam"),
    # Diálogos flotantes de Steam (shaders de Vulkan, «Iniciando…») con título genérico o sin título
    (("steam", "Steam", {}, False, True), "lanzador"),
    (("steam", "", {}, False, True), "lanzador"),
    (("steam", "Algo nuevo de Steam", {}, False, True), "lanzador"),
    (("steam", "Lista de amigos", {}, False, True), "steam"),
    # Sin clase todavía (XWayland la pone después): se reconoce por el proceso
    (("", "", {"steam": True}, True, False), "lanzador"),
    (("", "Steam", {"steam": True}, False, False), "steam"),
    (("", "", {}, False, False), None),
    # Juegos y sus lanzadores
    (("steam_app_271590", "Grand Theft Auto V", {"juego": True}, False, False), "juego"),
    (("steam_app_271590", "Rockstar Games Launcher", {"juego": True}, False, False), "lanzador"),
    (("steam_app_1238840", "EA", {"juego": True}, False, False), "lanzador"),
    (("upc.exe", "Ubisoft Connect", {"juego": True}, False, False), "lanzador"),
    (("start_protected_game.exe", "EasyAntiCheat", {"juego": True}, False, False), "lanzador"),
    (("steam_app_1", "Algo", {"juego": True}, False, True), "lanzador"),
    (("cs2", "Counter-Strike 2", {}, False, False), "juego"),
    (("gamescope", "gamescope", {}, False, False), "juego"),
    (("juego-nativo", "Un juego", {"juego": True}, False, False), "juego"),
    # Lo lanzado por la consola y lo demás
    (("mpv", "película.mkv", {"consola": True}, False, False), "consola"),
    (("com.google.Chrome", "YouTube", {"consola": True}, False, False), "consola"),
    (("org.gnome.Nautilus", "Descargas", {}, False, False), None),
]


def lua_str(s):
    """Cadena larga de Lua con un nivel de = que no aparezca adentro."""
    n = 1
    while "]" + "=" * n + "]" in s:
        n += 1
    return "[" + "=" * n + "[" + s + "]" + "=" * n + "]"


def correr_lua(fuente, cuerpo):
    """Carga `fuente` en un entorno aislado, corre `cuerpo` ahí y devuelve lo que escribió."""
    with tempfile.TemporaryDirectory() as d:
        salida = os.path.join(d, "salida.txt")
        prog = f"""
-- Aislado: ni los globales GEN_CONSOLA_* ni hl de la sesión viva son visibles desde la prueba
-- (si lo fueran, cargar tv-ventanas.lua acá quitaría los ganchos del modo activo).
local env = setmetatable({{}}, {{ __index = function(_, k)
    if type(k) == "string" and (k:find("^GEN_CONSOLA") or k == "hl") then return nil end
    return _G[k]
end }})
local o = io.open({lua_str(salida)}, "w")
local f, err = load({lua_str(fuente)}, "prueba", "t", env)
if not f then o:write("ERROR\\t" .. tostring(err)) o:close() return end
local ok, e2 = pcall(f)
if not ok then o:write("ERROR\\t" .. tostring(e2)) o:close() return end
env.SALIDA = o
local g, err3 = load({lua_str(cuerpo)}, "cuerpo", "t", env)
local ok2, e3 = pcall(g)
if not ok2 then o:write("ERROR\\t" .. tostring(e3)) end
o:close()
"""
        r = subprocess.run(["hyprctl", "eval", prog], capture_output=True, text=True, timeout=10)
        if not os.path.exists(salida):
            raise RuntimeError("hyprctl eval no escribió la salida: " + (r.stdout + r.stderr))
        return Path(salida).read_text()


def hay_hyprland():
    return shutil.which("hyprctl") and os.environ.get("HYPRLAND_INSTANCE_SIGNATURE")


@unittest.skipUnless(hay_hyprland(), "sin Hyprland corriendo")
class PruebaClasificar(unittest.TestCase):
    def test_casos(self):
        lineas = []
        for i, ((clase, titulo, env, lanz, flot), _) in enumerate(CASOS):
            env_lua = "{ consola = %s, juego = %s, steam = %s }" % tuple(
                "true" if env.get(k) else "false" for k in ("consola", "juego", "steam"))
            lineas.append(
                f"SALIDA:write({i}, '\\t', tostring(GEN_CONSOLA_CLASIFICAR("
                f"{{ class = {lua_str(clase)}, title = {lua_str(titulo)}, initial_class = '', "
                f"initial_title = '', floating = {'true' if flot else 'false'} }}, {env_lua}, "
                f"{'true' if lanz else 'false'})), '\\n')")
        texto = correr_lua(CLASIFICAR.read_text(), "\n".join(lineas))
        self.assertNotIn("ERROR", texto, texto)
        obtenidos = dict(l.split("\t") for l in texto.strip().splitlines())
        for i, (entrada, esperado) in enumerate(CASOS):
            with self.subTest(entrada=entrada):
                self.assertEqual(obtenidos[str(i)], str(esperado) if esperado else "nil")

    def test_titulo_vacio_usa_el_inicial(self):
        texto = correr_lua(CLASIFICAR.read_text(),
                           "SALIDA:write(GEN_CONSOLA_CLASIFICAR({ class = 'steam', title = '', "
                           "initial_title = 'Lista de amigos' }, {}, true))")
        self.assertEqual(texto, "steam")

    def test_entorno_de_un_proceso(self):
        # El propio hyprctl eval corre en Hyprland: leer el entorno de este proceso de prueba
        env = dict(os.environ, GEN_CONSOLA="1", SteamGameId="271590")
        p = subprocess.Popen(["sleep", "5"], env=env)
        try:
            texto = correr_lua(CLASIFICAR.read_text(),
                               f"local e = GEN_CONSOLA_ENTORNO({p.pid}) "
                               "SALIDA:write(tostring(e.consola), ' ', tostring(e.juego))")
        finally:
            p.kill()
            p.wait()
        self.assertEqual(texto, "true true")

    def test_registro_de_ventanas(self):
        # tv-ventanas.lua con un «hl» de mentira: no registra ganchos ni despacha nada de verdad
        with tempfile.TemporaryDirectory() as d:
            log = os.path.join(d, "ventanas.log")
            stub = (f"GEN_CONSOLA_LOG = {lua_str(log)}\n"
                    "local nada = function() return { set_enabled = function() end, remove = function() end } end\n"
                    "hl = { window_rule = nada, on = nada, get_monitors = function() return {} end, "
                    "dispatch = function() end, timer = nada, get_window = function() return nil end, "
                    "dsp = setmetatable({}, { __index = function() return setmetatable({}, "
                    "{ __index = function() return function() end end }) end }) }\n")
            texto = correr_lua(stub + CLASIFICAR.read_text() + VENTANAS.read_text(),
                               "GEN_CONSOLA_REGISTRAR('abre', { address = '0x1', class = 'steam', "
                               "title = 'Procesando sombreadores Vulkan', floating = true, pid = 0, "
                               "workspace = { id = 1, name = '1' } }, 'lanzador') SALIDA:write('ok')")
            self.assertEqual(texto, "ok")
            linea = Path(log).read_text()
        self.assertIn('class="steam"', linea)
        self.assertIn('title="Procesando sombreadores Vulkan"', linea)
        self.assertIn("-> lanzador", linea)

    def test_tv_ventanas_compila(self):
        texto = correr_lua("", "local f, err = load(" + lua_str(
            CLASIFICAR.read_text() + VENTANAS.read_text()) + ") SALIDA:write(tostring(err))")
        self.assertEqual(texto, "nil")


if __name__ == "__main__":
    unittest.main(verbosity=2)
