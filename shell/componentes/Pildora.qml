import QtQuick
import ".."

// Botón/opción de menú en forma de píldora (menú de Sistema, menú Home).
// Enfocada: fondo ámbar con texto oscuro + contorno.
Item {
    id: p
    property string icono: ""
    property string texto: ""
    property string detalle: ""            // texto a la derecha (opcional)
    property bool enfocado: false
    property bool seleccionado: false      // elegido pero sin foco (p. ej. categoría abierta)
    property real radio: Tema.radioChico
    signal activado()
    implicitHeight: 3.6 * Tema.u
    implicitWidth: fila.implicitWidth + 2.6 * Tema.u

    MarcoFoco { activo: p.enfocado; radio: p.radio }
    Rectangle {
        anchors.fill: parent
        radius: p.radio
        color: p.enfocado ? Tema.acento : p.seleccionado ? Tema.tarjetaFuerte : "transparent"
        Behavior on color { ColorAnimation { duration: Tema.animRapida } }
    }
    Row {
        id: fila
        anchors { left: parent.left; leftMargin: 1.3 * Tema.u; verticalCenter: parent.verticalCenter }
        spacing: 0.9 * Tema.u
        Icono {
            visible: p.icono !== ""
            nombre: p.icono; tam: 1.7
            color: p.enfocado ? Tema.textoSobreAcento : Tema.texto
            anchors.verticalCenter: parent.verticalCenter
        }
        Texto {
            text: p.texto
            tam: 1.6
            font.weight: p.enfocado ? Font.Bold : Font.Normal
            color: p.enfocado ? Tema.textoSobreAcento : Tema.texto
            anchors.verticalCenter: parent.verticalCenter
        }
    }
    Texto {
        visible: p.detalle !== ""
        anchors { right: parent.right; rightMargin: 1.3 * Tema.u; verticalCenter: parent.verticalCenter }
        text: p.detalle; tam: 1.3
        color: p.enfocado ? Tema.textoSobreAcento : Tema.tenue
    }
    MouseArea { anchors.fill: parent; onClicked: p.activado() }
}
