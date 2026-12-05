import QtQuick
import ".."

// Diálogo modal centrado (lo maneja Estado.dialogo). Hoy se usa para instalar APK:
//   confirmar  «¿Instalar X?»        A Instalar · B Cancelar
//   instalando barra de progreso indeterminada (no se puede cancelar)
//   listo      «Instalada»            A Abrir · B Cerrar
//   error      mensaje del backend    B Cerrar
// La navegación (izq/der/A/B) la resuelve Estado.manejarDialogo().
Item {
    id: d
    anchors.fill: parent
    readonly property var datos: Estado.dialogo
    readonly property bool abierto: datos !== null
    readonly property string fase: abierto ? datos.fase : ""
    visible: opacity > 0.01
    opacity: abierto ? 1 : 0
    z: 50
    Behavior on opacity { NumberAnimation { duration: Tema.animNormal; easing.type: Easing.OutCubic } }

    // El último contenido mostrado queda mientras se desvanece
    property var ultimo: ({ nombre: "", fase: "", mensaje: "" })
    onDatosChanged: if (datos) ultimo = datos

    Rectangle { anchors.fill: parent; color: Tema.sombra; MouseArea { anchors.fill: parent } }

    Tarjeta {
        id: caja
        anchors.centerIn: parent
        width: 46 * Tema.u
        height: col.implicitHeight + 5 * Tema.u
        scale: d.abierto ? 1 : 0.96
        Behavior on scale { NumberAnimation { duration: Tema.animNormal; easing.type: Easing.OutCubic } }

        Column {
            id: col
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: 2.5 * Tema.u }
            spacing: 1.4 * Tema.u

            Row {
                spacing: 1.5 * Tema.u
                width: parent.width
                Rectangle {
                    width: 5 * Tema.u; height: width; radius: width / 2
                    color: d.ultimo.fase === "error" ? Qt.rgba(0.88, 0.11, 0.14, 0.25) : Tema.resalte
                    Icono {
                        anchors.centerIn: parent
                        nombre: d.ultimo.fase === "error" ? "action-unavailable" : d.ultimo.fase === "listo" ? "starred" : "package-x-generic"
                        tam: 2.4
                    }
                }
                Column {
                    width: parent.width - 6.5 * Tema.u
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 0.3 * Tema.u
                    Texto {
                        width: parent.width
                        tam: 2.2; font.weight: Font.Bold
                        text: ({
                            confirmar: "¿Instalar «" + d.ultimo.nombre + "»?",
                            instalando: "Instalando…",
                            listo: d.ultimo.paquete ? "Instalada" : "Listo",
                            error: "No se pudo instalar"
                        })[d.ultimo.fase] || ""
                    }
                    Texto {
                        width: parent.width
                        tam: 1.4; color: Tema.tenue
                        text: d.ultimo.fase === "confirmar" ? "Se instala en Android (Waydroid)." : d.ultimo.nombre
                    }
                }
            }

            Texto {
                width: parent.width
                visible: text !== ""
                text: d.ultimo.fase === "confirmar" ? "" : (d.ultimo.mensaje || "")
                tam: 1.4; color: d.ultimo.fase === "error" ? Tema.texto : Tema.tenue
                wrapMode: Text.WordWrap; elide: Text.ElideNone
            }

            // Progreso indeterminado
            Rectangle {
                visible: d.ultimo.fase === "instalando"
                width: parent.width; height: 0.6 * Tema.u; radius: height / 2
                color: Tema.riel
                clip: true
                Rectangle {
                    id: barra
                    width: parent.width * 0.3; height: parent.height; radius: parent.radius
                    color: Tema.foco
                    SequentialAnimation on x {
                        running: d.fase === "instalando"
                        loops: Animation.Infinite
                        NumberAnimation { from: -barra.width; to: caja.width; duration: 1100; easing.type: Easing.InOutQuad }
                    }
                }
            }

            Row {
                visible: Estado.botonesDialogo.length > 0
                spacing: Tema.separacion
                anchors.right: parent.right
                Repeater {
                    model: Estado.botonesDialogo
                    Pildora {
                        required property var modelData
                        required property int index
                        width: Math.max(implicitWidth, 13 * Tema.u)
                        texto: modelData[1]
                        enfocado: Estado.dialogoBoton === index
                        onActivado: { Estado.dialogoBoton = index; Estado.manejarDialogo("a"); }
                    }
                }
            }
        }
    }

    PistasBotones {
        anchors { right: parent.right; bottom: parent.bottom; rightMargin: 2.5 * Tema.u; bottomMargin: 1.6 * Tema.u }
        pistas: Estado.botonesDialogo
    }
}
