import QtQuick
import ".."
import "../componentes"

// Inicio estilo «B · Forja»: saludo, grilla 2fr/1fr/1fr/1fr con un mosaico grande («Continuar»:
// el último juego), seis chicos (recientes + accesos a Juegos y Sistema) y la fila «Fijados».
//
// Foco: zona "grilla" (0 = grande, 1..6 = chicos en 2 filas × 3 columnas) o zona "fijados".
Item {
    id: s
    property bool activa: false
    property string zona: "grilla"
    property int indice: 0
    property int indiceFijado: 0

    readonly property var grande: Estado.continuar
        ? Object.assign({}, Estado.continuar, { subtitulo: "Continuar · " + Estado.continuar.subtitulo })
        : Estado.normalizar({ tipo: "seccion", id: "juegos", nombre: "Mis juegos" })
    // Hasta 4 recientes (completando con juegos y programas si faltan) + accesos a Juegos y Sistema
    readonly property var chicos: {
        const vistos = {};
        if (grande) vistos[grande.tipo + grande.id] = true;
        const lista = [];
        Estado.recientes.concat(Estado.juegos, Estado.programas).forEach(x => {
            if (lista.length < 4 && !vistos[x.tipo + x.id]) { vistos[x.tipo + x.id] = true; lista.push(x); }
        });
        return lista.concat([Estado.normalizar({ tipo: "seccion", id: "juegos", nombre: "Mis juegos" }),
                 Estado.normalizar({ tipo: "seccion", id: "sistema" })]);
    }
    readonly property var fijados: Estado.fijados

    readonly property var enfocado: zona === "grilla" ? (indice === 0 ? grande : chicos[indice - 1]) : fijados[indiceFijado]
    readonly property var pistas: [["A", "Abrir"], ["Y", "Opciones"], ["LB RB", "Sección"], ["⌂", "Menú"]]

    function manejar(acc) {
        if (zona === "grilla") {
            const fila = indice === 0 ? -1 : Math.floor((indice - 1) / 3);
            const col = indice === 0 ? 0 : (indice - 1) % 3 + 1;
            switch (acc) {
            case "der":
                if (indice === 0 && chicos.length > 0) { indice = 1; return true; }
                if (indice > 0 && col < 3 && indice + 1 <= chicos.length) { indice++; return true; }
                return true;
            case "izq":
                if (indice === 0) return false;              // a la barra lateral
                indice = col === 1 ? 0 : indice - 1; return true;
            case "arriba":
                if (fila === 1) indice -= 3;
                return true;
            case "abajo":
                if (fila === 0 && indice + 3 <= chicos.length) { indice += 3; return true; }
                if (fijados.length > 0) { zona = "fijados"; indiceFijado = Math.min(col, fijados.length - 1); }
                return true;
            }
        } else {
            switch (acc) {
            case "der": indiceFijado = Math.min(indiceFijado + 1, fijados.length - 1); return true;
            case "izq":
                if (indiceFijado === 0) return false;
                indiceFijado--; return true;
            case "arriba": {
                zona = "grilla";
                const c = Math.min(indiceFijado, 3);
                indice = c === 0 ? 0 : Math.min(3 + c, chicos.length);
                return true;
            }
            case "abajo": return true;
            }
        }
        if (acc === "a") { Estado.lanzar(enfocado); return true; }
        if (acc === "y") { Estado.avisar("Opciones de «" + (enfocado ? enfocado.nombre : "") + "»: pendiente"); return true; }
        return false;
    }

    Texto {
        x: Tema.margenContenido; y: 3 * Tema.u
        text: Estado.nombreUsuario ? "Hola, " + Estado.nombreUsuario : "Inicio"
        tam: 2.6; font.weight: Font.Bold
    }

    // Grilla 2fr 1fr 1fr 1fr × 2 filas de 12u
    Item {
        id: grilla
        x: Tema.margenContenido; y: 8 * Tema.u
        width: s.width - Tema.margenContenido - Tema.margenDerecho
        height: 2 * fila + Tema.separacion
        readonly property real fr: (width - 3 * Tema.separacion) / 5
        readonly property real fila: 12 * Tema.u

        Mosaico {
            width: 2 * grilla.fr; height: grilla.height
            item: s.grande
            imagen: s.grande ? (s.grande.heroe || s.grande.imagen || "") : ""
            etiquetaGrande: true
            enfocado: s.activa && !Estado.enLateral && s.zona === "grilla" && s.indice === 0
            onActivado: Estado.lanzar(item)
        }
        Repeater {
            model: s.chicos
            Mosaico {
                required property var modelData
                required property int index
                x: 2 * grilla.fr + Tema.separacion + (index % 3) * (grilla.fr + Tema.separacion)
                y: Math.floor(index / 3) * (grilla.fila + Tema.separacion)
                width: grilla.fr; height: grilla.fila
                item: modelData
                imagen: modelData.heroe || modelData.imagen || ""
                enfocado: s.activa && !Estado.enLateral && s.zona === "grilla" && s.indice === index + 1
                onActivado: Estado.lanzar(item)
            }
        }
    }

    // Fijados
    Column {
        x: Tema.margenContenido
        anchors { bottom: parent.bottom; bottomMargin: 5 * Tema.u }
        spacing: 1 * Tema.u
        visible: s.fijados.length > 0
        Row {
            spacing: 1 * Tema.u
            Texto { text: "Fijados"; tam: 1.6; font.weight: Font.DemiBold; color: Tema.tenue }
            Texto {
                text: s.zona === "fijados" && s.enfocado ? "·  " + s.enfocado.nombre : ""
                tam: 1.6; color: Tema.textoActivo
            }
        }
        Row {
            spacing: Tema.separacion
            Repeater {
                model: s.fijados
                Mosaico {
                    required property var modelData
                    required property int index
                    width: 7 * Tema.u; height: width
                    item: modelData
                    imagen: modelData.imagen || ""
                    etiqueta: false
                    enfocado: s.activa && !Estado.enLateral && s.zona === "fijados" && s.indiceFijado === index
                    onActivado: Estado.lanzar(item)
                }
            }
        }
    }
}
