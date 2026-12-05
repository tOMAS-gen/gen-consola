import QtQuick
import ".."

// Fila horizontal de mosaicos que se desplaza sola para mostrar el enfocado.
//   modelo   lista de ítems      indice  el enfocado (-1 = ninguno)
Item {
    id: f
    property var modelo: []
    property int indice: -1
    readonly property int columnas: 6
    property real anchoMosaico: (width - (columnas - 1) * Tema.separacion) / columnas
    property real altoMosaico: 10 * Tema.u
    signal activado(var item, int indice)
    readonly property real margen: 1.6 * Tema.u     // lugar para el contorno y el brillo
    readonly property real margenHorizontal: 0.7 * Tema.u
    implicitHeight: altoMosaico + 2 * margen
    onIndiceChanged: if (indice >= 0) lista.positionViewAtIndex(indice, ListView.Contain)

    ListView {
        id: lista
        x: -f.margenHorizontal; y: 0
        width: f.width + 2 * f.margenHorizontal; height: f.implicitHeight
        orientation: ListView.Horizontal
        interactive: false
        clip: true
        spacing: Tema.separacion
        leftMargin: f.margenHorizontal; rightMargin: f.margenHorizontal
        model: f.modelo
        Behavior on contentX { NumberAnimation { duration: Tema.animNormal; easing.type: Easing.OutCubic } }
        delegate: Item {
            id: celda
            required property var modelData
            required property int index
            width: f.anchoMosaico; height: f.implicitHeight
            Mosaico {
                y: f.margen
                width: parent.width; height: f.altoMosaico
                estiloAplicacion: true
                item: celda.modelData
                imagen: item.heroe || item.imagen || ""
                enfocado: f.indice === celda.index
                onActivado: f.activado(celda.modelData, celda.index)
            }
        }
    }
}
