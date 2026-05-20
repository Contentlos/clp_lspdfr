local ESX = exports['es_extended']:getSharedObject()

LSPDFR = LSPDFR or {}
LSPDFR.Client = {
    ESX = ESX,
    state = nil,
    config = nil,
    tabletOpen = false,
    activeCallout = nil,
    trafficStop = nil,
    dispatchOffer = nil,
    spawned = {},
    blips = {},
    targetZones = {},
    backupUnits = {},
}

local C = LSPDFR.Client

function C.Notify(message, kind)
    message = tostring(message or '')
    if ESX and ESX.ShowNotification then
        ESX.ShowNotification(('[LSPDFR] %s'):format(message))
    end
    SendNUIMessage({ action = 'toast', message = message, kind = kind or 'info' })
end

function C.ErrorText(code)
    local messages = {
        empty_response = 'Keine Antwort vom Server.',
        rate_limited = 'Bitte kurz warten.',
        no_permission = 'Keine Berechtigung.',
        no_player = 'Spieler nicht gefunden.',
        not_on_duty = _U('not_on_duty'),
        already_has_callout = 'Du hast bereits einen aktiven Einsatz.',
        traffic_stop_active = 'Du hast bereits eine Verkehrskontrolle.',
        no_traffic_stop = 'Keine aktive Verkehrskontrolle.',
        unit_unavailable = 'Einheit ist nicht verfuegbar.',
        no_dispatch_offer = 'Kein offener Funkauftrag.',
        offer_expired = 'Funkauftrag ist abgelaufen.',
        global_spawn_budget = 'Zu viele aktive Einsatz-Entities auf dem Server.',
        no_callouts = 'Keine Einsaetze verfuegbar.',
        no_active_callout = _U('no_active_callout'),
        player_target_blocked = _U('player_target_blocked'),
        too_far = 'Du bist zu weit entfernt.',
        bad_payload = 'Ungueltige Anfrage.',
        bad_kind = 'Ungueltiger Vorlagentyp.',
        missing_id = 'ID fehlt.',
        missing_query = 'Suchtext fehlt.',
        missing_plate = 'Kennzeichen fehlt.',
        missing_label = 'Bezeichnung fehlt.',
        unknown_action = 'Unbekannte Aktion.',
        server_error = 'Serverfehler.',
    }
    return messages[code] or 'Aktion fehlgeschlagen.'
end

function C.Api(action, payload, cb)
    ESX.TriggerServerCallback('clp_lspdfr:server:api', function(resp)
        resp = resp or { ok = false, error = 'empty_response' }
        if cb then cb(resp) end
    end, action, payload or {})
end

function C.ApplyState(state)
    C.state = state
    C.activeCallout = state and state.activeCallout or nil
    C.trafficStop = state and state.trafficStop or nil
    C.dispatchOffer = state and state.dispatchOffer or C.dispatchOffer
    if C.SyncNui then C.SyncNui() end
end

function C.CoordsPayload()
    local coords = GetEntityCoords(PlayerPedId())
    return { x = coords.x, y = coords.y, z = coords.z }
end

function C.IsOnDuty()
    return C.state and C.state.duty and C.state.duty.active == true
end

function C.HasActiveCallout()
    return C.activeCallout ~= nil
end

function C.OxTargetReady()
    return Config.Target.enabled and GetResourceState(Config.Target.resource or 'ox_target') == 'started'
end

function C.RequestModel(model, kind)
    if not model or model == '' then return nil end
    local hash = type(model) == 'number' and model or GetHashKey(model)
    if kind == 'vehicle' and (not IsModelInCdimage(hash) or not IsModelAVehicle(hash)) then return nil end
    if kind == 'ped' and (not IsModelInCdimage(hash) or not IsModelAPed(hash)) then return nil end
    if not IsModelInCdimage(hash) then return nil end
    RequestModel(hash)
    local deadline = GetGameTimer() + 5000
    while not HasModelLoaded(hash) and GetGameTimer() < deadline do Wait(0) end
    if not HasModelLoaded(hash) then return nil end
    return hash
end

