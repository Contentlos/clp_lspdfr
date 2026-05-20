local C = LSPDFR.Client

C.scanner = C.scanner or {
    enabled = false,
    lastScan = 0,
    drawThread = false,
}

C.markedVehicle = C.markedVehicle or nil

local EMERGENCY_VEHICLE_CLASS = 18

local function scannerConfig()
    return Config.TrafficScanner or {}
end

local function isEmergencyVehicle(vehicle)
    if not DoesEntityExist(vehicle) then return false end
    return GetVehicleClass(vehicle) == EMERGENCY_VEHICLE_CLASS
end

local function isAcceptableDriver(driver)
    if not driver or driver == 0 then return false end
    if IsPedAPlayer(driver) and not (Config.Access and Config.Access.playerRpMode) then return false end
    if scannerConfig().ignoreDeadDrivers ~= false and IsEntityDead(driver) then return false end
    return true
end

local function vehicleHasDriver(vehicle)
    local driver = GetPedInVehicleSeat(vehicle, -1)
    if scannerConfig().ignoreEmptyVehicles ~= false and (not driver or driver == 0) then return false end
    return driver
end

local function readableModel(vehicle)
    local hash = GetEntityModel(vehicle)
    local name = GetDisplayNameFromVehicleModel(hash)
    if name and name ~= '' and name ~= 'CARNOTFOUND' then
        local label = GetLabelText(name)
        if label and label ~= 'NULL' and label ~= '' then return label end
        return name
    end
    return tostring(hash)
end

local function plateOf(vehicle)
    local raw = GetVehicleNumberPlateText(vehicle) or ''
    return (raw:gsub('^%s+', ''):gsub('%s+$', ''))
end

function C.GetNearestNpcVehicleInFront(maxDistance, maxAngle)
    local cfg = scannerConfig()
    maxDistance = maxDistance or cfg.maxDistance or 45.0
    maxAngle = maxAngle or cfg.maxAngle or 35.0

    local playerPed = PlayerPedId()
    local playerVeh = GetVehiclePedIsIn(playerPed, false)
    local playerCoords = GetEntityCoords(playerPed)
    local forward = GetEntityForwardVector(playerPed)

    local pool = GetGamePool('CVehicle')
    local bestVehicle = nil
    local bestScore = 1e9

    for i = 1, #pool do
        local vehicle = pool[i]
        if vehicle ~= 0 and DoesEntityExist(vehicle) and vehicle ~= playerVeh then
            local driver = vehicleHasDriver(vehicle)
            if driver and isAcceptableDriver(driver) then
                if not (cfg.ignoreEmergencyVehicles and isEmergencyVehicle(vehicle)) then
                    local coords = GetEntityCoords(vehicle)
                    local distance = #(playerCoords - coords)
                    if distance <= maxDistance then
                        local dx = coords.x - playerCoords.x
                        local dy = coords.y - playerCoords.y
                        local dz = coords.z - playerCoords.z
                        local length = math.sqrt(dx * dx + dy * dy + dz * dz)
                        if length > 0.0 then
                            local nx, ny, nz = dx / length, dy / length, dz / length
                            local dot = forward.x * nx + forward.y * ny + forward.z * nz
                            if dot > 0 then
                                local angle = math.deg(math.acos(math.min(1.0, math.max(-1.0, dot))))
                                if angle <= maxAngle then
                                    local score = distance + angle * 0.6
                                    if score < bestScore then
                                        bestScore = score
                                        bestVehicle = vehicle
                                    end
                                end
                            end
                        end
                    end
                end
            end
        end
    end

    return bestVehicle
end

local function spawnMarkedBlip(vehicle)
    if not C.markedBlip then
        local cfg = scannerConfig()
        local blip = AddBlipForEntity(vehicle)
        SetBlipSprite(blip, cfg.blipSprite or 225)
        SetBlipColour(blip, cfg.blipColor or 5)
        SetBlipScale(blip, 0.85)
        SetBlipAsShortRange(blip, true)
        BeginTextCommandSetBlipName('STRING')
        AddTextComponentString('Markiertes Fahrzeug')
        EndTextCommandSetBlipName(blip)
        C.markedBlip = blip
    end
end

local function removeMarkedBlip()
    if C.markedBlip then
        if DoesBlipExist(C.markedBlip) then RemoveBlip(C.markedBlip) end
        C.markedBlip = nil
    end
end

local function sendHud()
    if not scannerConfig().drawPlateHud then return end
    SendNUIMessage({
        action = 'scanner',
        marked = C.markedVehicle and {
            plate = C.markedVehicle.plate,
            model = C.markedVehicle.modelLabel,
            distance = math.floor((C.markedVehicle.distance or 0.0) * 10.0 + 0.5) / 10.0,
            expiresInMs = math.max(0, (C.markedVehicle.expiresAt or 0) - GetGameTimer()),
        } or nil,
    })
end

