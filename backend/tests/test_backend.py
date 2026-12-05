"""Tests del backend con fixtures. Correr desde la raíz del repo:

    python3 -m unittest discover -s backend/tests -v
"""
import io
import json
import os
import shutil
import subprocess
import sys
import tempfile
import unittest
from contextlib import redirect_stdout
from pathlib import Path
from unittest import mock

AQUI = Path(__file__).resolve().parent
FIX = AQUI / "fixtures"
BACKEND = AQUI.parent
sys.path.insert(0, str(BACKEND))

import accion  # noqa: E402
import comun  # noqa: E402
import datos  # noqa: E402


# Salida simulada de Waydroid: los tests la cambian (None = la sesión no responde).
WAYDROID = {"lista": None, "estado": "Session:\tRUNNING\n"}


def lista_waydroid(*apps):
    return "".join(f"Name: {n}\npackageName: {p}\ncategories:\n\tandroid.intent.category.LAUNCHER\n"
                   for n, p in apps)


def falso_ejecutar(cmd, timeout=5):
    """Reemplaza comandos del sistema por las fixtures."""
    if cmd == ["waydroid", "app", "list"]:
        v = WAYDROID["lista"]
        return v() if callable(v) else v
    if cmd == ["waydroid", "status"]:
        return WAYDROID["estado"]
    if cmd[:3] == ["hyprctl", "-j", "monitors"]:
        return (FIX / "monitors.json").read_text()
    if cmd[:3] == ["hyprctl", "-j", "clients"]:
        return (FIX / "clients.json").read_text()
    if cmd == ["pw-dump"]:
        return (FIX / "pw-dump.json").read_text()
    if cmd[:2] == ["wpctl", "get-volume"]:
        return "Volume: 0.40 [MUTED]\n"
    return None


class Base(unittest.TestCase):
    def setUp(self):
        self.tmp = Path(tempfile.mkdtemp(prefix="gen-consola-test-"))
        raiz = self.tmp / "Steam"
        sa = raiz / "steamapps"
        sa2 = raiz / "biblio2" / "steamapps"
        sa.mkdir(parents=True)
        sa2.mkdir(parents=True)
        (sa / "libraryfolders.vdf").write_text(
            (FIX / "libraryfolders.vdf").read_text().replace("__RAIZ__", str(raiz)))
        for n in ("730", "1493710", "228980"):
            shutil.copy(FIX / f"appmanifest_{n}.acf", sa)
        shutil.copy(FIX / "appmanifest_1971870.acf", sa2)
        cfg = raiz / "userdata" / "123" / "config"
        cfg.mkdir(parents=True)
        shutil.copy(FIX / "localconfig.vdf", cfg)
        cache = raiz / "appcache" / "librarycache"
        # 730: formato nuevo plano; 1971870: subcarpeta hash + capsule; viejo para el héroe.
        (cache / "730").mkdir(parents=True)
        (cache / "730" / "library_600x900.jpg").write_bytes(b"x")
        (cache / "1971870" / "abc123").mkdir(parents=True)
        (cache / "1971870" / "abc123" / "library_capsule.jpg").write_bytes(b"x")
        (cache / "1971870_library_hero.jpg").write_bytes(b"x")
        self.raiz = raiz

        conf = self.tmp / "config"
        conf.mkdir()
        (conf / "preferencias.json").write_text(json.dumps(
            {"salida_tv": "HDMI-A-1", "audio_tv": "hdmi", "steam": str(raiz)}))
        apps_dir = self.tmp / "share" / "applications"
        apps_dir.mkdir(parents=True)
        (apps_dir / "org.prueba.App.desktop").write_text(
            "[Desktop Entry]\nName=Prueba\nName[es]=Prueba ES\nIcon=/no/existe.png\n"
            "Exec=prueba\n[Desktop Action x]\nName=Otra\n")
        (conf / "apps.json").write_text(json.dumps([
            {"origen": "web", "id": "youtube", "nombre": "YouTube", "url": "https://youtube.com"},
            {"origen": "desktop", "id": "org.prueba.App"},
            {"origen": "desktop", "id": "no.instalada"},
            {"origen": "android", "id": "com.netflix"},
        ]))
        (conf / "fijados.json").write_text('[{"tipo":"juego","id":"730"}]')
        self.estado = self.tmp / "estado"
        self.env = mock.patch.dict(os.environ, {
            "GEN_CONSOLA_CONFIG": str(conf), "GEN_CONSOLA_ESTADO": str(self.estado),
            "XDG_DATA_HOME": str(self.tmp / "share"), "XDG_DATA_DIRS": str(self.tmp / "nada"),
            "LANG": "es_AR.UTF-8"})
        self.env.start()
        self.parches = [mock.patch.object(datos, "ejecutar", falso_ejecutar),
                        mock.patch.object(accion, "ejecutar", falso_ejecutar)]
        for p in self.parches:
            p.start()
        WAYDROID["lista"] = None
        WAYDROID["estado"] = "Session:\tRUNNING\n"

    def tearDown(self):
        for p in self.parches:
            p.stop()
        self.env.stop()
        shutil.rmtree(self.tmp)


