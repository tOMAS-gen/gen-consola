"""Pruebas de la lógica del modo puntero (sin mando, sin Hyprland, sin X).

    python3 -m unittest ayudante/test_puntero.py -v
"""
import os
import sys
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from puntero import Puntero  # noqa: E402

TV = {"id": 1, "name": "HDMI-A-1", "x": 10000, "y": 0, "width": 2560, "height": 1440,
      "scale": 1.3333334, "activeWorkspace": {"id": 10}}
DP = {"id": 0, "name": "DP-1", "x": 0, "y": 0, "width": 1920, "height": 1080, "scale": 1,
      "activeWorkspace": {"id": 1}}
XR = {"x": 1920, "y": 0, "w": 2560, "h": 1440}   # la TV en coordenadas de X (xrandr)


def cliente(addr, titulo, mon=1, ws=10, tags=(), at=(10480, 300), size=(960, 480), xwayland=True,
            historia=0):
    return {"address": addr, "title": titulo, "class": "steam", "monitor": mon,
            "workspace": {"id": ws}, "tags": list(tags), "at": list(at), "size": list(size),
            "xwayland": xwayland, "mapped": True, "hidden": False, "focusHistoryID": historia}


def press(btn):
    return {"ev": "press", "btn": btn}


def release(btn):
    return {"ev": "release", "btn": btn}


