-- GrandOSC Runtime: meldet Executoren, Seite, Gruppen, Presets und Layouts an die GrandOSC-App.
-- Protokoll: docs/PROTOCOLS.md, Abschnitt "GrandOSC Runtime-Protokoll".
-- Starten: Plugin aufrufen. Beenden: Plugin noch einmal aufrufen.

local VERSION = "1.0.0"
local PROTOCOL = 1
local ROWS = { 100, 200, 300, 400 }
local COLUMNS = 15
local PHASER_POOL = 21
local BURST = 20          -- Pakete je Takt, damit beim Verbinden nichts verloren geht
local CLIENT_TIMEOUT = 15 -- Sekunden ohne Gruss

local socket = require("socket")

-- OSC ------------------------------------------------------------------------

local function pad(s) return s .. string.rep("\0", 4 - #s % 4) end

local function clean(s, limit)
    s = tostring(s or ""):gsub("%z", "")
    limit = limit or 64
    if #s <= limit then return s end
    s = s:sub(1, limit)
    -- kein halbes UTF-8-Zeichen am Ende
    while #s > 0 and not utf8.len(s) do s = s:sub(1, -2) end
    return s
end

local function encode(address, types, values)
    local out = { pad(address), pad("," .. types) }
    for i = 1, #types do
        local t, v = types:sub(i, i), values[i]
        if t == "i" then out[#out + 1] = string.pack(">i4", math.floor(tonumber(v) or 0))
        elseif t == "f" then out[#out + 1] = string.pack(">f", tonumber(v) or 0)
        else out[#out + 1] = pad(clean(v)) end
    end
    return table.concat(out)
end

local function readString(data, pos)
    local stop = data:find("\0", pos, true)
    if not stop then return nil end
    return data:sub(pos, stop - 1), pos + ((stop - pos) // 4 + 1) * 4
end

local function decode(data)
    local address, pos = readString(data, 1)
    if not address then return nil end
    local tags, args = nil, {}
    tags, pos = readString(data, pos)
    if tags then
        for i = 2, #tags do
            local t = tags:sub(i, i)
            if t == "i" and pos + 3 <= #data then args[#args + 1], pos = string.unpack(">i4", data, pos)
            elseif t == "f" and pos + 3 <= #data then args[#args + 1], pos = string.unpack(">f", data, pos)
            elseif t == "s" then args[#args + 1], pos = readString(data, pos)
            else return nil end
        end
    end
    return address, args
end

-- MA3 lesen (alles abgesichert, die Namen der Eigenschaften sind versionsabhaengig) --

local function try(fn, fallback)
    local ok, value = pcall(fn)
    if ok and value ~= nil then return value end
    return fallback
end

local function color(object)
    local rgb = try(function()
        local a = object.Appearance
        return tonumber(a.BackR) * 65536 + tonumber(a.BackG) * 256 + tonumber(a.BackB)
    end, -1)
    return rgb
end

local function pool(path)
    return try(path, nil)
end

local function currentPage()
    return try(function() local p = CurrentExecPage(); return p.no or p.index end, 1)
end

local function pageExecutors(page)
    local map = {}
    pcall(function()
        for _, e in ipairs(DataPool().Pages[page]:Children()) do
            local n = tonumber(e.no)
            if n then map[n] = e end
        end
    end)
    return map
end

local function executorPacket(page, number, executor)
    local object = executor and try(function() return executor.Object end, nil)
    local flags, name, rgb, level, cue = 0, "", -1, 0, ""
    if object then
        flags = 1
        name = try(function() return object.name end, "")
        rgb = color(object)
        level = try(function() return object:GetFader({ token = "FaderMaster" }) / 100 end, 0)
        if try(function() return object:HasActivePlayback() end, false) then
            flags = flags | 2
            cue = try(function() return object:CurrentChild().name end, "")
        end
    end
    return encode("/gosc/exec", "iiisifs", { page, number, flags, name, rgb, level, cue })
end

local function slotPacket(address, slot, object)
    local name, rgb = "", -1
    if object then
        name = try(function() return object.name end, "")
        rgb = color(object)
    end
    return encode(address, "isi", { slot, name, rgb })
end

-- Zustand --------------------------------------------------------------------

local function run()
    local port = tonumber(try(function() return GetVar(GlobalVars(), "GrandOSC_RuntimePort") end, 8006)) or 8006
    local udp = assert(socket.udp())
    local bound, err = udp:setsockname("*", port)
    if not bound then
        ErrPrintf("GrandOSC: Port " .. port .. " nicht frei: " .. tostring(err))
        udp:close()
        return
    end
    udp:settimeout(0)

    local session = math.floor(try(function() return Time() end, os.time()) * 1000) % 0x7FFFFFFF
    local clients = {}
    local cache = {}
    local pageOverride, layoutSlot = 0, 1
    local snapshotID = 0
    local lastPools = 0

    local function activePage()
        if pageOverride > 0 then return pageOverride end
        return currentPage()
    end

    local function send(packet, client)
        if client then udp:sendto(packet, client.ip, client.port) return end
        for _, c in pairs(clients) do udp:sendto(packet, c.ip, c.port) end
    end

    local function changed(key, packet)
        if cache[key] == packet then return false end
        cache[key] = packet
        return true
    end

    local function pools(page)
        local list = {}
        for slot = 1, 8 do
            list[#list + 1] = { "layoutslot" .. slot, slotPacket("/gosc/layoutslot", slot, pool(function() return DataPool().Layouts[slot] end)) }
            list[#list + 1] = { "group" .. slot, slotPacket("/gosc/group", slot, pool(function() return DataPool().Groups[slot] end)) }
            list[#list + 1] = { "preset" .. slot, slotPacket("/gosc/preset", slot, pool(function() return DataPool().PresetPools[PHASER_POOL][slot] end)) }
        end
        return list
    end

    local function executors(page)
        local map, list = pageExecutors(page), {}
        for _, row in ipairs(ROWS) do
            for i = 1, COLUMNS do
                local n = row + i
                list[#list + 1] = { "exec" .. n, executorPacket(page, n, map[n]) }
            end
        end
        return list
    end

    local function pagePacket(page)
        return encode("/gosc/page", "is", { page, try(function() return DataPool().Pages[page].name end, "") })
    end

    -- Momentaufnahme fuer einen Empfaenger, in kleinen Schueben.
    local function snapshot(client)
        snapshotID = snapshotID + 1
        client.snapshotAt = socket.gettime()
        local page = activePage()
        local body = { pagePacket(page) }
        for _, e in ipairs(executors(page)) do body[#body + 1] = e[2] end
        for _, e in ipairs(pools(page)) do body[#body + 1] = e[2] end
        local counted = #body
        local states = {}
        if GrandOSCLayout then
            local ok, grid, cells = pcall(GrandOSCLayout.grid, layoutSlot, encode)
            if ok then
                for _, packet in ipairs(grid) do body[#body + 1] = packet; counted = counted + 1 end
                states = cells
            end
        end
        for _, packet in ipairs(states) do body[#body + 1] = packet end
        send(encode("/gosc/snapshot/begin", "i", { snapshotID }), client)
        for i, packet in ipairs(body) do
            send(packet, client)
            if i % BURST == 0 then coroutine.yield(0.02) end
        end
        send(encode("/gosc/prompt", "s", { try(function() return CurrentUser().name end, "") .. ">" }), client)
        send(encode("/gosc/snapshot/end", "ii", { snapshotID, counted }), client)
    end

    local function loadGrid()
        if not GrandOSCLayout then
            send(encode("/gosc/error", "s", { "Layout-Plugin nicht geladen" }))
            return
        end
        local grid, states = GrandOSCLayout.grid(layoutSlot, encode)
        for _, list in ipairs({ grid, states }) do
            for i, packet in ipairs(list) do
                send(packet)
                if i % BURST == 0 then coroutine.yield(0.02) end
            end
        end
    end

    local function handle(data, ip, sourcePort)
        local address, args = decode(data)
        if not address then return end
        local key = ip .. ":" .. sourcePort
        local client = clients[key]
        if address == "/gosc/hello" then
            if args[1] ~= PROTOCOL then
                udp:sendto(encode("/gosc/error", "s", { "Protokollversion passt nicht" }), ip, sourcePort)
                return
            end
            local reply = tonumber(args[2]) or 0
            local fresh = client == nil
            client = client or { ip = ip }
            client.port = reply > 0 and reply or sourcePort
            client.seen = socket.gettime()
            clients[key] = client
            send(encode("/gosc/pong", "iis", { PROTOCOL, session, VERSION }), client)
            if fresh then snapshot(client) end
            return
        end
        if not client then return end -- ohne Gruss keine Befehle
        client.seen = socket.gettime()
        if address == "/gosc/refresh" then
            if socket.gettime() - (client.snapshotAt or 0) > 1 then snapshot(client) end
        elseif address == "/gosc/page" then
            pageOverride = math.max(math.floor(tonumber(args[1]) or 0), 0)
            cache = {}
        elseif address == "/gosc/layout" then
            layoutSlot = math.min(math.max(math.floor(tonumber(args[1]) or 1), 1), 8)
            loadGrid()
        elseif address == "/gosc/bye" then
            clients[key] = nil
        end
    end

    local function tick()
        for _ = 1, 50 do
            local data, ip, sourcePort = udp:receivefrom()
            if not data then break end
            handle(data, ip, sourcePort)
        end
        local now = socket.gettime()
        for key, c in pairs(clients) do
            if now - c.seen > CLIENT_TIMEOUT then clients[key] = nil end
        end
        if next(clients) == nil then return end
        local page = activePage()
        local p = pagePacket(page)
        if changed("page", p) then send(p) end
        for _, e in ipairs(executors(page)) do
            if changed(e[1], e[2]) then send(e[2]) end
        end
        if now - lastPools > 1 then
            lastPools = now
            for _, e in ipairs(pools(page)) do
                if changed(e[1], e[2]) then send(e[2]) end
            end
        end
        if GrandOSCLayout then
            for i, packet in ipairs(GrandOSCLayout.states()) do
                if changed("cells" .. i, packet) then send(packet) end
            end
        end
    end

    Printf("GrandOSC Runtime " .. VERSION .. " laeuft, Port " .. port)
    local lastError
    while GrandOSCRunning do
        local ok, problem = pcall(tick)
        if not ok and tostring(problem) ~= lastError then
            lastError = tostring(problem)
            ErrPrintf("GrandOSC: " .. lastError)
        end
        coroutine.yield(0.1)
    end
    udp:close()
    Printf("GrandOSC Runtime beendet")
end

return function()
    if GrandOSCRunning then
        GrandOSCRunning = false
        return
    end
    GrandOSCRunning = true
    local ok, problem = pcall(run)
    GrandOSCRunning = false
    if not ok then ErrPrintf("GrandOSC: " .. tostring(problem)) end
end
