import QtQuick
import Quickshell
import Quickshell.Wayland
import ".."

// Indicador del volumen de la consola: aparece ~1,5 s arriba al centro de la TV cada vez que
// el volumen cambia (LT/RT, menú Home, Sistema → Sonido), también encima de un juego (capa Overlay).
// No toma el teclado ni el mouse. Se dispara con la señal Estado.volumenCambiado().
PanelWindow {
    id: ind
    screen: Quickshell.screens.find(s => s.name === Estado.pantalla) ?? Quickshell.screens[0]
    anchors.top: true
    margins.top: 4 * Tema.u
    implicitWidth: 26 * Tema.u
    implicitHeight: 5.6 * Tema.u
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    mask: Region {}
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "gen-consola-volumen"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    visible: tarjeta.opacity > 0

    readonly property var audio: Estado.sistema.audio || {}
    readonly property real nivel: Math.max(0, Math.min(1, audio.volumen || 0))
    readonly property bool mudo: !!audio.silencio
    property bool mostrar: false

    Connections {
        target: Estado
        function onVolumenCambiado() {
            ind.mostrar = true; ocultar.restart();
            if (!pitido.running) {                 // como la tele: un "bip" al nivel nuevo
                if (!Estado.prueba) Quickshell.execDetached(["pw-play", "--target", "gen_consola",
                    "/usr/share/sounds/freedesktop/stereo/audio-volume-change.oga"]);
                pitido.start();
            }
        }
    }
    // Bip de referencia por la salida de la consola (sink gen_consola), como hace el escritorio.
    // El Timer evita que al mantener LT/RT se encimen: como mucho un bip cada 150 ms.
    Timer { id: pitido; interval: 150 }
    Timer { id: ocultar; interval: 1500; onTriggered: ind.mostrar = false }

    Rectangle {
        id: tarjeta
        anchors.fill: parent
        radius: Tema.radioPanel
        color: Tema.fondoAviso
        border.color: Tema.borde
        border.width: 1
        opacity: ind.mostrar ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Tema.animNormal } }

        Row {
            anchors.centerIn: parent
            spacing: 1.2 * Tema.u
            Icono {
                anchors.verticalCenter: parent.verticalCenter
                nombre: ind.mudo || ind.nivel === 0 ? "audio-volume-muted" : "audio-volume-high"
                tam: 1.8
            }
            Item {
                anchors.verticalCenter: parent.verticalCenter
                width: 15 * Tema.u; height: 0.6 * Tema.u
                Rectangle { anchors.fill: parent; radius: height / 2; color: Tema.riel }
                Rectangle {
                    width: parent.width * ind.nivel; height: parent.height; radius: height / 2
                    color: ind.mudo ? Tema.tenue : Tema.foco
                    Behavior on width { NumberAnimation { duration: Tema.animRapida } }
                }
            }
            Texto {
                anchors.verticalCenter: parent.verticalCenter
                width: 4.5 * Tema.u
                horizontalAlignment: Text.AlignRight
                tam: 1.5; font.bold: true
                text: ind.mudo ? "Mudo" : Math.round(ind.nivel * 100) + " %"
            }
        }
    }
}
