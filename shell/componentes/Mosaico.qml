import QtQuick
import QtQuick.Effects
import Quickshell
import ".."

// Mosaico de la grilla (juego, app, sección, archivo). Muestra imagen si hay; si no, un degradado
// del tema con ícono. Al enfocarse crece un poco y muestra el contorno violeta.
//   item       objeto resuelto por Estado.resolver() o del catálogo ({nombre, subtitulo, imagen, icono})
//   imagen     ruta a usar (por defecto item.imagen); para mosaicos grandes se pasa item.heroe
//   etiqueta   mostrar nombre/subtítulo abajo a la izquierda
Item {
    id: m
    property var item: null
    property bool enfocado: false
    property string imagen: item ? (item.imagen || "") : ""
    property bool etiqueta: true
    property bool estiloAplicacion: false
    property bool etiquetaGrande: false
    property bool iconoCentral: !imagen
    property real radio: Tema.radio
    readonly property string marca: {
        if (!estiloAplicacion || !item) return "";
        switch (item.id) {
        case "youtube":
        case "youtube-tv": return "youtube";
        case "netflix":
        case "com.netflix.mediaclient": return "netflix";
        case "disney": return "disney";
        default: return "";
        }
    }
    signal activado()

    scale: enfocado ? Tema.escalaFoco : 1
    z: enfocado ? 2 : 1
    Behavior on scale { NumberAnimation { duration: Tema.animNormal; easing.type: Easing.OutCubic } }

    MarcoFoco { activo: m.enfocado; radio: m.radio }

    Rectangle {
        id: caja
        anchors.fill: parent
        radius: m.radio
        clip: true
        readonly property var deg: Tema.degradadoDe(m.item ? m.item.nombre : "")
        color: m.enfocado ? Tema.seleccion : Tema.fondoPanel
        Behavior on color { ColorAnimation { duration: Tema.animRapida } }
        gradient: m.estiloAplicacion ? null : portada
        Gradient {
            id: portada
            orientation: Gradient.Vertical
            GradientStop { position: 0; color: caja.deg[0] }
            GradientStop { position: 1; color: caja.deg[1] }
        }
        layer.enabled: true
        layer.effect: MultiEffect {
            maskEnabled: true
            maskSource: mascara
        }

        Image {
            id: foto
            anchors.fill: parent
            source: m.imagen ? "file://" + m.imagen : ""
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            sourceSize.width: Math.max(64, m.width * 1.5)
            opacity: status === Image.Ready ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: Tema.animLenta } }
        }
        Rectangle {
            anchors.centerIn: logo
            width: 4.5 * Tema.u; height: width; radius: width / 2
            visible: m.estiloAplicacion && foto.status !== Image.Ready
            color: logo.status !== Image.Ready && m.marca === "disney" ? "#16375d"
                : m.enfocado ? Tema.botonHover : Tema.boton
            Behavior on color { ColorAnimation { duration: Tema.animRapida } }
        }
        Image {   // logo/ícono de app (centrado, sobre el degradado)
            id: logo
            anchors.centerIn: parent
            anchors.verticalCenterOffset: m.estiloAplicacion ? -1.5 * Tema.u : m.etiqueta ? -0.8 * Tema.u : 0
            width: m.estiloAplicacion ? 2.9 * Tema.u : Math.min(m.width, m.height) * 0.42
            height: width
            source: {
                if (foto.status === Image.Ready || !m.item) return "";
                if (m.item.logo) return "file://" + m.item.logo;
                if (!m.marca) return "";
                const icono = Quickshell.iconPath(m.marca, true);
                return icono || (m.marca === "disney" ? "" :
                    "file://" + Estado.home + "/.local/share/icons/Papirus/64x64/apps/" + m.marca + ".svg");
            }
            sourceSize: Qt.size(width * 2, height * 2)
            fillMode: Image.PreserveAspectFit
            asynchronous: true
        }
        Icono {
            anchors.centerIn: parent
            anchors.verticalCenterOffset: m.estiloAplicacion ? -1.5 * Tema.u : m.etiqueta ? -0.8 * Tema.u : 0
            visible: m.iconoCentral && !m.marca && foto.status !== Image.Ready && logo.status !== Image.Ready
            nombre: m.item ? (m.item.icono || "") : ""
            tam: m.estiloAplicacion ? 2.4 : Math.min(m.width, m.height) / Tema.u * 0.32
            color: Tema.texto
        }
        Texto {
            anchors.centerIn: logo
            visible: m.marca !== "" && foto.status !== Image.Ready && logo.status !== Image.Ready
            text: m.marca === "disney" ? "D+" : m.marca === "netflix" ? "N" : "YT"
            color: m.marca === "netflix" ? "#ff4b55" : Tema.texto
            tam: 2
            font.bold: true
        }
        Rectangle {   // sombreado para que se lea la etiqueta
            anchors.fill: parent
            visible: m.etiqueta && foto.status === Image.Ready
            gradient: Gradient {
                GradientStop { position: 0.45; color: "transparent" }
                GradientStop { position: 1; color: Qt.rgba(0, 0, 0, 0.75) }
            }
        }
        Column {
            visible: m.etiqueta
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 0.9 * Tema.u; bottomMargin: 0.7 * Tema.u }
            Texto {
                width: parent.width
                text: m.item ? m.item.nombre : ""
                tam: m.etiquetaGrande ? 2.2 : m.estiloAplicacion ? 1.5 : 1.4
                wrapMode: m.estiloAplicacion ? Text.WordWrap : Text.NoWrap
                maximumLineCount: m.estiloAplicacion ? 2 : 1
                horizontalAlignment: m.estiloAplicacion ? Text.AlignHCenter : Text.AlignLeft
                font.weight: m.etiquetaGrande ? Font.Bold : Font.DemiBold
            }
            Texto {
                width: parent.width
                visible: m.etiquetaGrande && text !== ""
                text: m.item ? (m.item.subtitulo || "") : ""
                tam: 1.3
                color: Tema.tenue
            }
        }
    }
    Rectangle { id: mascara; anchors.fill: parent; radius: m.radio; visible: false; layer.enabled: true }

    Rectangle {
        anchors.fill: parent
        radius: m.radio
        color: area.containsMouse ? Tema.tarjeta : "transparent"
        border.color: area.containsMouse ? Tema.botonHover : Tema.borde
        Behavior on color { ColorAnimation { duration: Tema.animRapida } }
    }

    MouseArea { id: area; anchors.fill: parent; hoverEnabled: true; onClicked: m.activado() }
}
