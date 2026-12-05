import QtQuick
import Quickshell
import Quickshell.Wayland
import ".."

// Indicador del mando manejando una ventana ajena en la TV (ayudante/puntero.py): una píldora
// abajo al centro con la forma activa (Teclas o Cursor) y sus botones, y en modo cursor un mini
// cursor dibujado en la posición que el ayudante le manda a XWayland. Capa Overlay a pantalla
// completa pero transparente al mouse y sin teclado: no tapa ni le saca nada a la ventana.
PanelWindow {
    id: pm
    screen: Quickshell.screens.find(s => s.name === Estado.pantalla) ?? Quickshell.screens[0]
    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    mask: Region {}
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "gen-consola-puntero"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    visible: pildora.opacity > 0

    readonly property var p: Estado.puntero || {}
    readonly property bool activo: !!p.activo && !Estado.menuHome
    readonly property bool cursor: p.modo === "cursor"

    // ---- Mini cursor ----
    Item {
        id: mini
        visible: pm.activo && pm.cursor
        x: (pm.p.x || 0) * pm.width - 0.35 * Tema.u
        y: (pm.p.y || 0) * pm.height - 0.35 * Tema.u
        width: 2.4 * Tema.u; height: 2.4 * Tema.u
        Behavior on x { NumberAnimation { duration: 40 } }
        Behavior on y { NumberAnimation { duration: 40 } }
        // Flecha: contorno oscuro + relleno del color de foco del tema
        Canvas {
            anchors.fill: parent
            onPaint: {
                const c = getContext("2d"), u = Tema.u;
                c.reset();
                c.beginPath();
                c.moveTo(0.35 * u, 0.35 * u);
                c.lineTo(0.35 * u, 2.1 * u);
                c.lineTo(0.8 * u, 1.65 * u);
                c.lineTo(1.15 * u, 2.25 * u);
                c.lineTo(1.45 * u, 2.1 * u);
                c.lineTo(1.1 * u, 1.5 * u);
                c.lineTo(1.75 * u, 1.5 * u);
                c.closePath();
                c.lineWidth = 0.18 * u;
                c.strokeStyle = "#000000";
                c.fillStyle = Tema.foco;
                c.stroke();
                c.fill();
            }
        }
    }

    // ---- Píldora con la forma activa y los botones ----
    Rectangle {
        id: pildora
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 3 * Tema.u
        width: fila.implicitWidth + 3 * Tema.u
        height: 4.4 * Tema.u
        radius: height / 2
        color: Tema.fondoAviso
        border.color: Tema.borde
        border.width: 1
        opacity: pm.activo ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Tema.animNormal } }

        Row {
            id: fila
            anchors.centerIn: parent
            spacing: 1.6 * Tema.u
            Icono {
                anchors.verticalCenter: parent.verticalCenter
                nombre: pm.cursor ? "input-mouse" : "input-keyboard"
                tam: 1.8
            }
            Column {
                anchors.verticalCenter: parent.verticalCenter
                Texto { text: pm.cursor ? "Mando como cursor" : "Mando como teclado"; tam: 1.4; font.bold: true }
                Texto {
                    text: pm.p.compatible === false ? "Esta ventana no acepta el mando"
                                                   : (pm.p.titulo || "Ventana en la TV")
                    tam: 1.1; color: Tema.tenue; width: Math.min(implicitWidth, 22 * Tema.u)
                }
            }
            Rectangle { width: 1; height: 2.4 * Tema.u; color: Tema.borde; anchors.verticalCenter: parent.verticalCenter }
            PistasBotones {
                anchors.verticalCenter: parent.verticalCenter
                pistas: pm.cursor
                    ? [["R", "Mover"], ["A", "Clic"], ["B", "Cancelar"], ["Y", "Teclas"], ["⌂ Y", "Salir"]]
                    : [["✚", "Moverse"], ["A", "Aceptar"], ["B", "Cancelar"], ["Y", "Cursor"], ["⌂ Y", "Salir"]]
            }
        }
    }
}
