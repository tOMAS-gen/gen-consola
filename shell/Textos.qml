pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Textos de la interfaz en un solo lugar, para traducir. Uso:  Textos.t("red")  o  Textos.t("conectadoA", nombre)
// El idioma sale de config/idioma.json («consola»), que escribe backend/sistema.py idioma-consola.
// Para agregar un idioma: una entrada más en «tabla» (las claves que falten caen en español).
Singleton {
    id: tx
    property string idioma: "es"

    FileView {
        path: Quickshell.shellPath("../config/idioma.json")
        watchChanges: true
        printErrors: false                    // sin config/idioma.json: español
        onFileChanged: reload()
        onLoaded: { try { tx.idioma = JSON.parse(text()).consola || "es"; } catch (err) {} }
    }

    function t(clave, a, b) {
        const s = (tabla[idioma] || {})[clave] ?? tabla.es[clave] ?? clave;
        return s.replace("%1", a === undefined ? "" : a).replace("%2", b === undefined ? "" : b);
    }

    readonly property var tabla: ({
        es: {
            sistema: "Sistema",
            // categorías
            red: "Red", pantalla: "Pantalla", sonido: "Sonido", mando: "Mando", android: "Android",
            idioma: "Idioma", energia: "Energía", acerca: "Acerca de",
            // pistas
            cambiar: "Cambiar", elegir: "Elegir", atras: "Atrás", entrar: "Entrar", menu: "Menú",
            escribir: "Escribir", borrar: "Borrar", mayusculas: "Mayús.", listo: "Listo", cancelar: "Cancelar",
            // red
            conexion: "Conexión", cable: "Cable", wifi: "Wi-Fi", activado: "Activado", desactivado: "Desactivado",
            sinConexion: "Sin conexión", noDisponible: "No disponible", redesCercanas: "Redes cercanas",
            buscarRedes: "Buscar redes", ningunaRed: "No se encontraron redes", conectada: "Conectada",
            guardada: "Guardada", abierta: "Abierta", olvidar: "Olvidar «%1»", conectarA: "Conectar a «%1»",
            contrasenaDe: "Contraseña de «%1»", conectando: "Conectando a «%1»…", conectadoA: "Conectado a %1",
            olvidada: "Red «%1» olvidada", wifiApagado: "El Wi-Fi está apagado",
            // pantalla
            salida: "Salida", resolucion: "Resolución", frecuencia: "Frecuencia", modoActual: "Modo actual",
            aplicar: "Aplicar %1",
            // sonido
            volumen: "Volumen", silencio: "Silencio", salidasAudio: "Salidas de audio", enUso: "En uso",
            usarSalida: "Usar esta salida",
            // mando
            estado: "Estado", conectado: "Conectado", desconectado: "Desconectado", bateria: "Batería",
            botonHome: "Botón Home", abreMenu: "Abre el menú de la consola",
            // android
            sesion: "Sesión", enMarcha: "En marcha", detenida: "Detenida", noInstalado: "No instalado",
            iniciar: "Iniciar Android", detener: "Detener Android", interfazCompleta: "Abrir la interfaz completa",
            appsInstaladas: "Apps instaladas (%1)", sinApps: "Iniciá Android para ver las apps",
            // idioma
            idiomaConsola: "Idioma de la consola", idiomaAndroid: "Idioma de Android",
            aplicarAndroid: "Aplicar a Android", seAplicaAlReiniciar: "se aplica al reiniciar Android",
            // energía
            suspender: "Suspender", reiniciar: "Reiniciar", apagar: "Apagar", volverEscritorio: "Volver al escritorio",
            confirmarSuspender: "¿Suspender el equipo?", confirmarReiniciar: "¿Reiniciar el equipo?",
            confirmarApagar: "¿Apagar el equipo?", confirmarEscritorio: "¿Salir del modo entretenimiento?",
            si: "Sí", no: "No",
            // acerca de
            version: "Versión", equipo: "Equipo", cpu: "Procesador", gpu: "Gráficos", ram: "Memoria",
            temperatura: "Temperatura", nucleo: "Núcleo", uso: "%1 % de uso",
            simulado: "Simulado: %1"
        },
        en: {
            sistema: "System",
            red: "Network", pantalla: "Display", sonido: "Sound", mando: "Controller", android: "Android",
            idioma: "Language", energia: "Power", acerca: "About",
            cambiar: "Change", elegir: "Select", atras: "Back", entrar: "Enter", menu: "Menu",
            escribir: "Type", borrar: "Delete", mayusculas: "Shift", listo: "Done", cancelar: "Cancel",
            conexion: "Connection", cable: "Ethernet", wifi: "Wi-Fi", activado: "On", desactivado: "Off",
            sinConexion: "Offline", noDisponible: "Not available", redesCercanas: "Nearby networks",
            buscarRedes: "Scan for networks", ningunaRed: "No networks found", conectada: "Connected",
            guardada: "Saved", abierta: "Open", olvidar: "Forget “%1”", conectarA: "Connect to “%1”",
            contrasenaDe: "Password for “%1”", conectando: "Connecting to “%1”…", conectadoA: "Connected to %1",
            olvidada: "Forgot “%1”", wifiApagado: "Wi-Fi is off",
            salida: "Output", resolucion: "Resolution", frecuencia: "Refresh rate", modoActual: "Current mode",
            aplicar: "Apply %1",
            volumen: "Volume", silencio: "Mute", salidasAudio: "Audio outputs", enUso: "In use",
            usarSalida: "Use this output",
            estado: "Status", conectado: "Connected", desconectado: "Disconnected", bateria: "Battery",
            botonHome: "Home button", abreMenu: "Opens the console menu",
            sesion: "Session", enMarcha: "Running", detenida: "Stopped", noInstalado: "Not installed",
            iniciar: "Start Android", detener: "Stop Android", interfazCompleta: "Open full interface",
            appsInstaladas: "Installed apps (%1)", sinApps: "Start Android to see the apps",
            idiomaConsola: "Console language", idiomaAndroid: "Android language",
            aplicarAndroid: "Apply to Android", seAplicaAlReiniciar: "applies after restarting Android",
            suspender: "Sleep", reiniciar: "Restart", apagar: "Power off", volverEscritorio: "Back to desktop",
            confirmarSuspender: "Put the computer to sleep?", confirmarReiniciar: "Restart the computer?",
            confirmarApagar: "Power off the computer?", confirmarEscritorio: "Leave entertainment mode?",
            si: "Yes", no: "No",
            version: "Version", equipo: "Computer", cpu: "Processor", gpu: "Graphics", ram: "Memory",
            temperatura: "Temperature", nucleo: "Kernel", uso: "%1 % in use",
            simulado: "Simulated: %1"
        }
    })
}
