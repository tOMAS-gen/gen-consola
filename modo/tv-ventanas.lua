-- gen-consola · Modo Entretenimiento: la TV es solo de la consola.
--
-- modo.sh on lo carga con `hyprctl eval` (después de modo/tv-clasificar.lua y de fijar
-- GEN_CONSOLA_TV = "<salida de la TV>"); modo.sh off llama a GEN_CONSOLA_APAGAR(), que devuelve
-- las ventanas de Steam ocultas y duerme los ganchos (desaparecen con el próximo `hyprctl reload`).
-- No toca la config permanente (~/.config/hypr/hyprland.lua).
--
-- Cada ventana que abre mientras dura el modo se clasifica con GEN_CONSOLA_CLASIFICAR
-- (modo/tv-clasificar.lua) y se manda a su lugar:
--   juego, app de Android, Big Picture → escritorio 10 (la TV), pantalla completa y foco
--   «Iniciando…», shaders, lanzadores, anticheat → TV, flotante, centrada, con foco y la etiqueta
--       gen-mando (ayudante/puntero.py la maneja con el mando: teclas o mini cursor)
--   Steam (ventana principal, amigos, chat) → special:gen-steam, sin foco; vuelve al salir
--   lanzada por la consola (GEN_CONSOLA=1) → se queda donde la abrió accion.py
--   cualquier otra que abra en la TV → al escritorio activo del otro monitor, sin foco
-- Si el título cambia después de abrir (Steam abre sus ventanas sin título y se lo pone
-- después), se vuelve a clasificar.

GEN_CONSOLA_ESCRITORIO = GEN_CONSOLA_ESCRITORIO or 10
GEN_CONSOLA_ESPECIAL = "special:gen-steam"
GEN_CONSOLA_VISTAS = GEN_CONSOLA_VISTAS or {}     -- dirección → destino asignado
GEN_CONSOLA_OCULTAS = GEN_CONSOLA_OCULTAS or {}   -- dirección → escritorio al que devolverla

local function dir(w) return "address:" .. w.address end

local function monitor_de(w)
    if w.monitor and w.monitor.name then return w.monitor.name end
    if w.workspace and w.workspace.monitor then return w.workspace.monitor.name end
    return nil
end

local function lanzando()
    return GEN_CONSOLA_LANZANDO ~= nil and os.time() - GEN_CONSOLA_LANZANDO < 120
end

-- Escritorio activo del otro monitor (el enfocado si hay): a donde van las ventanas del escritorio
local function escritorio_otro(tv)
    local destino
    for _, m in ipairs(hl.get_monitors()) do
        if m.name ~= tv then
            local ws = m.active_workspace or m.activeWorkspace
            if ws and ws.id and ws.id > 0 and (not destino or m.focused) then destino = ws.id end
        end
    end
    return destino
end

local function a_la_tv(w, completa)
    local d = dir(w)
    if not w.workspace or w.workspace.id ~= GEN_CONSOLA_ESCRITORIO then
        hl.dispatch(hl.dsp.window.move({ workspace = GEN_CONSOLA_ESCRITORIO, window = d, silent = true }))
    end
    if completa then
        hl.dispatch(hl.dsp.window.fullscreen({ mode = "fullscreen", action = "set", window = d }))
    end
    hl.dispatch(hl.dsp.focus({ window = d }))
end

local function centrar(d)
    local w = hl.get_window(d)
    if w and w.floating then hl.dispatch(hl.dsp.window.center({ window = d })) end
end

local function como_lanzador(w)
    local d = dir(w)
    a_la_tv(w, false)
    hl.dispatch(hl.dsp.window.fullscreen({ mode = "fullscreen", action = "unset", window = d }))
    hl.dispatch(hl.dsp.window.float({ action = "enable", window = d }))
    hl.dispatch(hl.dsp.window.tag({ tag = "+gen-mando", window = d }))
    centrar(d)
    -- El tamaño final llega un poco después del mapeo: centrar otra vez
    hl.timer(function() centrar(d) end, { timeout = 400, type = "oneshot" })
    hl.dispatch(hl.dsp.focus({ window = d }))
