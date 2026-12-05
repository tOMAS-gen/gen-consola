import QtQuick
import ".."

// Fila horizontal de mosaicos que se desplaza sola para mostrar el enfocado.
//   modelo   lista de ítems      indice  el enfocado (-1 = ninguno)
Item {
    id: f
    property var modelo: []
    property int indice: -1
    readonly property int columnas: 6
    property real anchoMosaico: width / columnas - 2 * margenHorizontal
    property real altoMosaico: 10 * Tema.u
    signal activado(var item, int indice)
    readonly property real margen: 1.6 * Tema.u     // lugar para el contorno y el brillo
    // El espacio del contorno forma parte de la celda para que Contain lo mantenga visible.
    readonly property real margenHorizontal: Math.max(Tema.separacion / 2,
        (Tema.grosorFoco + Tema.separacionFoco) * Tema.escalaFoco
        + (width / columnas) * (Tema.escalaFoco - 1) / 2 + 1)
    implicitHeight: altoMosaico + 2 * margen
    onIndiceChanged: if (indice >= 0) lista.positionViewAtIndex(indice, ListView.Contain)

    ListView {
        id: lista
        anchors.fill: parent
        orientation: ListView.Horizontal
        interactive: false
        clip: true
        model: f.modelo
        Behavior on contentX { NumberAnimation { duration: Tema.animNormal; easing.type: Easing.OutCubic } }
        delegate: Item {
            id: celda
            required property var modelData
            required property int index
            width: f.width / f.columnas; height: f.implicitHeight
            z: f.indice === index ? 1 : 0
            Mosaico {
                x: f.margenHorizontal; y: f.margen
                width: f.anchoMosaico; height: f.altoMosaico
                estiloAplicacion: true
                item: celda.modelData
                imagen: item.heroe || item.imagen || ""
                enfocado: f.indice === celda.index
                onActivado: f.activado(celda.modelData, celda.index)
            }
        }
    }
}
