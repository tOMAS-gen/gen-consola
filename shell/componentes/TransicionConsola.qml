import QtQuick
import ".."

Rectangle {
    id: cortina

    property string fase: "lista"
    property real avance: 1
    readonly property bool activa: fase !== "lista"

    visible: activa
    color: Tema.negroTransicion
    opacity: 1 - avance

    function preparar() {
        avance = 0;
        fase = "cubierta";
    }

    function entrar() {
        if (fase !== "cubierta") return;
        fase = "entrando";
        entrada.start();
    }

    function salir() {
        if (fase === "saliendo" || fase === "cerrada") return;
        entrada.stop();
        fase = "saliendo";
        salida.start();
    }

    NumberAnimation {
        id: entrada
        target: cortina
        property: "avance"
        to: 1
        duration: Tema.animEntradaConsola
        easing.type: Easing.BezierSpline
        easing.bezierCurve: Tema.curvaEntradaConsola
        onFinished: cortina.fase = "lista"
    }

    NumberAnimation {
        id: salida
        target: cortina
        property: "avance"
        to: 0
        duration: Tema.animSalidaConsola
        easing.type: Easing.BezierSpline
        easing.bezierCurve: Tema.curvaSalidaConsola
        onFinished: asentar.start()
    }

    // Dar tiempo al compositor de presentar la cortina opaca antes de restaurar la salida.
    Timer {
        id: asentar
        interval: 50
        onTriggered: cortina.fase = "cerrada"
    }
}
