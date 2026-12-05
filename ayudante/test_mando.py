"""Tests del ayudante del mando: simulan eventos evdev crudos.

Correr desde la raíz del repo:  python3 -m unittest discover -s ayudante
"""

import io
import json
import os
import struct
import sys
import tempfile
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import mando  # noqa: E402
from mando import (EV_KEY, EV_ABS, EV_SYN, Procesador, decodificar,  # noqa: E402
                   FORMATO_EVENTO)


def crudo(*eventos):
    """Empaqueta (tipo, código, valor) como lo haría el kernel."""
    return b"".join(struct.pack(FORMATO_EVENTO, 1, 0, t, c, v) for t, c, v in eventos)


def procesar_crudo(proc, datos, ahora=0.0):
    salida = []
    for t, c, v in decodificar(datos):
        salida += proc.procesar(t, c, v, ahora)
    return salida


class TestDecodificar(unittest.TestCase):
    def test_tamano_y_campos(self):
        datos = crudo((EV_KEY, mando.BTN_SOUTH, 1), (EV_SYN, 0, 0))
        self.assertEqual(len(datos), 2 * mando.TAM_EVENTO)
        self.assertEqual(decodificar(datos), [(EV_KEY, 0x130, 1), (EV_SYN, 0, 0)])

    def test_evento_incompleto_se_ignora(self):
        datos = crudo((EV_KEY, mando.BTN_SOUTH, 1))
        self.assertEqual(decodificar(datos + b"\x00" * 5), [(EV_KEY, 0x130, 1)])

    def test_valor_negativo(self):
        self.assertEqual(decodificar(crudo((EV_ABS, mando.ABS_X, -32768))),
                         [(EV_ABS, 0, -32768)])


class TestBotones(unittest.TestCase):
    def test_todos_los_botones(self):
        esperado = {
            mando.BTN_SOUTH: "a", mando.BTN_EAST: "b", mando.BTN_WEST: "x",
            mando.BTN_NORTH: "y", mando.BTN_TL: "lb", mando.BTN_TR: "rb",
            mando.BTN_TL2: "lt", mando.BTN_TR2: "rt", mando.BTN_THUMBL: "l3",
            mando.BTN_THUMBR: "r3", mando.BTN_START: "start",
            mando.BTN_SELECT: "select", mando.BTN_MODE: "home",
        }
        for codigo, nombre in esperado.items():
            p = Procesador()
            ev = procesar_crudo(p, crudo((EV_KEY, codigo, 1), (EV_SYN, 0, 0),
                                         (EV_KEY, codigo, 0), (EV_SYN, 0, 0)))
            self.assertEqual(ev, [{"ev": "press", "btn": nombre},
                                  {"ev": "release", "btn": nombre}], nombre)

    def test_codigo_desconocido_no_emite(self):
        self.assertEqual(procesar_crudo(Procesador(), crudo((EV_KEY, 0x2FF, 1))), [])

    def test_autorepeat_del_kernel_ignorado(self):
        p = Procesador()
        ev = procesar_crudo(p, crudo((EV_KEY, mando.BTN_SOUTH, 1), (EV_KEY, mando.BTN_SOUTH, 2)))
        self.assertEqual(ev, [{"ev": "press", "btn": "a"}])

    def test_botones_no_direccionales_no_repiten(self):
        p = Procesador()
        procesar_crudo(p, crudo((EV_KEY, mando.BTN_SOUTH, 1)))
        self.assertEqual(p.tick(5.0), [])


class TestCruceta(unittest.TestCase):
    def test_hat(self):
        p = Procesador()
        ev = procesar_crudo(p, crudo((EV_ABS, mando.ABS_HAT0Y, -1), (EV_ABS, mando.ABS_HAT0Y, 0),
                                     (EV_ABS, mando.ABS_HAT0X, 1), (EV_ABS, mando.ABS_HAT0X, -1),
                                     (EV_ABS, mando.ABS_HAT0X, 0)))
        self.assertEqual(ev, [
            {"ev": "press", "btn": "up"}, {"ev": "release", "btn": "up"},
            {"ev": "press", "btn": "right"}, {"ev": "release", "btn": "right"},
            {"ev": "press", "btn": "left"}, {"ev": "release", "btn": "left"},
        ])

    def test_dpad_como_botones(self):
        p = Procesador()
        ev = procesar_crudo(p, crudo((EV_KEY, mando.BTN_DPAD_DOWN, 1), (EV_KEY, mando.BTN_DPAD_DOWN, 0)))
        self.assertEqual(ev, [{"ev": "press", "btn": "down"}, {"ev": "release", "btn": "down"}])


