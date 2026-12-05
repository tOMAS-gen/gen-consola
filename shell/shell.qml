import QtQuick
import Quickshell
import Quickshell.Io
import "componentes"

// gen-consola · Modo Entretenimiento (interfaz). Se ejecuta aparte de la barra:
//   qs -p <repo>/shell
// Variables útiles: CONSOLA_PANTALLA=DP-1 (otra salida), CONSOLA_PRUEBA=1 (acciones simuladas y
// sin tomar el teclado), CONSOLA_SIMULADO=1 (usar shell/simulado/*.json aunque exista el backend).
ShellRoot {
    Ventana { id: ventana }
    MenuHome {}
    IndicadorVolumen {}
    PunteroMando {}

    Binding {
        target: Estado
        property: "transicionActiva"
        value: ventana.transicion.activa
    }

    IpcHandler {
        target: "transicion"
        function entrar(): void { ventana.transicion.entrar(); }
        function salir(): string {
            Estado.menuHome = false;
            ventana.transicion.salir();
            return "saliendo";
        }
        function fase(): string { return ventana.transicion.fase; }
    }

    Connections {
        target: Quickshell
        function onReloadCompleted() { Quickshell.inhibitReloadPopup(); }
        function onReloadFailed() { Quickshell.inhibitReloadPopup(); }
    }

    // Control externo:  qs -p <repo>/shell ipc call consola entrada abajo
    IpcHandler {
        target: "consola"
        function entrada(accion: string): void { Estado.entrada(accion); }
        function home(): void { Estado.entrada("home"); }
        function seccion(id: string): void { Estado.menuHome = false; Estado.oculta = false; Estado.irA(id); }
        function mostrar(): void { Estado.oculta = false; }
        function recargar(): void { Estado.recargar(); }
    }
}
