import QtQuick
import ".."

// Barra lateral de iconos (estilo Forja): una entrada por sección + reloj abajo.
// La sección activa va en ámbar; si el foco está en la barra, la activa lleva contorno.
Rectangle {
    id: b
    width: Tema.anchoLateral
    color: Tema.barra

    Rectangle {
        anchors { right: parent.right; top: parent.top; bottom: parent.bottom }
        width: 1
        color: Tema.borde
    }

    Column {
        anchors { top: parent.top; topMargin: 3 * Tema.u; horizontalCenter: parent.horizontalCenter }
        spacing: 0.9 * Tema.u
        Repeater {
            model: Estado.secciones
            Item {
                required property var modelData
                required property int index
                readonly property bool activa: Estado.seccion === modelData.id
                width: 3.5 * Tema.u; height: width
                MarcoFoco { activo: parent.activa && Estado.enLateral && !Estado.menuHome; radio: width / 2 }
                Rectangle {
                    anchors.fill: parent; radius: width / 2
                    color: parent.activa ? Tema.resalte : area.containsMouse ? Tema.botonHover : Tema.boton
                    Behavior on color { ColorAnimation { duration: Tema.animRapida } }
                }
                Icono {
                    anchors.centerIn: parent
                    nombre: modelData.icono; tam: 1.8
                    color: parent.activa ? Tema.acentoBarra : Tema.texto
                }
                MouseArea { id: area; anchors.fill: parent; hoverEnabled: true; onClicked: Estado.irA(modelData.id) }
            }
        }
    }
    Column {
        anchors { bottom: parent.bottom; bottomMargin: 2 * Tema.u; horizontalCenter: parent.horizontalCenter }
        spacing: 0.6 * Tema.u
        Icono {
            anchors.horizontalCenter: parent.horizontalCenter
            nombre: "input-gaming"; tam: 1.25
            color: Estado.mandoConectado ? Tema.acentoBarra : Tema.tenue
        }
        Reloj { anchors.horizontalCenter: parent.horizontalCenter; tam: 1.25 }
    }
}
