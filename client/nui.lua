local C = LSPDFR.Client

function C.SyncNui()
    SendNUIMessage({
        action = 'sync',
        state = C.state,
        activeCallout = C.activeCallout,
        trafficStop = C.trafficStop,
        dispatchOffer = C.dispatchOffer,
    })
end

function C.OpenTablet(tab)
    C.Api('bootstrap', {}, function(resp)
        if resp.ok then
            C.config = resp.config
            C.ApplyState(resp.state)
            SendNUIMessage({ action = 'config', config = resp.config })
            SendNUIMessage({ action = 'open', tab = tab or 'dashboard' })
            SetNuiFocus(true, true)
            C.tabletOpen = true
        else
            C.Notify(C.ErrorText(resp.error), 'error')
        end
    end)
end

function C.CloseTablet()
    SetNuiFocus(false, false)
    C.tabletOpen = false
    SendNUIMessage({ action = 'close' })
end

RegisterNUICallback('close', function(_, cb)
    C.CloseTablet()
    cb({ ok = true })
end)

RegisterNUICallback('api', function(data, cb)
    data = data or {}
    local payload = data.payload or {}
    local action = data.action
    if action == 'dispatch:request'
        or action == 'patrol:pulse'
        or action == 'callout:phase'
        or action == 'callout:code4'
        or action == 'callout:backup'
        or action == 'traffic:action'
        or action == 'evidence:add'
        or action == 'reports:create'
    then
        payload.coords = C.CoordsPayload()
    end

    C.Api(action, payload, function(resp)
        if resp.state then C.ApplyState(resp.state) end
        if resp.callout then C.activeCallout = resp.callout end
        if resp.trafficStop ~= nil then C.trafficStop = resp.trafficStop end
        if resp.offer ~= nil then C.dispatchOffer = resp.offer end
        if resp.message then C.Notify(resp.message, resp.ok and 'info' or 'error') end
        if not resp.ok then C.Notify(C.ErrorText(resp.error), 'error') end
        C.SyncNui()
        cb(resp)
    end)
end)

RegisterNetEvent('clp_lspdfr:client:openTablet', function()
    C.OpenTablet('dashboard')
end)