class TestVDF(unittest.TestCase):
    def test_anidado_comentarios_escapes(self):
        d = comun.parsear_vdf('"A"\n{\n // nota\n "b" "1"\n "c" { "d" "x \\"y\\"" }\n "e" "2" [$WIN32]\n}')
        self.assertEqual(d, {"A": {"b": "1", "c": {"d": 'x "y"'}, "e": "2"}})

    def test_buscar_sin_mayusculas(self):
        d = comun.parsear_vdf('"Raiz" { "Apps" { "1" "x" } }')
        self.assertEqual(comun.buscar_ci(d, "raiz", "apps", "1"), "x")
        self.assertIsNone(comun.buscar_ci(d, "raiz", "nada", "1"))


class TestJuegos(Base):
    def test_lista_excluye_herramientas_y_ordena(self):
        js = datos.juegos()
        self.assertEqual([j["id"] for j in js], ["1971870", "730"])
        mk, cs = js
        self.assertEqual(mk["nombre"], 'Mortal "Kombat" 1')
        self.assertEqual(mk["ultima_vez"], 1750000000)  # de localconfig
        self.assertEqual(mk["horas"], 13.0)
        self.assertTrue(mk["portada"].endswith("abc123/library_capsule.jpg"))
        self.assertTrue(mk["heroe"].endswith("1971870_library_hero.jpg"))
        self.assertEqual(cs["ultima_vez"], 1700000500)
        self.assertEqual(cs["horas"], 2.5)
        self.assertIsNone(cs["heroe"])
        self.assertEqual(cs["origen"], "steam")

    def test_sin_steam(self):
        with mock.patch.object(datos, "raiz_steam", return_value=None):
            self.assertEqual(datos.juegos(), [])

    def test_cli_juegos(self):
        r = subprocess.run([sys.executable, str(BACKEND / "datos.py"), "juegos"],
                           capture_output=True, text=True, env=os.environ.copy())
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertEqual(len(json.loads(r.stdout)), 2)

    def test_cli_error(self):
        r = subprocess.run([sys.executable, str(BACKEND / "datos.py"), "cualquiera"],
                           capture_output=True, text=True)
        self.assertEqual(r.returncode, 1)
        self.assertIn("error", json.loads(r.stdout))


