import QtQuick
import ".."

// Texto con la fuente y el color del tema. «tam» en unidades del tema (1 = 1 % del ancho).
Text {
    property real tam: 1.6
    color: Tema.texto
    font.family: Tema.fuente
    font.pixelSize: Math.max(8, tam * Tema.u)
    elide: Text.ElideRight
    renderType: Text.NativeRendering
}
