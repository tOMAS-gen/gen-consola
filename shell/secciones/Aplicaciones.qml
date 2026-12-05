import QtQuick
import ".."
import "../componentes"

// Aplicaciones: fila «Programas» (apps de escritorio/web de la lista curada) y fila «Android»
// (Waydroid). Datos: backend «datos apps». Si Waydroid no está, la fila muestra un mensaje.
Item {
    id: s
    property bool activa: false
    property int fila: 0
    property var indices: [0, 0]

    readonly property var programas: Estado.programas
    readonly property var androidApps: Estado.appsAndroid
    readonly property var filas: [programas, androidApps]
    readonly property var enfocado: (filas[fila] || [])[indices[fila]] || null
    readonly property var pistas: [["A", "Abrir"], ["B", "Atrás"], ["⌂", "Menú"]]

    function mover(d) {
        const n = Math.max(1, filas[fila].length);
        const nuevo = indices.slice();
        const i = nuevo[fila] + d;
        if (i < 0) return false;
        nuevo[fila] = Math.min(i, n - 1);
        indices = nuevo;
        return true;
    }
    function manejar(acc) {
        switch (acc) {
        case "der": return mover(1) || true;
        case "izq": return mover(-1);
        case "arriba": fila = 0; return true;
        case "abajo": fila = 1; return true;
        case "a":
            if (fila === 1 && androidApps.length === 0) { Estado.avisar(Estado.mensajeAndroid); return true; }
            Estado.lanzar(enfocado); return true;
        }
        return false;
    }

    TituloSeccion { x: Tema.margenContenido; y: 3 * Tema.u; titulo: "Aplicaciones" }

    Column {
        x: Tema.margenContenido; y: 9 * Tema.u
        width: parent.width - x - Tema.margenDerecho
        spacing: 1.5 * Tema.u

        // ---- Programas ----
        Column {
            width: parent.width
            spacing: 1 * Tema.u
            Texto { text: "Programas"; tam: 1.6; font.weight: Font.DemiBold; color: Tema.tenue }
            FilaMosaicos {
                width: parent.width
                visible: s.programas.length > 0
                modelo: s.programas
                indice: s.activa && !Estado.enLateral && s.fila === 0 ? s.indices[0] : -1
                onActivado: (item, i) => Estado.lanzar(item)
            }
            MensajeVacio {
                visible: s.programas.length === 0
                width: 50 * Tema.u
                enfocado: s.activa && !Estado.enLateral && s.fila === 0
                icono: "view-app-grid"
                titulo: "Sin programas"
                texto: "Agregalos a la lista curada (config/apps.json)."
            }
        }

        // ---- Android ----
        Item {
            width: parent.width
            implicitHeight: grupoAndroid.implicitHeight
            Tarjeta { anchors.fill: grupoAndroid; anchors.margins: -Tema.u }
            Column {
                id: grupoAndroid
                width: parent.width
                spacing: 1 * Tema.u
                Texto { text: "Android"; tam: 1.6; font.weight: Font.DemiBold; color: Tema.tenue }
                FilaMosaicos {
                    width: parent.width
                    visible: s.androidApps.length > 0
                    modelo: s.androidApps
                    indice: s.activa && !Estado.enLateral && s.fila === 1 ? s.indices[1] : -1
                    onActivado: (item, i) => Estado.lanzar(item)
                }
                MensajeVacio {
                    visible: s.androidApps.length === 0
                    width: parent.width
                    enfocado: s.activa && !Estado.enLateral && s.fila === 1
                    icono: "phone"
                    titulo: Estado.avisoAndroid ? "Android no disponible" : "Sin apps de Android"
                    texto: Estado.mensajeAndroid
                }
            }
        }
    }
}