function C.ResolveVehicleModel(setName, preferredModel)
    if preferredModel then
        local preferred = C.RequestModel(preferredModel, 'vehicle')
        if preferred then return preferred, preferredModel end
    end
    local set = Config.Vehicles[setName or 'patrol'] or Config.Vehicles.patrol
    for _, model in ipairs(set.preferred or {}) do
        local hash = C.RequestModel(model, 'vehicle')
        if hash then return hash, model end
    end
    for _, model in ipairs(set.fallback or {}) do
        local hash = C.RequestModel(model, 'vehicle')
        if hash then return hash, model end
    end
    return C.RequestModel('police', 'vehicle'), 'police'
end

function C.ResolvePedModel(pool)
    local list = Config.Peds[pool or 'suspects'] or Config.Peds.suspects
    local model = list[math.random(1, #list)]
    local hash = C.RequestModel(model, 'ped')
    if hash then return hash, model end
    return C.RequestModel('a_m_m_business_01', 'ped'), 'a_m_m_business_01'
end

function C.TrackEntity(entity, tag)
    if entity and entity ~= 0 then
        if #C.spawned >= Config.SpawnBudgets.perOfficerEntities then
            if DoesEntityExist(entity) then DeleteEntity(entity) end
            C.Notify('Spawn-Grenze erreicht.', 'error')
            return 0
        end
        SetEntityAsMissionEntity(entity, true, true)
        C.spawned[#C.spawned + 1] = { entity = entity, tag = tag or 'entity' }
    end
    return entity
end

function C.CleanupEntities()
    for _, item in ipairs(C.spawned) do
        if item.entity and DoesEntityExist(item.entity) then
            DeleteEntity(item.entity)
        end
    end
    C.spawned = {}
    if C.ClearBlips then C.ClearBlips() end
end

function C.VehicleInFront(distance)
    local player = PlayerPedId()
    local coords = GetEntityCoords(player)
    local forward = GetEntityForwardVector(player)
    local target = coords + forward * (distance or 35.0)
    local ray = StartShapeTestRay(coords.x, coords.y, coords.z + 0.5, target.x, target.y, target.z + 0.5, 10, player, 7)
    local _, hit, _, _, entity = GetShapeTestResult(ray)
    if hit == 1 and entity and entity ~= 0 and IsEntityAVehicle(entity) then return entity end
    return nil
end

function C.IsNpcVehicle(entity)
    if not entity or entity == 0 or not DoesEntityExist(entity) or not IsEntityAVehicle(entity) then return false end
    local driver = GetPedInVehicleSeat(entity, -1)
    return driver and driver ~= 0 and not IsPedAPlayer(driver)
end

function C.IsNpcPed(entity)
    return entity and entity ~= 0 and DoesEntityExist(entity) and IsEntityAPed(entity) and not IsPedAPlayer(entity)
end

RegisterNetEvent('clp_lspdfr:client:notify', function(message, kind)
    C.Notify(message, kind)
end)

RegisterNetEvent('clp_lspdfr:client:syncState', function(state)
    C.ApplyState(state)
end)

RegisterNetEvent('clp_lspdfr:client:cleanupDuty', function()
    C.dispatchOffer = nil
    C.activeCallout = nil
    if C.ClearLocalTrafficStop then C.ClearLocalTrafficStop() else C.trafficStop = nil end
    if C.ClearMarkedVehicle then C.ClearMarkedVehicle(true) end
    C.CleanupEntities()
    if C.SyncNui then C.SyncNui() end
end)

CreateThread(function()
    Wait(1000)
    C.Api('bootstrap', {}, function(resp)
        if resp.ok then
            C.config = resp.config
            C.ApplyState(resp.state)
            SendNUIMessage({ action = 'config', config = resp.config })
        else
            C.Notify(C.ErrorText(resp.error), 'error')
        end
    end)
end)

AddEventHandler('onClientResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() then return end
    if C.ClearLocalTrafficStop then C.ClearLocalTrafficStop() else C.trafficStop = nil end
    if C.ClearMarkedVehicle then C.ClearMarkedVehicle(true) end
    if C.RemoveTargets then C.RemoveTargets() end
    C.CleanupEntities()
    if C.ClearBlips then C.ClearBlips() end
end)
