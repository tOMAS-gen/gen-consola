import QtQuick
import ".."

// Fila de ajuste de la pantalla Sistema: «Etiqueta ........ ‹ valor ›».
// Si «cambiable» es true muestra las flechas; el que la usa maneja izq/der.
Item {
    id: f
    property string etiqueta: ""
    property string valor: ""
    property bool cambiable: false
    property bool enfocado: false
    property bool destacado: false         // valor en color de acento
    property real progreso: -1             // 0..1 para mostrar una barra (volumen); -1 = sin barra
    implicitHeight: (progreso >= 0 ? 6 : 4.6) * Tema.u

    MarcoFoco { activo: f.enfocado; radio: Tema.radio }
    Rectangle { anchors.fill: parent; radius: Tema.radio; color: f.enfocado ? Tema.tarjetaFuerte : Tema.tarjeta }

    Texto {
        id: lbl
        anchors { left: parent.left; leftMargin: 1.8 * Tema.u; top: parent.top; topMargin: 1.4 * Tema.u }
        text: f.etiqueta; tam: 1.6
    }
    Texto {
        anchors { right: parent.right; rightMargin: 1.8 * Tema.u; verticalCenter: lbl.verticalCenter }
        width: Math.min(implicitWidth, f.width - lbl.implicitWidth - 5 * Tema.u)
        horizontalAlignment: Text.AlignRight
        text: f.cambiable ? "‹  " + f.valor + "  ›" : f.valor
        tam: 1.6; font.bold: true
        color: f.destacado || f.enfocado && f.cambiable ? Tema.acento : f.cambiable ? Tema.texto : Tema.tenue
    }
    Rectangle {
        visible: f.progreso >= 0
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 1.8 * Tema.u; bottomMargin: 1.3 * Tema.u }
        height: 0.7 * Tema.u; radius: height / 2
        color: Qt.rgba(1, 1, 1, 0.15)
        Rectangle {
            width: parent.width * Math.max(0, Math.min(1, f.progreso)); height: parent.height; radius: parent.radius
            color: Tema.acento
            Behavior on width { NumberAnimation { duration: Tema.animRapida } }
        }
    }
}
