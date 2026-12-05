import QtQuick
import ".."

// Cabecera con icono redondo, como las tarjetas del panel de Quickshell.
Row {
    id: cabecera
    property string icono
    property string titulo
    spacing: 0.9 * Tema.u

    Rectangle {
        width: 3.4 * Tema.u
        height: width
        radius: width / 2
        color: Tema.resalte

        Icono { anchors.centerIn: parent; nombre: cabecera.icono; tam: 1.55 }
    }

    Texto {
        anchors.verticalCenter: parent.verticalCenter
        text: cabecera.titulo
        tam: 1.65
        font.weight: Font.DemiBold
    }
}
