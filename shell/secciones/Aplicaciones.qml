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
    readonly property var pistas: [["A", "Abrir"], ["B", "Atrás"], ["LB RB", "Sección"], ["⌂", "Menú"]]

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

    component Grupo: Tarjeta {
        id: grupo
        required property int indiceFila
        required property string titulo
        required property string icono
        required property string tituloVacio
        required property string mensajeVacio
        readonly property var apps: s.filas[indiceFila]
        readonly property bool conFoco: s.activa && !Estado.enLateral && s.fila === indiceFila
        implicitHeight: contenido.implicitHeight + 2.4 * Tema.u

        Column {
            id: contenido
            anchors { top: parent.top; left: parent.left; right: parent.right; margins: 1.2 * Tema.u }
            spacing: 0.6 * Tema.u

            EncabezadoTarjeta { icono: grupo.icono; titulo: grupo.titulo }
            FilaMosaicos {
                width: parent.width
                visible: grupo.apps.length > 0
                modelo: grupo.apps
                indice: grupo.conFoco ? s.indices[grupo.indiceFila] : -1
                onActivado: (item, i) => Estado.lanzar(item)
            }
            MensajeVacio {
                width: parent.width
                visible: grupo.apps.length === 0
                enfocado: grupo.conFoco
                icono: grupo.icono
                titulo: grupo.tituloVacio
                texto: grupo.mensajeVacio
            }
        }
    }

    Column {
        x: Tema.margenContenido; y: 9 * Tema.u
        width: parent.width - x - Tema.margenDerecho
        spacing: 1.2 * Tema.u

        Grupo {
            width: parent.width
            indiceFila: 0
            titulo: "Programas"
            icono: "view-app-grid"
            tituloVacio: "Sin programas"
            mensajeVacio: "Agregalos a la lista curada (config/apps.json)."
        }
        Grupo {
            width: parent.width
            indiceFila: 1
            titulo: "Android"
            icono: "phone"
            tituloVacio: Estado.avisoAndroid ? "Android no disponible" : "Sin apps de Android"
            mensajeVacio: Estado.mensajeAndroid
        }
    }
}