class TestStick(unittest.TestCase):
    def test_zona_muerta(self):
        p = Procesador()
        # 30% del recorrido: dentro de la zona muerta, no pasa nada.
        self.assertEqual(procesar_crudo(p, crudo((EV_ABS, mando.ABS_X, 10000),
                                                 (EV_ABS, mando.ABS_Y, -9000))), [])

    def test_empuje_y_histeresis(self):
        p = Procesador()
        ev = procesar_crudo(p, crudo((EV_ABS, mando.ABS_Y, 30000)))
        self.assertEqual(ev, [{"ev": "press", "btn": "down"}])
        # Baja a ~43%: sigue apretado (histéresis).
        self.assertEqual(procesar_crudo(p, crudo((EV_ABS, mando.ABS_Y, 14000))), [])
        # Baja a ~15%: se suelta.
        self.assertEqual(procesar_crudo(p, crudo((EV_ABS, mando.ABS_Y, 5000))),
                         [{"ev": "release", "btn": "down"}])

    def test_cruce_directo_de_lado(self):
        p = Procesador()
        ev = procesar_crudo(p, crudo((EV_ABS, mando.ABS_X, -32768), (EV_ABS, mando.ABS_X, 32767)))
        self.assertEqual(ev, [{"ev": "press", "btn": "left"}, {"ev": "release", "btn": "left"},
                              {"ev": "press", "btn": "right"}])

    def test_rango_de_absinfo(self):
        p = Procesador(rangos={mando.ABS_X: (0, 255)})
        self.assertEqual(procesar_crudo(p, crudo((EV_ABS, mando.ABS_X, 128))), [])
        self.assertEqual(procesar_crudo(p, crudo((EV_ABS, mando.ABS_X, 0))),
                         [{"ev": "press", "btn": "left"}])

    def test_stick_y_cruceta_combinados(self):
        p = Procesador()
        ev = procesar_crudo(p, crudo((EV_ABS, mando.ABS_HAT0Y, 1), (EV_ABS, mando.ABS_Y, 32767),
                                     (EV_ABS, mando.ABS_HAT0Y, 0)))
        # Un solo press: el stick sigue manteniendo "down".
        self.assertEqual(ev, [{"ev": "press", "btn": "down"}])
        self.assertEqual(procesar_crudo(p, crudo((EV_ABS, mando.ABS_Y, 0))),
                         [{"ev": "release", "btn": "down"}])

    def test_stick_derecho_ignorado(self):
        self.assertEqual(procesar_crudo(Procesador(), crudo((EV_ABS, mando.ABS_RX, 32767))), [])


class TestGatillos(unittest.TestCase):
    def test_gatillo_analogico(self):
        p = Procesador()
        self.assertEqual(procesar_crudo(p, crudo((EV_ABS, mando.ABS_Z, 300))), [])
        self.assertEqual(procesar_crudo(p, crudo((EV_ABS, mando.ABS_Z, 1023))),
                         [{"ev": "press", "btn": "lt"}])
        self.assertEqual(procesar_crudo(p, crudo((EV_ABS, mando.ABS_Z, 0))),
                         [{"ev": "release", "btn": "lt"}])
        self.assertEqual(procesar_crudo(p, crudo((EV_ABS, mando.ABS_RZ, 900))),
                         [{"ev": "press", "btn": "rt"}])

    def test_gatillo_digital_y_analogico_no_duplican(self):
        p = Procesador()
        ev = procesar_crudo(p, crudo((EV_KEY, mando.BTN_TR2, 1), (EV_ABS, mando.ABS_RZ, 1023)))
        self.assertEqual(ev, [{"ev": "press", "btn": "rt"}])


