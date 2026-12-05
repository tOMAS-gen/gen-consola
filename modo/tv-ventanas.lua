-- gen-consola · Modo Entretenimiento: la TV es solo de la consola.
--
-- modo.sh on lo carga con `hyprctl eval` después de fijar GEN_CONSOLA_TV = "<salida de la TV>";
-- modo.sh off pone GEN_CONSOLA_TV = nil y el gancho queda dormido (y desaparece con el
-- próximo `hyprctl reload`). No toca la config permanente (~/.config/hypr/hyprland.lua).
--
-- Regla: toda ventana que abre en la TV mientras el modo está activo se manda (sin robar el
-- foco) al escritorio activo de otro monitor, salvo que la haya lanzado la consola
-- (su proceso tiene GEN_CONSOLA=1 en el entorno: backend/accion.py lo agrega al lanzar)
-- o sea un juego (cs2, gamescope, steam_app_*: los abre Steam, que no hereda la marca).

local function es_de_la_consola(w)
    local c = w.class or ""
    if c == "cs2" or c == "gamescope" or c:match("^steam_app_") then return true end
    if not w.pid or w.pid <= 0 then return false end
    local f = io.open("/proc/" .. w.pid .. "/environ", "rb")
    if not f then return false end
    local env = f:read("*a") or ""
    f:close()
    return ("\0" .. env):find("\0GEN_CONSOLA=1\0", 1, true) ~= nil
end

local function monitor_de(w)
    if w.monitor and w.monitor.name then return w.monitor.name end
    if w.workspace and w.workspace.monitor then return w.workspace.monitor.name end
    return nil
end

if not GEN_CONSOLA_GANCHO then
    GEN_CONSOLA_GANCHO = true
    hl.on("window.open", function(w)
        local tv = GEN_CONSOLA_TV
        if not tv or not w or monitor_de(w) ~= tv or es_de_la_consola(w) then return end
        -- Destino: el escritorio activo del primer monitor que no sea la TV (el enfocado si hay)
        local destino
        for _, m in ipairs(hl.get_monitors()) do
            if m.name ~= tv then
                local ws = m.active_workspace or m.activeWorkspace
                if ws and (not destino or m.focused) then destino = ws.id end
            end
        end
        if destino then
            hl.dispatch(hl.dsp.window.move({ workspace = destino, window = "address:" .. w.address, silent = true }))
        end
    end)
end

-- La TV queda clavada en el escritorio de juegos (10) mientras dura el modo: la consola vive ahí
-- y los juegos se abren ahí a pantalla completa (regla "juegos-escritorio" de hyprland.lua).
-- Si algo la cambia (Super + número, Super + 0, una ventana nueva), se vuelve al 10 y el foco
-- vuelve al monitor donde estaba. modo.sh on activa cursor.no_warps, así esos cambios de foco
-- (y un juego que abre en la TV y toma el foco del mando) no mueven el cursor del escritorio;
-- modo.sh off restaura el escritorio previo y el valor de no_warps.
GEN_CONSOLA_ESCRITORIO = GEN_CONSOLA_ESCRITORIO or 10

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

if not GEN_CONSOLA_GANCHO_ESCRITORIO then
    GEN_CONSOLA_GANCHO_ESCRITORIO = true
    hl.on("workspace.active", function() GEN_CONSOLA_FIJAR() end)
end
