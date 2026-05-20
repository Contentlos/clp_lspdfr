local C = LSPDFR.Client

local function groundCoords(coords)
    local x, y, z = coords.x, coords.y, coords.z + 35.0
    local found, groundZ = GetGroundZFor_3dCoord(x, y, z, false)
    if found then z = groundZ + 0.2 else z = coords.z end
    return vector3(x, y, z)
end

local function spawnSuspectVehicle(callout, coords)
    local hash = C.RequestModel('oracle', 'vehicle') or C.RequestModel('asea', 'vehicle')
    if not hash then return nil, nil end
    local vehicle = CreateVehicle(hash, coords.x, coords.y, coords.z, math.random(0, 360) + 0.0, true, true)
    C.TrackEntity(vehicle, 'callout_vehicle')
    SetVehicleOnGroundProperly(vehicle)
    SetVehicleNumberPlateText(vehicle, callout.data and callout.data.plate or ('CLP' .. math.random(100, 999)))
    local pedHash = C.ResolvePedModel('suspects')
    local ped = CreatePedInsideVehicle(vehicle, 4, pedHash, -1, true, true)
    C.TrackEntity(ped, 'callout_suspect')
    SetPedKeepTask(ped, true)
    return vehicle, ped
end

local function spawnSuspectPed(callout, coords)
    local pedHash = C.ResolvePedModel('suspects')
    local ped = CreatePed(4, pedHash, coords.x, coords.y, coords.z, math.random(0, 360) + 0.0, true, true)
    C.TrackEntity(ped, 'callout_suspect')
    SetPedKeepTask(ped, true)
    if callout.type == 'shots_fired' or callout.type == 'robbery' or callout.type == 'officer_needs_help' then
        GiveWeaponToPed(ped, GetHashKey('WEAPON_PISTOL'), 60, false, true)
        SetPedCombatAttributes(ped, 46, true)
    elseif callout.type == 'wanted_person' then
        TaskWanderStandard(ped, 10.0, 10)
    else
        TaskStartScenarioInPlace(ped, 'WORLD_HUMAN_STAND_MOBILE', 0, true)
    end
    return ped
end

local function spawnWitness(coords)
    local pedHash = C.ResolvePedModel('suspects')
    local witnessCoords = GetOffsetFromCoordAndHeadingInWorldCoords(coords.x, coords.y, coords.z, math.random(0, 360) + 0.0, 2.0, 2.0, 0.0)
    local ped = CreatePed(4, pedHash, witnessCoords.x, witnessCoords.y, witnessCoords.z, 0.0, true, true)
    C.TrackEntity(ped, 'callout_witness')
    TaskStartScenarioInPlace(ped, 'WORLD_HUMAN_STAND_MOBILE', 0, true)
    return ped
end

function C.SpawnCallout(callout)
    C.CleanupEntities()
    if not callout or not callout.coords then return end
    C.activeCallout = callout
    local coords = groundCoords(callout.coords)
    C.AddBlip(coords, 161, callout.priority == 1 and 1 or 3, callout.title or 'Einsatz', true)

    if callout.type == 'traffic_stop' then
        C.Notify('Funk hat eine Verkehrskontrolle markiert. Nutze ein KI-Fahrzeug in der Naehe.', 'info')
        return
    end

    if callout.type == 'stolen_vehicle' or callout.type == 'impaired_driver' then
        local vehicle, ped = spawnSuspectVehicle(callout, coords)
        if vehicle and ped then
            C.AddBlip(vehicle, 225, 1, callout.title, true)
            TaskVehicleDriveWander(ped, vehicle, callout.type == 'stolen_vehicle' and 38.0 or 16.0, 786603)
        end
        return
    end

    if callout.type == 'traffic_accident' then
        local vehicle = spawnSuspectVehicle(callout, coords)
        if vehicle then
            SetVehicleEngineHealth(vehicle, 180.0)
            SetVehicleBodyHealth(vehicle, 350.0)
            SetVehicleUndriveable(vehicle, true)
        end
        spawnWitness(coords)
        return
    end

    local suspect = spawnSuspectPed(callout, coords)
    if suspect then C.AddBlip(suspect, 280, callout.priority == 1 and 1 or 5, callout.title, true) end
    if callout.spawn and callout.spawn.witnessPed then spawnWitness(coords) end
end

RegisterNetEvent('clp_lspdfr:client:syncActiveCallout', function(callout)
    if callout then
        C.SpawnCallout(callout)
    else
        C.activeCallout = nil
        if C.SyncNui then C.SyncNui() end
    end
end)

RegisterNetEvent('clp_lspdfr:client:cleanupCallout', function(_, outcome)
    C.activeCallout = nil
    C.dispatchOffer = nil
    C.CleanupEntities()
    if outcome then C.Notify('Code 4: Lage beendet.', 'success') end
    if C.SyncNui then C.SyncNui() end
end)