local function startDrawThread()
    if C.scanner.drawThread then return end
    C.scanner.drawThread = true
    CreateThread(function()
        while C.markedVehicle do
            local cfg = scannerConfig()
            local vehicle = C.markedVehicle and C.markedVehicle.entity
            if not vehicle or not DoesEntityExist(vehicle) then
                C.ClearMarkedVehicle()
                break
            end
            local driver = GetPedInVehicleSeat(vehicle, -1)
            if not driver or driver == 0 or IsEntityDead(driver) then
                C.ClearMarkedVehicle()
                break
            end
            if GetGameTimer() > (C.markedVehicle.expiresAt or 0) and not (C.trafficStop and C.trafficStop.vehicle == vehicle) then
                C.ClearMarkedVehicle()
                break
            end

            local coords = GetEntityCoords(vehicle)
            local playerCoords = GetEntityCoords(PlayerPedId())
            C.markedVehicle.distance = #(playerCoords - coords)

            if cfg.drawMarker then
                local color = cfg.markerColor or { r = 255, g = 200, b = 0, a = 140 }
                DrawMarker(
                    cfg.markerType or 1,
                    coords.x, coords.y, coords.z + (cfg.markerHeight or 1.0),
                    0.0, 0.0, 0.0,
                    0.0, 0.0, 0.0,
                    cfg.markerSize or 1.0, cfg.markerSize or 1.0, 0.5,
                    color.r or 255, color.g or 200, color.b or 0, color.a or 140,
                    false, true, 2, false, nil, nil, false
                )
            end

            Wait(0)
        end
        C.scanner.drawThread = false
    end)
end

function C.MarkVehicle(vehicle)
    local cfg = scannerConfig()
    if not C.IsOnDuty() then
        C.Notify(_U('not_on_duty'), 'error')
        return false
    end
    if cfg.requirePoliceVehicle then
        local playerVeh = GetVehiclePedIsIn(PlayerPedId(), false)
        if not playerVeh or playerVeh == 0 or GetVehicleClass(playerVeh) ~= EMERGENCY_VEHICLE_CLASS then
            C.Notify('Nur aus Polizeifahrzeug verfuegbar.', 'error')
            return false
        end
    end

    if not vehicle or vehicle == 0 or not DoesEntityExist(vehicle) then
        C.Notify(_U('traffic_stop_no_vehicle'), 'error')
        return false
    end
    if not IsEntityAVehicle(vehicle) then
        C.Notify(_U('traffic_stop_no_vehicle'), 'error')
        return false
    end

    local driver = GetPedInVehicleSeat(vehicle, -1)
    if not driver or driver == 0 then
        C.Notify(_U('traffic_stop_no_driver'), 'error')
        return false
    end
    if IsPedAPlayer(driver) and not (Config.Access and Config.Access.playerRpMode) then
        C.Notify(_U('player_target_blocked'), 'error')
        return false
    end
    if cfg.ignoreDeadDrivers ~= false and IsEntityDead(driver) then
        C.Notify(_U('traffic_stop_dead_driver'), 'error')
        return false
    end

    removeMarkedBlip()
    local coords = GetEntityCoords(vehicle)
    local distance = #(GetEntityCoords(PlayerPedId()) - coords)

    C.markedVehicle = {
        entity = vehicle,
        netId = NetworkGetEntityIsNetworked(vehicle) and NetworkGetNetworkIdFromEntity(vehicle) or nil,
        plate = plateOf(vehicle),
        model = tostring(GetEntityModel(vehicle)),
        modelLabel = readableModel(vehicle),
        distance = distance,
        markedAt = GetGameTimer(),
        expiresAt = GetGameTimer() + (cfg.markedExpireMs or 12000),
    }

    spawnMarkedBlip(vehicle)
    startDrawThread()
    sendHud()
    C.Notify(_U('traffic_stop_marked', C.markedVehicle.plate ~= '' and C.markedVehicle.plate or '?', distance), 'success')
    return true
end

function C.ClearMarkedVehicle(silent)
    if not C.markedVehicle then
        if not silent then C.Notify(_U('traffic_stop_cleared'), 'info') end
        sendHud()
        return false
    end
    removeMarkedBlip()
    C.markedVehicle = nil
    sendHud()
    if not silent then C.Notify(_U('traffic_stop_cleared'), 'info') end
    return true
end

function C.RescanMarkedVehicle()
    local vehicle = C.GetNearestNpcVehicleInFront()
    if not vehicle then
        C.Notify(_U('traffic_stop_no_vehicle'), 'error')
        return false
    end
    return C.MarkVehicle(vehicle)
end

function C.GetMarkedVehicle()
    return C.markedVehicle
end

function C.RefreshMarkedVehicleExpiry()
    if not C.markedVehicle then return end
    C.markedVehicle.expiresAt = GetGameTimer() + (scannerConfig().markedExpireMs or 12000)
end

