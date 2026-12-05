import QtQuick
import QtQuick.Effects
import Quickshell
import ".."

// Ícono simbólico (SVG blanco en shell/iconos/), opcionalmente teñido con «color».
Item {
    id: i
    property string nombre: ""
    property real tam: 2.2                 // en unidades del tema
    property color color: Tema.texto
    width: tam * Tema.u; height: width

    Image {
        id: img
        anchors.fill: parent
        sourceSize: Qt.size(i.width * 2, i.height * 2)
        source: i.nombre ? Quickshell.shellPath("iconos/" + i.nombre + ".svg") : ""
        fillMode: Image.PreserveAspectFit
        smooth: true
        visible: false
    }
    MultiEffect {
        anchors.fill: img
        source: img
        colorization: 1
        colorizationColor: i.color
        Behavior on colorizationColor { ColorAnimation { duration: Tema.animRapida } }
    }
}