class TestRepeat(unittest.TestCase):
    def test_tiempos(self):
        p = Procesador()
        procesar_crudo(p, crudo((EV_ABS, mando.ABS_HAT0Y, 1)), ahora=10.0)
        self.assertEqual(p.tick(10.39), [])
        self.assertEqual(p.tick(10.40), [{"ev": "repeat", "btn": "down"}])
        self.assertEqual(p.tick(10.50), [])
        self.assertEqual(p.tick(10.52), [{"ev": "repeat", "btn": "down"}])
        self.assertEqual(p.tick(10.64), [{"ev": "repeat", "btn": "down"}])
        procesar_crudo(p, crudo((EV_ABS, mando.ABS_HAT0Y, 0)), ahora=10.7)
        self.assertEqual(p.tick(20.0), [])
        self.assertIsNone(p.proximo_vencimiento())

    def test_sin_rafagas_si_se_atrasa(self):
        p = Procesador()
        procesar_crudo(p, crudo((EV_KEY, mando.BTN_DPAD_LEFT, 1)), ahora=0.0)
        self.assertEqual(len(p.tick(5.0)), 1)
        self.assertEqual(p.tick(5.0), [])

    def test_soltar_todo(self):
        p = Procesador()
        procesar_crudo(p, crudo((EV_KEY, mando.BTN_SOUTH, 1), (EV_ABS, mando.ABS_X, 32767)))
        self.assertEqual(p.soltar_todo(), [{"ev": "release", "btn": "a"},
                                           {"ev": "release", "btn": "right"}])
        self.assertIsNone(p.proximo_vencimiento())


class TestGrabacionReal(unittest.TestCase):
    """Secuencias copiadas de la grabación del mando real (5/12/2026, xpad)."""

    # Rangos leídos con EVIOCGABS del mando real.
    RANGOS = {mando.ABS_X: (-32768, 32767), mando.ABS_Y: (-32768, 32767),
              mando.ABS_Z: (0, 255), mando.ABS_RZ: (0, 255),
              mando.ABS_HAT0X: (-1, 1), mando.ABS_HAT0Y: (-1, 1)}

    def test_cruceta_derecha_derecha_izquierda_abajo(self):
        p = Procesador(self.RANGOS)
        seq = [(159.395, 0x10, 1), (159.493, 0x10, 0), (159.917, 0x10, 1),
               (160.054, 0x10, 0), (160.324, 0x10, -1), (160.487, 0x10, 0),
               (160.680, 0x11, 1), (160.824, 0x11, 0)]
        salida = []
        for t, c, v in seq:
            salida += p.tick(t)
            salida += p.procesar(EV_ABS, c, v, t)
        self.assertEqual([(e["ev"], e["btn"]) for e in salida], [
            ("press", "right"), ("release", "right"), ("press", "right"),
            ("release", "right"), ("press", "left"), ("release", "left"),
            ("press", "down"), ("release", "down")])

    def test_diagonales_rapidas(self):
        # Tramo real con X e Y solapados: cada dirección se aprieta y suelta pareja.
        p = Procesador(self.RANGOS)
        seq = [(0x10, -1), (0x11, 1), (0x10, 0), (0x11, 0), (0x10, 1), (0x11, -1),
               (0x10, 0), (0x10, -1), (0x11, 0), (0x10, 0)]
        salida = []
        for c, v in seq:
            salida += p.procesar(EV_ABS, c, v, 0.0)
        for d in mando.DIRECCIONES:
            pr = sum(1 for e in salida if e == {"ev": "press", "btn": d})
            rl = sum(1 for e in salida if e == {"ev": "release", "btn": d})
            self.assertEqual(pr, rl, d)
        self.assertEqual(p.soltar_todo(), [])

    def test_gatillo_0_255(self):
        p = Procesador(self.RANGOS)
        self.assertEqual(p.procesar(EV_ABS, mando.ABS_RZ, 100, 0), [])
        self.assertEqual(p.procesar(EV_ABS, mando.ABS_RZ, 200, 0),
                         [{"ev": "press", "btn": "rt"}])
        self.assertEqual(p.procesar(EV_ABS, mando.ABS_RZ, 90, 0), [])
        self.assertEqual(p.procesar(EV_ABS, mando.ABS_RZ, 50, 0),
                         [{"ev": "release", "btn": "rt"}])


