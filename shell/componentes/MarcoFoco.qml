import QtQuick
import QtQuick.Effects
import ".."

// Contorno ámbar + brillo del elemento enfocado. Se pone como hijo del elemento y lo rodea.
// Uso:  MarcoFoco { activo: miMosaico.enfocado; radio: Tema.radio }
Item {
    id: m
    property bool activo: false
    property real radio: Tema.radio
    anchors.fill: parent
    anchors.margins: -(Tema.separacionFoco + Tema.grosorFoco)
    opacity: activo ? 1 : 0
    visible: opacity > 0.01
    z: -1
    Behavior on opacity { NumberAnimation { duration: Tema.animNormal; easing.type: Easing.OutCubic } }

    RectangularShadow {
        anchors.fill: parent
        radius: m.radio + Tema.separacionFoco
        blur: 3 * Tema.u
        spread: 0
        color: Tema.brilloFoco
    }
    Rectangle {
        anchors.fill: parent
        radius: m.radio + Tema.separacionFoco + Tema.grosorFoco
        color: "transparent"
        border.width: Tema.grosorFoco
        border.color: Tema.acento
    }
}
