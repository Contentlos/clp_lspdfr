local C = LSPDFR.Client

local function sendDispatchHud()
    SendNUIMessage({ action = 'dispatch', offer = C.dispatchOffer, activeCallout = C.activeCallout })
end

function C.AcceptDispatch()
    C.Api('dispatch:accept', { offerId = C.dispatchOffer and C.dispatchOffer.id or nil }, function(resp)
        if not resp.ok then
            C.Notify(C.ErrorText(resp.error), 'error')
        end
    end)
end

function C.RejectDispatch()
    C.Api('dispatch:reject', {}, function(resp)
        if not resp.ok then C.Notify(C.ErrorText(resp.error), 'error') end
    end)
end

function C.MarkCode4()
    if C.trafficStop then
        C.Api('traffic:action', { action = 'release', stopId = C.trafficStop.id, coords = C.CoordsPayload() }, function(resp)
            if not resp.ok then C.Notify(C.ErrorText(resp.error), 'error') end
        end)
        return
    end
    C.Api('callout:code4', { coords = C.CoordsPayload() }, function(resp)
        if not resp.ok then C.Notify(C.ErrorText(resp.error), 'error') end
    end)
end

RegisterNetEvent('clp_lspdfr:client:dispatchOffer', function(offer)
    C.dispatchOffer = offer
    C.Notify(('[FUNK] %s | %s | Prioritaet %s'):format(offer.title, offer.locationLabel, offer.priority), 'info')
    sendDispatchHud()
    if C.SyncNui then C.SyncNui() end
end)

RegisterNetEvent('clp_lspdfr:client:dispatchClear', function()
    C.dispatchOffer = nil
    sendDispatchHud()
    if C.SyncNui then C.SyncNui() end
end)

RegisterCommand('clp_lspdfr_accept_dispatch', function()
    if C.dispatchOffer then C.AcceptDispatch() end
end, false)

RegisterCommand('clp_lspdfr_reject_dispatch', function()
    if C.dispatchOffer then C.RejectDispatch() end
end, false)

RegisterCommand('clp_lspdfr_code4', function()
    if C.IsOnDuty() then C.MarkCode4() end
end, false)

RegisterKeyMapping('clp_lspdfr_accept_dispatch', 'LSPDFR Funkauftrag annehmen', 'keyboard', Config.Keybinds.acceptDispatch)
RegisterKeyMapping('clp_lspdfr_reject_dispatch', 'LSPDFR Funkauftrag ablehnen', 'keyboard', Config.Keybinds.rejectDispatch)
RegisterKeyMapping('clp_lspdfr_code4', 'LSPDFR Code 4', 'keyboard', Config.Keybinds.code4)

CreateThread(function()
    while true do
        Wait(Config.Patrol.pulseIntervalMs)
        if C.IsOnDuty()
            and not C.activeCallout
            and not C.trafficStop
            and not C.dispatchOffer
            and C.state.duty.availableForCalls
        then
            C.Api('patrol:pulse', { coords = C.CoordsPayload() }, function(resp)
                if resp.ok and resp.offer then
                    C.dispatchOffer = resp.offer
                    sendDispatchHud()
                end
            end)
        end
    end
end)