class TestApps(Base):
    def test_curadas_sin_waydroid(self):
        with mock.patch.object(datos, "waydroid_instalado", return_value=False):
            a = datos.apps()
        self.assertEqual(a[0], {"aviso": "waydroid-no-instalado"})
        self.assertEqual([x["id"] for x in a[1:]], ["youtube", "org.prueba.App"])
        self.assertEqual(a[2]["nombre"], "Prueba ES")
        self.assertIsNone(a[2]["icono"])

    def test_con_waydroid_solo_instaladas_y_sin_sistema(self):
        WAYDROID["lista"] = lista_waydroid(("Settings", "com.android.settings"),
                                           ("Browser", "org.lineageos.jelly"),
                                           ("F-Droid", "org.fdroid.fdroid"))
        with mock.patch.object(datos, "waydroid_instalado", return_value=True):
            a = datos.apps()
        self.assertNotIn({"aviso": "waydroid-no-instalado"}, a)
        android = [x for x in a if x.get("origen") == "android"]
        # com.netflix está curada pero NO instalada: no aparece. Las de sistema tampoco.
        self.assertEqual([(x["id"], x["nombre"]) for x in android], [("org.fdroid.fdroid", "F-Droid")])

    def test_curada_instalada_usa_nombre_de_config(self):
        WAYDROID["lista"] = lista_waydroid(("Netflix", "com.netflix"))
        with mock.patch.object(datos, "waydroid_instalado", return_value=True):
            a = datos.apps()
        self.assertEqual([x["id"] for x in a if x.get("origen") == "android"], ["com.netflix"])

    def test_waydroid_detenido_usa_ultima_lista(self):
        WAYDROID["lista"] = lista_waydroid(("F-Droid", "org.fdroid.fdroid"))
        with mock.patch.object(datos, "waydroid_instalado", return_value=True):
            datos.apps()                     # guarda la lista
            WAYDROID["lista"] = None         # la sesión se detuvo
            a = datos.apps()
        self.assertEqual([x["id"] for x in a if x.get("origen") == "android"], ["org.fdroid.fdroid"])

    def test_waydroid_detenido_sin_cache(self):
        with mock.patch.object(datos, "waydroid_instalado", return_value=True):
            a = datos.apps()
        self.assertEqual(a[0], {"aviso": "waydroid-detenido"})
        self.assertFalse([x for x in a if x.get("origen") == "android"])


class TestArchivos(Base):
    def test_listado(self):
        c = self.tmp / "media"
        (c / "zcarpeta").mkdir(parents=True)
        (c / "Acarpeta").mkdir()
        (c / "peli.MKV").write_bytes(b"123")
        (c / "tema.flac").write_bytes(b"")
        (c / "foto.jpg").write_bytes(b"")
        (c / "doc.pdf").write_bytes(b"")
        (c / "app.APK").write_bytes(b"")
        (c / ".oculto").write_bytes(b"")
        r = datos.archivos(str(c))
        self.assertEqual(r["carpeta"], str(c))
        self.assertEqual(r["padre"], str(self.tmp))
        self.assertEqual([(i["nombre"], i["tipo"]) for i in r["items"]], [
            ("Acarpeta", "carpeta"), ("zcarpeta", "carpeta"), ("app.APK", "apk"), ("doc.pdf", "otro"),
            ("foto.jpg", "imagen"), ("peli.MKV", "video"), ("tema.flac", "audio")])
        self.assertEqual(r["items"][5]["tamano"], 3)

    def test_raiz_y_error(self):
        self.assertIsNone(datos.archivos("/")["padre"])
        with self.assertRaises(ValueError):
            datos.archivos(str(self.tmp / "no-existe"))


class TestSistema(Base):
    def test_sistema(self):
        s = datos.sistema()
        self.assertEqual(s["pantalla"]["modo"], "2560x1440@60")
        self.assertEqual(s["pantalla"]["modos"],
                         ["3840x2160@60", "2560x1440@60", "1920x1080@60", "1920x1080@50"])
        self.assertEqual(s["audio"]["volumen"], 0.4)
        self.assertTrue(s["audio"]["silencio"])
        self.assertEqual(s["audio"]["salida"], "Navi HDMI [SAMSUNG]")
        self.assertIn("conectado", s["mando"])

    def test_fijados(self):
        self.assertEqual(datos.fijados(), [{"tipo": "juego", "id": "730"}])


