pragma Singleton
import QtQuick
import Quickshell

// Paleta de la barra y los paneles de Quickshell, con medidas para la TV.
Singleton {
    readonly property color barra: "#211C19"
    readonly property color acentoBarra: "#FFAD66"
    readonly property color acento: "#9141ac"
    readonly property color seleccion: "#72457e"
    readonly property color seleccionHover: "#83518e"
    readonly property color fondo: "#1a1717"
    readonly property color fondoPanel: "#f21c1715"
    readonly property color fondoAviso: Qt.rgba(0.12, 0.12, 0.13, 0.95)
    readonly property color tarjeta: Qt.rgba(1, 1, 1, 0.07)
    readonly property color borde: Qt.rgba(1, 1, 1, 0.08)
    readonly property color boton: Qt.rgba(1, 1, 1, 0.10)
    readonly property color botonHover: Qt.rgba(1, 1, 1, 0.17)
    readonly property color resalte: Qt.rgba(1, 1, 1, 0.12)
    readonly property color riel: Qt.rgba(1, 1, 1, 0.15)
    readonly property color texto: "#ffffff"
    readonly property color tenue: Qt.rgba(1, 1, 1, 0.60)
    readonly property color textoActivo: "#e6c6ef"
    readonly property color foco: "#e5a9f4"
    readonly property color sombra: Qt.rgba(0, 0, 0, 0.52)
    readonly property color veloFondo: Qt.rgba(0.10, 0.09, 0.09, 0.70)
    readonly property color negroTransicion: "#000000"

    // Variaciones de las superficies de GNOME para mosaicos sin portada.
    readonly property var degradados: [
        ["#4b3651", "#251c29"], ["#43394b", "#27212e"], ["#40363a", "#261f23"],
        ["#44343f", "#262027"], ["#3e3c46", "#26242d"], ["#4a3547", "#291f2b"]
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

    readonly property real anchoLateral: 5 * u
    readonly property real margenContenido: anchoLateral + 3 * u   // izquierda del contenido (después de la barra)
    readonly property real margenDerecho: 3 * u
    readonly property real separacion: 1.3 * u
    readonly property real radioPanel: 1.65 * u
    readonly property real radio: 1.2 * u
    readonly property real radioChico: 1 * u
    readonly property real grosorFoco: 0.2 * u
    readonly property real separacionFoco: 0.15 * u

    readonly property real textoTitulo: 2.6 * u
    readonly property real textoGrande: 2.2 * u
    readonly property real textoNormal: 1.6 * u
    readonly property real textoChico: 1.3 * u

    // ---------- Animaciones ----------
    readonly property int animRapida: 120
    readonly property int animNormal: 200
    readonly property int animLenta: 260
    readonly property int animEntradaConsola: 500
    readonly property int animSalidaConsola: 300
    readonly property real escalaConsola: 0.96
    // easeOutQuint de la barra, e inversa para apagar la consola.
    readonly property var curvaEntradaConsola: [0.23, 1, 0.32, 1, 1, 1]
    readonly property var curvaSalidaConsola: [0.68, 0, 0.77, 0, 1, 1]
    readonly property real escalaFoco: 1.025
}
