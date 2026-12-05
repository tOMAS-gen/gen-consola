import QtQuick
import ".."

// Teclado en pantalla manejable con el mando (reutilizable). Se pone encima de todo y recibe la entrada
// con manejar(accion) mientras «abierto» sea true.
//   TecladoPantalla { id: tec; onAceptado: texto => … }
//   tec.abrir("Contraseña de «Casa»", "", true)
// Mando: cruceta mueve · A escribe la tecla · X borra · Y mayúsculas · Start acepta · B cancela.
Item {
    id: k
    property bool abierto: false
    property string titulo: ""
    property string texto: ""
    property bool oculto: false            // contraseña: muestra puntos
    property bool mayus: false
    property bool simbolos: false
    property int fila: 1
    property int col: 0
    signal aceptado(string texto)
    signal cancelado()

    readonly property var pistas: [["A", Textos.t("escribir")], ["X", Textos.t("borrar")], ["Y", Textos.t("mayusculas")],
                                   ["≡", Textos.t("listo")], ["B", Textos.t("cancelar")]]

    function abrir(tit, inicial, esClave) {
        titulo = tit; texto = inicial || ""; oculto = !!esClave; mayus = false; simbolos = false;
        fila = 1; col = 0; abierto = true;
    }
    function cerrar() { abierto = false; }

    readonly property var letras: [
        "1234567890".split(""),
        "qwertyuiop".split(""),
        "asdfghjklñ".split(""),
        "zxcvbnm,.-".split("")
    ]
    readonly property var signos: [
        "1234567890".split(""),
        "!@#$%&*()_".split(""),
        "+=/\\?¿¡:;'".split(""),
        "\"<>[]{}~|^".split("")
    ]
    // Fila especial: { id, ancho (en columnas) }
    readonly property var especiales: [
        { id: "mayus", ancho: 2 }, { id: "simbolos", ancho: 2 }, { id: "espacio", ancho: 3 },
        { id: "borrar", ancho: 1.5 }, { id: "listo", ancho: 1.5 }
    ]
    readonly property var filas: simbolos ? signos : letras
    readonly property int nFilas: filas.length + 1

    function tecla(f, c) {
        if (f < filas.length) {
            const t = filas[f][c];
            return mayus ? t.toUpperCase() : t;
        }
        return especiales[c].id;
    }
    function largoFila(f) { return f < filas.length ? filas[f].length : especiales.length; }
    function pulsar(t) {
        switch (t) {
        case "mayus": mayus = !mayus; return;
        case "simbolos": simbolos = !simbolos; return;
        case "espacio": texto += " "; return;
        case "borrar": texto = texto.slice(0, -1); return;
        case "listo": aceptar(); return;
        }
        texto += t;
    }
    function aceptar() { abierto = false; aceptado(texto); }

    function manejar(acc) {
        switch (acc) {
        case "arriba": fila = Math.max(0, fila - 1); col = Math.min(col, largoFila(fila) - 1); break;
        case "abajo": {
            const desde = fila;
            fila = Math.min(nFilas - 1, fila + 1);
            // de una fila de letras a la especial: elegir la tecla debajo según la posición
            if (fila === filas.length && desde !== fila) {
                let acum = 0, i = 0;
                for (; i < especiales.length; i++) { acum += especiales[i].ancho; if (col < acum) break; }
                col = Math.min(i, especiales.length - 1);
            } else col = Math.min(col, largoFila(fila) - 1);
            break;
        }
        case "izq": col = (col - 1 + largoFila(fila)) % largoFila(fila); break;
        case "der": col = (col + 1) % largoFila(fila); break;
        case "a": pulsar(tecla(fila, col)); break;
        case "x": texto = texto.slice(0, -1); break;
        case "y": mayus = !mayus; break;
        case "start": aceptar(); break;
        case "b": abierto = false; cancelado(); break;
        }
        return true;
    }

    visible: opacity > 0.01
    opacity: abierto ? 1 : 0
    Behavior on opacity { NumberAnimation { duration: Tema.animNormal } }
    z: 50

    Rectangle { anchors.fill: parent; color: Tema.veloFondo }
    MouseArea { anchors.fill: parent; onClicked: {} }    // que no pasen clics a lo de atrás

    Tarjeta {
        id: panel
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 6 * Tema.u
        width: 62 * Tema.u
        height: contenido.implicitHeight + 4 * Tema.u

        Column {
            id: contenido
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: 2 * Tema.u }
            spacing: 1 * Tema.u

            Texto { text: k.titulo; tam: 1.5; color: Tema.tenue; width: parent.width }
            Rectangle {
                width: parent.width; height: 4.4 * Tema.u
                radius: Tema.radio
                color: Tema.tarjeta
                border.color: Tema.foco
                border.width: Math.max(1, 0.12 * Tema.u)
                Texto {
                    id: campo
                    anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; margins: 1.4 * Tema.u }
                    text: (k.oculto ? "•".repeat(k.texto.length) : k.texto)
                    tam: 1.8
                    elide: Text.ElideLeft
                }
                Rectangle {           // cursor
                    x: campo.x + Math.min(campo.width, campo.contentWidth) + 0.2 * Tema.u
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.max(2, 0.15 * Tema.u); height: 2.4 * Tema.u
                    color: Tema.foco
                    SequentialAnimation on opacity { loops: Animation.Infinite; running: k.abierto
                        NumberAnimation { to: 0; duration: 500 } NumberAnimation { to: 1; duration: 500 } }
                }
            }

            Item { width: 1; height: 0.4 * Tema.u }

            // filas de letras
            Repeater {
                model: k.filas.length
                Row {
                    id: filaTeclas
                    required property int index
                    readonly property int nf: index
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: 0.6 * Tema.u
                    Repeater {
                        model: k.filas[filaTeclas.nf]
                        Tecla {
                            required property int index
                            required property string modelData
                            ancho: 1
                            rotulo: k.mayus ? modelData.toUpperCase() : modelData
                            enfocado: k.fila === filaTeclas.nf && k.col === index
                            onActivado: { k.fila = filaTeclas.nf; k.col = index; k.pulsar(k.tecla(k.fila, k.col)); }
                        }
                    }
                }
            }
            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 0.6 * Tema.u
                Repeater {
                    model: k.especiales
                    Tecla {
                        required property int index
                        required property var modelData
                        ancho: modelData.ancho
                        rotulo: ({ mayus: "⇧", simbolos: k.simbolos ? "abc" : "#+=", espacio: "␣",
                                   borrar: "⌫", listo: Textos.t("listo") })[modelData.id]
                        activa: (modelData.id === "mayus" && k.mayus) || modelData.id === "listo"
                        enfocado: k.fila === k.filas.length && k.col === index
                        onActivado: { k.fila = k.filas.length; k.col = index; k.pulsar(modelData.id); }
                    }
                }
            }
        }
    }

    component Tecla: Item {
        id: t
        property real ancho: 1
        property string rotulo: ""
        property bool enfocado: false
        property bool activa: false
        signal activado()
        readonly property real base: 5.2 * Tema.u
        width: base * ancho + 0.6 * Tema.u * (Math.ceil(ancho) - 1)
        height: 4.4 * Tema.u
        scale: enfocado ? Tema.escalaFoco : 1
        Behavior on scale { NumberAnimation { duration: Tema.animRapida } }
        MarcoFoco { activo: t.enfocado; radio: Tema.radioChico }
        Rectangle {
            anchors.fill: parent
            radius: Tema.radioChico
            color: t.enfocado ? Tema.seleccion : t.activa ? Tema.botonHover : Tema.boton
            border.color: Tema.borde
            Behavior on color { ColorAnimation { duration: Tema.animRapida } }
        }
        Texto { anchors.centerIn: parent; text: t.rotulo; tam: 1.7; font.bold: t.enfocado }
        MouseArea { anchors.fill: parent; onClicked: t.activado() }
    }
}