class TestAcciones(Base):
    def correr(self, *args):
        f = io.StringIO()
        with redirect_stdout(f), self.assertRaises(SystemExit) as cm:
            accion.main(list(args))
        return cm.exception.code, json.loads(f.getvalue())

    def test_simular_no_ejecuta_ni_registra(self):
        with mock.patch("subprocess.run") as run, mock.patch("subprocess.Popen") as popen:
            codigo, r = self.correr("--simular", "abrir", "juego", "730")
            run.assert_not_called()
            popen.assert_not_called()
        self.assertEqual(codigo, 0)
        self.assertEqual(r["comandos"][-1], ["steam", "steam://rungameid/730"])
        self.assertFalse((self.estado / "recientes.json").exists())

    def test_juego_marca_el_lanzamiento_para_tv_ventanas(self):
        with mock.patch("shutil.which", return_value="/usr/bin/hyprctl"):
            codigo, r = self.correr("--simular", "abrir", "juego", "730")
        self.assertEqual(r["comandos"], [["hyprctl", "eval", "GEN_CONSOLA_LANZANDO = os.time()"],
                                         ["steam", "steam://rungameid/730"]])

    def test_big_picture(self):
        apps = json.loads((self.tmp / "config" / "apps.json").read_text()) if (self.tmp / "config" / "apps.json").exists() else []
        apps.append({"origen": "desktop", "id": "steam", "nombre": "Steam Big Picture",
                     "especial": "bigpicture"})
        (self.tmp / "config" / "apps.json").write_text(json.dumps(apps))
        with mock.patch("shutil.which", return_value="/usr/bin/hyprctl"):
            codigo, r = self.correr("--simular", "abrir", "app", "desktop", "steam")
        self.assertEqual(codigo, 0, r)
        # sin env GEN_CONSOLA=1 ni hl.exec_cmd: la ventana la abre el Steam que ya corre
        self.assertEqual(r["comandos"], [["hyprctl", "eval", "GEN_CONSOLA_LANZANDO = os.time()"],
                                         ["steam", "steam://open/bigpicture"]])

    def test_abrir_app_web_en_tv(self):
        codigo, r = self.correr("abrir", "app", "web", "youtube", "--simular")
        self.assertEqual(codigo, 0)
        cmd = r["comandos"][0]
        if cmd[0] == "hyprctl":
            self.assertEqual(cmd[1], "eval")
            self.assertTrue(cmd[2].startswith("hl.exec_cmd([==[env GEN_CONSOLA=1 "))
            self.assertIn('{ monitor = "HDMI-A-1", fullscreen = true }', cmd[2])
            self.assertIn("youtube.com", cmd[2])

    def test_app_no_curada(self):
        codigo, r = self.correr("--simular", "abrir", "app", "desktop", "firefox")
        self.assertEqual(codigo, 1)
        self.assertFalse(r["ok"])

    def test_android_sin_waydroid(self):
        with mock.patch.object(datos, "waydroid_instalado", return_value=False):
            codigo, r = self.correr("--simular", "abrir", "app", "android", "com.netflix")
        self.assertEqual(r, {"ok": False, "error": "waydroid-no-instalado"})

    def test_abrir_archivo(self):
        p = self.tmp / "peli.mkv"
        p.write_bytes(b"")
        codigo, r = self.correr("--simular", "abrir", "archivo", str(p))
        self.assertEqual(codigo, 0)
        self.assertIn(str(p), json.dumps(r["comandos"]))
        codigo, r = self.correr("--simular", "abrir", "archivo", str(self.tmp / "no.mkv"))
        self.assertEqual(codigo, 1)

    def test_cerrar_ventana_de_la_tv(self):
        codigo, r = self.correr("--simular", "cerrar")
        self.assertEqual(r["comandos"], [["hyprctl", "eval", "hl.dispatch(hl.dsp.window.close({ window = 'address:0xbbb' }))"]])
        self.assertEqual(r["ventana"]["clase"], "mpv")

    def test_volumen(self):
        self.assertEqual(self.correr("--simular", "volumen", "0.4")[1]["comandos"],
                         [["wpctl", "set-volume", "-l", "1.0", "89", "0.4"]])
        self.assertEqual(self.correr("--simular", "volumen", "+0.05")[1]["comandos"][0][-1], "0.05+")
        self.assertEqual(self.correr("--simular", "volumen", "-0.05")[1]["comandos"][0][-1], "0.05-")
        self.assertEqual(self.correr("--simular", "volumen", "1.5")[0], 1)
        self.assertEqual(self.correr("--simular", "volumen", "abc")[0], 1)
        self.assertEqual(self.correr("--simular", "silencio")[1]["comandos"],
                         [["wpctl", "set-mute", "89", "toggle"]])

    def test_pantalla(self):
        codigo, r = self.correr("--simular", "pantalla", "1920x1080@60")
        self.assertEqual(r["comandos"],
                         [["hyprctl", "eval", 'hl.monitor({ output = "HDMI-A-1", mode = "1920x1080@60", '
                                    'position = "1920x0", scale = "1.3333334" })']])
        self.assertEqual(self.correr("--simular", "pantalla", "800x600@60")[0], 1)

    def test_fallo_hyprctl(self):
        self.assertFalse(accion._hyprctl_fallo(["hyprctl", "eval", "x"], ""))
        self.assertFalse(accion._hyprctl_fallo(["hyprctl", "dispatch", "x"], "ok"))
        self.assertTrue(accion._hyprctl_fallo(["hyprctl", "eval", "x"], "Lua error: algo"))
        self.assertTrue(accion._hyprctl_fallo(["hyprctl", "dispatch", "x"], "Invalid dispatcher"))

    def test_ejecucion_real_registra_recientes(self):
        """Sin --simular, con subprocess simulado: lanza y registra en recientes."""
        with mock.patch("subprocess.Popen") as popen, mock.patch("subprocess.run") as run:
            codigo, r = self.correr("abrir", "juego", "730")
        self.assertEqual(r, {"ok": True})
        popen.assert_called_once()
        # la marca para tv-ventanas.lua va por run (si hay hyprctl), nunca al Hyprland de verdad
        for c in run.call_args_list:
            self.assertEqual(c.args[0], accion.MARCA_LANZAMIENTO)
        with mock.patch("subprocess.run") as run, mock.patch("subprocess.Popen"):
            run.return_value = subprocess.CompletedProcess([], 0, "ok", "")
            p = self.tmp / "tema.mp3"
            p.write_bytes(b"")
            self.correr("abrir", "archivo", str(p))
        rec = datos.recientes()
        tipos = [e["tipo"] for e in rec]
        self.assertIn("archivo", tipos)
        # el juego 730 no se duplica: viene de Steam con su tipo
        self.assertEqual([e["id"] for e in rec if e["tipo"] == "juego"].count("730"), 1)
        self.assertEqual(rec[0]["tipo"], "archivo")


