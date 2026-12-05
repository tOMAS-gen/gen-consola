# Verificación del Modo Entretenimiento

Cada flujo se prueba de verdad, de a uno, con el modo activo, y se anota el resultado y la fecha.
«Pendiente» = no probado todavía (no se da por bueno). Antes de lanzar algo o prender el modo,
pedir permiso (Tomi usa la PC). Nunca mover el cursor del ViewSonic.

Cómo mirar mientras se prueba (sin tocar nada): `hyprctl clients -j | jq -c '.[]|{class,title,ws:.workspace.name,mon:.monitor,tags}'`,
`hyprctl cursorpos` (tiene que quedar igual), `hyprctl layers`, `~/.cache/gen-consola/{interfaz,pantalla}`.

## Pruebas automáticas

| Prueba | Resultado |
|---|---|
| `python3 -m unittest discover -s backend/tests` | OK 5/12/2026 (52 pruebas) |
| `python3 -m unittest ayudante/test_puntero.py ayudante/test_mando.py` | OK 5/12/2026 (44 pruebas) |
| `python3 modo/prueba_ventanas.py` (clasificador en el Lua de Hyprland) | OK 5/12/2026 (5 pruebas, 36 casos, con registro) |
| `python3 modo/prueba_combo.py` | OK 5/12/2026 |
| XTest no mueve el cursor de Hyprland (`xdotool mousemove` + `hyprctl cursorpos`) | OK 5/12/2026: X pasó de y=654 a 660, `cursorpos` siguió en 1258, 614 |

## Flujos con el modo activo

| # | Flujo | Qué tiene que pasar | Resultado |
|---|---|---|---|
| 1 | Teclado en el escritorio | Con el modo activo se puede escribir en el ViewSonic (ninguna capa de la consola toma el teclado en exclusiva) | Pendiente |
| 2 | Abrir juego de Steam (5/12 18:43, REANIMAL, versión anterior: el diálogo de shaders salió en el ViewSonic; corregido, falta volver a probar y mirar `ventanas.log`) | «Iniciando…» (y shaders / «de todos modos» si aparecen) en la TV, centrado y con foco; la ventana principal de Steam no aparece ni roba el foco; el juego en la TV a pantalla completa | Pendiente |
| 3 | Mando en «Iniciando…» | Píldora «Mando como teclado»; B = Escape, A = Enter; Y cambia a cursor (stick der. mueve, A clic); el cursor del ViewSonic no se mueve | Pendiente |
| 4 | Cerrar el juego con el menú Home | Se cierra y la consola vuelve a Inicio | Pendiente |
| 5 | Cerrar el juego desde el juego / desde afuera | La consola vuelve a Inicio en ~5 s | Pendiente |
| 6 | Home dentro del juego | Abre el menú Home sobre el juego; Home otra vez lo cierra | Pendiente |
| 7 | Abrir app Android (F-Droid) | Abre en la TV, escritorio 10, pantalla completa, con foco | Pendiente |
| 8 | Cerrar app Android con el menú | Se cierra; la consola vuelve | Pendiente |
| 9 | Cerrar app Android a mano desde el escritorio | La consola se entera y vuelve a Inicio | Pendiente |
| 10 | Home dentro de la app Android | Menú Home | Pendiente |
| 11 | Abrir app web (YouTube) | Chrome en la TV a pantalla completa | Pendiente |
| 12 | Cerrar app web con el menú / desde afuera | La consola vuelve | Pendiente |
| 13 | Película con mpv (Archivos) | mpv en la TV a pantalla completa, audio por la TV | Pendiente |
| 14 | Cerrar mpv (menú / fin del video / q) | La consola vuelve | Pendiente |
| 15 | Steam Big Picture (Aplicaciones) | En la TV a pantalla completa con el mando; al salir de Big Picture vuelve la consola | Pendiente |
| 16 | Volumen LT/RT y menú Home | Cambia el volumen de la consola, indicador arriba | Pendiente |
| 17 | Salir del modo | Las ventanas de Steam ocultas vuelven al escritorio de donde salieron; TV, audio, cursor como estaban | Pendiente |
