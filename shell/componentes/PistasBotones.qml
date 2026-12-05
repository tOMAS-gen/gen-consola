import QtQuick
import ".."

// Pistas de botones (abajo a la derecha): [["A", "Abrir"], ["B", "Atrás"], ["⌂", "Menú"]]
Row {
    id: p
    property var pistas: []
    spacing: 2 * Tema.u
    Repeater {
        model: p.pistas
        Row {
            required property var modelData
            spacing: 0.5 * Tema.u
            Rectangle {
                width: Math.max(2 * Tema.u, tecla.implicitWidth + 0.8 * Tema.u); height: 2 * Tema.u; radius: height / 2
                color: Tema.boton
                border.color: Tema.borde
                anchors.verticalCenter: parent.verticalCenter
                Texto { id: tecla; anchors.centerIn: parent; text: modelData[0]; tam: 1.1; font.bold: true }
            }
            Texto { text: modelData[1]; tam: 1.3; color: Tema.tenue; anchors.verticalCenter: parent.verticalCenter }
        }
    }
}