if __name__ == "__main__":
    unittest.main()


class TestInstalarApk(Base):
    def setUp(self):
        super().setUp()
        self.apk = self.tmp / "app.apk"
        self.apk.write_bytes(b"PK")
        self.wd = mock.patch.object(datos, "waydroid_instalado", return_value=True)
        self.wd.start()
        self.sleep = mock.patch.object(accion.time, "sleep")
        self.sleep.start()

    def tearDown(self):
        self.sleep.stop()
        self.wd.stop()
        super().tearDown()

    def correr(self, *args):
        f = io.StringIO()
        with redirect_stdout(f), self.assertRaises(SystemExit) as cm:
            accion.main(list(args))
        return cm.exception.code, json.loads(f.getvalue())

    def test_simular(self):
        with mock.patch("subprocess.run") as run, mock.patch("subprocess.Popen") as popen:
            codigo, r = self.correr("--simular", "instalar", "apk", str(self.apk))
            run.assert_not_called()
            popen.assert_not_called()
        self.assertEqual(codigo, 0)
        self.assertEqual(r["comandos"], [["waydroid", "app", "install", str(self.apk)]])

    def test_simular_con_sesion_detenida(self):
        WAYDROID["estado"] = "Session:\tSTOPPED\n"
        codigo, r = self.correr("--simular", "instalar", "apk", str(self.apk))
        self.assertEqual(r["comandos"][0], ["waydroid", "session", "start"])

    def test_detecta_paquete_nuevo(self):
        llamadas = {"n": 0}

        def lista():
            llamadas["n"] += 1
            base = [("Settings", "com.android.settings")]
            # recién aparece en la tercera consulta (después de instalar)
            return lista_waydroid(*(base + ([("F-Droid", "org.fdroid.fdroid")] if llamadas["n"] >= 3 else [])))
        WAYDROID["lista"] = lista
        ok = subprocess.CompletedProcess([], 0, "", "")
        with mock.patch("subprocess.run", return_value=ok) as run:
            codigo, r = self.correr("instalar", "apk", str(self.apk))
        self.assertEqual(codigo, 0, r)
        self.assertEqual(r, {"ok": True, "paquete": "org.fdroid.fdroid", "nombre": "F-Droid"})
        run.assert_called_once()
        self.assertEqual(run.call_args[0][0], ["waydroid", "app", "install", str(self.apk)])

    def test_arranca_la_sesion_si_no_corre(self):
        WAYDROID["estado"] = "Session:\tSTOPPED\n"
        estado = {"arrancada": False}

        def lista():
            return lista_waydroid(("F-Droid", "org.fdroid.fdroid")) if estado["arrancada"] else None

        def popen(cmd, **kw):
            self.assertEqual(cmd, ["waydroid", "session", "start"])
            estado["arrancada"] = True
            return mock.Mock()
        WAYDROID["lista"] = lista
        ok = subprocess.CompletedProcess([], 0, "", "")
        with mock.patch("subprocess.Popen", side_effect=popen), \
                mock.patch("subprocess.run", return_value=ok), \
                mock.patch.object(accion, "ESPERA_PAQUETE", 0):
            codigo, r = self.correr("instalar", "apk", str(self.apk))
        self.assertTrue(estado["arrancada"])
        # ya estaba instalada: no hay paquete nuevo
        self.assertEqual(r, {"ok": True, "paquete": None, "aviso": "sin-paquete-nuevo"})

    def test_sesion_que_no_responde(self):
        WAYDROID["estado"] = "Session:\tSTOPPED\n"
        with mock.patch("subprocess.Popen"), mock.patch.object(accion, "ESPERA_SESION", 0):
            codigo, r = self.correr("instalar", "apk", str(self.apk))
        self.assertEqual(codigo, 1)
        self.assertIn("no respondió", r["error"])

    def test_error_de_instalacion(self):
        WAYDROID["lista"] = lista_waydroid(("Settings", "com.android.settings"))
        mal = subprocess.CompletedProcess([], 0, "", "Failed to install: INSTALL_FAILED_INVALID_APK")
        with mock.patch("subprocess.run", return_value=mal):
            codigo, r = self.correr("instalar", "apk", str(self.apk))
        self.assertEqual(codigo, 1)
        self.assertIn("INSTALL_FAILED_INVALID_APK", r["error"])

    def test_no_es_apk_o_no_existe(self):
        pdf = self.tmp / "doc.pdf"
        pdf.write_bytes(b"")
        self.assertIn("no es un APK", self.correr("instalar", "apk", str(pdf))[1]["error"])
        self.assertIn("no existe", self.correr("instalar", "apk", str(self.tmp / "x.apk"))[1]["error"])

    def test_sin_waydroid(self):
        with mock.patch.object(datos, "waydroid_instalado", return_value=False):
            codigo, r = self.correr("instalar", "apk", str(self.apk))
        self.assertEqual(r, {"ok": False, "error": "waydroid-no-instalado"})

    def test_abrir_android_instalada_no_curada(self):
        codigo, r = self.correr("--simular", "abrir", "app", "android", "org.fdroid.fdroid")
        self.assertEqual(codigo, 0, r)
        self.assertIn("org.fdroid.fdroid", r["comandos"][0][-1])
