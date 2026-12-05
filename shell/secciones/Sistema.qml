import QtQuick
import ".."
import "../componentes"

// Sistema: categorías a la izquierda (Pantalla, Sonido, Mando, Android, Volver al escritorio) y
// ajustes a la derecha. Datos: backend «datos sistema». Cambios: backend «accion volumen|silencio|pantalla».
// La resolución solo se aplica con «Aplicar» (y en pruebas va con --simular).
Item {
    id: s
    property bool activa: false
    property string zona: "menu"             // "menu" | "panel"
    property int indiceMenu: 0
    property int indiceFila: 0

    readonly property var categorias: [
        { id: "pantalla", nombre: "Pantalla", icono: "video-display" },
        { id: "sonido", nombre: "Sonido", icono: "audio-volume-high" },
        { id: "mando", nombre: "Mando", icono: "input-gaming" },
        { id: "android", nombre: "Android", icono: "phone" },
        { id: "escritorio", nombre: "Volver al escritorio", icono: "system-log-out" }
    ]
    readonly property string categoria: categorias[indiceMenu].id
    readonly property var pistas: zona === "panel" ? [["◀▶", "Cambiar"], ["A", "Elegir"], ["B", "Atrás"]] : [["A", "Entrar"], ["B", "Atrás"], ["⌂", "Menú"]]

    onActivaChanged: if (activa) Estado.actualizarSistema()

    // ---- Pantalla: modos "2560x1440@59.95" agrupados por resolución ----
    readonly property var pantalla: Estado.sistema.pantalla || {}
    readonly property var resoluciones: {
        const r = [];
        (pantalla.modos || []).forEach(m => { const res = m.split("@")[0]; if (r.indexOf(res) < 0) r.push(res); });
        return r;
    }
    function frecuenciasDe(res) { return (pantalla.modos || []).filter(m => m.split("@")[0] === res).map(m => m.split("@")[1]); }
    property int selRes: 0
    property int selHz: 0
    function sincronizarPantalla() {
        const actual = (pantalla.modo || "").split("@");
        selRes = Math.max(0, resoluciones.indexOf(actual[0]));
        const f = frecuenciasDe(resoluciones[selRes]);
        selHz = Math.max(0, f.findIndex(x => Math.abs(parseFloat(x) - parseFloat(actual[1])) < 0.1));
    }
    onPantallaChanged: sincronizarPantalla()
    readonly property string resElegida: resoluciones[selRes] || "—"
    readonly property string hzElegida: frecuenciasDe(resElegida)[selHz] || "—"
    readonly property string modoElegido: resElegida + "@" + hzElegida

    readonly property var audio: Estado.sistema.audio || {}
    readonly property var bateria: Estado.mandoBateria !== null ? Estado.mandoBateria : (Estado.sistema.mando || {}).bateria
    readonly property bool mandoConectado: Estado.mandoConectado || !!(Estado.sistema.mando || {}).conectado

    // Filas del panel: { clave, etiqueta, valor, cambiable, progreso, boton }
    readonly property var filas: {
        switch (categoria) {
        case "pantalla": return [
            { clave: "salida", etiqueta: "Salida", valor: (pantalla.salida || Estado.pantalla) + " · TV" },
            { clave: "res", etiqueta: "Resolución", valor: resElegida.replace("x", " × "), cambiable: true },
            { clave: "hz", etiqueta: "Frecuencia", valor: hzElegida + " Hz", cambiable: true },
            { clave: "aplicar", etiqueta: modoElegido === pantalla.modo ? "Modo actual" : "Aplicar " + modoElegido, boton: true }
        ];
        case "sonido": return [
            { clave: "salidaAudio", etiqueta: "Salida", valor: audio.salida || "—" },
            { clave: "volumen", etiqueta: "Volumen", valor: Math.round((audio.volumen || 0) * 100) + " %", cambiable: true, progreso: audio.volumen || 0 },
            { clave: "silencio", etiqueta: "Silencio", valor: audio.silencio ? "Activado" : "Desactivado", boton: true }
        ];
        case "mando": return [
            { clave: "estadoMando", etiqueta: "Estado", valor: mandoConectado ? "Conectado" : "Desconectado" },
            { clave: "nombreMando", etiqueta: "Mando", valor: Estado.mandoNombre || "8BitDo Ultimate 2C" },
            { clave: "bateria", etiqueta: "Batería", valor: bateria === null || bateria === undefined ? "No disponible" : bateria + " %" },
            { clave: "home", etiqueta: "Botón Home", valor: "Abre el menú de la consola" }
        ];
        case "android": return [
            { clave: "waydroid", etiqueta: "Waydroid", valor: Estado.avisoAndroid === "waydroid-no-instalado" ? "No instalado" : "Instalado" },
            { clave: "appsAndroid", etiqueta: "Apps", valor: String(Estado.appsAndroid.length) }
        ];
        case "escritorio": return [
            { clave: "salir", etiqueta: "Salir del modo entretenimiento", boton: true }
        ];
        }
        return [];
    }

    function cambiar(clave, d) {
        switch (clave) {
        case "res": selRes = Math.max(0, Math.min(resoluciones.length - 1, selRes + d)); selHz = 0; break;
        case "hz": selHz = Math.max(0, Math.min(frecuenciasDe(resElegida).length - 1, selHz + d)); break;
        case "volumen": Estado.cambiarVolumen(0.05 * d); break;
        }
    }
    function elegir(clave) {
        switch (clave) {
        case "aplicar": if (modoElegido !== pantalla.modo) Estado.aplicarPantalla(modoElegido); break;
        case "silencio": Estado.alternarSilencio(); break;
        case "salir": Estado.salirDelModo(); break;
        }
    }

    function manejar(acc) {
        if (zona === "menu") {
            switch (acc) {
            case "arriba": indiceMenu = Math.max(0, indiceMenu - 1); return true;
            case "abajo": indiceMenu = Math.min(categorias.length - 1, indiceMenu + 1); return true;
            case "der": case "a": zona = "panel"; indiceFila = Math.max(0, filas.findIndex(f => f.cambiable || f.boton)); return true;
            }
            return false;
        }
        const f = filas[indiceFila];
        switch (acc) {
        case "arriba": indiceFila = Math.max(0, indiceFila - 1); return true;
        case "abajo": indiceFila = Math.min(filas.length - 1, indiceFila + 1); return true;
        case "izq": if (f && f.cambiable) { cambiar(f.clave, -1); return true; } zona = "menu"; return true;
        case "der": if (f && f.cambiable) cambiar(f.clave, 1); return true;
        case "a": if (f && f.boton) elegir(f.clave); return true;
        case "b": zona = "menu"; return true;
        }
        return false;
    }

    TituloSeccion { x: Tema.margenContenido; y: 3 * Tema.u; titulo: "Sistema" }

    Tarjeta { anchors.fill: menuCategorias; anchors.margins: -Tema.u }

    Column {
        id: menuCategorias
        x: Tema.margenContenido; y: 9 * Tema.u
        width: 24 * Tema.u
        spacing: 0.8 * Tema.u
        Repeater {
            model: s.categorias
            Pildora {
                required property var modelData
                required property int index
                width: parent.width
                icono: modelData.icono
                texto: modelData.nombre
                enfocado: s.activa && !Estado.enLateral && s.zona === "menu" && s.indiceMenu === index
                conFondo: true
                seleccionado: s.indiceMenu === index
                onActivado: { s.indiceMenu = index; s.zona = "panel"; }
            }
        }
    }

    Tarjeta { anchors.fill: ajustes; anchors.margins: -Tema.u }

    Column {
        id: ajustes
        x: Tema.margenContenido + 27 * Tema.u; y: 9 * Tema.u
        width: parent.width - x - Tema.margenDerecho
        spacing: 0.9 * Tema.u
        Texto {
            width: parent.width
            text: s.categorias[s.indiceMenu].nombre
            tam: 1.65
            font.weight: Font.DemiBold
        }
        Repeater {
            model: s.filas
            Item {
                required property var modelData
                required property int index
                readonly property bool foco: s.activa && !Estado.enLateral && s.zona === "panel" && s.indiceFila === index
                width: parent.width
                height: modelData.boton ? boton.implicitHeight : fila.implicitHeight
                FilaAjuste {
                    id: fila
                    visible: !modelData.boton
                    anchors.fill: parent
                    etiqueta: modelData.etiqueta
                    valor: modelData.valor || ""
                    cambiable: !!modelData.cambiable
                    progreso: modelData.progreso === undefined ? -1 : modelData.progreso
                    valorDebajo: modelData.clave === "salidaAudio"
                    destacado: modelData.clave === "res"
                    enfocado: parent.foco
                }
                Pildora {
                    id: boton
                    visible: !!modelData.boton
                    width: parent.width
                    texto: modelData.etiqueta
                    detalle: modelData.valor || ""
                    enfocado: parent.foco
                    implicitHeight: 4.6 * Tema.u
                    radio: Tema.radio
                    conFondo: true
                    seleccionado: modelData.clave === "aplicar" && s.modoElegido !== s.pantalla.modo
                    icono: modelData.clave === "silencio" ? "audio-volume-muted"
                        : modelData.clave === "salir" ? "system-log-out" : "video-display"
                    onActivado: s.elegir(modelData.clave)
                }
            }
        }
    }
}
