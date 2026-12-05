import QtQuick
import ".."

// Botón/opción de menú en forma de píldora (menú de Sistema, menú Home).
// La selección usa el violeta de los ajustes rápidos.
Item {
    id: p
    property string icono: ""
    property string texto: ""
    property string detalle: ""            // texto a la derecha (opcional)
    property bool enfocado: false
    property int lineas: 1
    property bool conFondo: false
    property bool seleccionado: false      // elegido pero sin foco (p. ej. categoría abierta)
    property real radio: Tema.radioChico
    signal activado()
    implicitHeight: 3.6 * Tema.u
    implicitWidth: rotulo.implicitWidth + (p.icono === "" ? 0 : 2.6 * Tema.u)
        + (p.detalle === "" ? 0 : valor.implicitWidth + 0.9 * Tema.u) + 2.6 * Tema.u

    MarcoFoco { activo: p.enfocado; radio: p.radio }
    Rectangle {
        anchors.fill: parent
        radius: p.radio
        color: p.enfocado || p.seleccionado
            ? (area.containsMouse ? Tema.seleccionHover : Tema.seleccion)
            : (area.containsMouse ? Tema.resalte : p.conFondo ? Tema.tarjeta : "transparent")
        border.color: p.seleccionado || p.conFondo ? Tema.borde : "transparent"
        Behavior on color { ColorAnimation { duration: Tema.animRapida } }
    }
    Row {
        id: fila
        anchors { left: parent.left; leftMargin: 1.3 * Tema.u; verticalCenter: parent.verticalCenter }
        width: p.width - 2.6 * Tema.u - (p.detalle === "" ? 0 : valor.width + 0.9 * Tema.u)
        spacing: 0.9 * Tema.u
        Icono {
            visible: p.icono !== ""
            nombre: p.icono; tam: 1.7
            anchors.verticalCenter: parent.verticalCenter
        }
        Texto {
            id: rotulo
            width: Math.max(0, fila.width - (p.icono === "" ? 0 : 2.6 * Tema.u))
            text: p.texto
            maximumLineCount: p.lineas
            wrapMode: p.lineas > 1 ? Text.Wrap : Text.NoWrap
            tam: 1.6
            font.weight: p.enfocado ? Font.Bold : Font.Normal
            anchors.verticalCenter: parent.verticalCenter
        }
    }
    Texto {
        id: valor
        width: Math.min(implicitWidth, p.width * 0.35)
        horizontalAlignment: Text.AlignRight
        visible: p.detalle !== ""
        anchors { right: parent.right; rightMargin: 1.3 * Tema.u; verticalCenter: parent.verticalCenter }
        text: p.detalle; tam: 1.3
        color: p.enfocado || p.seleccionado ? Tema.texto : Tema.tenue
    }
    MouseArea { id: area; anchors.fill: parent; hoverEnabled: true; onClicked: p.activado() }
}
