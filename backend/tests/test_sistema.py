"""Tests de backend/sistema.py con fixtures (no toca la red, el audio, Waydroid ni la energía).

    python3 -m unittest discover -s backend/tests -v
"""
import io
import json
import os
import sys
import tempfile
import unittest
from contextlib import redirect_stdout
from pathlib import Path
from unittest import mock

AQUI = Path(__file__).resolve().parent
FIX = AQUI / "fixtures" / "sistema"
sys.path.insert(0, str(AQUI.parent))

import sistema  # noqa: E402


def falso(cmd, timeout=5):
    tabla = {
        ("nmcli", "-t", "-f", "DEVICE,TYPE,STATE,CONNECTION"): "nmcli-device.txt",
        ("nmcli", "-t", "-f", "IN-USE,SSID,SIGNAL,SECURITY"): "nmcli-wifi.txt",
        ("nmcli", "-t", "-f", "NAME,TYPE"): "nmcli-conexiones.txt",
        ("waydroid", "status"): "waydroid-status.txt",
        ("waydroid", "app", "list"): "waydroid-apps.txt",
        ("pw-dump",): "pw-dump.json",
        ("sensors", "-j"): "sensors.json",
    }
    for prefijo, archivo in tabla.items():
        if tuple(cmd[:len(prefijo)]) == prefijo:
            return (FIX / archivo).read_text()
    if cmd == ["nmcli", "radio", "wifi"]:
        return "enabled\n"
    if cmd == ["sh", "-c", "command -v waydroid"]:
        return "/usr/bin/waydroid\n"
    if cmd[:3] == ["waydroid", "prop", "get"]:
        return "es-AR\n"
    return None


def correr_main(args):
    buf = io.StringIO()
    with redirect_stdout(buf), mock.patch.object(sistema, "ejecutar", falso):
        try:
            sistema.main(args)
        except SystemExit as e:
            codigo = e.code
    return json.loads(buf.getvalue()), codigo


class Red(unittest.TestCase):
    def test_partir_escapes(self):
        self.assertEqual(sistema.partir_nmcli(r" :Vecino\:2:41:WPA2"), [" ", "Vecino:2", "41", "WPA2"])

    def test_estado_y_redes(self):
        with mock.patch.object(sistema, "ejecutar", falso):
            r = sistema.red()
        self.assertTrue(r["wifi_habilitado"])
        self.assertTrue(r["cable"]["conectado"])
        self.assertEqual(r["activa"], {"tipo": "cable", "nombre": "Conexión cableada 1", "dispositivo": "enp5s0"})
        ssids = [x["ssid"] for x in r["redes"]]
        self.assertEqual(ssids, ["Casa", "Vecino:2", "Bar"])          # activa primero, sin duplicados ni ocultas
        casa = r["redes"][0]
        self.assertTrue(casa["activa"] and casa["conocida"] and casa["segura"])
        self.assertEqual(casa["senal"], 82)
        self.assertFalse(r["redes"][2]["segura"])

    def test_conectar_simulado_oculta_clave(self):
        d, c = correr_main(["--simular", "red-conectar", "Casa", "secreta123"])
        self.assertEqual(c, 0)
        self.assertTrue(d["simulado"])
        self.assertNotIn("secreta123", json.dumps(d))
        self.assertIn("nmcli device wifi connect Casa password", d["comandos"][0])

    def test_olvidar_y_wifi(self):
        d, _ = correr_main(["--simular", "red-olvidar", "Casa"])
        self.assertEqual(d["comandos"], ["nmcli connection delete id Casa"])
        d, c = correr_main(["--simular", "wifi", "talvez"])
        self.assertEqual((d["ok"], c), (False, 1))

    def test_nunca_ejecuta_con_simular(self):
        with mock.patch.object(sistema.subprocess, "run") as run, mock.patch.object(sistema.subprocess, "Popen") as po:
            for args in (["wifi", "off"], ["energia", "apagar"], ["salida-audio", "72"], ["android-detener"],
                         ["android-interfaz"], ["idioma-android", "en-US"], ["red-buscar"]):
                d, c = correr_main(["--simular"] + args)
                self.assertEqual((d["ok"], d["simulado"], c), (True, True, 0), args)
            run.assert_not_called()
            po.assert_not_called()


