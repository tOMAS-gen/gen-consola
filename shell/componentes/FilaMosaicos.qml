import QtQuick
import ".."

// Fila horizontal de mosaicos que se desplaza sola para mostrar el enfocado.
//   modelo   lista de ítems      indice  el enfocado (-1 = ninguno)
Item {
    id: f
    property var modelo: []
    property int indice: -1
    property real anchoMosaico: 16 * Tema.u
    property real altoMosaico: 9 * Tema.u
    signal activado(var item, int indice)
    readonly property real margen: 1.6 * Tema.u     // lugar para el contorno y el brillo
    implicitHeight: altoMosaico + 2 * margen
    onIndiceChanged: if (indice >= 0) lista.positionViewAtIndex(indice, ListView.Contain)

    ListView {
        id: lista
        x: -f.margen; y: 0
        width: f.width + 2 * f.margen; height: f.implicitHeight
        orientation: ListView.Horizontal
        interactive: false
        clip: true
        spacing: Tema.separacion
        leftMargin: f.margen; rightMargin: f.margen; topMargin: f.margen
        model: f.modelo
        Behavior on contentX { NumberAnimation { duration: Tema.animNormal; easing.type: Easing.OutCubic } }
        delegate: Mosaico {
            required property var modelData
            required property int index
            width: f.anchoMosaico; height: f.altoMosaico
            item: modelData
            imagen: modelData.heroe || modelData.imagen || ""
            enfocado: f.indice === index
            onActivado: f.activado(modelData, index)
        }
    }
}
