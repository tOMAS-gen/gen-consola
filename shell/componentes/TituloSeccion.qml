import QtQuick
import ".."

// Título grande de sección con subtítulo opcional (p. ej. «Juegos · 7»).
Row {
    property string titulo: ""
    property string detalle: ""
    spacing: 1.2 * Tema.u
    Texto { text: parent.titulo; tam: 2.6; font.weight: Font.ExtraBold }
    Texto { text: parent.detalle; tam: 1.6; color: Tema.tenue; anchors.baseline: parent.children[0].baseline; visible: text !== "" }
}
