-- GrandOSC Layout: liefert der Runtime das Zellenraster eines MA3-Layouts.
-- Einmal aufrufen, bevor oder nachdem die Runtime laeuft. Meldet Position, Kennung,
-- Appearance-Farbe und Auswahl. Live-Dimmer und Ausgangsfarbe werden nicht gelesen (dimmer = -1).

local PER_PACKET = 20
local current = {} -- Zellen des zuletzt geladenen Layouts

local function try(fn, fallback)
    local ok, value = pcall(fn)
    if ok and value ~= nil then return value end
    return fallback
end

local function color(element, object)
    for _, o in ipairs({ element, object }) do
        local rgb = try(function()
            local a = o.Appearance
            return tonumber(a.BackR) * 65536 + tonumber(a.BackG) * 256 + tonumber(a.BackB)
        end, nil)
        if rgb then return rgb end
    end
    return -1
end

local function selection()
    local set = {}
    pcall(function()
        local index = SelectionFirst()
        while index do
            set[HandleToInt(GetSubfixture(index))] = true
            index = SelectionNext(index)
        end
    end)
    return set
end

local encoder

local function states()
    if not encoder then return {} end
    local selected, packets, types, values = selection(), {}, "", {}
    for i, cell in ipairs(current) do
        local isSelected = cell.object and selected[try(function() return HandleToInt(cell.object) end, -1)]
        types = types .. "iifi"
        for _, v in ipairs({ cell.index, color(cell.element, cell.object), -1, isSelected and 1 or 0 }) do
            values[#values + 1] = v
        end
        if i % PER_PACKET == 0 or i == #current then
            packets[#packets + 1] = encoder("/gosc/cells", types, values)
            types, values = "", {}
        end
    end
    return packets
end

local function grid(slot, encode)
    encoder = encode
    current = {}
    local layout = try(function() return DataPool().Layouts[slot] end, nil)
    local elements = layout and try(function() return layout:Children() end, {}) or {}
    for i, element in ipairs(elements) do
        local object = try(function() return element.Object end, nil)
        current[#current + 1] = {
            index = i,
            element = element,
            object = object,
            label = tostring(try(function() return object.FID end, nil) or try(function() return object.name end, i)),
            x = tonumber(try(function() return element.PosX end, 0)) or 0,
            y = tonumber(try(function() return element.PosY end, 0)) or 0,
            w = tonumber(try(function() return element.PositionW end, 50)) or 50,
            h = tonumber(try(function() return element.PositionH end, 50)) or 50,
        }
    end
    local name = layout and try(function() return layout.name end, "") or ""
    local packets = { encode("/gosc/grid/begin", "iisi", { slot, slot, name, #current }) }
    local types, values = "", {}
    for i, c in ipairs(current) do
        types = types .. "isiiii"
        for _, v in ipairs({ c.index, c.label, c.x, c.y, c.w, c.h }) do values[#values + 1] = v end
        if i % PER_PACKET == 0 or i == #current then
            packets[#packets + 1] = encode("/gosc/grid/cells", types, values)
            types, values = "", {}
        end
    end
    packets[#packets + 1] = encode("/gosc/grid/end", "i", { slot })
    return packets, states()
end

return function()
    GrandOSCLayout = { grid = grid, states = states }
    Printf("GrandOSC Layout geladen")
end
