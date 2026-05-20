local C = LSPDFR.Client

function C.RemoveTargets()
    if C.OxTargetReady() then
        local target = exports[Config.Target.resource or 'ox_target']
        pcall(function()
            target:removeGlobalVehicle({ 'clp_lspdfr_vehicle_stop', 'clp_lspdfr_vehicle_tow', 'clp_lspdfr_vehicle_backup' })
            target:removeGlobalPed({ 'clp_lspdfr_ped_secure', 'clp_lspdfr_ped_arrest', 'clp_lspdfr_ped_transport' })
        end)
        for _, zoneId in ipairs(C.targetZones) do
            pcall(function() target:removeZone(zoneId) end)
        end
    end
    C.targetZones = {}
end

local function startDuty(station)
    TriggerServerEvent('clp_lspdfr:server:startDuty', {
        department = station.department or 'lspd',
        patrolZone = station.patrolZone or 'city',
    })
    Wait(250)
    C.Api('bootstrap', {}, function(resp)
        if resp.ok then C.ApplyState(resp.state) end
    end)
end

function C.RegisterDutyTargets()
    if not C.OxTargetReady() then
        C.Notify('ox_target nicht gestartet. LSPDFR nutzt nur das Tablet als Ausweichbedienung.', 'error')
        return
    end
    local target = exports[Config.Target.resource or 'ox_target']
    for _, station in ipairs(Config.Target.stations or {}) do
        local zoneId = target:addSphereZone({
            coords = station.coords,
            radius = Config.Target.stationRadius,
            debug = Config.Debug,
            options = {
                {
                    name = 'clp_lspdfr_station_tablet_' .. station.id,
                    icon = 'fa-solid fa-tablet-screen-button',
                    label = 'LSPDFR-Tablet',
                    distance = Config.Target.stationDistance,
                    onSelect = function() C.OpenTablet('dashboard') end,
                },
                {
                    name = 'clp_lspdfr_station_duty_start_' .. station.id,
                    icon = 'fa-solid fa-user-shield',
                    label = 'Dienst starten',
                    distance = Config.Target.stationDistance,
                    canInteract = function() return not C.IsOnDuty() end,
                    onSelect = function() startDuty(station) end,
                },
                {
                    name = 'clp_lspdfr_station_duty_end_' .. station.id,
                    icon = 'fa-solid fa-right-from-bracket',
                    label = 'Dienst beenden',
                    distance = Config.Target.stationDistance,
                    canInteract = function() return C.IsOnDuty() end,
                    onSelect = function()
                        TriggerServerEvent('clp_lspdfr:server:endDuty')
                        Wait(250)
                        C.Api('bootstrap', {}, function(resp)
                            if resp.ok then C.ApplyState(resp.state) end
                        end)
                    end,
                },
                {
                    name = 'clp_lspdfr_station_dispatch_' .. station.id,
                    icon = 'fa-solid fa-tower-broadcast',
                    label = 'Funkauftrag anfragen',
                    distance = Config.Target.stationDistance,
                    canInteract = function() return C.IsOnDuty() and not C.HasActiveCallout() end,
                    onSelect = function()
                        C.Api('dispatch:request', { coords = C.CoordsPayload() }, function(resp)
                            if not resp.ok then C.Notify(C.ErrorText(resp.error), 'error') end
                        end)
                    end,
                },
                {
                    name = 'clp_lspdfr_station_admin_' .. station.id,
                    icon = 'fa-solid fa-screwdriver-wrench',
                    label = 'Admin-Ersteller',
                    distance = Config.Target.stationDistance,
                    canInteract = function() return C.state and C.state.admin == true end,
                    onSelect = function() C.OpenTablet('admin') end,
                },
            },
        })
        C.targetZones[#C.targetZones + 1] = zoneId
    end
end

RegisterCommand(Config.Commands.tablet, function()
    C.OpenTablet('dashboard')
end, false)

RegisterCommand('clp_lspdfr_tablet_key', function()
    C.OpenTablet('dashboard')
end, false)

RegisterKeyMapping('clp_lspdfr_tablet_key', 'CLP LSPDFR-Tablet', 'keyboard', Config.Keybinds.tablet)

CreateThread(function()
    Wait(600)
    C.RegisterDutyTargets()
end)
