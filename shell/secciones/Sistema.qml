import QtQuick
import ".."
import "../componentes"

// Sistema: categorías a la izquierda y ajustes a la derecha.
//   Red, Idioma, Android, Energía y Acerca de: backend/sistema.py (vía «puente.sh sistema …»).
//   Pantalla, Sonido (volumen) y Mando: «datos sistema» + «accion volumen|silencio|pantalla».
// Todo lo que cambia el sistema va con --simular en pruebas (CONSOLA_PRUEBA=1, lo agrega el puente).
// La resolución solo se aplica con «Aplicar»; Energía pide confirmación; las contraseñas se escriben
// con el teclado en pantalla (componentes/TecladoPantalla.qml).
Item {
    id: s
    property bool activa: false
    property string zona: "menu"             // "menu" | "panel"
    property int indiceMenu: 0
    property int indiceFila: 0

    readonly property var categorias: [
        { id: "red", icono: "network-wireless" },
        { id: "pantalla", icono: "video-display" },
        { id: "sonido", icono: "audio-volume-high" },
        { id: "mando", icono: "input-gaming" },
        { id: "android", icono: "phone" },
        { id: "idioma", icono: "preferences-desktop-locale" },
        { id: "energia", icono: "system-shutdown" },
        { id: "acerca", icono: "help-about" }
    ]
    readonly property string categoria: categorias[indiceMenu].id
    readonly property var filaActual: filas[indiceFila] || null

    readonly property var pistas: {
        if (teclado.abierto) return teclado.pistas;
        if (confirmacion) return [["◀▶", Textos.t("cambiar")], ["A", Textos.t("elegir")], ["B", Textos.t("cancelar")]];
        if (zona !== "panel") return [["A", Textos.t("entrar")], ["B", Textos.t("atras")], ["⌂", Textos.t("menu")]];
        const p = [];
        if (filaActual && filaActual.cambiable) p.push(["◀▶", Textos.t("cambiar")]);
        if (filaActual && filaActual.boton) p.push(["A", Textos.t("elegir")]);
        if (filaActual && filaActual.red && filaActual.red.conocida) p.push(["X", Textos.t("olvidar", "").replace(/[«»“”]/g, "").trim()]);
        p.push(["B", Textos.t("atras")]);
        return p;
    }

    onActivaChanged: if (activa) actualizar()
    onCategoriaChanged: if (activa) actualizar()
    function actualizar() {
        switch (categoria) {
        case "red": cRed.pedir(["sistema", "red"]); break;
        case "pantalla": case "mando": Estado.actualizarSistema(); break;
        case "sonido": Estado.actualizarSistema(); cSalidas.pedir(["sistema", "salidas-audio"]); break;
        case "android": cAndroid.pedir(["sistema", "android"]); break;
        case "idioma": cIdioma.pedir(["sistema", "idioma"]); break;
        case "acerca": cAcerca.pedir(["sistema", "acerca"]); break;
        }
    }

    // ---- Datos de backend/sistema.py ----
    property var red: ({ redes: [] })
    property var salidas: []
    property var android: ({ apps: [] })
    property var idioma: ({ consola: Textos.idioma, android: null, idiomas: [] })
    property var acerca: ({})
    Consulta { id: cRed; onResultado: d => s.red = d }
    Consulta { id: cSalidas; onResultado: d => s.salidas = Array.isArray(d) ? d : [] }
    Consulta { id: cAndroid; onResultado: d => s.android = d }
    Consulta { id: cIdioma; onResultado: d => { s.idioma = d; s.sincronizarIdioma(); } }
    Consulta { id: cAcerca; onResultado: d => s.acerca = d }
    Timer {                                   // «Acerca de» se refresca solo mientras se ve
        interval: 3000; repeat: true
        running: s.activa && s.categoria === "acerca" && !Estado.oculta
        onTriggered: if (!cAcerca.running) cAcerca.pedir(["sistema", "acerca"])
    }

    // Acción de sistema.py; avisa si fue simulada o si falló.
    Component { id: compConsulta; Consulta {} }
    function sis(args, texto, alTerminar) {
        const c = compConsulta.createObject(s);
        c.resultado.connect(d => {
            if (d && d.ok === false) Estado.avisar(d.error || args.join(" "));
            else {
                if (d && d.simulado) Estado.avisar(Textos.t("simulado", (d.comandos || [args.join(" ")]).join(" · ")));
                else if (texto) Estado.avisar(texto);
                if (alTerminar) alTerminar(d || {});
            }
            c.destroy();
        });
        c.fallo.connect(err => { Estado.avisar(err); c.destroy(); });
        c.pedir(["sistema"].concat(args));
    }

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

    // ---- Idioma ----
    readonly property var idiomas: idioma.idiomas && idioma.idiomas.length ? idioma.idiomas
        : [{ id: "es", nombre: "Español", android: "es-AR" }, { id: "en", nombre: "English", android: "en-US" }]
    property int selAndroid: 0
    function sincronizarIdioma() {
        const loc = idioma.android || "";
        selAndroid = Math.max(0, idiomas.findIndex(i => loc && (i.android === loc || loc.startsWith(i.id))));
    }
    function nombreIdioma(id) { const i = idiomas.find(x => x.id === id); return i ? i.nombre : id; }

    // ---- Filas del panel ----
    // { clave, etiqueta, valor, cambiable, progreso, boton, encabezado, red, dato }
    function conPorcentaje(v, temp) {
        if (v === null || v === undefined) return Textos.t("noDisponible");
        return Textos.t("uso", v) + (temp ? " · " + temp + " °C" : "");
    }
    readonly property var filas: {
        const T = Textos.t;
        switch (categoria) {
        case "red": {
            const a = red.activa;
            const f = [
                { clave: "conexion", etiqueta: T("conexion"), valor: a ? (a.tipo === "cable" ? T("cable") : T("wifi")) + " · " + a.nombre : T("sinConexion"), destacado: !!a },
                { clave: "cable", etiqueta: T("cable"), valor: (red.cable || {}).conectado ? T("conectado") : T("desconectado") },
                { clave: "wifi", etiqueta: T("wifi"), valor: !red.wifi_disponible ? T("noDisponible") : red.wifi_habilitado ? T("activado") : T("desactivado"), cambiable: !!red.wifi_disponible }
            ];
            if (red.wifi_habilitado) {
                f.push({ clave: "buscar", etiqueta: T("buscarRedes"), boton: true });
                f.push({ clave: "titRedes", etiqueta: T("redesCercanas"), encabezado: true });
                (red.redes || []).forEach(r => f.push({
                    clave: "red", red: r, boton: true, icono: "network-wireless", etiqueta: r.ssid,
                    valor: [r.activa ? T("conectada") : r.conocida ? T("guardada") : "", r.segura ? "" : T("abierta"), r.senal + " %"].filter(x => x).join(" · ")
                }));
                if (!(red.redes || []).length) f.push({ clave: "ningunaRed", etiqueta: T("ningunaRed") });
            } else if (red.wifi_disponible) f.push({ clave: "wifiApagado", etiqueta: T("wifiApagado") });
            return f;
        }
        case "pantalla": return [
            { clave: "salida", etiqueta: T("salida"), valor: (pantalla.salida || Estado.pantalla) + " · TV" },
            { clave: "res", etiqueta: T("resolucion"), valor: resElegida.replace("x", " × "), cambiable: true, destacado: true },
            { clave: "hz", etiqueta: T("frecuencia"), valor: hzElegida + " Hz", cambiable: true },
            { clave: "aplicar", etiqueta: modoElegido === pantalla.modo ? T("modoActual") : T("aplicar", modoElegido), boton: true }
        ];
        case "sonido": {
            const f = [
                { clave: "volumen", etiqueta: T("volumen"), valor: Math.round((audio.volumen || 0) * 100) + " %", cambiable: true, progreso: audio.volumen || 0 },
                { clave: "silencio", etiqueta: T("silencio"), valor: audio.silencio ? T("activado") : T("desactivado"), boton: true },
                { clave: "titSalidas", etiqueta: T("salidasAudio"), encabezado: true }
            ];
            salidas.forEach(o => f.push({ clave: "salidaAudio", dato: o, boton: true, icono: "audio-volume-high",
                                          etiqueta: o.nombre, valor: o.predeterminada ? T("enUso") : "" }));
            return f;
        }
        case "mando": return [
            { clave: "estadoMando", etiqueta: T("estado"), valor: mandoConectado ? T("conectado") : T("desconectado"), destacado: mandoConectado },
            { clave: "nombreMando", etiqueta: T("mando"), valor: Estado.mandoNombre || "8BitDo Ultimate 2C" },
            { clave: "bateria", etiqueta: T("bateria"), valor: bateria === null || bateria === undefined ? T("noDisponible") : bateria + " %",
              progreso: bateria === null || bateria === undefined ? -1 : bateria / 100 },
            { clave: "home", etiqueta: T("botonHome"), valor: T("abreMenu") }
        ];
        case "android": {
            if (android.instalado === false) return [{ clave: "sesion", etiqueta: "Waydroid", valor: T("noInstalado") }];
            const enMarcha = android.sesion === "RUNNING";
            const f = [
                { clave: "sesion", etiqueta: T("sesion"), valor: android.sesion === undefined ? "…" : enMarcha ? T("enMarcha") : T("detenida"), destacado: enMarcha },
                { clave: enMarcha ? "detener" : "iniciar", etiqueta: enMarcha ? T("detener") : T("iniciar"), boton: true },
                { clave: "interfaz", etiqueta: T("interfazCompleta"), boton: true },
                { clave: "titApps", etiqueta: T("appsInstaladas", (android.apps || []).length), encabezado: true }
            ];
            (android.apps || []).forEach(a => f.push({ clave: "app", dato: a, boton: true, icono: "phone", etiqueta: a.nombre, valor: a.id }));
            if (!enMarcha) f.push({ clave: "sinApps", etiqueta: T("sinApps") });
            return f;
        }
        case "idioma": return [
            { clave: "idiomaConsola", etiqueta: T("idiomaConsola"), valor: nombreIdioma(Textos.idioma), cambiable: true, destacado: true },
            { clave: "idiomaAndroid", etiqueta: T("idiomaAndroid"), valor: (idiomas[selAndroid] || {}).nombre + " · " + (idiomas[selAndroid] || {}).android, cambiable: true },
            { clave: "aplicarAndroid", etiqueta: T("aplicarAndroid"), valor: T("seAplicaAlReiniciar"), boton: true }
        ];
        case "energia": return [
            { clave: "suspender", etiqueta: T("suspender"), boton: true, icono: "system-shutdown" },
            { clave: "reiniciar", etiqueta: T("reiniciar"), boton: true, icono: "system-shutdown" },
            { clave: "apagar", etiqueta: T("apagar"), boton: true, icono: "system-shutdown" },
            { clave: "escritorio", etiqueta: T("volverEscritorio"), boton: true, icono: "system-log-out" }
        ];
        case "acerca": {
            const c = acerca.cpu || {}, g = acerca.gpu, r = acerca.ram;
            return [
                { clave: "version", etiqueta: T("version"), valor: "gen-consola " + (acerca.version || "…"), destacado: true },
                { clave: "equipo", etiqueta: T("equipo"), valor: (acerca.equipo || "…") + " · " + T("nucleo").toLowerCase() + " " + (acerca.nucleo || "") },
                { clave: "cpu", etiqueta: T("cpu"), valor: (c.modelo ? c.modelo.replace(/ \d+-Core Processor/, "") + " · " : "") + conPorcentaje(c.uso, c.temperatura),
                  progreso: c.uso === null || c.uso === undefined ? -1 : c.uso / 100 },
                { clave: "gpu", etiqueta: T("gpu"), valor: g ? conPorcentaje(g.uso, g.temperatura) : T("noDisponible"), progreso: g ? g.uso / 100 : -1 },
                { clave: "ram", etiqueta: T("ram"), valor: r ? r.usada_gb + " / " + r.total_gb + " GB" : T("noDisponible"), progreso: r ? r.porcentaje / 100 : -1 }
            ];
        }
        }
        return [];
    }
    function enfocable(i) { return filas[i] && !filas[i].encabezado; }
    function primeraEnfocable() { const i = filas.findIndex(f => f.cambiable || f.boton); return i >= 0 ? i : Math.max(0, filas.findIndex(f => !f.encabezado)); }
    function mover(d) {
        let i = indiceFila + d;
        while (i >= 0 && i < filas.length && !enfocable(i)) i += d;
        if (i >= 0 && i < filas.length) indiceFila = i;
    }
    onFilasChanged: if (indiceFila >= filas.length) indiceFila = Math.max(0, filas.length - 1)

    function cambiar(clave, d) {
        switch (clave) {
        case "res": selRes = Math.max(0, Math.min(resoluciones.length - 1, selRes + d)); selHz = 0; break;
        case "hz": selHz = Math.max(0, Math.min(frecuenciasDe(resElegida).length - 1, selHz + d)); break;
        case "volumen": Estado.cambiarVolumen(0.05 * d); break;
        case "wifi": {
            const on = !red.wifi_habilitado;
            sis(["wifi", on ? "on" : "off"], "", () => cRed.pedir(["sistema", "red"]));
            break;
        }
        case "idiomaConsola": {
            const i = idiomas.findIndex(x => x.id === Textos.idioma);
            const nuevo = idiomas[(i + d + idiomas.length) % idiomas.length].id;
            // El archivo lo escribe el backend; en pruebas (simulado) se cambia solo en memoria para verlo.
            sis(["idioma-consola", nuevo], "", () => Textos.idioma = nuevo);
            break;
        }
        case "idiomaAndroid": selAndroid = (selAndroid + d + idiomas.length) % idiomas.length; break;
        }
    }

    // ---- Confirmación (Energía) ----
    property var confirmacion: null          // { texto, alConfirmar }
    property int indiceConfirmar: 1          // 0 = Sí, 1 = No (por defecto «No»)
    function confirmar(texto, alConfirmar) { confirmacion = { texto: texto, alConfirmar: alConfirmar }; indiceConfirmar = 1; }

    function elegir(fila) {
        const T = Textos.t;
        switch (fila.clave) {
        case "aplicar": if (modoElegido !== pantalla.modo) Estado.aplicarPantalla(modoElegido); break;
        case "silencio": Estado.alternarSilencio(); break;
        case "buscar": sis(["red-buscar"], "", () => cRed.pedir(["sistema", "red"])); break;
        case "red": {
            const r = fila.red;
            if (r.activa) { Estado.avisar(T("conectadoA", r.ssid)); break; }
            if (r.segura && !r.conocida) { redPendiente = r.ssid; teclado.abrir(T("contrasenaDe", r.ssid), "", true); break; }
            conectar(r.ssid, "");
            break;
        }
        case "salidaAudio":
            sis(["salida-audio", String(fila.dato.id)], "", () => { cSalidas.pedir(["sistema", "salidas-audio"]); Estado.actualizarSistema(); });
            break;
        case "iniciar": case "detener": case "interfaz":
            sis(["android-" + fila.clave], "", () => tAndroid.restart()); break;
        case "app": Estado.lanzar({ tipo: "app", origen: "android", id: fila.dato.id, nombre: fila.dato.nombre }); break;
        case "aplicarAndroid": sis(["idioma-android", idiomas[selAndroid].android], "", () => cIdioma.pedir(["sistema", "idioma"])); break;
        case "suspender": case "reiniciar": case "apagar": {
            const cual = fila.clave;
            confirmar(T("confirmar" + cual[0].toUpperCase() + cual.slice(1)), () => sis(["energia", cual]));
            break;
        }
        case "escritorio": confirmar(T("confirmarEscritorio"), () => Estado.salirDelModo()); break;
        }
    }
    Timer { id: tAndroid; interval: 2500; onTriggered: cAndroid.pedir(["sistema", "android"]) }

    property string redPendiente: ""
    function conectar(ssid, clave) {
        Estado.avisar(Textos.t("conectando", ssid));
        sis(clave ? ["red-conectar", ssid, clave] : ["red-conectar", ssid], Textos.t("conectadoA", ssid),
            () => cRed.pedir(["sistema", "red"]));
    }

    function manejar(acc) {
        if (teclado.abierto) return teclado.manejar(acc);
        if (confirmacion) {
            switch (acc) {
            case "izq": case "der": case "arriba": case "abajo": indiceConfirmar = 1 - indiceConfirmar; break;
            case "a": { const c = confirmacion; confirmacion = null; if (indiceConfirmar === 0) c.alConfirmar(); break; }
            case "b": confirmacion = null; break;
            }
            return true;
        }
        if (zona === "menu") {
            switch (acc) {
            case "arriba": indiceMenu = Math.max(0, indiceMenu - 1); return true;
            case "abajo": indiceMenu = Math.min(categorias.length - 1, indiceMenu + 1); return true;
            case "der": case "a": zona = "panel"; indiceFila = primeraEnfocable(); return true;
            }
            return false;
        }
        const f = filaActual;
        switch (acc) {
        case "arriba": mover(-1); return true;
        case "abajo": mover(1); return true;
        case "izq": if (f && f.cambiable) { cambiar(f.clave, -1); return true; } zona = "menu"; return true;
        case "der": if (f && f.cambiable) cambiar(f.clave, 1); return true;
        case "a": if (f && f.boton) elegir(f); else if (f && f.cambiable) cambiar(f.clave, 1); return true;
        case "x":
            if (f && f.red && f.red.conocida) {
                const ssid = f.red.ssid;
                confirmar(Textos.t("olvidar", ssid) + "?", () => sis(["red-olvidar", ssid], Textos.t("olvidada", ssid), () => cRed.pedir(["sistema", "red"])));
            }
            return true;
        case "b": zona = "menu"; return true;
        }
        return false;
    }

    TituloSeccion { x: Tema.margenContenido; y: 3 * Tema.u; titulo: Textos.t("sistema") }

    Tarjeta { anchors.fill: menuCategorias; anchors.margins: -Tema.u }

    Column {
        id: menuCategorias
        x: Tema.margenContenido; y: 9 * Tema.u
        width: 24 * Tema.u
        spacing: 0.6 * Tema.u
        Repeater {
            model: s.categorias
            Pildora {
                required property var modelData
                required property int index
                width: parent.width
                icono: modelData.icono
                texto: Textos.t(modelData.id)
                enfocado: s.activa && !Estado.enLateral && s.zona === "menu" && s.indiceMenu === index
                seleccionado: s.indiceMenu === index
                onActivado: { s.indiceMenu = index; s.zona = "panel"; s.indiceFila = s.primeraEnfocable(); }
            }
        }
    }

    Tarjeta {
        id: panelAjustes
        x: Tema.margenContenido + 26 * Tema.u; y: 8 * Tema.u
        width: parent.width - x - Tema.margenDerecho + Tema.u
        height: cabecera.height + ajustes.height + 2.6 * Tema.u

        EncabezadoTarjeta {
            id: cabecera
            anchors { top: parent.top; left: parent.left; margins: Tema.u }
            icono: s.categorias[s.indiceMenu].icono
            titulo: Textos.t(s.categoria)
        }

        ListView {
            id: ajustes
            anchors { top: cabecera.bottom; left: parent.left; right: parent.right; margins: 0.6 * Tema.u }
            height: Math.min(contentHeight, s.height - panelAjustes.y - cabecera.height - 9 * Tema.u)
            readonly property real margenFoco: Tema.grosorFoco + Tema.separacionFoco + 1
            clip: true
            interactive: true
            boundsBehavior: Flickable.StopAtBounds
            model: s.filas
            Connections { target: s; function onIndiceFilaChanged() { ajustes.positionViewAtIndex(s.indiceFila, ListView.Contain); } }

            delegate: Item {
                id: del
                required property var modelData
                required property int index
                readonly property bool foco: s.activa && !Estado.enLateral && s.zona === "panel" && s.indiceFila === index
                    && !teclado.abierto && !s.confirmacion
                width: ajustes.width - 2 * ajustes.margenFoco
                x: ajustes.margenFoco
                height: modelData.encabezado ? encabezado.implicitHeight + 0.6 * Tema.u
                      : (modelData.boton ? boton.implicitHeight : fila.implicitHeight) + 2 * ajustes.margenFoco
                z: foco ? 1 : 0
                Texto {
                    id: encabezado
                    visible: !!del.modelData.encabezado
                    anchors { left: parent.left; leftMargin: 0.6 * Tema.u; bottom: parent.bottom }
                    text: del.modelData.etiqueta
                    tam: 1.3
                    color: Tema.tenue
                    font.bold: true
                }
                FilaAjuste {
                    id: fila
                    visible: !del.modelData.boton && !del.modelData.encabezado
                    anchors { fill: parent; topMargin: ajustes.margenFoco; bottomMargin: ajustes.margenFoco }
                    etiqueta: del.modelData.etiqueta
                    valor: del.modelData.valor || ""
                    cambiable: !!del.modelData.cambiable
                    progreso: del.modelData.progreso === undefined ? -1 : del.modelData.progreso
                    valorDebajo: del.modelData.clave === "equipo"
                    destacado: !!del.modelData.destacado
                    enfocado: del.foco
                }
                Pildora {
                    id: boton
                    visible: !!del.modelData.boton
                    y: ajustes.margenFoco
                    width: parent.width
                    implicitHeight: (lineas > 1 ? 5 : 4.2) * Tema.u
                    lineas: del.modelData.clave === "salidaAudio" ? 2 : 1
                    conFondo: true
                    icono: del.modelData.icono || ({
                        aplicar: "video-display", silencio: "audio-volume-muted",
                        buscar: "network-wireless", aplicarAndroid: "preferences-desktop-locale",
                        iniciar: "media-playback-start", interfaz: "phone", detener: "window-close"
                    })[del.modelData.clave] || ""
                    texto: del.modelData.etiqueta
                    detalle: del.modelData.valor || ""
                    enfocado: del.foco
                    seleccionado: (del.modelData.clave === "aplicar" && s.modoElegido !== s.pantalla.modo)
                        || !!del.modelData.red?.activa || !!del.modelData.dato?.predeterminada
                    radio: height / 2
                    onActivado: { s.zona = "panel"; s.indiceFila = del.index; s.elegir(del.modelData); }
                }
            }
        }
    }

    // ---- Diálogo de confirmación ----
    Item {
        anchors.fill: parent
        z: 40
        visible: opacity > 0.01
        opacity: s.confirmacion ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Tema.animNormal } }
        Rectangle { anchors.fill: parent; color: Tema.veloFondo }
        Tarjeta {
            anchors.centerIn: parent
            width: 40 * Tema.u
            height: colConf.implicitHeight + 5 * Tema.u
            Column {
                id: colConf
                anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; margins: 2.5 * Tema.u }
                spacing: 2.2 * Tema.u
                Texto {
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WordWrap
                    text: s.confirmacion ? s.confirmacion.texto : ""
                    tam: 2; font.bold: true
                }
                Row {
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: 1.5 * Tema.u
                    Repeater {
                        model: [Textos.t("si"), Textos.t("no")]
                        Pildora {
                            required property string modelData
                            required property int index
                            width: 14 * Tema.u
                            texto: modelData
                            radio: height / 2
                            enfocado: !!s.confirmacion && s.indiceConfirmar === index
                            seleccionado: false
                            onActivado: { s.indiceConfirmar = index; s.manejar("a"); }
                        }
                    }
                }
            }
        }
    }

    TecladoPantalla {
        id: teclado
        anchors.fill: parent
        onAceptado: texto => { if (s.redPendiente) s.conectar(s.redPendiente, texto); s.redPendiente = ""; }
        onCancelado: s.redPendiente = ""
    }
}
