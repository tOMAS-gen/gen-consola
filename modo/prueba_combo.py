#!/usr/bin/env python3
"""Pruebas del detector de la combinación (python3 modo/prueba_combo.py)."""
import os
import sys
import tempfile
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from combo import Detector, accion_a_ejecutar  # noqa: E402


def p(b): return {"ev": "press", "btn": b}
def r(b): return {"ev": "release", "btn": b}


class Reloj:
    def __init__(self): self.t = 100.0
    def __call__(self): return self.t


class PruebaDetector(unittest.TestCase):
    """Home + Start mantenidos 1 s."""
    def setUp(self):
        self.reloj = Reloj()
        self.d = Detector(reloj=self.reloj)

    def correr(self, evs):
        return [self.d.evento(e) for e in evs]

    def esperar(self, s):
        self.reloj.t += s
        return self.d.tick()

    def test_mantener_un_segundo_dispara(self):
        self.assertEqual(self.correr([p("home"), p("start")]), [False, False])
        self.assertEqual(self.d.proximo(), 1.0)
        self.assertFalse(self.esperar(0.5))
        self.assertTrue(self.esperar(0.6))
        self.assertIsNone(self.d.proximo())

    def test_en_cualquier_orden(self):
        self.correr([p("start"), p("home")])
        self.assertTrue(self.esperar(1.0))

    def test_soltar_antes_no_dispara(self):
        self.correr([p("home"), p("start")])
        self.reloj.t += 0.5
        self.assertEqual(self.correr([r("start")]), [False])
        self.assertFalse(self.esperar(2))

    def test_home_solo_no_dispara(self):
        self.correr([p("home")])
        self.assertFalse(self.esperar(3))
        self.assertEqual(self.correr([r("home")]), [False])

    def test_mantener_mas_no_redispara(self):
        self.correr([p("home"), p("start")])
        self.assertTrue(self.esperar(1))
        self.assertFalse(self.esperar(5))
        self.assertEqual(self.correr([{"ev": "repeat", "btn": "start"}, p("a")]), [False, False])

    def test_soltar_y_volver(self):
        self.correr([p("home"), p("start")])
        self.assertTrue(self.esperar(1))
        self.reloj.t += 5
        self.correr([r("start"), p("start")])
        self.assertTrue(self.esperar(1))

    def test_espera_entre_disparos(self):
        self.correr([p("home"), p("start")])
        self.assertTrue(self.esperar(1))
        self.correr([r("start"), p("start")])
        self.assertFalse(self.esperar(0.5))  # 1,5 s desde el disparo anterior: no

    def test_desconexion_limpia(self):
        self.correr([p("home"), p("start"), {"ev": "disconnected"}])
        self.assertFalse(self.esperar(2))

    def test_eventos_raros(self):
        self.assertEqual(self.correr([{}, {"ev": "connected", "nombre": "x", "bateria": None}]), [False, False])


class PruebaAccion(unittest.TestCase):
    def setUp(self):
        self.dir = tempfile.mkdtemp()

    def escribir(self, nombre, texto):
        with open(os.path.join(self.dir, nombre), "w") as f:
            f.write(texto)

    def test_apagado_activa(self):
        self.assertEqual(accion_a_ejecutar(self.dir), "on")

    def test_activo_en_inicio_desactiva(self):
        self.escribir("estado.json", "{}")
        self.escribir("pantalla", "inicio\n")
        self.assertEqual(accion_a_ejecutar(self.dir), "off")

    def test_activo_con_juego_o_menu_ignora(self):
        self.escribir("estado.json", "{}")
        for pantalla in ("juego", "menu", "juegos", "dialogo"):
            self.escribir("pantalla", pantalla)
            self.assertIsNone(accion_a_ejecutar(self.dir), pantalla)

    def test_activo_sin_interfaz_deja_salir(self):
        self.escribir("estado.json", "{}")
        self.assertEqual(accion_a_ejecutar(self.dir), "off")


if __name__ == "__main__":
    unittest.main(verbosity=2)
