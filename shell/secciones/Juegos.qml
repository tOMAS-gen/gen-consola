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
        x: Tema.margenContenido - Tema.separacion / 2
        y: 12 * Tema.u - Tema.separacion / 2
        width: cellWidth * s.columnas
        height: parent.height - y - 6 * Tema.u
        cellWidth: Math.floor((s.width - Tema.margenContenido - Tema.margenDerecho + Tema.separacion) / s.columnas)
        readonly property real anchoMosaico: cellWidth - Tema.separacion
        readonly property real altoMosaico: anchoMosaico * 1.5
        // La celda incluye el espacio que ocupa el contorno al crecer la portada.
        readonly property real margenVertical: Math.max(Tema.separacion / 2,
            (Tema.grosorFoco + Tema.separacionFoco) * Tema.escalaFoco
            + altoMosaico * (Tema.escalaFoco - 1) / 2 + 1)
        cellHeight: Math.ceil(altoMosaico + 2 * margenVertical)
        model: s.lista
        interactive: false
        clip: true
        Behavior on contentY { NumberAnimation { duration: Tema.animNormal; easing.type: Easing.OutCubic } }
        delegate: Item {
            required property var modelData
            required property int index
            width: grid.cellWidth; height: grid.cellHeight
            z: s.indice === index ? 1 : 0
            Mosaico {
                anchors.centerIn: parent
                width: grid.anchoMosaico; height: grid.altoMosaico
                item: modelData
                imagen: modelData.imagen
                etiqueta: !modelData.imagen
                enfocado: s.activa && !Estado.enLateral && s.indice === index
                onActivado: { s.indice = index; Estado.lanzar(item); }
            }
        }
    }
}
