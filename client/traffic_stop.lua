local C = LSPDFR.Client

C.trafficStop = C.trafficStop or nil

local TrafficStop = {
    STATE = {
        MARKED = 'marked',
        SIGNAL = 'signal_given',
        PULLING_OVER = 'pulling_over',
        STOPPED = 'stopped',
        APPROACH = 'approach',
        INTERACTION = 'interaction',
        PURSUIT = 'pursuit',
        RELEASED = 'released',
        ARRESTED = 'arrested',
        COMPLETED = 'completed',
    },
}

local function stopConfig()
    return Config.TrafficStop or {}
end

local function notify(message, kind) C.Notify(message, kind or 'info') end

local function ensureLocalStop()
    if not C.trafficStop then return nil end
    return C.trafficStop
end

local function applyBehaviorIndicators(vehicle, behavior)
    if not DoesEntityExist(vehicle) then return end
    local profile = stopConfig().behaviorIndicators and stopConfig().behaviorIndicators[behavior] or { indicators = true }
    if profile.indicators == false then
        SetVehicleIndicatorLights(vehicle, 0, false)
        SetVehicleIndicatorLights(vehicle, 1, false)
    else
        SetVehicleIndicatorLights(vehicle, 0, true)
        SetVehicleIndicatorLights(vehicle, 1, true)
    end
end

local function signalSiren(seconds)
    local playerVeh = GetVehiclePedIsIn(PlayerPedId(), false)
    if not playerVeh or playerVeh == 0 then return end
    if GetVehicleClass(playerVeh) ~= 18 then return end
    SetVehicleSiren(playerVeh, true)
    local releaseAt = GetGameTimer() + (seconds * 1000)
    CreateThread(function()
        while GetGameTimer() < releaseAt and DoesEntityExist(playerVeh) do Wait(250) end
        if DoesEntityExist(playerVeh) then SetVehicleSiren(playerVeh, false) end
    end)
end

local function rollsFlee(behavior)
    local table = stopConfig().fleeChance or {}
    local chance = table[behavior] or 0
    return math.random(1, 100) <= chance
end

local function commitState(state, payload)
    if not C.trafficStop then return end
    C.trafficStop.state = state
    C.trafficStop.lastAction = state
    C.trafficStop.lastActionAt = GetGameTimer()
    if C.SyncNui then C.SyncNui() end
    if not state then return end
    if state == TrafficStop.STATE.PURSUIT then
        C.Api('traffic:state', { stopId = C.trafficStop.id, state = state, coords = C.CoordsPayload() })
    else
        C.Api('traffic:state', { stopId = C.trafficStop.id, state = state, payload = payload, coords = C.CoordsPayload() })
    end
end

local function attachLocalStop(stop, vehicle, driver)
    C.trafficStop = {
        id = stop.id,
        vehicle = vehicle,
        driver = driver,
        plate = stop.plate,
        netId = NetworkGetEntityIsNetworked(vehicle) and NetworkGetNetworkIdFromEntity(vehicle) or nil,
        state = TrafficStop.STATE.MARKED,
        profile = stop.vehicle,
        driverProfile = stop.profile,
        startedAt = GetGameTimer(),
        lastAction = TrafficStop.STATE.MARKED,
        behavior = stop.behavior,
        public = stop,
    }
    C.AddBlip(vehicle, 225, 3, 'Verkehrskontrolle', true)
    if C.SyncNui then C.SyncNui() end
end

local function setVehicleHeadingToRoad(vehicle)
    if not DoesEntityExist(vehicle) then return end
    SetVehicleEngineOn(vehicle, true, true, false)
    local coords = GetEntityCoords(vehicle)
    local found, roadCoords, heading = GetClosestVehicleNodeWithHeading(coords.x, coords.y, coords.z, 1, 3.0, 0)
    if found then
        SetEntityHeading(vehicle, heading)
    end
end

local function softFreezeOnRoadside(vehicle)
    if not DoesEntityExist(vehicle) then return end
    setVehicleHeadingToRoad(vehicle)
    SetVehicleForwardSpeed(vehicle, 0.0)
    SetVehicleEngineOn(vehicle, false, true, true)
    SetVehicleBrake(vehicle, true)
    local driver = GetPedInVehicleSeat(vehicle, -1)
    if driver and driver ~= 0 then
        ClearPedTasks(driver)
        TaskVehicleTempAction(driver, vehicle, 27, 5000)
    end
end

