pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "componentes"

// Estado central de la interfaz: catálogos, navegación global (sección, barra lateral, menú Home),
// mando y acciones. Las secciones solo leen de acá y llaman a sus funciones.
//
// Todo lo que sale de la interfaz pasa por shell/puente.sh (ver docs/contratos.md):
//   datos   → backend/datos.py   (o shell/simulado/*.json mientras no exista)
//   accion  → backend/accion.py  (o respuesta simulada)
//   mando   → ayudante/mando.py  (o nada: se usa el teclado)
Singleton {
    id: e

    readonly property string home: Quickshell.env("HOME") || ""
    function expandir(p) { return (p || "").replace(/^~(?=\/|$)/, home); }

    // CONSOLA_PRUEBA=1: las acciones se piden con --simular y la interfaz no toma el teclado de forma exclusiva.
    readonly property bool prueba: (Quickshell.env("CONSOLA_PRUEBA") || "") === "1"

    // ---------- Preferencias (config/preferencias.json, o simulado) ----------
    property var preferencias: ({})
    readonly property string pantalla: Quickshell.env("CONSOLA_PANTALLA") || preferencias.salida_tv || "HDMI-A-1"
    readonly property string nombreUsuario: Quickshell.env("CONSOLA_USUARIO") || preferencias.nombre_usuario || "Tomi"
    readonly property string fondo: expandir(preferencias.fondo || "~/.config/background")
    // CONSOLA_CARPETAS="~/a:~/b" reemplaza las carpetas de las preferencias (útil para pruebas).
    readonly property var carpetas: ((Quickshell.env("CONSOLA_CARPETAS") || "").split(":").filter(x => x).length
            ? Quickshell.env("CONSOLA_CARPETAS").split(":").filter(x => x)
            : (preferencias.carpetas_video || ["~/Videos", "~/Descargas"])).map(c => {
        const ruta = typeof c === "string" ? c : c.ruta;
        return { ruta: expandir(ruta), nombre: (typeof c === "string" ? null : c.nombre) || ruta.replace(/\/$/, "").split("/").pop() };
    })
    FileView {
        path: Quickshell.shellPath("../config/preferencias.json")
        watchChanges: true
        onFileChanged: reload()
        onLoaded: { try { e.preferencias = JSON.parse(text()); } catch (err) { e.avisar("config/preferencias.json tiene un error"); } }
        onLoadFailed: simPref.reload()
    }
    FileView {
        id: simPref
        path: Quickshell.shellPath("simulado/preferencias.json")
        blockLoading: false
        onLoaded: { if (Object.keys(e.preferencias).length === 0) { try { e.preferencias = JSON.parse(text()); } catch (err) {} } }
    }

    // ---------- Secciones y navegación global ----------
    readonly property var secciones: [
        { id: "inicio", nombre: "Inicio", icono: "go-home" },
        { id: "juegos", nombre: "Juegos", icono: "input-gaming" },
        { id: "aplicaciones", nombre: "Aplicaciones", icono: "view-app-grid" },
        { id: "archivos", nombre: "Archivos", icono: "folder-videos" },
        { id: "sistema", nombre: "Sistema", icono: "emblem-system" }
    ]
    property string seccion: "inicio"

    // Pantalla actual para modo/combo.py (~/.cache/gen-consola/pantalla): Home + Start solo saca
    // del modo si dice "inicio". En CONSOLA_PRUEBA=1 no se escribe (no es la consola de verdad).
    readonly property string pantallaActual: menuHome ? "menu" : dialogo ? "dialogo"
            : oculta ? "juego" : seccion
    onPantallaActualChanged: escribirPantalla()
    function escribirPantalla() {
        if (prueba) return;
        Quickshell.execDetached(["sh", "-c", 'd="${GEN_CACHE:-${XDG_CACHE_HOME:-$HOME/.cache}/gen-consola}"; mkdir -p "$d" && printf "%s\\n" "$1" > "$d/pantalla"', "sh", pantallaActual]);
    }
    property bool enLateral: false
    readonly property int indiceSeccion: Math.max(0, secciones.findIndex(s => s.id === seccion))
    function irA(id) { seccion = id; enLateral = false; }
    function seccionRelativa(delta, circular) {
        const n = secciones.length;
        let i = indiceSeccion + delta;
        i = circular ? (i + n) % n : Math.max(0, Math.min(n - 1, i));
        seccion = secciones[i].id;
    }

    property bool menuHome: false            // menú del botón Home abierto
    property bool oculta: false              // la interfaz quedó detrás de un juego/app/video
    property var enCurso: null               // ítem abierto en primer plano (o null)
    property string carpetaPedida: ""        // carpeta a abrir en Archivos (desde un fijado/reciente)

    signal entradaInterfaz(string accion)    // para la ventana principal
    signal entradaMenu(string accion)        // para el menú Home

    property bool transicionActiva: false

    // Punto único de entrada de navegación: mando, teclado e IPC llegan acá.
    // Acciones: arriba abajo izq der a b x y lb rb home start select
    function entrada(accion) {
        if (transicionActiva) return;
        if (accion === "home") { menuHome = !menuHome; return; }
        // LT / RT: volumen, en cualquier pantalla de la consola (con un juego abierto los usa el juego).
        if ((accion === "lt" || accion === "rt") && (!oculta || menuHome)) {
            cambiarVolumen(accion === "lt" ? -0.05 : 0.05);
            return;
        }
        if (menuHome) { entradaMenu(accion); return; }
        if (dialogo) { manejarDialogo(accion); return; }
        if (oculta) return;                  // con algo abierto solo importa Home
        entradaInterfaz(accion);
    }
    function volverAlInicio() { menuHome = false; oculta = false; irA("inicio"); }

    // ---------- Diálogo modal (hoy: instalar un APK) ----------
    // fase: "confirmar" → "instalando" → "listo" | "error". Mientras está abierto se lleva la entrada.
    property var dialogo: null       // { tipo: "apk", ruta, nombre, fase, mensaje, paquete, nombreApp }
    property int dialogoBoton: 0     // botón enfocado (0 = principal)
    readonly property var botonesDialogo: !dialogo ? [] : ({
        confirmar: [["A", "Instalar"], ["B", "Cancelar"]],
        instalando: [],
        listo: dialogo.paquete ? [["A", "Abrir"], ["B", "Cerrar"]] : [["B", "Cerrar"]],
        error: [["B", "Cerrar"]]
    })[dialogo.fase] || []
    function abrirDialogo(d) { dialogoBoton = 0; dialogo = d; }
    function cerrarDialogo() { dialogo = null; }
    function faseDialogo(fase, extra) { dialogo = Object.assign({}, dialogo, { fase: fase }, extra || {}); dialogoBoton = 0; }
    function pedirInstalarApk(ruta, nombre) {
        abrirDialogo({ tipo: "apk", ruta: ruta, nombre: nombre, fase: "confirmar", mensaje: "", paquete: "" });
    }
    function manejarDialogo(acc) {
        if (!dialogo || dialogo.fase === "instalando") return;      // no se cancela a mitad
        const n = botonesDialogo.length;
        if (acc === "izq") { dialogoBoton = Math.max(0, dialogoBoton - 1); return; }
        if (acc === "der") { dialogoBoton = Math.min(n - 1, dialogoBoton + 1); return; }
        if (acc === "b") { cerrarDialogo(); return; }
        if (acc !== "a") return;
        const boton = (botonesDialogo[dialogoBoton] || [])[1];
        if (boton === "Instalar") instalarApk();
        else if (boton === "Abrir") {
            const app = { tipo: "app", origen: "android", id: dialogo.paquete, nombre: dialogo.nombreApp || dialogo.paquete };
            cerrarDialogo();
            lanzar(app);
        } else cerrarDialogo();
    }
    function instalarApk() {
        faseDialogo("instalando", { mensaje: "Si Android estaba apagado, puede tardar hasta un minuto." });
        accion(["instalar", "apk", dialogo.ruta], d => {
            if (d.simulado) { faseDialogo("listo", { mensaje: "Simulado: no se instaló nada (modo prueba).", paquete: "" }); return; }
            cApps.pedir(["datos", "apps"]);              // refrescar Aplicaciones
            if (!d.paquete) { faseDialogo("listo", { mensaje: "Ya estaba instalada: se actualizó.", paquete: "" }); return; }
            faseDialogo("listo", { paquete: d.paquete, nombreApp: d.nombre || d.paquete,
                                   mensaje: (d.nombre || d.paquete) + " ya está en Aplicaciones → Android." });
        }, err => {
            const textos = { "waydroid-no-instalado": "Waydroid no está instalado." };
            faseDialogo("error", { mensaje: textos[err] || err });
        });
    }

    // ---------- Avisos ----------
    property string aviso: ""
    property int avisoSerie: 0
    function avisar(texto) { aviso = texto; avisoSerie++; console.log("[aviso] " + texto); }

    // ---------- Catálogos ----------
    property var juegos: []
    property bool juegosCargando: true
    property string juegosError: ""
    property var programas: []               // apps de escritorio/web (lista curada del backend)
    property var appsAndroid: []
    property string avisoAndroid: ""         // p. ej. "waydroid-no-instalado"
    property var recientes: []
    property var fijadosCrudos: []
    // Los fijados del backend no traen imágenes: se completan con el catálogo (portada, héroe, logo).
    readonly property var fijados: fijadosCrudos.map(f => completar(f))
    function completar(x) {
        const fuente = x.tipo === "juego" ? juegos : x.tipo === "app" ? programas.concat(appsAndroid) : [];
        const c = fuente.find(y => y.id === x.id);
        return c ? Object.assign({}, x, { imagen: x.imagen || c.imagen, heroe: x.heroe || c.heroe, logo: x.logo || c.logo, subtitulo: c.subtitulo }) : x;
    }
    property var sistema: ({ pantalla: { salida: "", modo: "", modos: [] }, audio: { volumen: 0, silencio: false, salida: "" }, mando: { conectado: false, bateria: null } })

    readonly property var continuar: juegos.length > 0 ? juegos[0] : null

    function haceCuanto(seg) {
        if (!seg) return "";
        const d = Date.now() / 1000 - seg;
        if (d < 3600) return "hace un rato";
        if (d < 86400) return "hace " + Math.round(d / 3600) + " h";
        const dias = Math.round(d / 86400);
        return dias === 1 ? "ayer" : "hace " + dias + " días";
    }
    // Convierte cualquier elemento del backend (juego, app, archivo, reciente, fijado) al formato de la interfaz:
    // { tipo: juego|app|archivo|seccion, id, origen, nombre, subtitulo, imagen, heroe, logo, icono, ruta }
    function normalizar(x) {
        if (!x || x.aviso) return null;
        const tipo = x.tipo || (x.ruta && !x.origen ? "archivo" : x.origen === "steam" ? "juego" : "app");
        if (tipo === "juego" || tipo === "steam") {
            const partes = ["Steam"];
            if (x.ultima_vez) partes.push(haceCuanto(x.ultima_vez));
            if (x.horas) partes.push(Math.round(x.horas) + " h jugadas");
            return { tipo: "juego", id: String(x.id), origen: x.origen || "steam", nombre: x.nombre, subtitulo: partes.join(" · "),
                     imagen: x.portada || "", heroe: x.heroe || "", logo: "", icono: "input-gaming" };
        }
        if (tipo === "archivo" || tipo === "video" || tipo === "carpeta") {
            const ruta = expandir(x.ruta);
            const carpeta = tipo === "carpeta" || !/\.[A-Za-z0-9]{2,5}$/.test(ruta);
            return { tipo: "archivo", id: ruta, ruta: ruta, carpeta: carpeta, nombre: x.nombre || ruta.split("/").pop(),
                     subtitulo: "Archivos", imagen: "", heroe: "", logo: "", icono: carpeta ? "folder-videos" : "video-x-generic" };
        }
        if (tipo === "seccion") {
            const s = secciones.find(z => z.id === x.id) || {};
            return { tipo: "seccion", id: x.id, nombre: x.nombre || s.nombre, subtitulo: "", imagen: "", heroe: "", logo: "", icono: s.icono || "go-home" };
        }
        const origenes = { android: "Android", web: "Web", desktop: "Aplicación" };
        return { tipo: "app", id: String(x.id), origen: x.origen || "desktop", nombre: x.nombre, subtitulo: origenes[x.origen] || "Aplicación",
                 imagen: "", heroe: "", logo: x.icono || "", icono: x.origen === "android" ? "phone" : "media-playback-start" };
    }
    function normalizarLista(l) { return (Array.isArray(l) ? l : []).map(normalizar).filter(x => x); }

    // ---------- Datos (contrato 2) ----------
    function recargar() {
        cJuegos.pedir(["datos", "juegos"]);
        cApps.pedir(["datos", "apps"]);
        cRecientes.pedir(["datos", "recientes"]);
        cFijados.pedir(["datos", "fijados"]);
        actualizarSistema();
    }
    function actualizarSistema() { cSistema.pedir(["datos", "sistema"]); }
    Component.onCompleted: { recargar(); escribirPantalla(); }

    Consulta {
        id: cJuegos
        onResultado: d => { e.juegos = e.normalizarLista(d); e.juegosCargando = false; }
        onFallo: err => { e.juegosError = err; e.juegosCargando = false; }
    }
    Consulta {
        id: cApps
        onResultado: d => {
            const lista = Array.isArray(d) ? d : [];
            const aviso = lista.find(x => x && x.aviso);
            e.avisoAndroid = aviso ? aviso.aviso : "";
            const apps = e.normalizarLista(lista);
            e.programas = apps.filter(a => a.origen !== "android");
            e.appsAndroid = apps.filter(a => a.origen === "android");
        }
    }
    Consulta { id: cRecientes; onResultado: d => e.recientes = e.normalizarLista(d).map(r => e.completar(r)) }
    Consulta { id: cFijados; onResultado: d => e.fijadosCrudos = e.normalizarLista(Array.isArray(d) ? d : (d.fijados || [])) }
    Consulta { id: cSistema; onResultado: d => e.sistema = d }

    readonly property string mensajeAndroid: avisoAndroid === "waydroid-no-instalado"
        ? "Waydroid no está instalado. Cuando lo instales («sudo dnf install waydroid» y «sudo waydroid init») las apps de Android aparecen acá."
        : avisoAndroid === "waydroid-detenido" ? "Android (Waydroid) está apagado. Se enciende solo al instalar un APK o con «waydroid session start»."
        : avisoAndroid ? "Android: " + avisoAndroid
        : "No hay apps de Android instaladas. Descargá un .apk y abrilo desde Archivos para instalarlo."

    // ---------- Acciones (contrato 3) ----------
    Component { id: compAccion; Consulta {} }
    function accion(args, alTerminar, alFallar) {
        const c = compAccion.createObject(e);
        const fallar = err => { if (alFallar) alFallar(err); else e.avisar(err); };
        c.resultado.connect(d => {
            if (d && d.ok === false) fallar(d.error || "No se pudo: " + args.join(" "));
            else if (alTerminar) alTerminar(d || {});
            c.destroy();
        });
        c.fallo.connect(err => { fallar(err); c.destroy(); });
        c.pedir(["accion"].concat(args));
    }

    function lanzar(item) {
        if (!item) return;
        let args;
        switch (item.tipo) {
        case "seccion": irA(item.id); return;
        case "juego": args = ["abrir", "juego", item.id]; break;
        case "app": args = ["abrir", "app", item.origen, item.id]; break;
        case "archivo":
            if (item.carpeta) { carpetaPedida = item.ruta; irA("archivos"); return; }
            args = ["abrir", "archivo", item.ruta]; break;
        default: return;
        }
        accion(args, d => {
            if (d.simulado) { avisar("Simulado: " + args.join(" ")); return; }
            tvConVentana = ventanasTv > 0;
            enCurso = item;
            oculta = true;
        });
    }
    function cerrarEnCurso() {
        menuHome = false;
        if (!enCurso) { avisar("No hay nada abierto"); return; }
        accion(["cerrar"], () => { enCurso = null; tvConVentana = false; oculta = false; });
    }
    signal volumenCambiado()                 // lo muestra componentes/IndicadorVolumen.qml
    function cambiarVolumen(delta) {
        const a = sistema.audio || {};
        const v = Math.max(0, Math.min(1, (a.volumen || 0) + delta));
        sistema = Object.assign({}, sistema, { audio: Object.assign({}, a, { volumen: v }) });
        accion(["volumen", (delta >= 0 ? "+" : "-") + Math.abs(delta).toFixed(2)]);
        volumenCambiado();
    }
    function alternarSilencio() {
        const a = sistema.audio || {};
        sistema = Object.assign({}, sistema, { audio: Object.assign({}, a, { silencio: !a.silencio }) });
        accion(["silencio"]);
        volumenCambiado();
    }
    function aplicarPantalla(modo) {
        accion(["pantalla", modo], d => avisar((d.simulado ? "Simulado: " : "Aplicado: ") + modo));
    }
    // Salir del modo: lo hace modo/modo.sh off (contrato 4), que también cierra esta interfaz.
    function salirDelModo() {
        menuHome = false;
        const cmd = [Quickshell.shellPath("../modo/modo.sh"), "off"];
        if (prueba) { avisar("Prueba: modo.sh off --simular"); cmd.push("--simular"); }
        Quickshell.execDetached(cmd);
    }

    // ---------- Mando (contrato 1) ----------
    property bool mandoConectado: false
    property var mandoBateria: null
    property string mandoNombre: ""
    readonly property var botones: ({
        up: "arriba", down: "abajo", left: "izq", right: "der",
        a: "a", b: "b", x: "x", y: "y", lb: "lb", rb: "rb", lt: "lt", rt: "rt", start: "start", select: "select", home: "home"
    })
    // Home del mando abre el menú al SOLTARLO, y solo si no se apretó otro botón mientras tanto:
    // Home + Start mantenidos es la combinación de modo/combo.py (entrar/salir del modo).
    property bool homeApretado: false
    property bool homeConOtro: false
    function eventoMando(ev) {
        if (ev.btn === "home" && (ev.ev === "press" || ev.ev === "release")) {
            if (ev.ev === "press") { homeApretado = true; homeConOtro = false; }
            else { if (homeApretado && !homeConOtro) entrada("home"); homeApretado = false; }
            return;
        }
        if (ev.ev === "press" && homeApretado) { homeConOtro = true; return; }
        if (ev.ev === "press" || (ev.ev === "repeat" && ["up", "down", "left", "right"].indexOf(ev.btn) >= 0)) {
            const acc = botones[ev.btn];
            if (acc) entrada(acc);
        } else if (ev.ev === "connected") {
            mandoConectado = true; mandoNombre = ev.nombre || "Mando"; mandoBateria = ev.bateria === undefined ? null : ev.bateria;
        } else if (ev.ev === "disconnected") {
            mandoConectado = false; homeApretado = false;
        }
    }
    Process {
        id: mando
        running: true
        command: [Quickshell.shellPath("puente.sh"), "mando"]
        stdout: SplitParser {
            onRead: linea => { try { e.eventoMando(JSON.parse(linea)); } catch (err) {} }
        }
        onExited: reinicioMando.start()
    }
    Timer { id: reinicioMando; interval: 3000; onTriggered: mando.running = true }

    // ---------- Ventanas de la TV y mando como puntero (ayudante/puntero.py) ----------
    // El ayudante informa cuántas ventanas hay en el escritorio de la TV y si el mando está
    // manejando una ventana ajena (lanzador, «Iniciando…» de Steam…): ver componentes/PunteroMando.qml.
    property var puntero: ({ activo: false, modo: "teclas", x: 0.5, y: 0.5, titulo: "", compatible: true })
    property int ventanasTv: 0
    property bool tvConVentana: false        // ya apareció algo en la TV desde que se lanzó
    function eventoPuntero(ev) {
        if (ev.ev === "puntero") { puntero = ev; return; }
        if (ev.ev !== "tv") return;
        ventanasTv = ev.ventanas;
        if (ev.ventanas > 0) {
            // Apareció algo en la TV (lo lanzado, un diálogo de Steam o un juego abierto desde otro
            // lado): la consola se corre y queda «en curso» para el menú Home (Cerrar).
            volverTv.stop();
            tvConVentana = true;
            if (!enCurso) enCurso = { tipo: "ventana", nombre: ev.titulo || "Ventana" };
            if (!oculta && !menuHome && !dialogo) oculta = true;
        } else if (tvConVentana && (enCurso || oculta)) {
            volverTv.restart();
        }
    }
    // Se cerró todo lo de la TV (con el menú, desde el juego o a mano desde el escritorio):
    // volver a Inicio con el foco del mando. Espera un poco: entre el lanzador y el juego,
    // o entre «Iniciando…» y la ventana del juego, la TV queda vacía unos segundos.
    Timer {
        id: volverTv
        interval: 5000
        onTriggered: {
            if (e.ventanasTv > 0) return;
            e.enCurso = null; e.tvConVentana = false;
            if (e.oculta) e.volverAlInicio();
        }
    }
    // Lanzado pero nunca apareció nada en la TV (falló, o Steam no abrió el juego): volver igual.
    Timer {
        id: sinVentana
        interval: 120000
        onTriggered: { if (e.enCurso && !e.tvConVentana && e.ventanasTv === 0) { e.enCurso = null; e.volverAlInicio(); } }
    }
    onEnCursoChanged: { if (enCurso && !tvConVentana) sinVentana.restart(); }
    Process {
        id: procPuntero
        running: true
        command: [Quickshell.shellPath("puente.sh"), "puntero"]
        stdout: SplitParser {
            onRead: linea => { try { e.eventoPuntero(JSON.parse(linea)); } catch (err) {} }
        }
        onExited: reinicioPuntero.start()
    }
    Timer { id: reinicioPuntero; interval: 3000; onTriggered: procPuntero.running = true }
}
