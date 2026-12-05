-- gen-consola · Modo Entretenimiento: a dónde va cada ventana que abre mientras dura el modo.
--
-- Funciones puras (sin hl.*): modo.sh on las carga junto con tv-ventanas.lua, y
-- modo/prueba_ventanas.py las prueba con `hyprctl eval` sin despachar nada.
--
-- GEN_CONSOLA_CLASIFICAR(v, env, lanzando) → destino
--   v        = { class, title, initial_class, initial_title, floating }
--   env      = { consola = bool (GEN_CONSOLA=1), juego = bool (SteamGameId/SteamAppId),
--                steam = bool (el proceso es steam o steamwebhelper) }
--   lanzando = true si la consola lanzó un juego o Big Picture hace poco (GEN_CONSOLA_LANZANDO)
-- Destinos:
--   "android"    ventana de Waydroid (una app o la interfaz completa): TV, pantalla completa, foco
--   "bigpicture" Steam Big Picture: TV, pantalla completa, foco
--   "lanzador"   «Iniciando…», shaders, «de todos modos», lanzadores (Rockstar, EA, Ubisoft…),
--                anticheat: TV, flotante, centrada, foco y manejo con el mando (ayudante/puntero.py)
--   "juego"      el juego en sí: TV a pantalla completa (regla juegos-escritorio de hyprland.lua)
--   "steam"      ventana principal de Steam, amigos y chat (no flotantes): escritorio especial
--                oculto (special:gen-steam) sin foco; vuelven al salir del modo
--   "consola"    la lanzó la consola (GEN_CONSOLA=1): se queda donde la abrió accion.py (la TV)
--   nil          cualquier otra: si abrió en la TV se manda al escritorio del otro monitor

local function min(s) return string.lower(s or "") end

local function coincide(texto, patrones)
    local t = min(texto)
    for _, p in ipairs(patrones) do
        if t:find(p) then return true end
    end
    return false
end

-- Títulos de Steam (en español latino, español y en inglés) que hay que ver en la TV al lanzar.
-- Salen de ~/.local/share/Steam/steamui/localization/steamui_latam-json.js.
GEN_CONSOLA_TITULOS_LANZAMIENTO = {
    "^iniciando", "^launching", "^starting",                 -- GameAction_LaunchingDialog_Title
    "sombreador", "shader", "vulkan",                         -- LaunchApp_Action_ProcessingShaderCache
    "de todos modos", "anyway",                               -- «Iniciar X de todos modos», «Play anyway»
    "^iniciar ", "^jugar ", "^launch ", "^play ",             -- GameAction_Launch_Multiple_Title
    "configuraciones? de lanzamiento", "launch option",       -- LaunchOptionsDialog
    "elige una opci", "^steam %- ", "^steam dialog",          -- «Steam - Error», «Steam - Error de configuración»
    "error", "cloud", "sincroniz", "^instal", "^actualiz", "^updating", "^preparando", "^preparing",
    "salir del juego", "forzar la salida", "exit game",
}

-- Steam que nunca va a la TV: ventana principal, amigos y chat (los títulos del chat son
-- nombres de amigos: por eso lo desconocido también se oculta, salvo justo después de lanzar).
GEN_CONSOLA_TITULOS_STEAM_OCULTA = {
    "^steam$", "^lista de amigos", "^friends list", "^amigos$", "^friends$",
    "dice%.%.%.$", "says%.%.%.$", " chats?$", "^chat de amigos", "^friends chat",
    "^tienda", "^store$", "^biblioteca", "^library$", "^notificaciones", "^notifications",
}

-- Lanzadores propios de los juegos y anticheat (corren con el entorno del juego, SteamGameId).
GEN_CONSOLA_TITULOS_LANZADOR = {
    "launcher", "lanzador", "rockstar", "social club", "^ea$", "^ea app", "electronic arts", "origin",
    "ubisoft", "uplay", "battle%.net", "epic games", "bethesda", "paradox", "^2k ", "2k launcher",
    "anti%-?cheat", "easyanticheat", "battleye", "^eac", "setup", "instalador", "installer",
    "redistributable", "directx", "vcredist", "configuraci", "^settings$", "^options$", "^opciones$",
}

function GEN_CONSOLA_CLASIFICAR(v, env, lanzando)
    v = v or {}
    env = env or {}
    local c = min(v.class ~= "" and v.class or v.initial_class)
    local t = v.title ~= "" and v.title or (v.initial_title or "")

    if c:find("^waydroid%.") or c == "waydroid" then return "android" end

    -- Steam mismo (también cuando lo arrancó la consola y heredó GEN_CONSOLA=1). XWayland puede
    -- mapear la ventana antes de ponerle la clase: entonces se reconoce por el proceso (env.steam).
    if c == "steam" or c == "steamwebhelper" or (c == "" and env.steam) then
        local tt = min(t)
        if tt:find("big picture") then return "bigpicture" end
        if coincide(t, GEN_CONSOLA_TITULOS_LANZAMIENTO) then return "lanzador" end
        -- Los diálogos de Steam (shaders, «Iniciando…», errores) son ventanas flotantes; la principal,
        -- la lista de amigos y el chat no. Un diálogo flotante que todavía dice «Steam» o nada, a la TV.
        if v.floating and (tt == "" or tt == "steam") then return "lanzador" end
        if coincide(t, GEN_CONSOLA_TITULOS_STEAM_OCULTA) then return "steam" end
        if lanzando and tt ~= "" and tt ~= "steam" then return "lanzador" end
        if lanzando and tt == "" then return "lanzador" end
        if v.floating then return "lanzador" end
        return "steam"
    end

    if env.juego or c == "cs2" or c == "gamescope" or c:find("^steam_app_") then
        if coincide(t, GEN_CONSOLA_TITULOS_LANZADOR) then return "lanzador" end
        if v.floating then return "lanzador" end
        return "juego"
    end

    if env.consola then return "consola" end
    return nil
end

-- Entorno del proceso (/proc/<pid>/environ) → { consola, juego }
function GEN_CONSOLA_ENTORNO(pid)
    local r = { consola = false, juego = false }
    if not pid or pid <= 0 then return r end
    local f = io.open("/proc/" .. pid .. "/environ", "rb")
    if not f then return r end
    local env = "\0" .. (f:read("*a") or "")
    f:close()
    r.consola = env:find("\0GEN_CONSOLA=1\0", 1, true) ~= nil
    r.juego = env:find("\0SteamGameId=%d") ~= nil or env:find("\0SteamAppId=%d") ~= nil
    local comando = GEN_CONSOLA_COMANDO(pid)
    r.steam = comando == "steam" or comando == "steamwebhelper"
    return r
end

-- Nombre del proceso (/proc/<pid>/comm), o nil
function GEN_CONSOLA_COMANDO(pid)
    if not pid or pid <= 0 then return nil end
    local f = io.open("/proc/" .. pid .. "/comm", "r")
    if not f then return nil end
    local c = (f:read("*l") or ""):gsub("%s+$", "")
    f:close()
    return c
end
