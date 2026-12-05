import QtQuick
import ".."

// Hora actual (HH:mm), se actualiza sola.
Texto {
    id: r
    property date ahora: new Date()
    text: Qt.formatTime(ahora, "HH:mm")
    color: Tema.tenue
    Timer { interval: 10000; running: true; repeat: true; triggeredOnStart: true; onTriggered: r.ahora = new Date() }
}