end

local function ocultar_steam(w)
    local tv = GEN_CONSOLA_TV
    if not GEN_CONSOLA_OCULTAS[w.address] then
        local vuelta = w.workspace and w.workspace.id
        if not vuelta or vuelta <= 0 or vuelta == GEN_CONSOLA_ESCRITORIO or monitor_de(w) == tv then
            vuelta = escritorio_otro(tv) or 1
        end
        GEN_CONSOLA_OCULTAS[w.address] = vuelta
    end
    hl.dispatch(hl.dsp.window.move({ workspace = GEN_CONSOLA_ESPECIAL, window = dir(w), silent = true }))
end

function GEN_CONSOLA_UBICAR(w, destino)
    local tv = GEN_CONSOLA_TV
    GEN_CONSOLA_VISTAS[w.address] = destino or "otra"
    if destino == "android" or destino == "bigpicture" then
        GEN_CONSOLA_OCULTAS[w.address] = nil
        a_la_tv(w, true)
    elseif destino == "juego" then
        a_la_tv(w, false)   -- pantalla completa la pone la regla juegos-escritorio de hyprland.lua
    elseif destino == "lanzador" then
        GEN_CONSOLA_OCULTAS[w.address] = nil
        como_lanzador(w)
    elseif destino == "steam" then
        ocultar_steam(w)
    elseif destino == nil and monitor_de(w) == tv then
        local otro = escritorio_otro(tv)
        if otro then
            hl.dispatch(hl.dsp.window.move({ workspace = otro, window = dir(w), silent = true }))
        end
    end
end

local function clasificar(w)
    return GEN_CONSOLA_CLASIFICAR({
        class = w.class, title = w.title, initial_class = w.initial_class,
        initial_title = w.initial_title, floating = w.floating,
    }, GEN_CONSOLA_ENTORNO(w.pid), lanzando())
end

-- Registro liviano de cada ventana durante el modo (~/.cache/gen-consola/ventanas.log), para
-- averiguar clase y título de las ventanas de Steam y de los lanzadores. Se recorta solo.
GEN_CONSOLA_LOG = GEN_CONSOLA_LOG or ((os.getenv("XDG_CACHE_HOME") or (os.getenv("HOME") .. "/.cache"))
    .. "/gen-consola/ventanas.log")

function GEN_CONSOLA_REGISTRAR(evento, w, destino)
    if not GEN_CONSOLA_LOG or not w then return end
    local f = io.open(GEN_CONSOLA_LOG, "a")
    if not f then return end
    if f:seek("end") > 512 * 1024 then
        f:close()
        f = io.open(GEN_CONSOLA_LOG, "w")
        if not f then return end
    end
    local ws = w.workspace and (w.workspace.name or w.workspace.id) or "?"
    f:write(string.format("%s\t%s\t%s\tclass=%q\tinitial_class=%q\ttitle=%q\tinitial_title=%q\tfloating=%s\txwayland=%s\tws=%s\tmon=%s\tpid=%s\tcomm=%s\tlanzando=%s\t-> %s\n",
        os.date("%Y-%m-%d %H:%M:%S"), evento, w.address or "?", w.class or "", w.initial_class or "",
        w.title or "", w.initial_title or "", tostring(w.floating), tostring(w.xwayland), tostring(ws),
        tostring(monitor_de(w)), tostring(w.pid), GEN_CONSOLA_COMANDO(w.pid) or "", tostring(lanzando()),
        tostring(destino)))
    f:close()
end

