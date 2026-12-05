import QtQuick
import Quickshell
import Quickshell.Io

// Ejecuta «puente.sh <args…>» y entrega el JSON de la respuesta en la señal «resultado».
//   Consulta { id: c; onResultado: d => … }   c.pedir(["datos", "juegos"])
Process {
    id: c
    signal resultado(var datos)
    signal fallo(string error)
    function pedir(args) {
        command = [Quickshell.shellPath("puente.sh")].concat(args);
        running = true;
    }
    stdout: StdioCollector {
        onStreamFinished: {
            let d = null;
            try { d = JSON.parse(text); } catch (err) { c.fallo("respuesta inválida: " + text.slice(0, 120)); return; }
            if (d && d.error) c.fallo(d.error); else c.resultado(d);
        }
    }
}