function C.RunMarkedPlateCheck()
    if not C.IsOnDuty() then
        C.Notify(_U('not_on_duty'), 'error')
        return
    end
    local marked = C.markedVehicle
    if not marked or not marked.entity or not DoesEntityExist(marked.entity) then
        C.Notify(_U('traffic_stop_no_marked'), 'error')
        return
    end
    C.RefreshMarkedVehicleExpiry()
    local plate = marked.plate ~= '' and marked.plate or plateOf(marked.entity)
    C.Notify(_U('plate_check_running'), 'info')
    C.Api('traffic:plateCheck', {
        plate = plate,
        model = marked.model,
        modelLabel = marked.modelLabel,
        vehicleNetId = marked.netId,
        coords = C.CoordsPayload(),
    }, function(resp)
        if not resp.ok then
            C.Notify(C.ErrorText(resp.error), 'error')
            return
        end
        local profile = resp.profile or {}
        C.markedVehicle.profile = profile
        local registration = profile.registrationStatus or 'unbekannt'
        local insurance = profile.insuranceStatus or 'unbekannt'
        C.Notify(_U('plate_check_result', plate, registration, insurance), 'info')
        if profile.stolen then
            C.Notify(_U('plate_check_stolen'), 'error')
        end
        if profile.bolo then
            C.Notify(_U('plate_check_bolo', plate), 'error')
        end
        if not profile.stolen and not profile.bolo and registration == 'valid' and insurance == 'valid' then
            C.Notify(_U('plate_check_clear'), 'success')
        end
        SendNUIMessage({ action = 'scanner:plate', plate = plate, profile = profile })
    end)
end

local function ensureScannerLoop()
    if C.scanner.enabled then return end
    C.scanner.enabled = true
    CreateThread(function()
        while true do
            local cfg = scannerConfig()
            local sleep = cfg.updateMs or 350
            if cfg.enabled == false then sleep = 1500 end
            if C.IsOnDuty() and cfg.enabled ~= false then
                if C.markedVehicle then
                    local vehicle = C.markedVehicle.entity
                    if not vehicle or not DoesEntityExist(vehicle) then
                        C.ClearMarkedVehicle(true)
                    else
                        local driver = GetPedInVehicleSeat(vehicle, -1)
                        if not driver or driver == 0 or IsEntityDead(driver) then
                            C.ClearMarkedVehicle(true)
                        else
                            C.markedVehicle.distance = #(GetEntityCoords(PlayerPedId()) - GetEntityCoords(vehicle))
                            sendHud()
                        end
                    end
                end
            else
                if C.markedVehicle then C.ClearMarkedVehicle(true) end
            end
            Wait(sleep)
        end
    end)
end

CreateThread(function()
    Wait(700)
    ensureScannerLoop()
end)

RegisterCommand('clp_lspdfr_scan_vehicle', function()
    if not C.IsOnDuty() then C.Notify(_U('not_on_duty'), 'error') return end
    if (GetGameTimer() - (C.scanner.lastScan or 0)) < (scannerConfig().rescanGraceMs or 250) then return end
    C.scanner.lastScan = GetGameTimer()
    C.RescanMarkedVehicle()
end, false)

RegisterCommand('clp_lspdfr_clear_marked', function()
    C.ClearMarkedVehicle(false)
end, false)

RegisterCommand('clp_lspdfr_plate_check', function()
    C.RunMarkedPlateCheck()
end, false)

RegisterKeyMapping('clp_lspdfr_scan_vehicle', 'LSPDFR Fahrzeug scannen', 'keyboard', (Config.TrafficScanner and Config.TrafficScanner.scanKey) or 'LMENU')
RegisterKeyMapping('clp_lspdfr_clear_marked', 'LSPDFR Markierung loeschen', 'keyboard', (Config.TrafficScanner and Config.TrafficScanner.clearKey) or 'BACK')
RegisterKeyMapping('clp_lspdfr_plate_check', 'LSPDFR Kennzeichen pruefen', 'keyboard', (Config.TrafficScanner and Config.TrafficScanner.checkPlateKey) or 'G')

AddEventHandler('clp_lspdfr:client:markVehicle', function(entity)
    if entity and DoesEntityExist(entity) then
        C.MarkVehicle(entity)
    else
        C.RescanMarkedVehicle()
    end
end)
RegisterNetEvent('clp_lspdfr:client:markVehicle')

AddEventHandler('clp_lspdfr:client:clearMarkedVehicle', function()
    C.ClearMarkedVehicle(false)
end)
RegisterNetEvent('clp_lspdfr:client:clearMarkedVehicle')

AddEventHandler('clp_lspdfr:client:runPlateCheck', function()
    C.RunMarkedPlateCheck()
end)
RegisterNetEvent('clp_lspdfr:client:runPlateCheck')

exports('MarkVehicle', function(entity) return C.MarkVehicle(entity) end)
exports('GetMarkedVehicle', function() return C.markedVehicle end)
exports('ClearMarkedVehicle', function() return C.ClearMarkedVehicle(true) end)
exports('RunPlateCheck', function() return C.RunMarkedPlateCheck() end)
