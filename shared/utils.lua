LSPDFR = LSPDFR or {}
LSPDFR.Utils = LSPDFR.Utils or {}

local U = LSPDFR.Utils

function U.debug(...)
    if Config and Config.Debug then
        print(('[clp_lspdfr] %s'):format(table.concat({ ... }, ' ')))
    end
end

function U.now()
    return os.time()
end

function U.uuid(prefix)
    prefix = prefix or 'id'
    return ('%s_%s_%s'):format(prefix, os.time(), math.random(100000, 999999))
end

function U.trim(value)
    if type(value) ~= 'string' then return '' end
    return (value:gsub('^%s+', ''):gsub('%s+$', ''))
end

function U.cleanString(value, maxLen)
    value = U.trim(tostring(value or ''))
    value = value:gsub('[%c]', '')
    if maxLen and #value > maxLen then
        value = value:sub(1, maxLen)
    end
    return value
end

function U.copy(value)
    if type(value) ~= 'table' then return value end
    local out = {}
    for k, v in pairs(value) do
        out[k] = U.copy(v)
    end
    return out
end

function U.encode(value)
    return json.encode(value or {})
end

function U.decode(value, fallback)
    if not value or value == '' then return fallback or {} end
    local ok, decoded = pcall(json.decode, value)
    if ok and decoded ~= nil then return decoded end
    return fallback or {}
end

function U.vecToTable(coords)
    if not coords then return nil end
    return {
        x = coords.x or coords[1] or 0.0,
        y = coords.y or coords[2] or 0.0,
        z = coords.z or coords[3] or 0.0,
        w = coords.w or coords[4],
    }
end

function U.tableToVec3(coords)
    if not coords then return vector3(0.0, 0.0, 0.0) end
    return vector3(tonumber(coords.x) or 0.0, tonumber(coords.y) or 0.0, tonumber(coords.z) or 0.0)
end

function U.distance(a, b)
    if not a or not b then return 999999.0 end
    local ax, ay, az = a.x or a[1] or 0.0, a.y or a[2] or 0.0, a.z or a[3] or 0.0
    local bx, by, bz = b.x or b[1] or 0.0, b.y or b[2] or 0.0, b.z or b[3] or 0.0
    local dx, dy, dz = ax - bx, ay - by, az - bz
    return math.sqrt(dx * dx + dy * dy + dz * dz)
end

function U.weightedPick(list, weightKey)
    weightKey = weightKey or 'weight'
    local total = 0
    for _, item in pairs(list or {}) do
        total = total + (tonumber(item[weightKey]) or 1)
    end
    if total <= 0 then return nil end

    local roll = math.random() * total
    local cursor = 0
    for _, item in pairs(list or {}) do
        cursor = cursor + (tonumber(item[weightKey]) or 1)
        if roll <= cursor then return item end
    end
    return nil
end

function U.randomFrom(list)
    if not list or #list == 0 then return nil end
    return list[math.random(1, #list)]
end

function U.weightedMapPick(map)
    local list = {}
    for id, weight in pairs(map or {}) do
        list[#list + 1] = { id = id, weight = weight }
    end
    local pick = U.weightedPick(list)
    return pick and pick.id or nil
end

function U.clamp(value, minValue, maxValue)
    value = tonumber(value) or 0
    if value < minValue then return minValue end
    if value > maxValue then return maxValue end
    return value
end

function U.hashString(value)
    value = tostring(value or '')
    local hash = 0
    for i = 1, #value do
        hash = (hash * 31 + value:byte(i)) % 2147483647
    end
    return hash
end

function U.seedRoll(seed, salt, minValue, maxValue)
    minValue = minValue or 0
    maxValue = maxValue or 100
    local span = maxValue - minValue + 1
    local value = (tonumber(seed) or 1) + ((tonumber(salt) or 1) * 1103515245)
    value = (value * 1664525 + 1013904223) % 2147483647
    return minValue + (value % span)
end

function U.generatePlate()
    local letters = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ'
    local function letter()
        local index = math.random(1, #letters)
        return letters:sub(index, index)
    end
    return ('%s%s%s %03d'):format(letter(), letter(), letter(), math.random(0, 999))
end

function U.nextRank(xp)
    xp = tonumber(xp) or 0
    local current = Config.Ranks[1]
    local nextRank = nil
    for i = 1, #Config.Ranks do
        local rank = Config.Ranks[i]
        if xp >= rank.minXp then
            current = rank
            nextRank = Config.Ranks[i + 1]
        end
    end
    return current, nextRank
end

function U.notify(source, message, kind)
    if source and source > 0 then
        TriggerClientEvent('clp_lspdfr:client:notify', source, message, kind or 'info')
    end
end