function GEN_CONSOLA_AL_ABRIR(w)
    if not GEN_CONSOLA_TV or not w or not w.address then return end
    local destino = clasificar(w)
    GEN_CONSOLA_REGISTRAR("abre", w, destino)
    GEN_CONSOLA_UBICAR(w, destino)
    -- XWayland a veces pone la clase o el título después de mapear la ventana sin avisar con un
    -- evento: volver a mirarla un rato después.
    local addr = w.address
    for _, ms in ipairs({ 500, 1500 }) do
        hl.timer(function()
            local v = hl.get_window("address:" .. addr)
            if v then GEN_CONSOLA_AL_TITULO(v, "revisa") end
        end, { timeout = ms, type = "oneshot" })
    end
end

-- Cambios de título que sí mueven una ventana ya ubicada (los demás se ignoran: así una ventana
-- no salta de un lado a otro, y las que Tomi tenía abiertas antes del modo no se tocan)
local CAMBIOS = {
    steam = { lanzador = true, bigpicture = true },
    lanzador = { steam = true, bigpicture = true },
    juego = { lanzador = true },
    -- «otra»: abrió sin clase conocida (XWayland la pone después) → cualquier destino real
    otra = { lanzador = true, bigpicture = true, steam = true, juego = true, android = true },
}

function GEN_CONSOLA_AL_TITULO(w, evento)
    if not GEN_CONSOLA_TV or not w or not w.address then return end
    local antes = GEN_CONSOLA_VISTAS[w.address]
    if not antes then return end
    local ahora = clasificar(w) or "otra"
    if evento ~= "revisa" or ahora ~= antes then GEN_CONSOLA_REGISTRAR(evento or "titulo", w, ahora) end
    if ahora ~= antes and CAMBIOS[antes] and CAMBIOS[antes][ahora] then
        GEN_CONSOLA_UBICAR(w, ahora)
    end
end

-- Si Steam logra activar una ventana oculta (Hyprland abre special:gen-steam en el monitor de
-- Tomi para mostrarla), se vuelve a clasificar: un diálogo de lanzamiento va a la TV; la
-- principal o el chat vuelven a esconderse y el escritorio especial se cierra.
function GEN_CONSOLA_AL_ACTIVAR(w)
    if not GEN_CONSOLA_TV or not w or not w.address then return end
    if not (w.workspace and w.workspace.name == GEN_CONSOLA_ESPECIAL) then return end
    local ahora = clasificar(w) or "otra"
    GEN_CONSOLA_REGISTRAR("activa-oculta", w, ahora)
    if ahora == "lanzador" or ahora == "bigpicture" then
        GEN_CONSOLA_UBICAR(w, ahora)
    end
    GEN_CONSOLA_CERRAR_ESPECIAL()
end

function GEN_CONSOLA_CERRAR_ESPECIAL()
    if not GEN_CONSOLA_TV then return end
    for _, m in ipairs(hl.get_monitors()) do
        local esp = hl.get_active_special_workspace(m.name)
        if esp and esp.name == GEN_CONSOLA_ESPECIAL then
            hl.dispatch(hl.dsp.focus({ monitor = m.name }))
            hl.dispatch(hl.dsp.workspace.toggle_special((GEN_CONSOLA_ESPECIAL:gsub("^special:", ""))))
        end
    end
end

function GEN_CONSOLA_AL_CERRAR(w)
    if not w or not w.address then return end
    GEN_CONSOLA_VISTAS[w.address] = nil
    GEN_CONSOLA_OCULTAS[w.address] = nil
end

-- Al salir del modo: las ventanas de Steam ocultas vuelven, sin foco, al escritorio de donde salieron
function GEN_CONSOLA_DEVOLVER()
    for addr, ws in pairs(GEN_CONSOLA_OCULTAS) do
        local w = hl.get_window("address:" .. addr)
        if w and w.workspace and w.workspace.special then
            hl.dispatch(hl.dsp.window.move({ workspace = ws, window = "address:" .. addr, silent = true }))
        end
    end
    GEN_CONSOLA_OCULTAS = {}
    GEN_CONSOLA_VISTAS = {}
