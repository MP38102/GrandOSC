-- GrandOSC Setup: legt die zwei OSC-Zeilen an (In & Out -> OSC) und merkt sich den Runtime-Port.

local INPUT = "GrandOSC Input"
local ECHO = "GrandOSC Echo"

local function ask(title, default)
    local value = TextInput(title, default)
    if value == nil or value == "" then return nil end
    return value
end

local function port(value)
    local n = math.tointeger(tonumber(value))
    if n and n >= 1024 and n <= 65535 then return n end
    return nil
end

local function ipv4(value)
    local a, b, c, d = tostring(value):match("^(%d+)%.(%d+)%.(%d+)%.(%d+)$")
    for _, part in ipairs({ a, b, c, d }) do
        if not part or tonumber(part) > 255 then return false end
    end
    return d ~= nil
end

local function row(name, settings)
    Cmd('Store OSC "' .. name .. '" /Merge /NoConfirmation')
    for _, s in ipairs(settings) do
        Cmd('Set OSC "' .. name .. '" Property "' .. s[1] .. '" "' .. s[2] .. '"')
    end
end

return function()
    local app = ask("IP des Geraets mit GrandOSC", "192.168.0.2")
    if not app then return end
    if not ipv4(app) then ErrPrintf("GrandOSC: keine IPv4-Adresse: " .. app) return end
    local send = port(ask("Sendeport der App (MA3 empfaengt)", "8005"))
    local receive = port(ask("Empfangsport der App (MA3 sendet)", "8009"))
    local runtime = port(ask("Runtime-Port", "8006"))
    if not (send and receive and runtime) then ErrPrintf("GrandOSC: Ports muessen 1024 bis 65535 sein") return end
    if send == runtime then ErrPrintf("GrandOSC: Sendeport und Runtime-Port muessen verschieden sein") return end

    row(INPUT, {
        { "Mode", "UDP" }, { "Port", send }, { "Receive", "Yes" }, { "ReceiveCommand", "Yes" },
        { "Send", "No" }, { "SendCommand", "No" },
    })
    row(ECHO, {
        { "Mode", "UDP" }, { "Port", receive }, { "DestinationIP", app }, { "Receive", "No" },
        { "ReceiveCommand", "No" }, { "Send", "No" }, { "SendCommand", "Yes" },
    })
    Cmd('Set OSC Property "EnableInput" "Yes"')
    Cmd('Set OSC Property "EnableOutput" "Yes"')
    SetVar(GlobalVars(), "GrandOSC_RuntimePort", runtime)
    Printf("GrandOSC Setup fertig. Pruefe Menu -> In & Out -> OSC, dann Layout und Runtime starten.")
end
