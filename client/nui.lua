local C = LSPDFR.Client

local function publicTrafficStop()
    local stop = C.trafficStop
    if not stop then return nil end
    if stop.public then
        local copy = {}
        for k, v in pairs(stop.public) do copy[k] = v end
        copy.state = stop.state or copy.state
        copy.marked = C.markedVehicle and {
            plate = C.markedVehicle.plate,
            distance = C.markedVehicle.distance,
            model = C.markedVehicle.modelLabel,
        } or nil
        return copy
    end
    return {
        id = stop.id,
        plate = stop.plate,
        state = stop.state,
        behavior = stop.behavior,
        profile = stop.driverProfile,
        vehicle = stop.profile,
        checks = stop.checks or {},
    }
end

local function markedPayload()
    if not C.markedVehicle then return nil end
    return {
        plate = C.markedVehicle.plate,
        model = C.markedVehicle.modelLabel,
        distance = C.markedVehicle.distance,
        profile = C.markedVehicle.profile,
    }
end

function C.SyncNui()
    SendNUIMessage({
        action = 'sync',
        state = C.state,
        activeCallout = C.activeCallout,
        trafficStop = publicTrafficStop(),
        dispatchOffer = C.dispatchOffer,
        markedVehicle = markedPayload(),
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
            C.SyncNui()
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

local function annotateCoords(payload)
    payload.coords = C.CoordsPayload()
end

local NEEDS_COORDS = {
    ['dispatch:request'] = true,
    ['patrol:pulse'] = true,
    ['callout:phase'] = true,
    ['callout:code4'] = true,
    ['callout:backup'] = true,
    ['traffic:action'] = true,
    ['traffic:start'] = true,
    ['traffic:plateCheck'] = true,
    ['traffic:state'] = true,
    ['evidence:add'] = true,
    ['reports:create'] = true,
}

local function ensureStopId(payload)
    if not payload.stopId and C.trafficStop then payload.stopId = C.trafficStop.id end
end

RegisterNUICallback('api', function(data, cb)
    data = data or {}
    local payload = data.payload or {}
    local action = data.action

    if action == 'traffic:start' then
        if not C.markedVehicle and C.RescanMarkedVehicle then C.RescanMarkedVehicle() end
        if C.StartMarkedTrafficStop then C.StartMarkedTrafficStop() end
        cb({ ok = true })
        return
    end

    if action == 'traffic:plateCheck' and (not payload.plate or payload.plate == '') then
        if C.markedVehicle and C.markedVehicle.plate ~= '' then
            payload.plate = C.markedVehicle.plate
            payload.model = C.markedVehicle.model
            payload.modelLabel = C.markedVehicle.modelLabel
        end
    end

    if action == 'scanner:mark' then
        if C.RescanMarkedVehicle then C.RescanMarkedVehicle() end
        cb({ ok = true })
        return
    end
    if action == 'scanner:clear' then
        if C.ClearMarkedVehicle then C.ClearMarkedVehicle(false) end
        cb({ ok = true })
        return
    end

    if action == 'traffic:action' or action == 'traffic:state' then ensureStopId(payload) end
    if NEEDS_COORDS[action] then annotateCoords(payload) end

    C.Api(action, payload, function(resp)
        resp = resp or { ok = false }
        if resp.state then C.ApplyState(resp.state) end
        if resp.callout then C.activeCallout = resp.callout end
        if resp.trafficStop ~= nil then
            if resp.trafficStop == false or resp.trafficStop == nil then
                if C.ClearLocalTrafficStop then C.ClearLocalTrafficStop() else C.trafficStop = nil end
            else
                local incoming = resp.trafficStop
                if C.trafficStop and incoming.id and C.trafficStop.id == incoming.id then
                    C.trafficStop.public = incoming
                    C.trafficStop.plate = incoming.plate or C.trafficStop.plate
                    C.trafficStop.state = incoming.state or C.trafficStop.state
                    C.trafficStop.behavior = incoming.behavior or C.trafficStop.behavior
                    C.trafficStop.profile = incoming.vehicle or C.trafficStop.profile
                    C.trafficStop.driverProfile = incoming.profile or C.trafficStop.driverProfile
                else
                    C.trafficStop = C.trafficStop or {}
                    C.trafficStop.id = incoming.id
                    C.trafficStop.public = incoming
                    C.trafficStop.plate = incoming.plate
                    C.trafficStop.state = incoming.state
                    C.trafficStop.behavior = incoming.behavior
                    C.trafficStop.profile = incoming.vehicle
                    C.trafficStop.driverProfile = incoming.profile
                end
            end
        end
        if resp.offer ~= nil then C.dispatchOffer = resp.offer end
        if resp.message then C.Notify(resp.message, resp.ok and 'info' or 'error') end
        if not resp.ok and resp.error then C.Notify(C.ErrorText(resp.error), 'error') end
        C.SyncNui()
        cb(resp)
    end)
end)

RegisterNetEvent('clp_lspdfr:client:openTablet', function()
    C.OpenTablet('dashboard')
end)

RegisterNetEvent('clp_lspdfr:client:plateCheckResult', function(result)
    if not result or not result.ok then return end
    if C.markedVehicle and C.markedVehicle.plate == (result.plate or '') then
        C.markedVehicle.profile = result.profile
    end
    SendNUIMessage({ action = 'scanner:plate', plate = result.plate, profile = result.profile, driver = result.driver })
end)
