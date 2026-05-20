local ESX = exports['es_extended']:getSharedObject()
local U = LSPDFR.Utils
local DB = LSPDFR.DB

math.randomseed(os.time())

LSPDFR.Server = {
    ESX = ESX,
    State = {
        ready = false,
        officers = {},
        callouts = {},
        calloutBySource = {},
        dispatchOffers = {},
        trafficStops = {},
        backupRequests = {},
        rateLimits = {},
        calloutTypes = U.copy(Config.CalloutTypes),
    },
    ApiRoutes = {},
}

local S = LSPDFR.Server

function S.RegisterApi(action, handler)
    S.ApiRoutes[action] = handler
end

function S.GetXPlayer(source)
    if not source or source <= 0 then return nil end
    return ESX.GetPlayerFromId(source)
end

function S.GetIdentifier(source)
    local xPlayer = S.GetXPlayer(source)
    return xPlayer and xPlayer.identifier or nil, xPlayer
end

function S.GetPlayerName(source, xPlayer)
    xPlayer = xPlayer or S.GetXPlayer(source)
    if xPlayer and xPlayer.getName then
        local ok, name = pcall(function() return xPlayer.getName() end)
        if ok and name and name ~= '' then return name end
    end
    return GetPlayerName(source) or 'Beamter'
end

function S.IsAdmin(source)
    local xPlayer = S.GetXPlayer(source)
    if not xPlayer or not xPlayer.getGroup then return false end
    return Config.Access.adminGroups[xPlayer.getGroup()] == true
end

function S.ValidateAccess(source)
    return Config.Access.allowAllPlayers or S.IsAdmin(source)
end

function S.TableCount(value)
    local count = 0
    for _ in pairs(value or {}) do count = count + 1 end
    return count
end

function S.RateLimited(source, key, ms)
    local now = GetGameTimer()
    local slot = tostring(source) .. ':' .. tostring(key)
    local last = S.State.rateLimits[slot] or 0
    if now - last < (ms or Config.Security.eventRateLimitMs) then return true end
    S.State.rateLimits[slot] = now
    return false
end

function S.Audit(source, action, targetType, targetId, data)
    local identifier = nil
    if source and source > 0 then
        identifier = S.GetIdentifier(source)
    end
    DB.insert(
        'INSERT INTO clp_lspdfr_audit_logs (source, identifier, action, target_type, target_id, data_json) VALUES (?, ?, ?, ?, ?, ?)',
        { source, identifier, action, targetType, targetId, U.encode(data or {}) }
    )
end

function S.GetDuty(source)
    return S.State.officers[source]
end