end

function GEN_CONSOLA_APAGAR()
    GEN_CONSOLA_TV = nil
    GEN_CONSOLA_LANZANDO = nil
    GEN_CONSOLA_DEVOLVER()
    if GEN_CONSOLA_REGLA_STEAM then GEN_CONSOLA_REGLA_STEAM:set_enabled(false) end
end

-- Steam no roba el foco mientras dura el modo (pedidos de activación de sus ventanas)
GEN_CONSOLA_REGLA_STEAM = hl.window_rule({
    name = "gen-consola-steam", match = { class = "^(steam|steamwebhelper)$" },
    suppress_event = "activate activatefocus", enabled = GEN_CONSOLA_TV ~= nil,
})
GEN_CONSOLA_REGLA_STEAM:set_enabled(GEN_CONSOLA_TV ~= nil)

-- Ganchos: se registran una sola vez y llaman a las funciones globales de arriba, así volver
-- a cargar este archivo actualiza el comportamiento sin duplicar ganchos.
if GEN_CONSOLA_SUBS then
    for _, s in ipairs(GEN_CONSOLA_SUBS) do pcall(function() s:remove() end) end
end
GEN_CONSOLA_SUBS = {
    hl.on("window.open", function(w) GEN_CONSOLA_AL_ABRIR(w) end),
    hl.on("window.title", function(w) GEN_CONSOLA_AL_TITULO(w, "titulo") end),
    hl.on("window.class", function(w) GEN_CONSOLA_AL_TITULO(w, "clase") end),
    hl.on("window.active", function(w) GEN_CONSOLA_AL_ACTIVAR(w) end),
    hl.on("workspace.special_active", function() GEN_CONSOLA_CERRAR_ESPECIAL() end),
    hl.on("window.close", function(w) GEN_CONSOLA_AL_CERRAR(w) end),
    hl.on("workspace.active", function() GEN_CONSOLA_FIJAR() end),
}

-- La TV queda clavada en el escritorio de juegos (10) mientras dura el modo: la consola vive ahí
-- y los juegos se abren ahí a pantalla completa (regla "juegos-escritorio" de hyprland.lua).
-- Si algo la cambia (Super + número, Super + 0, una ventana nueva), se vuelve al 10 y el foco
-- vuelve al monitor donde estaba. modo.sh on activa cursor.no_warps, así esos cambios de foco
-- (y un juego que abre en la TV y toma el foco del mando) no mueven el cursor del escritorio;
-- modo.sh off restaura el escritorio previo y el valor de no_warps.
function GEN_CONSOLA_FIJAR()
    local tv = GEN_CONSOLA_TV
    if not tv then return end
    local foco, ws_tv
    for _, m in ipairs(hl.get_monitors()) do
        local ws = m.active_workspace or m.activeWorkspace
        if m.name == tv then ws_tv = ws and ws.id
        elseif m.focused then foco = m.name end
    end
    if ws_tv == GEN_CONSOLA_ESCRITORIO then return end
    for _, m in ipairs(hl.get_monitors()) do
        local ws = m.active_workspace or m.activeWorkspace
        if m.name ~= tv and ws and ws.id == GEN_CONSOLA_ESCRITORIO then
            -- el 10 quedó en otro monitor (p. ej. Super + 0): devolverlo a la TV
            hl.dispatch(hl.dsp.workspace.swap_monitors({ monitor1 = m.name, monitor2 = tv }))
            if foco then hl.dispatch(hl.dsp.focus({ monitor = foco })) end
            return
        end
    end
    hl.dispatch(hl.dsp.focus({ monitor = tv }))
    hl.dispatch(hl.dsp.focus({ workspace = GEN_CONSOLA_ESCRITORIO, on_current_monitor = true }))
    if foco and foco ~= tv then hl.dispatch(hl.dsp.focus({ monitor = foco })) end
end