local function fleeBehavior(vehicle, driver)
    if not DoesEntityExist(vehicle) or not driver or driver == 0 then return end
    SetVehicleEngineOn(vehicle, true, true, false)
    FreezeEntityPosition(vehicle, false)
    SetDriveTaskCruiseSpeed(driver, 38.0)
    TaskVehicleDriveWander(driver, vehicle, 38.0, 786603)
    commitState(TrafficStop.STATE.PURSUIT)
    notify(_U('traffic_stop_pursuit'), 'error')
end

local function aggressiveExit(vehicle, driver, hostile)
    CreateThread(function()
        Wait(2000)
        if not DoesEntityExist(driver) or not DoesEntityExist(vehicle) then return end
        TaskLeaveVehicle(driver, vehicle, 256)
        Wait(2000)
        if not DoesEntityExist(driver) then return end
        if hostile then
            GiveWeaponToPed(driver, GetHashKey('WEAPON_PISTOL'), 30, false, true)
            TaskCombatPed(driver, PlayerPedId(), 0, 16)
        else
            TaskTurnPedToFaceEntity(driver, PlayerPedId(), 5000)
        end
    end)
end

local function runPullOverSequence(vehicle, driver, stop)
    local cfg = stopConfig()
    local behaviorCfg = (cfg.behaviorIndicators and cfg.behaviorIndicators[stop.behavior]) or { delayMs = 1500, indicators = true, slowFactor = 1.0 }

    commitState(TrafficStop.STATE.SIGNAL)
    notify(_U('traffic_stop_signal'), 'info')
    applyBehaviorIndicators(vehicle, stop.behavior)
    signalSiren(math.floor((cfg.sirenSignalMs or 4000) / 1000))

    CreateThread(function()
        local delay = behaviorCfg.delayMs or 1500
        Wait(delay)
        if not C.trafficStop or C.trafficStop.id ~= stop.id then return end
        if not DoesEntityExist(vehicle) or not DoesEntityExist(driver) then return end

        if rollsFlee(stop.behavior) then
            fleeBehavior(vehicle, driver)
            return
        end

        commitState(TrafficStop.STATE.PULLING_OVER)
        notify(_U('traffic_stop_pulling_over'), 'info')

        ClearPedTasks(driver)
        TaskVehiclePark(driver, vehicle, GetEntityCoords(vehicle), GetEntityHeading(vehicle), 1, 20.0, false)
        TaskVehicleTempAction(driver, vehicle, 27, cfg.pullOverTimeoutMs or 14000)

        local deadline = GetGameTimer() + (cfg.pullOverTimeoutMs or 14000)
        local minSpeed = cfg.minStopSpeed or 1.6

        while GetGameTimer() < deadline do
            if not C.trafficStop or C.trafficStop.id ~= stop.id then return end
            if not DoesEntityExist(vehicle) or not DoesEntityExist(driver) then return end
            if C.trafficStop.state == TrafficStop.STATE.PURSUIT then return end
            local speed = GetEntitySpeed(vehicle)
            if speed < minSpeed then
                softFreezeOnRoadside(vehicle)
                commitState(TrafficStop.STATE.STOPPED)
                notify(_U('traffic_stop_stopped'), 'success')
                if stop.behavior == 'aggressive' or stop.behavior == 'hostile' then
                    aggressiveExit(vehicle, driver, stop.behavior == 'hostile')
                end
                return
            end
            Wait(400)
        end

        if not C.trafficStop or C.trafficStop.id ~= stop.id then return end
        notify(_U('traffic_stop_timeout'), 'error')
        softFreezeOnRoadside(vehicle)
        FreezeEntityPosition(vehicle, true)
        CreateThread(function()
            Wait(cfg.fallbackFreezeMs or 2500)
            if DoesEntityExist(vehicle) then FreezeEntityPosition(vehicle, false) end
        end)
        commitState(TrafficStop.STATE.STOPPED)
    end)
end

local function bootstrapStop(resp)
    local marked = C.markedVehicle
    if not marked or not DoesEntityExist(marked.entity) then
        notify(_U('traffic_stop_no_marked'), 'error')
        return
    end
    local vehicle = marked.entity
    local driver = GetPedInVehicleSeat(vehicle, -1)
    if not driver or driver == 0 then
        notify(_U('traffic_stop_no_driver'), 'error')
        return
    end

    attachLocalStop(resp.trafficStop, vehicle, driver)
    runPullOverSequence(vehicle, driver, resp.trafficStop)
end

