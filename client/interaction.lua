local C = LSPDFR.Client

local function arrestCurrent()
    if C.ReactToArrest then C.ReactToArrest(C.currentTrafficPed) end
    if C.trafficStop then
        C.Api('traffic:action', { action = 'arrest', stopId = C.trafficStop.id, charges = { 'resisting' }, sentence = 10, coords = C.CoordsPayload() }, function(resp)
            if not resp.ok then C.Notify(C.ErrorText(resp.error), 'error') end
        end)
    elseif C.activeCallout then
        C.Api('callout:phase', { calloutId = C.activeCallout.id, coords = C.CoordsPayload() })
    else
        C.Notify('Keine passende Interaktion aktiv.', 'error')
    end
end

function C.RegisterPedTargets()
    if not C.OxTargetReady() then return end
    local target = exports[Config.Target.resource or 'ox_target']
    target:addGlobalPed({
        {
            name = 'clp_lspdfr_ped_secure',
            icon = 'fa-solid fa-handcuffs',
            label = 'Person sichern',
            distance = Config.Target.pedDistance,
            canInteract = function(entity) return C.IsOnDuty() and C.IsNpcPed(entity) end,
            onSelect = function(data)
                C.currentTrafficPed = data.entity
                if C.SecureCurrentPed then C.SecureCurrentPed() end
            end,
        },
        {
            name = 'clp_lspdfr_ped_arrest',
            icon = 'fa-solid fa-file-signature',
            label = 'Festnahme protokollieren',
            distance = Config.Target.pedDistance,
            canInteract = function(entity) return C.IsOnDuty() and C.IsNpcPed(entity) and (C.trafficStop or C.activeCallout) end,
            onSelect = function(data)
                C.currentTrafficPed = data.entity
                arrestCurrent()
            end,
        },
        {
            name = 'clp_lspdfr_ped_transport',
            icon = 'fa-solid fa-van-shuttle',
            label = 'Transport anfordern',
            distance = Config.Target.pedDistance,
            canInteract = function(entity) return C.IsOnDuty() and C.IsNpcPed(entity) and (C.trafficStop or C.activeCallout) end,
            onSelect = function()
                C.Api('callout:backup', { backupType = 'transport', coords = C.CoordsPayload() })
            end,
        },
    })
end

RegisterCommand('clp_lspdfr_interact_key', function()
    if C.trafficStop then
        if C.SecureCurrentPed and C.SecureCurrentPed() then return end
    end
    C.Notify('Keine passende Personen-Interaktion in Reichweite.', 'error')
end, false)

RegisterKeyMapping('clp_lspdfr_interact_key', 'LSPDFR Interaktion', 'keyboard', Config.Keybinds.interact)

CreateThread(function()
    Wait(1100)
    C.RegisterPedTargets()
end)
