local C = LSPDFR.Client

local function spawnPoint()
    local player = PlayerPedId()
    local coords = GetOffsetFromEntityInWorldCoords(player, math.random(-25, 25) + 0.0, -85.0, 0.0)
    local found, z = GetGroundZFor_3dCoord(coords.x, coords.y, coords.z + 35.0, false)
    if found then coords = vector3(coords.x, coords.y, z + 0.2) end
    return coords
end

local function driveToScene(vehicle, backupType)
    local playerCoords = GetEntityCoords(PlayerPedId())
    local driver = GetPedInVehicleSeat(vehicle, -1)
    if driver and driver ~= 0 then
        TaskVehicleDriveToCoord(driver, vehicle, playerCoords.x, playerCoords.y, playerCoords.z, backupType == 'code3' and 32.0 or 22.0, 0, GetEntityModel(vehicle), 786603, 6.0, true)
    end
end

RegisterNetEvent('clp_lspdfr:client:backupRequested', function(requestId, backupType, backupConfig)
    backupConfig = backupConfig or Config.BackupTypes.patrol
    local vehicleHash = C.ResolveVehicleModel(backupConfig.vehicle or 'patrol')
    if not vehicleHash then return end
    local spawn = spawnPoint()
    local vehicle = CreateVehicle(vehicleHash, spawn.x, spawn.y, spawn.z, GetEntityHeading(PlayerPedId()), true, true)
    C.TrackEntity(vehicle, 'backup_vehicle')
    SetVehicleOnGroundProperly(vehicle)
    SetVehicleSiren(vehicle, backupType == 'code3' or backupType == 'swat' or backupType == 'air')

    for seat = -1, math.max(0, (backupConfig.units or 1) - 1) do
        local pedHash = C.ResolvePedModel(backupConfig.vehicle == 'ems' and 'medics' or (backupConfig.vehicle == 'fire' and 'firefighters' or 'officers'))
        local ped = CreatePedInsideVehicle(vehicle, 4, pedHash, seat, true, true)
        C.TrackEntity(ped, 'backup_ped')
        SetPedKeepTask(ped, true)
        if backupConfig.armed then
            GiveWeaponToPed(ped, GetHashKey('WEAPON_CARBINERIFLE'), 120, false, true)
        end
    end

    C.backupUnits[requestId] = {
        id = requestId,
        type = backupType,
        state = 'enroute',
        vehicle = vehicle,
    }
    C.AddBlip(vehicle, backupType == 'air' and 43 or 56, backupType == 'ems' and 2 or 3, backupConfig.label or 'Unterstuetzung', false)
    C.Notify(('Unterstuetzung unterwegs: %s'):format(backupConfig.label or backupType), 'info')
    driveToScene(vehicle, backupType)

    if backupType == 'tow' and C.currentTrafficVehicle then
        CreateThread(function()
            Wait(12000)
            if DoesEntityExist(C.currentTrafficVehicle) then DeleteEntity(C.currentTrafficVehicle) end
            C.currentTrafficVehicle = nil
        end)
    elseif backupType == 'transport' and C.currentTrafficPed then
        CreateThread(function()
            Wait(9000)
            if DoesEntityExist(C.currentTrafficPed) then DeleteEntity(C.currentTrafficPed) end
            C.currentTrafficPed = nil
        end)
    elseif backupType == 'ems' then
        C.Notify('Rettungsdienst behandelt verletzte Personen.', 'info')
    end
end)