function C.StartMarkedTrafficStop()
    if not C.IsOnDuty() then
        notify(_U('not_on_duty'), 'error')
        return
    end
    if C.trafficStop then
        notify('Du hast bereits eine Verkehrskontrolle.', 'error')
        return
    end
    local marked = C.markedVehicle
    if not marked or not marked.entity or not DoesEntityExist(marked.entity) then
        notify(_U('traffic_stop_no_marked'), 'error')
        return
    end
    local vehicle = marked.entity
    local driver = GetPedInVehicleSeat(vehicle, -1)
    if not driver or driver == 0 then
        notify(_U('traffic_stop_no_driver'), 'error')
        return
    end
    if IsPedAPlayer(driver) and not (Config.Access and Config.Access.playerRpMode) then
        notify(_U('player_target_blocked'), 'error')
        return
    end

    local coords = GetEntityCoords(vehicle)
    C.Api('traffic:start', {
        plate = marked.plate ~= '' and marked.plate or GetVehicleNumberPlateText(vehicle),
        model = marked.model or tostring(GetEntityModel(vehicle)),
        modelLabel = marked.modelLabel,
        vehicleNetId = marked.netId,
        coords = { x = coords.x, y = coords.y, z = coords.z },
    }, function(resp)
        if not resp.ok then
            notify(C.ErrorText(resp.error), 'error')
            return
        end
        bootstrapStop(resp)
    end)
end

function C.GetTrafficStop()
    return C.trafficStop
end

function C.ReleaseTrafficVehicle()
    local stop = C.trafficStop
    if not stop then return end
    local vehicle = stop.vehicle
    if vehicle and DoesEntityExist(vehicle) then
        FreezeEntityPosition(vehicle, false)
        SetVehicleIndicatorLights(vehicle, 0, false)
        SetVehicleIndicatorLights(vehicle, 1, false)
        SetVehicleEngineOn(vehicle, true, false, false)
        SetVehicleBrake(vehicle, false)
        local driver = GetPedInVehicleSeat(vehicle, -1)
        if driver and driver ~= 0 and not IsPedAPlayer(driver) then
            ClearPedTasks(driver)
            TaskVehicleDriveWander(driver, vehicle, 18.0, 786603)
        end
    end
end

function C.ClearLocalTrafficStop()
    if C.trafficStop then
        C.ReleaseTrafficVehicle()
    end
    C.trafficStop = nil
    if C.ClearMarkedVehicle then C.ClearMarkedVehicle(true) end
    if C.ClearBlips then C.ClearBlips() end
    if C.SyncNui then C.SyncNui() end
end

RegisterNetEvent('clp_lspdfr:client:syncTrafficStop', function(stop)
    if stop == nil then
        C.ClearLocalTrafficStop()
        return
    end
    if not C.trafficStop or C.trafficStop.id ~= stop.id then
        local marked = C.markedVehicle
        if marked and DoesEntityExist(marked.entity) then
            local driver = GetPedInVehicleSeat(marked.entity, -1)
            attachLocalStop(stop, marked.entity, driver)
            runPullOverSequence(marked.entity, driver, stop)
            return
        end
        C.trafficStop = {
            id = stop.id,
            plate = stop.plate,
            state = TrafficStop.STATE.MARKED,
            profile = stop.vehicle,
            driverProfile = stop.profile,
            behavior = stop.behavior,
            public = stop,
            startedAt = GetGameTimer(),
            lastAction = TrafficStop.STATE.MARKED,
        }
        if C.SyncNui then C.SyncNui() end
    else
        C.trafficStop.public = stop
        C.trafficStop.profile = stop.vehicle
        C.trafficStop.driverProfile = stop.profile
        C.trafficStop.behavior = stop.behavior
        if C.SyncNui then C.SyncNui() end
    end
end)

RegisterNetEvent('clp_lspdfr:client:trafficPursuit', function(stop)
    if not C.trafficStop then return end
    local vehicle = C.trafficStop.vehicle
    if vehicle and DoesEntityExist(vehicle) then
        local driver = GetPedInVehicleSeat(vehicle, -1)
        if driver and driver ~= 0 then
            fleeBehavior(vehicle, driver)
        end
    end
    commitState(TrafficStop.STATE.PURSUIT)
end)

