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
