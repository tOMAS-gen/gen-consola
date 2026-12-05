import QtQuick
import ".."
import "../componentes"

// Juegos de Steam: grilla de portadas verticales (librarycache/<id>/library_600x900.jpg),
// ordenadas por última vez jugado. A lanza con steam://rungameid/<id>.
Item {
    id: s
    property bool activa: false
    property int indice: 0
    readonly property int columnas: 7
    readonly property var lista: Estado.juegos
    readonly property var enfocado: lista[indice] || null
    readonly property var pistas: [["A", "Jugar"], ["Y", "Opciones"], ["LB RB", "Sección"], ["⌂", "Menú"]]

    onIndiceChanged: grid.positionViewAtIndex(indice, GridView.Contain)

    function manejar(acc) {
        const n = lista.length;
        if (n === 0) return acc !== "izq" && acc !== "b";
        const col = indice % columnas;
        switch (acc) {
        case "der": if (col < columnas - 1 && indice + 1 < n) indice++; return true;
        case "izq": if (col === 0) return false; indice--; return true;
        case "abajo": if (indice + columnas < n) indice += columnas; else if (Math.floor(indice / columnas) < Math.floor((n - 1) / columnas)) indice = n - 1; return true;
        case "arriba": if (indice - columnas >= 0) indice -= columnas; return true;
        case "a": Estado.lanzar(enfocado); return true;
        case "y": Estado.avisar("Opciones de «" + enfocado.nombre + "»: pendiente (fijar, ocultar…)"); return true;
        }
        return false;
    }

    TituloSeccion {
        x: Tema.margenContenido; y: 3 * Tema.u
        titulo: "Juegos"
        detalle: Estado.juegosCargando ? "cargando…" : s.lista.length + " instalados"
    }

    // Detalle del juego enfocado
    Column {
        x: Tema.margenContenido; y: 7.4 * Tema.u
        width: parent.width - Tema.margenContenido - Tema.margenDerecho
        visible: s.enfocado !== null
        Texto { width: parent.width; text: s.enfocado ? s.enfocado.nombre : ""; tam: 2.2; font.bold: true; color: Tema.textoActivo }
        Texto { width: parent.width; text: s.enfocado ? s.enfocado.subtitulo : ""; tam: 1.3; color: Tema.tenue }
    }

    MensajeVacio {
        visible: !Estado.juegosCargando && s.lista.length === 0
        x: Tema.margenContenido; y: 12 * Tema.u
        width: 50 * Tema.u
        icono: "input-gaming"
        titulo: "No hay juegos de Steam"
        texto: Estado.juegosError || "No se encontraron juegos instalados en las bibliotecas de Steam."
    }

    GridView {
        id: grid
        x: Tema.margenContenido - margen
        y: 12 * Tema.u - margen
        width: parent.width - x - Tema.margenDerecho + margen
        height: parent.height - y - 6 * Tema.u
        readonly property real margen: 1.6 * Tema.u     // espacio para el contorno y el brillo
        cellWidth: (width - margen) / s.columnas
        cellHeight: (cellWidth - Tema.separacion) * 1.5 + Tema.separacion
        model: s.lista
        interactive: false
        clip: true
        topMargin: margen; leftMargin: margen
        Behavior on contentY { NumberAnimation { duration: Tema.animNormal; easing.type: Easing.OutCubic } }
        delegate: Item {
            required property var modelData
            required property int index
            width: grid.cellWidth; height: grid.cellHeight
            Mosaico {
                width: parent.width - Tema.separacion; height: parent.height - Tema.separacion
                item: modelData
                imagen: modelData.imagen
                etiqueta: !modelData.imagen
                enfocado: s.activa && !Estado.enLateral && s.indice === index
                onActivado: { s.indice = index; Estado.lanzar(item); }
            }
        }
    }
}
