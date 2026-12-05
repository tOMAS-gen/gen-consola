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
    property bool valorDebajo: false
    property bool destacado: false         // valor en color de acento
    property real progreso: -1             // 0..1 para mostrar una barra (volumen); -1 = sin barra
    implicitHeight: valorDebajo ? valorFila.y + valorFila.height + 0.9 * Tema.u : (progreso >= 0 ? 6 : 4.6) * Tema.u

    MarcoFoco { activo: f.enfocado; radio: Tema.radio }
    Rectangle {
        anchors.fill: parent
        radius: Tema.radio
        border.color: Tema.borde
        color: f.enfocado ? Tema.resalte : Tema.tarjeta
        Behavior on color { ColorAnimation { duration: Tema.animRapida } }
    }

    Texto {
        id: lbl
        anchors { left: parent.left; leftMargin: 1.8 * Tema.u; top: f.progreso >= 0 || f.valorDebajo ? parent.top : undefined; topMargin: 1.4 * Tema.u; verticalCenter: f.progreso < 0 && !f.valorDebajo ? parent.verticalCenter : undefined }
        width: Math.min(implicitWidth, f.width * 0.53)
        text: f.etiqueta; tam: 1.6
    }
    Row {
        id: valorFila
        anchors { right: parent.right; rightMargin: 1.8 * Tema.u; verticalCenter: f.valorDebajo ? undefined : lbl.verticalCenter; top: f.valorDebajo ? lbl.bottom : undefined; topMargin: 0.2 * Tema.u }
        spacing: 0.5 * Tema.u
        readonly property color colorValor: f.destacado || f.enfocado && f.cambiable
            ? Tema.textoActivo : f.cambiable ? Tema.texto : Tema.tenue

        Icono {
            visible: f.cambiable
            anchors.verticalCenter: parent.verticalCenter
            nombre: "go-previous"
            tam: 1
            color: valorFila.colorValor
        }
        Texto {
            width: f.valorDebajo ? f.width - 3.6 * Tema.u
                : Math.min(implicitWidth, Math.max(0, f.width - lbl.width - (f.cambiable ? 7.3 : 4.3) * Tema.u))
            wrapMode: f.valorDebajo ? Text.Wrap : Text.NoWrap
            maximumLineCount: f.valorDebajo ? 2 : 1
            text: f.valor
            tam: 1.6
            font.bold: true
            color: valorFila.colorValor
        }
        Icono {
            visible: f.cambiable
            anchors.verticalCenter: parent.verticalCenter
            nombre: "go-next"
            tam: 1
            color: valorFila.colorValor
        }
    }
    Deslizador {
        visible: f.progreso >= 0
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 1.8 * Tema.u; bottomMargin: 1.3 * Tema.u }
        valor: f.progreso
    }
}
