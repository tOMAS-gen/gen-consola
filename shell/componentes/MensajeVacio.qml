import QtQuick
import ".."

// Tarjeta para estados vacíos o dependencias faltantes ("Waydroid no está instalado", etc.).
Rectangle {
    id: m
    property string icono: "action-unavailable"
    property string titulo: ""
    property string texto: ""
    property bool enfocado: false
    implicitHeight: col.implicitHeight + 3 * Tema.u
    radius: Tema.radio
    color: Tema.tarjeta
    border.color: Tema.borde
    MarcoFoco { activo: m.enfocado }
    Row {
        id: col
        anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; margins: 1.8 * Tema.u }
        spacing: 1.5 * Tema.u
        Icono { nombre: m.icono; tam: 3; color: Tema.acento; anchors.verticalCenter: parent.verticalCenter }
        Column {
            width: parent.width - 6 * Tema.u
            spacing: 0.4 * Tema.u
            Texto { width: parent.width; text: m.titulo; tam: 1.8; font.bold: true; visible: text !== "" }
            Texto { width: parent.width; text: m.texto; tam: 1.4; color: Tema.tenue; wrapMode: Text.WordWrap; elide: Text.ElideNone }
        }
    }
}
