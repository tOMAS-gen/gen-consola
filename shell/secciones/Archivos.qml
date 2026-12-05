import QtQuick
import ".."
import "../componentes"

// Archivos: carpetas de video (preferencias → carpetas_video) a la izquierda y el contenido de la
// carpeta abierta a la derecha (backend «datos archivos <carpeta>»). A entra en carpetas o abre
// videos (backend «accion abrir archivo»: mpv a pantalla completa en la TV).
Item {
    id: s
    property bool activa: false
    property string zona: "carpetas"           // "carpetas" | "lista"
    property int indiceCarpeta: 0
    property int indice: 0
    property string raiz: ""
    property string ruta: ""
    property string padre: ""
    property var entradas: []
    property bool existe: true
    property bool cargando: false

    readonly property var carpetas: Estado.carpetas
    readonly property var pistas: zona === "lista"
        ? [["A", (entradas[indice] || {}).tipo === "apk" ? "Instalar" : "Abrir"], ["B", ruta !== raiz ? "Subir" : "Carpetas"], ["LB RB", "Sección"], ["⌂", "Menú"]]
        : [["A", "Abrir"], ["B", "Atrás"], ["LB RB", "Sección"], ["⌂", "Menú"]]

    function abrirCarpeta(r) {
        ruta = Estado.expandir(r);
        indice = 0;
        cargando = true;
        lector.pedir(["datos", "archivos", ruta]);
    }
    function elegirRaiz(i) {
        indiceCarpeta = i;
        raiz = carpetas[i].ruta;
        abrirCarpeta(raiz);
    }
    onActivaChanged: if (activa && raiz === "" && carpetas.length > 0 && !Estado.carpetaPedida) elegirRaiz(0)
    // Pedido desde un fijado/reciente: abrir esa carpeta directamente
    Connections {
        target: Estado
        function onCarpetaPedidaChanged() {
            if (!Estado.carpetaPedida) return;
            const i = s.carpetas.findIndex(c => c.ruta === Estado.carpetaPedida);
            s.indiceCarpeta = Math.max(0, i);
            s.raiz = Estado.carpetaPedida;
            s.abrirCarpeta(Estado.carpetaPedida);
            s.zona = "lista";
            Estado.carpetaPedida = "";
        }
    }

    function manejar(acc) {
        if (zona === "carpetas") {
            switch (acc) {
            case "arriba": if (indiceCarpeta > 0) elegirRaiz(indiceCarpeta - 1); return true;
            case "abajo": if (indiceCarpeta < carpetas.length - 1) elegirRaiz(indiceCarpeta + 1); return true;
            case "der": case "a": if (entradas.length > 0) zona = "lista"; return true;
            }
            return false;
        }
        const e = entradas[indice];
        switch (acc) {
        case "arriba": indice = Math.max(0, indice - 1); return true;
        case "abajo": indice = Math.min(entradas.length - 1, indice + 1); return true;
        case "izq": zona = "carpetas"; return true;
        case "der": return true;
        case "b":
            if (ruta !== raiz) abrirCarpeta(padre || ruta.replace(/\/[^\/]+\/?$/, "") || "/");
            else zona = "carpetas";
            return true;
        case "a":
            if (!e) return true;
            if (e.tipo === "carpeta") abrirCarpeta(e.ruta);
            else if (e.tipo === "video") Estado.lanzar(Estado.normalizar({ tipo: "archivo", ruta: e.ruta, nombre: e.nombre }));
            else if (e.tipo === "apk") Estado.pedirInstalarApk(e.ruta, e.nombre);
            else Estado.avisar("Por ahora solo se abren videos y se instalan APK");
            return true;
        }
        return false;
    }

    Consulta {
        id: lector
        onResultado: d => {
            s.cargando = false;
            s.existe = true;
            s.padre = d.padre || "";
            s.entradas = d.items || [];
            if (s.entradas.length === 0 && s.zona === "lista") s.zona = "carpetas";
        }
        onFallo: err => { s.cargando = false; s.existe = false; s.entradas = []; s.zona = "carpetas"; }
    }

    TituloSeccion { x: Tema.margenContenido; y: 3 * Tema.u; titulo: "Archivos" }

    // ---- Carpetas configuradas ----
    Tarjeta { anchors.fill: menuCarpetas; anchors.margins: -Tema.u }

    Column {
        id: menuCarpetas
        x: Tema.margenContenido; y: 9 * Tema.u
        width: 22 * Tema.u
        spacing: 0.8 * Tema.u
        Repeater {
            model: s.carpetas
            Pildora {
                required property var modelData
                required property int index
                width: parent.width
                icono: /descarga|download/i.test(modelData.nombre) ? "folder-download" : "folder-videos"
                texto: modelData.nombre
                enfocado: s.activa && !Estado.enLateral && s.zona === "carpetas" && s.indiceCarpeta === index
                seleccionado: s.indiceCarpeta === index
                onActivado: s.elegirRaiz(index)
            }
        }
    }

    // ---- Contenido ----
    Item {
        id: panel
        x: Tema.margenContenido + 25 * Tema.u; y: 9 * Tema.u
        width: parent.width - x - Tema.margenDerecho
        height: parent.height - y - 6 * Tema.u

        Texto {
            id: migas
            width: parent.width
            text: s.ruta.replace(Estado.home, "~")
            tam: 1.3; color: Tema.tenue
        }

        MensajeVacio {
            anchors { top: migas.bottom; topMargin: 1 * Tema.u }
            width: parent.width
            visible: !s.cargando && s.entradas.length === 0
            icono: "folder"
            titulo: s.existe ? "Carpeta vacía" : "La carpeta no existe"
            texto: s.existe ? "No hay archivos para mostrar." : s.ruta + " no existe o no se pudo leer. Las carpetas se eligen en config/preferencias.json."
        }

        Tarjeta { anchors.fill: lista; visible: s.entradas.length > 0 }

        ListView {
            id: lista
            anchors { top: migas.bottom; topMargin: 1 * Tema.u; left: parent.left; right: parent.right; bottom: parent.bottom }
            clip: true
            interactive: false
            readonly property real margenFoco: Tema.grosorFoco + Tema.separacionFoco + 1
            model: s.entradas
            currentIndex: s.indice
            highlightFollowsCurrentItem: false
            onCurrentIndexChanged: positionViewAtIndex(currentIndex, ListView.Contain)
            topMargin: Tema.u; bottomMargin: Tema.u; leftMargin: Tema.u; rightMargin: Tema.u
            delegate: Item {
                id: celda
                required property var modelData
                required property int index
                width: lista.width - 2 * Tema.u
                height: opcion.implicitHeight + 2 * lista.margenFoco
                z: opcion.enfocado ? 1 : 0

                Pildora {
                    id: opcion
                    y: lista.margenFoco
                    width: parent.width
                    readonly property var entrada: celda.modelData
                    icono: ({ carpeta: "folder", video: "video-x-generic", apk: "package-x-generic" })[entrada.tipo] || ""
                    texto: entrada.nombre
                    detalle: entrada.tipo === "carpeta" ? "" : (entrada.tamano / 1048576 >= 1024
                        ? (entrada.tamano / 1073741824).toFixed(1) + " GB" : (entrada.tamano / 1048576).toFixed(1) + " MB")
                    opacity: enfocado || ["carpeta", "video", "apk"].includes(entrada.tipo) ? 1 : 0.55
                    enfocado: s.activa && !Estado.enLateral && s.zona === "lista" && s.indice === celda.index
                    onActivado: { s.indice = celda.index; s.zona = "lista"; s.manejar("a"); }
                }
            }
        }
    }
}