class Idioma(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.mkdtemp(prefix="gen-consola-idioma-")
        self.env = mock.patch.dict(os.environ, {"GEN_CONSOLA_CONFIG": self.tmp})
        self.env.start()

    def tearDown(self):
        self.env.stop()

    def test_leer_por_defecto(self):
        d, _ = correr_main(["idioma"])
        self.assertEqual((d["consola"], d["android"]), ("es", "es-AR"))

    def test_cambiar_consola(self):
        d, _ = correr_main(["--simular", "idioma-consola", "en"])
        self.assertTrue(d["simulado"])
        self.assertFalse((Path(self.tmp) / "idioma.json").exists())   # simulado no escribe
        d, _ = correr_main(["idioma-consola", "en"])
        self.assertEqual(d, {"ok": True})
        d, _ = correr_main(["idioma"])
        self.assertEqual(d["consola"], "en")
        d, c = correr_main(["idioma-consola", "klingon"])
        self.assertEqual((d["ok"], c), (False, 1))

    def test_android(self):
        d, _ = correr_main(["--simular", "idioma-android", "en-US"])
        self.assertEqual(d["comandos"], ["waydroid prop set persist.sys.locale en-US"])
        d, _ = correr_main(["--simular", "idioma-android", "en; rm -rf"])
        self.assertFalse(d["ok"])


class Sonido(unittest.TestCase):
    def test_salidas(self):
        with mock.patch.object(sistema, "ejecutar", falso):
            s = sistema.salidas_audio()
        self.assertEqual([(x["id"], x["nombre"], x["predeterminada"]) for x in s],
                         [(89, "HDMI [SAMSUNG]", True), (72, "Auriculares USB", False)])

    def test_elegir(self):
        d, _ = correr_main(["--simular", "salida-audio", "72"])
        self.assertEqual(d["comandos"], ["wpctl set-default 72"])
        d, _ = correr_main(["--simular", "salida-audio", "72; x"])
        self.assertFalse(d["ok"])


class Android(unittest.TestCase):
    def test_estado_y_apps(self):
        d, _ = correr_main(["android"])
        self.assertEqual((d["instalado"], d["sesion"], d["contenedor"]), (True, "RUNNING", "FROZEN"))
        self.assertEqual(d["apps"], [{"id": "com.android.calculator2", "nombre": "Calculator"},
                                     {"id": "com.android.documentsui", "nombre": "Files"}])

    def test_acciones(self):
        for cmd, esperado in (("android-iniciar", "waydroid session start"), ("android-detener", "waydroid session stop"),
                              ("android-interfaz", "waydroid show-full-ui")):
            d, _ = correr_main(["--simular", cmd])
            self.assertEqual(d["comandos"], [esperado])


class Energia(unittest.TestCase):
    def test_comandos(self):
        for cual, esperado in (("suspender", "systemctl suspend"), ("reiniciar", "systemctl reboot"),
                               ("apagar", "systemctl poweroff")):
            d, _ = correr_main(["--simular", "energia", cual])
            self.assertEqual(d["comandos"], [esperado])
        d, c = correr_main(["--simular", "energia", "hibernar"])
        self.assertEqual((d["ok"], c), (False, 1))


class Acerca(unittest.TestCase):
    def test_partes(self):
        self.assertEqual(sistema.uso_cpu((1000, 800), (1100, 850)), 50)
        self.assertIsNone(sistema.uso_cpu((1000, 800), (1000, 800)))
        self.assertEqual(sistema.tiempos_cpu("cpu  10 0 10 70 10 0 0 0\ncpu0 1 1 1 1"), (100, 80))
        self.assertEqual(sistema.ram((FIX / "meminfo.txt").read_text()),
                         {"usada_gb": 7.6, "total_gb": 30.5, "porcentaje": 25})
        self.assertEqual(sistema.temperatura(json.loads((FIX / "sensors.json").read_text())), 59)
        self.assertIsNone(sistema.temperatura({}))

    def test_completo(self):
        d, c = correr_main(["acerca"])
        self.assertEqual(c, 0)
        for k in ("version", "cpu", "ram", "gpu", "nucleo", "equipo"):
            self.assertIn(k, d)


class Errores(unittest.TestCase):
    def test_desconocido(self):
        d, c = correr_main(["volar"])
        self.assertEqual((d["ok"], c), (False, 1))


if __name__ == "__main__":
    unittest.main()
