pragma Singleton
import QtQuick
import Quickshell

// Tema central de gen-consola (estilo «B · Forja» de docs/bocetos.html).
// Todo color, medida, radio y duración de animación sale de acá: para cambiar el estilo,
// tocá este archivo y no los componentes.
Singleton {
    id: t

    // ---------- Paleta (boceto) ----------
    readonly property color fondo: "#140A05"        // --b0
    readonly property color panel: "#211C19"        // --b1
    readonly property color panel2: "#2C211B"       // --b2
    readonly property color acento: "#FFAD66"       // --ac  (foco, selección)
    readonly property color brasa: "#C3561D"        // --em
    readonly property color oro: "#F3AA3D"          // --au
    readonly property color texto: "#F6EADF"        // --tx
    readonly property color tenue: Qt.rgba(0.965, 0.918, 0.875, 0.62)   // --tn
    readonly property color textoSobreAcento: "#211C19"

    readonly property color tarjeta: Qt.rgba(1, 1, 1, 0.07)
    readonly property color tarjetaFuerte: Qt.rgba(1, 1, 1, 0.12)
    readonly property color borde: Qt.rgba(1, 1, 1, 0.08)
    readonly property color brilloFoco: Qt.rgba(1, 0.678, 0.4, 0.45)
    readonly property color velo: Qt.rgba(0.078, 0.039, 0.02, 0.75)      // barra lateral, paneles sobre el fondo
    readonly property color veloMenu: Qt.rgba(0.129, 0.11, 0.098, 0.94)  // menú Home

    // Degradés para mosaicos sin imagen (.g1 … .g6 del boceto)
    readonly property var degradados: [
        ["#C3561D", "#582912"], ["#F3AA3D", "#9D5626"], ["#6D4B29", "#2C211B"],
        ["#9D5626", "#3A1A0C"], ["#725F45", "#211C19"], ["#8A2F12", "#2A0F06"]
    ]
    function degradado(i) { return degradados[((i % degradados.length) + degradados.length) % degradados.length]; }
    // Índice de degradado estable a partir de un texto (para que cada app tenga siempre el mismo color)
    function degradadoDe(texto) {
        let h = 0;
        for (let i = 0; i < (texto || "").length; i++) h = (h * 31 + texto.charCodeAt(i)) | 0;
        return degradado(Math.abs(h));
    }

    // ---------- Tipografía ----------
    readonly property string fuente: "Adwaita Sans"

    // ---------- Medidas ----------
    // «u» equivale a 1cqw del boceto: 1 % del ancho de la ventana. La ventana principal lo fija
    // según su tamaño real, así la misma interfaz escala a 1920, 2560 o 4K.
    property real u: 19.2
    function px(n) { return Math.round(n * u); }

    readonly property real anchoLateral: 7 * u
    readonly property real margenContenido: 10 * u   // izquierda del contenido (después de la barra)
    readonly property real margenDerecho: 3 * u
    readonly property real separacion: 1.3 * u
    readonly property real radio: 1.2 * u
    readonly property real radioChico: 1 * u
    readonly property real grosorFoco: 0.3 * u
    readonly property real separacionFoco: 0.3 * u

    readonly property real textoTitulo: 2.6 * u
    readonly property real textoGrande: 2.2 * u
    readonly property real textoNormal: 1.6 * u
    readonly property real textoChico: 1.3 * u

    // ---------- Animaciones ----------
    readonly property int animRapida: 140
    readonly property int animNormal: 220
    readonly property int animLenta: 380
    readonly property real escalaFoco: 1.04
}
