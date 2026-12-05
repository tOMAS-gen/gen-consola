#!/usr/bin/env python3
"""Pruebas del detector de la combinación (python3 modo/prueba_combo.py)."""
import os
import sys
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from combo import Detector  # noqa: E402


def p(b): return {"ev": "press", "btn": b}
def r(b): return {"ev": "release", "btn": b}


class Reloj:
    def __init__(self): self.t = 100.0
    def __call__(self): return self.t


class PruebaDetector(unittest.TestCase):
    def setUp(self):
        self.reloj = Reloj()
        self.d = Detector(reloj=self.reloj)

    def correr(self, evs):
        return [self.d.evento(e) for e in evs]

    def test_combo_en_cualquier_orden(self):
        self.assertEqual(self.correr([p("l3"), p("start"), p("select")]), [False, False, True])

    def test_falta_uno_no_dispara(self):
        self.assertEqual(self.correr([p("select"), p("start"), r("select"), p("l3")]), [False] * 4)

    def test_mantener_y_repeat_no_redisparan(self):
        res = self.correr([p("select"), p("start"), p("l3"), {"ev": "repeat", "btn": "l3"}, p("a")])
        self.assertEqual(res, [False, False, True, False, False])

    def test_soltar_y_volver_a_apretar(self):
        self.correr([p("select"), p("start"), p("l3")])
        self.reloj.t += 5
        self.assertEqual(self.correr([r("l3"), p("l3")]), [False, True])

    def test_espera_entre_disparos(self):
        self.correr([p("select"), p("start"), p("l3")])
        self.reloj.t += 0.5
        self.assertEqual(self.correr([r("l3"), p("l3")]), [False, False])

    def test_desconexion_limpia(self):
        self.correr([p("select"), p("start"), {"ev": "disconnected"}])
        self.assertEqual(self.correr([p("l3")]), [False])

    def test_eventos_raros(self):
        self.assertEqual(self.correr([{}, {"ev": "connected", "nombre": "x", "bateria": None}]), [False, False])


if __name__ == "__main__":
    unittest.main(verbosity=2)
