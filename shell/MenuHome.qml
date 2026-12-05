import QtQuick
import Quickshell
import Quickshell.Wayland
import "componentes"

// Menú del botón Home: panel lateral encima de lo que esté abierto (juego, video o la propia interfaz).
// Es una ventana aparte en la capa Overlay para poder aparecer sobre un juego a pantalla completa.
PanelWindow {
    id: m
    screen: Quickshell.screens.find(s => s.name === Estado.pantalla) ?? Quickshell.screens[0]
    visible: Estado.menuHome || panel.x > -panel.width + 1
    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "gen-consola-menu"
    WlrLayershell.keyboardFocus: Estado.menuHome && !Estado.prueba ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.OnDemand

    property int indice: 1
    readonly property var opciones: [
        { id: "volumen" },
        { id: "inicio", texto: "Volver al inicio", icono: "go-home" },
        { id: "cerrar", texto: Estado.enCurso ? "Cerrar «" + Estado.enCurso.nombre + "»" : "Cerrar juego", icono: "window-close" },
        { id: "sistema", texto: "Sistema", icono: "emblem-system" },
        { id: "salir", texto: "Salir del modo", icono: "system-shutdown" }
    ]
    Connections {
        target: Estado
        function onMenuHomeChanged() { if (Estado.menuHome) { m.indice = 1; Estado.actualizarSistema(); } }
        function onEntradaMenu(acc) { m.manejar(acc); }
    }
    function manejar(acc) {
        const o = opciones[indice].id;
        switch (acc) {
        case "arriba": indice = Math.max(0, indice - 1); break;
        case "abajo": indice = Math.min(opciones.length - 1, indice + 1); break;
        case "izq": if (o === "volumen") Estado.cambiarVolumen(-0.05); break;
        case "der": if (o === "volumen") Estado.cambiarVolumen(0.05); break;
        case "b": case "start": Estado.menuHome = false; break;
        case "a": elegir(o); break;
        }
    }
    function elegir(o) {
        switch (o) {
        case "volumen": Estado.alternarSilencio(); break;
        case "inicio": Estado.volverAlInicio(); break;
        case "cerrar": Estado.cerrarEnCurso(); break;
        case "sistema": Estado.menuHome = false; Estado.oculta = false; Estado.irA("sistema"); break;
        case "salir": Estado.salirDelModo(); break;
        }
    }

    // Oscurece lo de atrás
    Rectangle {
        anchors.fill: parent
        color: "black"
        opacity: Estado.menuHome ? 0.55 : 0
        Behavior on opacity { NumberAnimation { duration: Tema.animNormal } }
        MouseArea { anchors.fill: parent; onClicked: Estado.menuHome = false }
    }

    Rectangle {
        id: panel
        width: 30 * Tema.u
        height: parent.height
        x: Estado.menuHome ? 0 : -width
        Behavior on x { NumberAnimation { duration: Tema.animNormal; easing.type: Easing.OutCubic } }
        color: Tema.veloMenu
        Rectangle { anchors { right: parent.right; top: parent.top; bottom: parent.bottom } width: 0.2 * Tema.u; color: Qt.rgba(1, 0.678, 0.4, 0.35) }

        focus: true
        Keys.onPressed: ev => {
            const t = { [Qt.Key_Up]: "arriba", [Qt.Key_Down]: "abajo", [Qt.Key_Left]: "izq", [Qt.Key_Right]: "der",
                        [Qt.Key_Return]: "a", [Qt.Key_Enter]: "a", [Qt.Key_Space]: "a", [Qt.Key_Escape]: "b", [Qt.Key_F1]: "home", [Qt.Key_Home]: "home" };
            if (t[ev.key]) { Estado.entrada(t[ev.key]); ev.accepted = true; }
        }

        Column {
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: 2.5 * Tema.u; topMargin: 3 * Tema.u }
            spacing: 1 * Tema.u
            Texto { text: "En curso"; tam: 1.3; color: Tema.tenue }
            Texto {
                width: parent.width
                text: Estado.enCurso ? Estado.enCurso.nombre : "Nada abierto"
                tam: 2.2; font.weight: Font.ExtraBold
            }
            Item { width: 1; height: 0.5 * Tema.u }
            FilaAjuste {
                width: parent.width
                etiqueta: Estado.sistema.audio && Estado.sistema.audio.silencio ? "Volumen (silencio)" : "Volumen"
                valor: Math.round(((Estado.sistema.audio || {}).volumen || 0) * 100) + " %"
                cambiable: true
                progreso: (Estado.sistema.audio || {}).volumen || 0
                enfocado: Estado.menuHome && m.indice === 0
            }
            Repeater {
                model: m.opciones.slice(1)
                Pildora {
                    required property var modelData
                    required property int index
                    width: parent.width
                    icono: modelData.icono
                    texto: modelData.texto
                    enfocado: Estado.menuHome && m.indice === index + 1
                    opacity: modelData.id === "cerrar" && !Estado.enCurso ? 0.5 : 1
                    onActivado: m.elegir(modelData.id)
                }
            }
        }
        Row {
            anchors { left: parent.left; bottom: parent.bottom; margins: 2.5 * Tema.u }
            spacing: 0.8 * Tema.u
            Icono { nombre: "input-gaming"; tam: 1.4; color: Estado.mandoConectado ? Tema.acento : Tema.tenue; anchors.verticalCenter: parent.verticalCenter }
            Texto {
                anchors.verticalCenter: parent.verticalCenter
                tam: 1.3; color: Tema.tenue
                text: (Estado.mandoConectado ? (Estado.mandoNombre || "8BitDo") + (Estado.mandoBateria !== null ? " · " + Estado.mandoBateria + " %" : "") : "Mando desconectado")
            }
            Reloj { tam: 1.3; anchors.verticalCenter: parent.verticalCenter }
        }
    }
}
