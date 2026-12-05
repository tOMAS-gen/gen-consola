import QtQuick
import ".."

// Indicador visual del volumen. La fila conserva el control mediante el mando.
Item {
    id: d
    property real valor: 0
    implicitHeight: Tema.u

    Rectangle {
        anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter }
        height: 0.25 * Tema.u
        radius: height / 2
        color: Tema.riel

        Rectangle {
            width: perilla.x + perilla.width / 2
            height: parent.height
            radius: parent.radius
            color: Tema.acento
        }
    }

    Rectangle {
        id: perilla
        anchors.verticalCenter: parent.verticalCenter
        width: 0.9 * Tema.u
        height: width
        radius: width / 2
        color: Tema.texto
        x: Math.max(0, Math.min(1, d.valor)) * Math.max(0, d.width - width)
        Behavior on x { NumberAnimation { duration: Tema.animRapida; easing.type: Easing.OutCubic } }
    }
}
