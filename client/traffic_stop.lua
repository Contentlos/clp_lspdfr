local C = LSPDFR.Client

local function stopVehicle(vehicle)
    if not vehicle or not DoesEntityExist(vehicle) then return end
    local driver = GetPedInVehicleSeat(vehicle, -1)
    if not driver or driver == 0 or IsPedAPlayer(driver) then return end
    TaskVehicleTempAction(driver, vehicle, 27, 12000)
    SetVehicleIndicatorLights(vehicle, 0, true)
    SetVehicleIndicatorLights(vehicle, 1, true)
    CreateThread(function()
        Wait(4500)
        if DoesEntityExist(vehicle) then
            SetVehicleForwardSpeed(vehicle, 0.0)
            SetVehicleEngineOn(vehicle, false, true, true)
            FreezeEntityPosition(vehicle, true)
        end
    end)
end

local function applyBehavior(vehicle, stop)
    if not vehicle or not DoesEntityExist(vehicle) or not stop then return end
    local driver = GetPedInVehicleSeat(vehicle, -1)
    if not driver or driver == 0 or IsPedAPlayer(driver) then return end

    C.currentTrafficVehicle = vehicle
    C.currentTrafficPed = driver
    C.AddBlip(vehicle, 225, 3, 'Verkehrskontrolle', true)

    if stop.behavior == 'fleeing' or stop.behavior == 'wanted' or stop.vehicle.stolen then
        SetVehicleSiren(vehicle, false)
        TaskVehicleDriveWander(driver, vehicle, 42.0, 786603)
        C.Notify('Fahrer fluechtet. Verfolgung gestartet.', 'error')
        C.Api('traffic:action', { action = 'pursuit', stopId = stop.id, coords = C.CoordsPayload() })
        return
    end

    stopVehicle(vehicle)
    if stop.behavior == 'aggressive' or stop.behavior == 'hostile' then
        CreateThread(function()
            Wait(6000)
            if DoesEntityExist(driver) then
                TaskLeaveVehicle(driver, vehicle, 256)
                Wait(1800)
                if stop.behavior == 'hostile' then
                    GiveWeaponToPed(driver, GetHashKey('WEAPON_PISTOL'), 40, false, true)
                    TaskCombatPed(driver, PlayerPedId(), 0, 16)
                else
                    TaskTurnPedToFaceEntity(driver, PlayerPedId(), 5000)
                end
            end
        end)
    end
end

local function startTrafficStop(vehicle)
    if not C.IsOnDuty() then
        C.Notify(_U('not_on_duty'), 'error')
        return
    end
    vehicle = vehicle or C.VehicleInFront(45.0)
    if not C.IsNpcVehicle(vehicle) then
        C.Notify(_U('traffic_stop_no_vehicle'), 'error')
        return
    end
    local driver = GetPedInVehicleSeat(vehicle, -1)
    if IsPedAPlayer(driver) then
        C.Notify(_U('player_target_blocked'), 'error')
        return
    end

    local netId = NetworkGetNetworkIdFromEntity(vehicle)
    local coords = GetEntityCoords(vehicle)
    C.Api('traffic:start', {
        vehicleNetId = netId,
        plate = GetVehicleNumberPlateText(vehicle),
        model = tostring(GetEntityModel(vehicle)),
        coords = { x = coords.x, y = coords.y, z = coords.z },
    }, function(resp)
        if resp.ok then
            C.trafficStop = resp.trafficStop
            applyBehavior(vehicle, resp.trafficStop)
            if C.SyncNui then C.SyncNui() end
        else
            C.Notify(C.ErrorText(resp.error), 'error')
        end
    end)
end

function C.ReleaseTrafficVehicle()
    if C.currentTrafficVehicle and DoesEntityExist(C.currentTrafficVehicle) then
        FreezeEntityPosition(C.currentTrafficVehicle, false)
        SetVehicleIndicatorLights(C.currentTrafficVehicle, 0, false)
        SetVehicleIndicatorLights(C.currentTrafficVehicle, 1, false)
        SetVehicleEngineOn(C.currentTrafficVehicle, true, false, false)
        local driver = GetPedInVehicleSeat(C.currentTrafficVehicle, -1)
        if driver and driver ~= 0 and not IsPedAPlayer(driver) then
            ClearPedTasks(driver)
            TaskVehicleDriveWander(driver, C.currentTrafficVehicle, 18.0, 786603)
        end
    end
    C.currentTrafficVehicle = nil
    C.currentTrafficPed = nil
end

function C.RegisterTrafficTargets()
    if not C.OxTargetReady() then return end
    local target = exports[Config.Target.resource or 'ox_target']
    target:addGlobalVehicle({
        {
            name = 'clp_lspdfr_vehicle_stop',
            icon = 'fa-solid fa-car-side',
            label = 'Verkehrskontrolle starten',
            distance = Config.Target.vehicleDistance,
            canInteract = function(entity) return C.IsOnDuty() and not C.trafficStop and C.IsNpcVehicle(entity) end,
            onSelect = function(data) startTrafficStop(data.entity) end,
        },
        {
            name = 'clp_lspdfr_vehicle_tow',
            icon = 'fa-solid fa-truck-pickup',
            label = 'Abschleppdienst anfordern',
            distance = Config.Target.vehicleDistance,
            canInteract = function(entity) return C.IsOnDuty() and C.trafficStop and entity == C.currentTrafficVehicle end,
            onSelect = function()
                C.Api('traffic:action', { action = 'tow', stopId = C.trafficStop and C.trafficStop.id, coords = C.CoordsPayload() })
            end,
        },
        {
            name = 'clp_lspdfr_vehicle_backup',
            icon = 'fa-solid fa-shield-halved',
            label = 'Code 3 Unterstuetzung',
            distance = Config.Target.vehicleDistance,
            canInteract = function(entity) return C.IsOnDuty() and (C.trafficStop or C.activeCallout) and entity and DoesEntityExist(entity) end,
            onSelect = function()
                C.Api('callout:backup', { backupType = 'code3', coords = C.CoordsPayload() })
            end,
        },
    })
end

RegisterNetEvent('clp_lspdfr:client:syncTrafficStop', function(stop)
    if stop == nil and C.trafficStop then
        C.ReleaseTrafficVehicle()
    end
    C.trafficStop = stop
    if C.SyncNui then C.SyncNui() end
end)

RegisterNetEvent('clp_lspdfr:client:trafficPursuit', function(stop)
    C.trafficStop = stop
    if C.currentTrafficVehicle and DoesEntityExist(C.currentTrafficVehicle) then
        local driver = GetPedInVehicleSeat(C.currentTrafficVehicle, -1)
        if driver and driver ~= 0 then
            FreezeEntityPosition(C.currentTrafficVehicle, false)
            SetVehicleEngineOn(C.currentTrafficVehicle, true, true, false)
            TaskVehicleDriveWander(driver, C.currentTrafficVehicle, 45.0, 786603)
        end
    end
    C.Notify('Verfolgung aktiv. Fordere bei Bedarf 10-32 an.', 'error')
end)

RegisterCommand('clp_lspdfr_traffic_stop_key', function()
    startTrafficStop()
end, false)

RegisterKeyMapping('clp_lspdfr_traffic_stop_key', 'LSPDFR Verkehrskontrolle starten', 'keyboard', Config.Keybinds.trafficStop)

CreateThread(function()
    Wait(900)
    C.RegisterTrafficTargets()
end)
