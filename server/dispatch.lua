local U = LSPDFR.Utils
local S = LSPDFR.Server
local E = LSPDFR.Enums

local function pickCalloutForDuty(duty)
    local list = {}
    for _, definition in pairs(S.State.calloutTypes) do
        if not definition.patrolZones or definition.patrolZones[duty.patrolZone] then
            list[#list + 1] = definition
        end
    end
    return U.weightedPick(list)
end

function S.CreateDispatchOffer(source, coords, manual)
    local duty = S.GetDuty(source)
    if not duty then return nil, 'not_on_duty' end
    if duty.currentCallout or duty.trafficStop or not duty.availableForCalls then return nil, 'unit_unavailable' end

    local now = GetGameTimer()
    local cooldown = manual and Config.Patrol.manualOfferCooldownMs or Config.Patrol.ambientOfferCooldownMs
    local last = manual and duty.lastManualOffer or duty.lastAmbientOffer
    if now - (last or 0) < cooldown then return nil, 'rate_limited' end
    if not manual and math.random(1, 100) > Config.Patrol.offerChance then return nil, 'no_callouts' end

    local definition = pickCalloutForDuty(duty)
    if not definition then return nil, 'no_callouts' end
    local zone = S.ChooseZone(coords, duty.patrolZone)
    local callCoords = S.RandomCoords(zone, coords)
    local firstPhase = definition.phases and definition.phases[1] or nil
    local offerId = U.uuid('offer')
    local offer = {
        id = offerId,
        source = source,
        type = definition.id,
        definition = definition,
        zone = zone,
        coords = callCoords,
        createdAt = now,
        expiresAt = now + Config.Patrol.offerExpireMs,
    }
    offer.public = {
        id = offer.id,
        type = offer.type,
        title = definition.label,
        priority = definition.priority,
        locationLabel = zone and zone.label or 'Unbekannt',
        objective = firstPhase and firstPhase.objective or 'Einsatz annehmen.',
        coords = callCoords,
        expiresIn = math.floor(Config.Patrol.offerExpireMs / 1000),
    }

    S.State.dispatchOffers[source] = offer
    if manual then duty.lastManualOffer = now else duty.lastAmbientOffer = now end
    TriggerClientEvent('clp_lspdfr:client:dispatchOffer', source, offer.public)
    S.Audit(source, 'dispatch.offer', 'offer', offer.id, { type = offer.type, manual = manual == true })
    return offer
end

function S.AcceptDispatchOffer(source, payload)
    local duty = S.GetDuty(source)
    if not duty then return { ok = false, error = 'not_on_duty' } end
    local offer = S.State.dispatchOffers[source]
    if not offer then return { ok = false, error = 'no_dispatch_offer' } end
    if payload and payload.offerId and payload.offerId ~= offer.id then return { ok = false, error = 'bad_payload' } end
    if GetGameTimer() > offer.expiresAt then
        S.State.dispatchOffers[source] = nil
        TriggerClientEvent('clp_lspdfr:client:dispatchClear', source)
        return { ok = false, error = 'offer_expired' }
    end

    S.State.dispatchOffers[source] = nil
    TriggerClientEvent('clp_lspdfr:client:dispatchClear', source)
    return S.CreateCallout(source, offer.type, offer.coords, {
        zone = offer.zone,
        locationLabel = offer.zone and offer.zone.label or nil,
        data = { dispatchOffer = offer.id },
    })
end

function S.RejectDispatchOffer(source)
    local offer = S.State.dispatchOffers[source]
    if offer then
        S.Audit(source, 'dispatch.reject', 'offer', offer.id, { type = offer.type })
    end
    S.State.dispatchOffers[source] = nil
    TriggerClientEvent('clp_lspdfr:client:dispatchClear', source)
    return { ok = true, state = S.GetPublicState(source) }
end

S.RegisterApi('patrol:pulse', function(source, payload)
    local duty = S.GetDuty(source)
    if not duty then return { ok = false, error = 'not_on_duty' } end
    if duty.radioStatus ~= E.DutyStatus.Available or not duty.availableForCalls then
        return { ok = true, state = S.GetPublicState(source) }
    end
    local offer = S.CreateDispatchOffer(source, payload and payload.coords, false)
    return { ok = true, offer = offer and offer.public or nil, state = S.GetPublicState(source) }
end)

S.RegisterApi('dispatch:request', function(source, payload)
    local offer, err = S.CreateDispatchOffer(source, payload and payload.coords, true)
    if not offer then return { ok = false, error = err or 'no_callouts' } end
    return { ok = true, offer = offer.public, state = S.GetPublicState(source) }
end)

S.RegisterApi('dispatch:accept', function(source, payload) return S.AcceptDispatchOffer(source, payload or {}) end)
S.RegisterApi('dispatch:reject', function(source) return S.RejectDispatchOffer(source) end)
