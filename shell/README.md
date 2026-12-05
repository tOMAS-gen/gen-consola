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

| Mando | Teclado | En toda la consola |
|---|---|---|
| Cruceta / stick izq. | Flechas | Mover el foco (en el borde izquierdo entra a la barra lateral) |
| A | Enter / Espacio | Abrir / elegir |
| B | Esc / Retroceso | Atrás (en Archivos sube de carpeta; en una sección vuelve a Inicio) |
| LB / RB | Q / E, RePág / AvPág | Sección anterior / siguiente (da la vuelta) |
| LT / RT | — | Bajar / subir el volumen **de la consola** 5 % (indicador arriba, `componentes/IndicadorVolumen.qml`). Con un juego abierto no hacen nada: los usa el juego |
| Home | F1 / Inicio | Abre o cierra el menú Home (al **soltar** Home, si no se apretó otro botón), **también con un juego abierto** |
| Start | Menú | Abre el menú Home (dentro del menú, lo cierra) |
| Home + Start (1 s) | Super + F12 | Prender el modo desde el escritorio; apagarlo solo desde Inicio (`modo/combo.py`, lee `~/.cache/gen-consola/pantalla`) |

Botones que dependen de la pantalla:

| Pantalla | X | Y |
|---|---|---|
| Inicio, Juegos | — | Opciones del enfocado (por ahora solo avisa «pendiente») |
| Sistema → Red | Olvidar la red guardada enfocada | — |
| Teclado en pantalla | Borrar | Mayúsculas (Start = listo, B = cancelar) |
| Menú Home | — (◀▶ en Volumen cambia el volumen, A lo silencia) | — |

Select, R3, L3 y los traseros no tienen acción.

La interfaz escribe su pantalla actual en `~/.cache/gen-consola/pantalla` (`inicio`, `juegos`, …, `menu`,
`dialogo` o `juego` si hay algo abierto); no lo hace con `CONSOLA_PRUEBA=1`.

El teclado solo funciona cuando la ventana tiene el foco (en modo normal lo toma en exclusiva; en
`CONSOLA_PRUEBA=1` no, para no quitarle el teclado al escritorio).

## Estructura

```
shell/
  shell.qml          ShellRoot: ventana principal + menú Home + IPC «consola»
  Tema.qml           ★ singleton con TODA la paleta, tipografía, medidas y duraciones
  Textos.qml         ★ textos traducibles (es/en) — Textos.t("clave"); idioma en config/idioma.json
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
    TecladoPantalla.qml teclado en pantalla para el mando (A escribe, X borra, Y mayús., Start listo, B cancela)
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
| Sistema (red, idioma, Android, energía…) | `puente.sh sistema <cmd>` | `backend/sistema.py` (+`--simular` con `CONSOLA_PRUEBA=1`) | `shell/simulado/sistema-<cmd>.json` |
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

Las capturas de `docs/capturas/` están a 2560 × 1440. Se tomaron con `CONSOLA_PRUEBA=1`
en el monitor secundario. Las vistas de red, teclado, idioma, energía, Android (21) y Acerca de
usan datos de ejemplo. El flujo de APK usa un archivo de prueba y simula la instalación.

- **Inicio**: grande = último juego («Continuar», imagen héroe de Steam); 6 chicos = recientes
  (completados con juegos/programas) + «Mis juegos» + «Sistema»; fila «Fijados» (`datos fijados`,
  completados con las portadas del catálogo). Un fijado de carpeta abre Archivos en esa carpeta.
- **Juegos**: grilla de portadas 600×900, 7 columnas, se desplaza sola; detalle del enfocado arriba.
- **Aplicaciones**: fila «Programas» (escritorio/web) y fila «Android»; sin Waydroid muestra el aviso.
- **Archivos**: carpetas de video a la izquierda, contenido a la derecha; A abre videos (mpv vía backend)
  o, sobre un `.apk`, abre el diálogo «¿Instalar…?» (`componentes/Dialogo.qml`): A Instalar / B Cancelar →
  progreso → «Instalada» (A la abre) o el error. Al terminar se refresca Aplicaciones.
  `CONSOLA_CARPETAS="~/a:~/b"` reemplaza las carpetas para probar.
- **Sistema**: Red (cable/Wi-Fi, redes cercanas; A conecta —pide la contraseña con el teclado en
  pantalla—, X olvida una red guardada), Pantalla (resolución/frecuencia, solo con «Aplicar»), Sonido
  (volumen, silencio, elegir salida), Mando (estado y batería), Android (sesión Waydroid, iniciar/detener,
  interfaz completa, apps instaladas), Idioma (consola es/en al instante; Android con «Aplicar»),
  Energía (suspender/reiniciar/apagar/volver al escritorio, siempre con confirmación) y Acerca de
  (versión, CPU/GPU/RAM y temperatura, se refresca cada 3 s). Capturas 16–22.
- **Menú Home**: en curso, volumen, volver al inicio, cerrar juego, sistema, salir del modo.

## Pendiente
- «Opciones» (Y): fijar/desfijar, ocultar juego — hoy solo muestra un aviso.
- Traducir al inglés el resto de las secciones (hoy `Textos` cubre Sistema y el teclado).
- Escala de la interfaz y HDR en Sistema.
- Imágenes de apps web/Android: hoy usan degradado + ícono (o el ícono del backend si viene).
- Sonido de navegación y vibración del mando.
- Probar con el mando real cuando `ayudante/mando.py` esté en main (hoy se probó por IPC).
