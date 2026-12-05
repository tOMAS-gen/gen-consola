# shell/ · interfaz del Modo Entretenimiento

Interfaz tipo consola en Quickshell/QML, estilo **B · Forja** de `docs/bocetos.html`. Corre aparte de la
barra (`~/.config/quickshell` no se toca) y se maneja con el mando o con el teclado.

```sh
qs -p shell                         # normal: pantalla completa en HDMI-A-1
CONSOLA_PRUEBA=1 qs -p shell        # prueba: acciones con --simular y sin tomar el teclado
CONSOLA_PANTALLA=DP-1 qs -p shell   # en otra salida (para probar en el monitor)
CONSOLA_SIMULADO=1 qs -p shell      # usar shell/simulado/*.json aunque exista el backend
```

Control externo (sirve para atajos de Hyprland o para probar sin mando):

```sh
qs -p shell ipc call consola entrada abajo     # arriba abajo izq der a b x y lb rb start select home
qs -p shell ipc call consola home              # abre/cierra el menú Home
qs -p shell ipc call consola seccion juegos    # inicio juegos aplicaciones archivos sistema
qs -p shell ipc call consola mostrar           # volver a mostrar la interfaz si quedó oculta
qs -p shell ipc call consola recargar          # volver a pedir los datos al backend
```

## Controles

| Mando | Teclado | Qué hace |
|---|---|---|
| Cruceta / stick izq. | Flechas | Mover el foco (en el borde izquierdo entra a la barra lateral) |
| A | Enter / Espacio | Abrir / elegir |
| B | Esc / Retroceso | Atrás (en Archivos sube de carpeta) |
| LB / RB | Q / E, RePág / AvPág | Sección anterior / siguiente |
| Y | Y | Opciones (pendiente) |
| Home | F1 / Inicio | Abre o cierra el menú Home, **también con un juego abierto** |
| Start | Menú | Abre el menú Home |
| Select | F2 | Abre o cierra el panel de fecha y reproductor |

El teclado solo funciona cuando la ventana tiene el foco (en modo normal lo toma en exclusiva; en
`CONSOLA_PRUEBA=1` no, para no quitarle el teclado al escritorio).

El panel de fecha también se abre con un clic en la hora de arriba. LB/RB cambia el mes y la cruceta selecciona los controles del reproductor MPRIS. El panel muestra los últimos avisos de la consola durante la sesión.

## Estructura

```
shell/
  shell.qml          ShellRoot: ventana principal + menú Home + IPC «consola»
  Tema.qml           ★ singleton con TODA la paleta, tipografía, medidas y duraciones
  Estado.qml         singleton: datos, navegación global, mando y acciones
  Ventana.qml        ventana a pantalla completa: fondo, barra lateral, secciones, pistas
  MenuHome.qml       menú del botón Home (ventana aparte en capa Overlay, encima de juegos)
  puente.sh          ★ único punto de acceso a backend/ y ayudante/ (ver abajo)
  componentes/       piezas reutilizables
    Mosaico.qml        mosaico con imagen/degradado, etiqueta, foco (crece + contorno)
    MarcoFoco.qml      contorno ámbar + brillo del elemento enfocado (lo usan todos)
    FilaMosaicos.qml   fila horizontal que se desplaza al enfocado
    Pildora.qml        opción de menú (Sistema, Archivos, menú Home)
    FilaAjuste.qml     «Etiqueta …… ‹ valor ›» con barra opcional (volumen)
    BarraLateral.qml   iconos de sección + mando + reloj
    PistasBotones.qml  «Ⓐ Abrir  Ⓑ Atrás  ⌂ Menú»
    MensajeVacio.qml   tarjeta de estado vacío / dependencia faltante
    TituloSeccion.qml, Texto.qml, Icono.qml, Reloj.qml, Aviso.qml (toast), Consulta.qml (Process→JSON)
  secciones/         Inicio (Forja), Juegos, Aplicaciones, Archivos, Sistema
  iconos/            íconos simbólicos de Adwaita en blanco (se tiñen con Icono.color)
  simulado/          datos de ejemplo con el formato de docs/contratos.md
```