-- ox_target as optional second path
function C.RegisterTrafficTargets()
    if not C.OxTargetReady() then return end
    local target = exports[(Config.Target and Config.Target.resource) or 'ox_target']
    pcall(function()
        target:addGlobalVehicle({
            {
                name = 'clp_lspdfr_vehicle_mark',
                icon = 'fa-solid fa-bullseye',
                label = 'Fahrzeug markieren',
                distance = (Config.Target and Config.Target.vehicleDistance) or 3.2,
                canInteract = function(entity)
                    if not C.IsOnDuty() then return false end
                    if not entity or not DoesEntityExist(entity) or not IsEntityAVehicle(entity) then return false end
                    local driver = GetPedInVehicleSeat(entity, -1)
                    if not driver or driver == 0 then return false end
                    if IsPedAPlayer(driver) and not (Config.Access and Config.Access.playerRpMode) then return false end
                    return true
                end,
                onSelect = function(data) C.MarkVehicle(data.entity) end,
            },
            {
                name = 'clp_lspdfr_vehicle_plate',
                icon = 'fa-solid fa-magnifying-glass',
                label = 'Kennzeichen pruefen',
                distance = (Config.Target and Config.Target.vehicleDistance) or 3.2,
                canInteract = function(entity)
                    if not C.IsOnDuty() then return false end
                    if not entity or not DoesEntityExist(entity) or not IsEntityAVehicle(entity) then return false end
                    return true
                end,
                onSelect = function(data)
                    if not C.markedVehicle or C.markedVehicle.entity ~= data.entity then
                        C.MarkVehicle(data.entity)
                    end
                    C.RunMarkedPlateCheck()
                end,
            },
            {
                name = 'clp_lspdfr_vehicle_stop',
                icon = 'fa-solid fa-car-side',
                label = 'Verkehrskontrolle starten',
                distance = (Config.Target and Config.Target.vehicleDistance) or 3.2,
                canInteract = function(entity)
                    if not C.IsOnDuty() then return false end
                    if C.trafficStop then return false end
                    if not entity or not DoesEntityExist(entity) or not IsEntityAVehicle(entity) then return false end
                    local driver = GetPedInVehicleSeat(entity, -1)
                    if not driver or driver == 0 then return false end
                    if IsPedAPlayer(driver) and not (Config.Access and Config.Access.playerRpMode) then return false end
                    return true
                end,
                onSelect = function(data)
                    if not C.markedVehicle or C.markedVehicle.entity ~= data.entity then
                        if not C.MarkVehicle(data.entity) then return end
                    end
                    C.StartMarkedTrafficStop()
                end,
            },
            {
                name = 'clp_lspdfr_vehicle_tow',
                icon = 'fa-solid fa-truck-pickup',
                label = 'Abschleppdienst anfordern',
                distance = (Config.Target and Config.Target.vehicleDistance) or 3.2,
                canInteract = function(entity)
                    if not C.IsOnDuty() then return false end
                    if not C.trafficStop then return false end
                    return entity == C.trafficStop.vehicle
                end,
                onSelect = function()
                    C.Api('traffic:action', { action = 'tow', stopId = C.trafficStop and C.trafficStop.id, coords = C.CoordsPayload() })
                end,
            },
            {
                name = 'clp_lspdfr_vehicle_backup',
                icon = 'fa-solid fa-shield-halved',
                label = 'Code 3 Unterstuetzung',
                distance = (Config.Target and Config.Target.vehicleDistance) or 3.2,
                canInteract = function(entity)
                    if not C.IsOnDuty() then return false end
                    if not (C.trafficStop or C.activeCallout) then return false end
                    return entity and DoesEntityExist(entity)
                end,
                onSelect = function()
                    C.Api('callout:backup', { backupType = 'code3', coords = C.CoordsPayload() })
                end,
            },
        })
    end)
end

RegisterCommand('clp_lspdfr_traffic_stop_key', function()
    if C.markedVehicle then
        C.StartMarkedTrafficStop()
        return
    end
    if C.RescanMarkedVehicle() then
        C.StartMarkedTrafficStop()
    end
end, false)

RegisterKeyMapping('clp_lspdfr_traffic_stop_key', 'LSPDFR Verkehrskontrolle starten', 'keyboard', (Config.Keybinds and Config.Keybinds.trafficStop) or 'E')

AddEventHandler('clp_lspdfr:client:startMarkedTrafficStop', function()
    C.StartMarkedTrafficStop()
end)
RegisterNetEvent('clp_lspdfr:client:startMarkedTrafficStop')

exports('StartMarkedTrafficStop', function() return C.StartMarkedTrafficStop() end)
exports('GetTrafficStop', function() return C.trafficStop end)

CreateThread(function()
    Wait(900)
    C.RegisterTrafficTargets()
end)