class PruebaPuntero(unittest.TestCase):
    def setUp(self):
        self.p = Puntero("HDMI-A-1")
        self.dialogo = cliente("0xa", "Iniciando...", tags=["gen-mando*"])
        self.juego = cliente("0xb", "Juego", tags=[], at=(10000, 0), size=(1920, 1080), historia=1)
        self.tomi = cliente("0xc", "Orca", mon=0, ws=1)

    def hypr(self, clientes, activa):
        return self.p.hypr(clientes, activa, [DP, TV], XR)

    def test_se_activa_solo_con_ventana_etiquetada_en_la_tv(self):
        ev = self.hypr([self.dialogo, self.juego, self.tomi], self.dialogo)
        self.assertTrue(self.p.activo)
        tv = [e for e in ev if e["ev"] == "tv"][0]
        self.assertEqual(tv["ventanas"], 2)
        pun = [e for e in ev if e["ev"] == "puntero"][0]
        self.assertEqual(pun["modo"], "teclas")
        self.assertEqual(pun["titulo"], "Iniciando...")

    def test_juego_sin_etiqueta_no_lo_activa(self):
        self.hypr([self.juego], self.juego)
        self.assertFalse(self.p.activo)
        self.assertEqual(self.p.boton(press("a")), ([], []))

    def test_foco_en_el_escritorio_de_tomi_no_lo_activa(self):
        self.hypr([self.dialogo, self.tomi], self.tomi)
        self.assertFalse(self.p.activo)

    def test_con_la_consola_al_frente_no_se_activa(self):
        self.p.pantalla = "inicio"
        self.hypr([self.dialogo], self.dialogo)
        self.assertFalse(self.p.activo)

    def test_teclas(self):
        self.hypr([self.dialogo], self.dialogo)
        self.assertEqual(self.p.boton(press("down"))[0], [("tecla", "Tab")])
        self.assertEqual(self.p.boton(press("up"))[0], [("tecla", "Shift+Tab")])
        self.assertEqual(self.p.boton({"ev": "repeat", "btn": "right"})[0], [("tecla", "Right")])
        self.assertEqual(self.p.boton(press("a"))[0], [("tecla", "Return")])
        self.assertEqual(self.p.boton(press("b"))[0], [("tecla", "Escape")])
        self.assertEqual(self.p.boton(release("a")), ([], []))

    def test_y_cambia_a_cursor_y_a_clic(self):
        self.hypr([self.dialogo], self.dialogo)
        acc, ev = self.p.boton(press("y"))
        self.assertEqual(ev[0]["modo"], "cursor")
        # centro del diálogo: 10480 + 480 = 10960 lógico → 960 desde la TV → X = 1920 + 960 * 1.333
        self.assertEqual(acc[0][0], "mover")
        self.assertAlmostEqual(acc[0][1], 1920 + 960 * 1.3333334, delta=1)
        self.assertAlmostEqual(acc[0][2], (300 + 240) * 1.3333334, delta=1)
        self.assertAlmostEqual(ev[0]["x"], 960 / 1920, places=3)
        acc, _ = self.p.boton(press("a"))
        self.assertEqual(acc[-1], ("clic", 1))
        acc, _ = self.p.boton(press("b"))
        self.assertEqual(acc, [("tecla", "Escape")])
        _, ev = self.p.boton(press("y"))
        self.assertEqual(ev[0]["modo"], "teclas")

    def test_stick_mueve_dentro_de_la_ventana(self):
        self.hypr([self.dialogo], self.dialogo)
        self.p.boton(press("y"))
        acc, ev = self.p.stick(1.0, 0.0, 5.0)    # mucho tiempo a fondo: queda en el borde
        self.assertEqual(self.p.fx, 1.0)
        self.assertAlmostEqual(acc[0][1], 1920 + (480 + 960) * 1.3333334, delta=1)
        self.assertEqual(self.p.stick(0.1, 0.1, 0.1), ([], []))   # zona muerta
        self.p.stick(0.0, -1.0, 5.0)
        self.assertEqual(self.p.fy, 0.0)

    def test_stick_en_modo_teclas_no_hace_nada(self):
        self.hypr([self.dialogo], self.dialogo)
        self.assertEqual(self.p.stick(1.0, 1.0, 0.1), ([], []))

    def test_home_y_apaga_y_prende(self):
        self.hypr([self.dialogo], self.dialogo)
        self.p.boton(press("home"))
        _, ev = self.p.boton(press("y"))
        self.assertFalse(ev[0]["activo"])
        self.p.boton(release("y"))
        self.p.boton(release("home"))
        self.assertEqual(self.p.boton(press("a")), ([], []))
        self.p.boton(press("home"))
        _, ev = self.p.boton(press("y"))
        self.assertTrue(ev[0]["activo"])

    def test_home_y_fuerza_en_un_juego_y_pide_foco(self):
        self.hypr([self.juego, self.tomi], self.tomi)    # Tomi tiene el foco en su escritorio
        self.assertFalse(self.p.activo)
        self.p.boton(press("home"))
        self.p.boton(press("y"))
        self.p.boton(release("y"))
        self.p.boton(release("home"))
        self.assertTrue(self.p.activo)
        acc, _ = self.p.boton(press("a"))
        self.assertEqual(acc, [("foco", "0xb"), ("tecla", "Return")])

    def test_mientras_home_esta_apretado_no_manda_teclas(self):
        self.hypr([self.dialogo], self.dialogo)
        self.p.boton(press("home"))
        self.assertEqual(self.p.boton(press("a")), ([], []))

    def test_cuenta_ventanas_de_la_tv_solo_al_cambiar(self):
        ev = self.hypr([self.dialogo, self.tomi], self.tomi)
        self.assertEqual([e["ventanas"] for e in ev if e["ev"] == "tv"], [1])
        ev = self.hypr([self.dialogo, self.tomi], self.tomi)
        self.assertEqual([e for e in ev if e["ev"] == "tv"], [])
        ev = self.hypr([self.tomi], self.tomi)
        self.assertEqual([e["ventanas"] for e in ev if e["ev"] == "tv"], [0])

    def test_oculta_en_especial_no_cuenta(self):
        steam = cliente("0xd", "Steam", ws=-98)
        ev = self.hypr([steam], None)
        self.assertEqual([e["ventanas"] for e in ev if e["ev"] == "tv"], [0])

    def test_ventana_wayland_avisa_que_no_es_compatible(self):
        w = cliente("0xe", "Lanzador", tags=["gen-mando"], xwayland=False)
        ev = self.hypr([w], w)
        self.assertFalse([e for e in ev if e["ev"] == "puntero"][0]["compatible"])

    def test_nueva_ventana_vuelve_a_teclas_y_al_centro(self):
        self.hypr([self.dialogo], self.dialogo)
        self.p.boton(press("y"))
        self.p.stick(1.0, 1.0, 5.0)
        otro = cliente("0xf", "Steam - Error", tags=["gen-mando"])
        self.hypr([otro], otro)
        self.assertEqual((self.p.modo, self.p.fx, self.p.fy), ("teclas", 0.5, 0.5))


if __name__ == "__main__":
    unittest.main(verbosity=2)