### Para cambiar el estilo (Codex)
- Colores, radios, tamaños de texto, separaciones y animaciones: **solo `Tema.qml`**.
- `Tema.u` = 1 % del ancho de la ventana (equivale a `1cqw` del boceto). Todas las medidas están en `u`,
  así que la interfaz escala igual en 1920, 2560 o 4K. Ej.: `width: 7 * Tema.u` es `7cqw` del boceto.
- El aspecto del foco está en un solo lugar: `componentes/MarcoFoco.qml` (+ `Tema.escalaFoco`).
- Cada sección expone `pistas` (botones de abajo) y `manejar(accion) → bool`; si devuelve `false`,
  la ventana decide (izquierda → barra lateral, B → Inicio).

## Cómo se conecta con el resto (docs/contratos.md)

Todo pasa por `shell/puente.sh`; la interfaz no llama a nada más:

| Interfaz | Puente | Real | Si no existe |
|---|---|---|---|
| Datos (`Consulta`) | `puente.sh datos <cmd>` | `backend/datos.py` | `shell/simulado/<cmd>.json` |
| Acciones (`Estado.accion`) | `puente.sh accion …` | `backend/accion.py` (+`--simular` con `CONSOLA_PRUEBA=1`) | `{"ok":true,"simulado":true}` |
| Mando (Process en `Estado`) | `puente.sh mando` | `ayudante/mando.py` (líneas JSON, contrato 1) | nada: queda el teclado |
| Salir del modo | — | `modo/modo.sh off` | — |

- La interfaz lanza su propia instancia del ayudante del mando y la reinicia si se cae. El puente la
  cierra si Quickshell muere (no quedan procesos huérfanos).
- Preferencias: lee `config/preferencias.json` (`salida_tv`, `carpetas_video`, y opcionales `fondo`,
  `nombre_usuario`); si no está, `shell/simulado/preferencias.json`.
- Al lanzar algo de verdad, la interfaz se oculta; Home muestra el menú encima del juego y
  «Volver al inicio» la vuelve a mostrar. «Cerrar juego» pide `accion cerrar`.

## Pantallas

Capturas en `docs/capturas/` (tomadas con `grim -o HDMI-A-1 -s 0.5`, backend real, `CONSOLA_PRUEBA=1`).

- **Inicio**: grande = último juego («Continuar», imagen héroe de Steam); 6 chicos = recientes
  (completados con juegos/programas) + «Mis juegos» + «Sistema»; fila «Fijados» (`datos fijados`,
  completados con las portadas del catálogo). Un fijado de carpeta abre Archivos en esa carpeta.
- **Juegos**: grilla de portadas 600×900, 7 columnas, se desplaza sola; detalle del enfocado arriba.
- **Aplicaciones**: fila «Programas» (escritorio/web) y fila «Android»; sin Waydroid muestra el aviso.
- **Archivos**: carpetas de video a la izquierda, contenido a la derecha; A abre videos (mpv vía backend).
- **Sistema**: Pantalla (resolución/frecuencia, solo se aplica con «Aplicar»), Sonido (volumen ‹›,
  silencio), Mando, Android, Volver al escritorio.
- **Menú Home**: en curso, volumen, volver al inicio, cerrar juego, sistema, salir del modo.

## Pendiente
- «Opciones» (Y): fijar/desfijar, ocultar juego — hoy solo muestra un aviso.
- Red y Energía del boceto de Sistema (no están en el contrato `datos sistema`).
- Escala de la interfaz y HDR en Sistema.
- Imágenes de apps web/Android: hoy usan degradado + ícono (o el ícono del backend si viene).
- Sonido de navegación y vibración del mando.
- Probar con el mando real cuando `ayudante/mando.py` esté en main (hoy se probó por IPC).
