import QtQuick
import ".."

// Aviso flotante (toast) arriba al centro; lo dispara Estado.avisar(texto).
Rectangle {
    id: a
    property string texto: Estado.aviso
    anchors.horizontalCenter: parent.horizontalCenter
    y: visible0 ? 2.5 * Tema.u : -height - Tema.u
    property bool visible0: false
    width: Math.min(parent.width * 0.6, t.implicitWidth + 4 * Tema.u)
    height: 4.2 * Tema.u
    radius: height / 2
    color: Tema.panel
    border.color: Qt.rgba(1, 0.678, 0.4, 0.45)
    border.width: Math.max(1, 0.15 * Tema.u)
    z: 100
    Behavior on y { NumberAnimation { duration: Tema.animNormal; easing.type: Easing.OutCubic } }
    Texto { id: t; anchors.centerIn: parent; width: Math.min(implicitWidth, a.width - 3 * Tema.u); text: a.texto; tam: 1.5 }
    Connections {
        target: Estado
        function onAvisoSerieChanged() { a.visible0 = true; ocultar.restart(); }
    }
    Timer { id: ocultar; interval: 3500; onTriggered: a.visible0 = false }
}
