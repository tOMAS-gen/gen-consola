import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Wayland
import "componentes"
import "secciones"

// Ventana principal a pantalla completa en la TV (Estado.pantalla, por defecto HDMI-A-1).
// Fondo desenfocado + barra lateral + la sección activa + pistas de botones.
// Enruta la entrada: LB/RB cambian de sección, izquierda desde el borde entra a la barra lateral.
PanelWindow {
    id: w
    readonly property bool arranqueCoordinado: Quickshell.env("CONSOLA_TRANSICION") === "1"
    readonly property var pantallaDestino: Quickshell.screens.find(s => s.name === Estado.pantalla)
        ?? (arranqueCoordinado ? null : Quickshell.screens[0])
    property alias transicion: cortina
    screen: pantallaDestino
    visible: !!pantallaDestino && (!Estado.oculta || cortina.activa)
    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "gen-consola"
    WlrLayershell.keyboardFocus: cortina.activa ? WlrKeyboardFocus.None
        : Estado.prueba || Estado.menuHome ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.Exclusive

    onWidthChanged: Tema.u = width / 100
    Component.onCompleted: {
        Tema.u = width / 100;
        if (arranqueCoordinado) cortina.preparar();
    }

    readonly property var mapaSecciones: ({ inicio: inicio, juegos: juegos, aplicaciones: aplicaciones, archivos: archivos, sistema: sistema })
    readonly property var actual: mapaSecciones[Estado.seccion]

    function manejar(acc) {
        if (acc === "lb") { Estado.seccionRelativa(-1, true); return; }
        if (acc === "rb") { Estado.seccionRelativa(1, true); return; }
        if (Estado.enLateral) {
            switch (acc) {
            case "arriba": Estado.seccionRelativa(-1, false); break;
            case "abajo": Estado.seccionRelativa(1, false); break;
            case "der": case "a": Estado.enLateral = false; break;
            case "b": if (Estado.seccion !== "inicio") Estado.irA("inicio"); break;
            }
            return;
        }
        if (actual && actual.manejar(acc)) return;
        if (acc === "izq") Estado.enLateral = true;
        else if (acc === "b") { if (Estado.seccion !== "inicio") Estado.irA("inicio"); else Estado.enLateral = true; }
        else if (acc === "start") Estado.menuHome = true;
    }
    Connections { target: Estado; function onEntradaInterfaz(acc) { w.manejar(acc); } }

    Rectangle {
        anchors.fill: parent
        color: Tema.negroTransicion
        visible: cortina.activa && !Estado.oculta
    }

    Rectangle {
        id: escena
        anchors.fill: parent
        color: Tema.fondo
        visible: !Estado.oculta && cortina.avance > 0
        scale: Tema.escalaConsola + (1 - Tema.escalaConsola) * cortina.avance

        // ---- Fondo: la imagen de ~/.config/background desenfocada y oscurecida (como el boceto) ----
        Item {
            anchors.fill: parent
            clip: true
            Image {
                id: imgFondo
                anchors.fill: parent
                anchors.margins: -5 * Tema.u          // «scale(1.1)» del boceto: que el desenfoque no deje bordes
                source: Estado.fondo ? "file://" + Estado.fondo : ""
                sourceSize.width: 1280                // la imagen original es enorme; se desenfoca igual
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                visible: false
            }
            MultiEffect {
                anchors.fill: imgFondo
                source: imgFondo
                blurEnabled: true; blurMax: 64; blur: 1.0
                brightness: -0.25
                saturation: -0.30
                opacity: imgFondo.status === Image.Ready ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: Tema.animLenta } }
            }
            Rectangle { anchors.fill: parent; color: Tema.veloFondo }
        }

        // ---- Secciones (todas cargadas; la activa aparece con fundido + desplazamiento) ----
        Item {
            id: contenido
            anchors.fill: parent
            focus: true
            Keys.onPressed: ev => {
                const teclas = {
                    [Qt.Key_Up]: "arriba", [Qt.Key_Down]: "abajo", [Qt.Key_Left]: "izq", [Qt.Key_Right]: "der",
                    [Qt.Key_Return]: "a", [Qt.Key_Enter]: "a", [Qt.Key_Space]: "a", [Qt.Key_Escape]: "b", [Qt.Key_Backspace]: "b",
                    [Qt.Key_F1]: "home", [Qt.Key_Home]: "home", [Qt.Key_X]: "x", [Qt.Key_Y]: "y",
                    [Qt.Key_Q]: "lb", [Qt.Key_E]: "rb", [Qt.Key_PageUp]: "lb", [Qt.Key_PageDown]: "rb", [Qt.Key_Menu]: "start"
                };
                const acc = teclas[ev.key];
                if (acc) { Estado.entrada(acc); ev.accepted = true; }
            }

            component Pagina: Item {
                required property string idSeccion
                readonly property bool activa: Estado.seccion === idSeccion
                width: contenido.width; height: contenido.height
                opacity: activa ? 1 : 0
                visible: opacity > 0.01
                transform: Translate { x: (activa ? 0 : 3) * Tema.u; Behavior on x { NumberAnimation { duration: Tema.animLenta; easing.type: Easing.OutCubic } } }
                Behavior on opacity { NumberAnimation { duration: Tema.animNormal; easing.type: Easing.OutCubic } }
            }
            Pagina { idSeccion: "inicio"; Inicio { id: inicio; anchors.fill: parent; activa: parent.activa } }
            Pagina { idSeccion: "juegos"; Juegos { id: juegos; anchors.fill: parent; activa: parent.activa } }
            Pagina { idSeccion: "aplicaciones"; Aplicaciones { id: aplicaciones; anchors.fill: parent; activa: parent.activa } }
            Pagina { idSeccion: "archivos"; Archivos { id: archivos; anchors.fill: parent; activa: parent.activa } }
            Pagina { idSeccion: "sistema"; Sistema { id: sistema; anchors.fill: parent; activa: parent.activa } }
        }

        BarraLateral { anchors { left: parent.left; top: parent.top; bottom: parent.bottom } }

        PistasBotones {
            anchors { right: parent.right; bottom: parent.bottom; rightMargin: 2.5 * Tema.u; bottomMargin: 1.6 * Tema.u }
            visible: !Estado.dialogo
            pistas: Estado.enLateral ? [["A", "Entrar"], ["LB RB", "Sección"], ["⌂", "Menú"]] : (w.actual ? w.actual.pistas : [])
        }

        Dialogo {}
        Aviso {}
    }

    TransicionConsola { id: cortina; anchors.fill: parent }
}