class TestEntorno(unittest.TestCase):
    def test_buscar_dispositivo_prefiere_8bitdo(self):
        with tempfile.TemporaryDirectory() as d:
            self.assertIsNone(mando.buscar_dispositivo(d))
            for n in ("usb-Otro_Pad-event-joystick",
                      "usb-8BitDo_8BitDo_Ultimate_2C_Wireless_Controller_X-event-joystick",
                      "usb-Teclado-event-kbd"):
                open(os.path.join(d, n), "w").close()
            self.assertTrue(mando.buscar_dispositivo(d).endswith(
                "Ultimate_2C_Wireless_Controller_X-event-joystick"))

    def test_bateria_por_power_supply(self):
        with tempfile.TemporaryDirectory() as raiz:
            disp = os.path.join(raiz, "devices/usb1/1-9/0003:2DC8:3106.0001")
            os.makedirs(os.path.join(disp, "input/input30"))
            ps = os.path.join(disp, "power_supply/hid-xx-battery")
            os.makedirs(ps)
            with open(os.path.join(ps, "capacity"), "w") as f:
                f.write("80\n")
            os.makedirs(os.path.join(raiz, "class/input/event20"))
            os.symlink(os.path.join(disp, "input/input30"),
                       os.path.join(raiz, "class/input/event20/device"))
            self.assertEqual(mando.leer_bateria("/dev/input/event20", raiz), 80)
            self.assertIsNone(mando.leer_bateria("/dev/input/event99", raiz))

    def test_modo_teclado(self):
        salida = io.StringIO()
        mando.bucle_teclado(io.StringIO("ws\x1b[Cjh"), salida)
        lineas = [json.loads(l) for l in salida.getvalue().splitlines()]
        self.assertEqual(lineas[0]["ev"], "connected")
        self.assertEqual([l["btn"] for l in lineas if l["ev"] == "press"],
                         ["up", "down", "right", "a", "home"])
        self.assertEqual(lineas[-1], {"ev": "disconnected"})

    def test_salida_json_compacta(self):
        s = io.StringIO()
        mando.emitir({"ev": "press", "btn": "a"}, s)
        self.assertEqual(s.getvalue(), '{"ev":"press","btn":"a"}\n')


class TestVariosMandos(unittest.TestCase):
    def test_mezclador(self):
        m = mando.Mezclador()
        self.assertEqual(m.conectar("uno", None)[0]["ev"], "connected")
        self.assertEqual(m.conectar("dos", None), [])          # el segundo no repite connected
        self.assertEqual(m.filtrar({"ev": "press", "btn": "a"}), [{"ev": "press", "btn": "a"}])
        self.assertEqual(m.filtrar({"ev": "press", "btn": "a"}), [])   # el otro mando también
        self.assertEqual(m.filtrar({"ev": "release", "btn": "a"}), [])
        self.assertEqual(m.filtrar({"ev": "release", "btn": "a"}), [{"ev": "release", "btn": "a"}])
        m.filtrar({"ev": "press", "btn": "b"})
        # se desconecta uno con b apretado: suelta b, pero queda un mando
        self.assertEqual(m.desconectar([{"ev": "release", "btn": "b"}]),
                         [{"ev": "release", "btn": "b"}])
        self.assertEqual(m.desconectar([]), [{"ev": "disconnected"}])

    def test_buscar_dispositivos_todos_sin_repetir(self):
        with tempfile.TemporaryDirectory() as d:
            for n in ("e1", "e2"):
                open(os.path.join(d, n), "w").close()
            os.symlink(os.path.join(d, "e1"), os.path.join(d, "usb-8BitDo_A-event-joystick"))
            os.symlink(os.path.join(d, "e2"), os.path.join(d, "usb-8BitDo_B-event-joystick"))
            os.symlink(os.path.join(d, "e2"), os.path.join(d, "usb-Otro-event-joystick"))
            rutas = mando.buscar_dispositivos(d)
            self.assertEqual(len(rutas), 2)
            self.assertTrue(all("8BitDo" in r for r in rutas))


if __name__ == "__main__":
    unittest.main()
