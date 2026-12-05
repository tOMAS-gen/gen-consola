import QtQuick
import Quickshell.Services.Mpris
import ".."

Item {
    id: fecha
    readonly property var idioma: Qt.locale("es_AR")
    property bool abierto: false
    property date hoy: new Date()
    property date mes: new Date(hoy.getFullYear(), hoy.getMonth(), 1)
    property int indice: 1
    readonly property var reproductores: Mpris.players.values
    readonly property var reproductor: reproductores.find(p => p.isPlaying)
        ?? reproductores.find(p => p.trackTitle) ?? null
    readonly property var controles: [
        { icono: "media-skip-backward", habilitado: reproductor?.canGoPrevious, accion: () => reproductor.previous() },
        { icono: reproductor?.isPlaying ? "media-playback-pause" : "media-playback-start",
          habilitado: reproductor?.canTogglePlaying, accion: () => reproductor.togglePlaying() },
        { icono: "media-skip-forward", habilitado: reproductor?.canGoNext, accion: () => reproductor.next() }
    ]

    Timer {
        interval: 10000
        repeat: true
        running: true
        onTriggered: fecha.hoy = new Date()
    }

    onAbiertoChanged: if (abierto) {
        hoy = new Date();
        mes = new Date(hoy.getFullYear(), hoy.getMonth(), 1);
        indice = 1;
    }

    function cambiarMes(delta) {
        mes = new Date(mes.getFullYear(), mes.getMonth() + delta, 1);
    }

    function reproducir(i) {
        const control = controles[i];
        if (control.habilitado && !Estado.prueba) control.accion();
    }

    function manejar(accion) {
        switch (accion) {
        case "b": case "select": abierto = false; break;
        case "lb": cambiarMes(-1); break;
        case "rb": cambiarMes(1); break;
        case "izq": indice = Math.max(0, indice - 1); break;
        case "der": indice = Math.min(2, indice + 1); break;
        case "a": reproducir(indice); break;
        }
    }

    component Redondo: Rectangle {
        id: boton
        property string icono
        property bool enfocado: false
        signal pulsado()
        width: 3.2 * Tema.u
        height: width
        radius: width / 2
        color: enfocado ? Tema.seleccion : area.containsMouse ? Tema.botonHover : Tema.boton
        opacity: enabled ? 1 : 0.42
        MarcoFoco { activo: boton.enfocado; radio: boton.radius }
        Icono { anchors.centerIn: parent; nombre: boton.icono; tam: 1.4 }
        MouseArea { id: area; anchors.fill: parent; hoverEnabled: true; onClicked: boton.pulsado() }
    }

    Rectangle {
        anchors.fill: parent
        visible: fecha.abierto
        color: "#99000000"
        MouseArea { anchors.fill: parent; onClicked: fecha.abierto = false }
    }

    Pildora {
        anchors { top: parent.top; horizontalCenter: parent.horizontalCenter; topMargin: 2.1 * Tema.u }
        height: 3.2 * Tema.u
        radio: height / 2
        conFondo: true
        seleccionado: fecha.abierto
        texto: fecha.hoy.toLocaleString(fecha.idioma, "ddd d MMM · HH:mm")
        onActivado: fecha.abierto = !fecha.abierto
    }

    Tarjeta {
        visible: fecha.abierto
        anchors { top: parent.top; horizontalCenter: parent.horizontalCenter; topMargin: 6.4 * Tema.u }
        width: 68 * Tema.u
        height: columnas.implicitHeight + 4 * Tema.u
        MouseArea { anchors.fill: parent }

        Row {
            id: columnas
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: 2 * Tema.u }
            spacing: 2 * Tema.u

            Column {
                width: parent.width * 0.53
                spacing: 0.8 * Tema.u

                Texto { text: "Notificaciones de la consola"; tam: 1.6; font.bold: true }
                Repeater {
                    model: Estado.historialAvisos.length ? Estado.historialAvisos : ["No hay avisos recientes"]
                    Rectangle {
                        required property string modelData
                        width: parent.width
                        height: mensaje.implicitHeight + 0.9 * Tema.u
                        radius: Tema.radioChico
                        color: Tema.tarjeta
                        Texto {
                            id: mensaje
                            anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; margins: Tema.u }
                            text: parent.modelData
                            textFormat: Text.PlainText
                            tam: 1.15
                            color: Tema.tenue
                            wrapMode: Text.Wrap
                            maximumLineCount: 2
                        }
                    }
                }

                Texto { text: "Reproductor"; tam: 1.6; font.bold: true }
                Rectangle {
                    width: parent.width
                    height: multimedia.implicitHeight + 1.8 * Tema.u
                    radius: Tema.radioChico
                    color: Tema.tarjeta
                    Column {
                        id: multimedia
                        width: parent.width - 2 * Tema.u
                        anchors.centerIn: parent
                        spacing: 0.6 * Tema.u
                        Texto {
                            width: parent.width
                            tam: 1.35
                            text: fecha.reproductor?.trackTitle || "Nada en reproducción"
                            textFormat: Text.PlainText
                        }
                        Texto {
                            width: parent.width
                            tam: 1.15
                            color: Tema.tenue
                            visible: !!text
                            text: fecha.reproductor?.trackArtist ?? ""
                            textFormat: Text.PlainText
                        }
                        Row {
                            spacing: 0.75 * Tema.u
                            Repeater {
                                model: fecha.controles
                                Redondo {
                                    required property var modelData
                                    required property int index
                                    icono: modelData.icono
                                    enabled: !!modelData.habilitado
                                    enfocado: enabled && fecha.indice === index
                                    onPulsado: fecha.reproducir(index)
                                }
                            }
                        }
                    }
                }
            }

            Column {
                width: parent.width * 0.47 - parent.spacing
                spacing: 0.7 * Tema.u

                Row {
                    width: parent.width
                    spacing: 0.7 * Tema.u
                    Redondo { icono: "go-previous"; onPulsado: fecha.cambiarMes(-1) }
                    Texto {
                        width: parent.width - 7.8 * Tema.u
                        anchors.verticalCenter: parent.verticalCenter
                        horizontalAlignment: Text.AlignHCenter
                        text: fecha.mes.toLocaleDateString(fecha.idioma, "MMMM yyyy")
                        tam: 1.5
                        font.bold: true
                    }
                    Redondo { icono: "go-next"; onPulsado: fecha.cambiarMes(1) }
                }

                Grid {
                    width: parent.width
                    columns: 7
                    Repeater {
                        model: ["L", "M", "X", "J", "V", "S", "D"]
                        Texto {
                            required property string modelData
                            width: parent.width / 7
                            height: 2.6 * Tema.u
                            horizontalAlignment: Text.AlignHCenter
                            verticalAlignment: Text.AlignVCenter
                            text: modelData
                            color: Tema.tenue
                            tam: 1.15
                        }
                    }
                    Repeater {
                        model: 42
                        Item {
                            required property int index
                            readonly property int dia: index - (fecha.mes.getDay() + 6) % 7 + 1
                            readonly property int total: new Date(fecha.mes.getFullYear(), fecha.mes.getMonth() + 1, 0).getDate()
                            readonly property bool esHoy: dia === fecha.hoy.getDate()
                                && fecha.mes.getMonth() === fecha.hoy.getMonth()
                                && fecha.mes.getFullYear() === fecha.hoy.getFullYear()
                            width: parent.width / 7
                            height: 2.8 * Tema.u
                            Rectangle {
                                visible: parent.esHoy
                                anchors.centerIn: parent
                                width: 2.6 * Tema.u
                                height: width
                                radius: width / 2
                                color: Tema.acento
                            }
                            Texto {
                                anchors.centerIn: parent
                                text: parent.dia > 0 && parent.dia <= parent.total ? parent.dia.toString() : ""
                                tam: 1.2
                            }
                        }
                    }
                }
            }
        }
    }

    PistasBotones {
        visible: fecha.abierto
        anchors { right: parent.right; bottom: parent.bottom; margins: 2 * Tema.u }
        pistas: [["LB RB", "Mes"], ["◀▶", "Control"], ["A", "Elegir"], ["B", "Cerrar"]]
    }
}