function S.ChooseZone(coords, patrolZone)
    local pos = coords and U.tableToVec3(coords) or nil
    local candidates = {}
    for _, zone in ipairs(Config.CalloutZones) do
        if (not patrolZone or zone.patrolZone == patrolZone) then
            if not pos or U.distance(pos, zone.coords) <= zone.radius then
                candidates[#candidates + 1] = zone
            end
        end
    end
    if #candidates > 0 then return U.weightedPick(candidates) end
    return U.weightedPick(Config.CalloutZones)
end

function S.RandomCoords(zone, origin)
    local base = zone and zone.coords or vector3(233.2, -860.5, 29.9)
    if origin then base = U.tableToVec3(origin) end
    local angle = math.random() * math.pi * 2.0
    local distance = math.random(220, 780)
    return {
        x = base.x + math.cos(angle) * distance,
        y = base.y + math.sin(angle) * distance,
        z = base.z,
    }
end

function S.ConfigPublic()
    local callouts = {}
    for id, data in pairs(S.State.calloutTypes) do
        callouts[#callouts + 1] = {
            id = id,
            label = data.label,
            category = data.category,
            priority = data.priority,
            weight = data.weight,
            rewardXp = data.rewardXp,
            phases = data.phases,
        }
    end

    return {
        commands = Config.Commands,
        keybinds = Config.Keybinds,
        departments = Config.Departments,
        ranks = Config.Ranks,
        ticketReasons = Config.TicketReasons,
        charges = Config.Charges,
        backupTypes = Config.BackupTypes,
        callouts = callouts,
        zones = Config.CalloutZones,
        patrol = Config.Patrol,
        creatorKinds = Config.Creator.presetKinds,
        access = {
            allowAllPlayers = Config.Access.allowAllPlayers,
            playerRpMode = Config.Access.playerRpMode,
        },
    }
end

function S.GetPublicState(source)
    local identifier, xPlayer = S.GetIdentifier(source)
    local officer = identifier and S.EnsureOfficer and S.EnsureOfficer(identifier, S.GetPlayerName(source, xPlayer)) or nil
    local duty = S.GetDuty(source)
    local activeCallout = duty and duty.currentCallout and S.State.callouts[duty.currentCallout] or nil
    local trafficStop = duty and duty.trafficStop and S.State.trafficStops[duty.trafficStop] or nil
    local offer = S.State.dispatchOffers[source]

    return {
        ready = S.State.ready,
        officer = S.OfficerPublic and S.OfficerPublic(officer) or nil,
        duty = duty and {
            active = true,
            sessionId = duty.sessionId,
            startedAt = duty.startedAt,
            department = duty.department,
            callsign = duty.callsign,
            patrolZone = duty.patrolZone,
            patrolState = duty.patrolState,
            radioStatus = duty.radioStatus,
            availableForCalls = duty.availableForCalls,
            currentCallout = duty.currentCallout,
            trafficStop = duty.trafficStop,
        } or { active = false },
        activeCallout = activeCallout,
        trafficStop = trafficStop,
        dispatchOffer = offer and offer.public or nil,
        admin = S.IsAdmin(source),
    }
end

function S.Sync(source)
    TriggerClientEvent('clp_lspdfr:client:syncState', source, S.GetPublicState(source))
end

S.RegisterApi('bootstrap', function(source)
    return { ok = true, state = S.GetPublicState(source), config = S.ConfigPublic() }
end)

ESX.RegisterServerCallback('clp_lspdfr:server:api', function(source, cb, action, payload)
    action = U.cleanString(action, 120)
    if action == '' then
        cb({ ok = false, error = 'unknown_action' })
        return
    end
    if S.RateLimited(source, 'nui:' .. action, Config.Security.nuiRateLimitMs) then
        cb({ ok = false, error = 'rate_limited' })
        return
    end

    local handler = S.ApiRoutes[action]
    if not handler then
        cb({ ok = false, error = 'unknown_action' })
        return
    end

    local ok, result = pcall(handler, source, payload or {})
    if not ok then
        print(('[clp_lspdfr] API-Fehler bei Aktion %s: %s'):format(action, tostring(result)))
        cb({ ok = false, error = 'server_error' })
        return
    end

    cb(result or { ok = true })
end)

RegisterNetEvent('clp_lspdfr:server:startDuty', function(options)
    if S.StartDuty then S.StartDuty(source, options or {}) end
end)

RegisterNetEvent('clp_lspdfr:server:endDuty', function()
    if S.EndDuty then S.EndDuty(source) end
end)

RegisterNetEvent('clp_lspdfr:server:calloutAction', function(payload)
    if S.HandleCalloutAction then S.HandleCalloutAction(source, payload or {}) end
end)

RegisterNetEvent('clp_lspdfr:server:startTrafficStop', function(payload)
    if S.StartTrafficStop then S.StartTrafficStop(source, payload or {}) end
end)

CreateThread(function()
    Wait(0)
    local ok, err = pcall(function()
        DB.migrate()
        if S.LoadCreatorPresets then S.LoadCreatorPresets() end
        S.State.ready = true
    end)
    if ok then
        print('[clp_lspdfr] Resource bereit')
    else
        print(('[clp_lspdfr] Start fehlgeschlagen: %s'):format(tostring(err)))
    end
end)

AddEventHandler('playerDropped', function()
    if S.EndDuty then S.EndDuty(source, 'dropped') end
end)

AddEventHandler('onResourceStop', function(resourceName)
    if resourceName ~= GetCurrentResourceName() then return end
    local sources = {}
    for source in pairs(S.State.officers) do sources[#sources + 1] = source end
    for _, source in ipairs(sources) do
        if S.EndDuty then S.EndDuty(source, 'resource_stop') end
    end
end)
