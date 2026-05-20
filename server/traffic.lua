local U = LSPDFR.Utils
local DB = LSPDFR.DB
local S = LSPDFR.Server
local E = LSPDFR.Enums

local function randomName(seed)
    local first = Config.NpcProfiles.firstNames[U.seedRoll(seed, 1, 1, #Config.NpcProfiles.firstNames)]
    local last = Config.NpcProfiles.lastNames[U.seedRoll(seed, 2, 1, #Config.NpcProfiles.lastNames)]
    return first .. ' ' .. last
end

local function randomDob(seed)
    local year = U.seedRoll(seed, 3, 1968, 2004)
    local month = U.seedRoll(seed, 4, 1, 12)
    local day = U.seedRoll(seed, 5, 1, 28)
    return ('%04d-%02d-%02d'):format(year, month, day)
end

local function makeProfile(seed, force)
    local intoxication = force and force.intoxicated and U.seedRoll(seed, 11, 65, 96) or U.seedRoll(seed, 11, 0, 100)
    local nervousness = U.seedRoll(seed, 12, 0, 100)
    local aggression = U.seedRoll(seed, 13, 0, 100)
    local hasWeapon = U.seedRoll(seed, 14, 1, 100) >= 88
    local hasContraband = U.seedRoll(seed, 15, 1, 100) >= 76
    local warrantCount = U.seedRoll(seed, 16, 1, 100) >= 84 and U.seedRoll(seed, 17, 1, 2) or 0
    local licenseRoll = U.seedRoll(seed, 18, 1, 100)
    local licenseStatus = licenseRoll >= 91 and 'none' or (licenseRoll >= 78 and 'suspended' or 'valid')
    local behavior = U.weightedMapPick(Config.NpcProfiles.behaviors) or 'cooperative'

    if force and force.fleeing then behavior = 'fleeing' end
    if force and force.wanted then behavior = 'wanted' end
    if intoxication >= 70 then behavior = 'intoxicated' end
    if warrantCount > 0 and nervousness >= 45 then behavior = 'wanted' end
    if aggression >= 80 and hasWeapon then behavior = 'aggressive' end
    if aggression >= 90 and hasWeapon then behavior = 'hostile' end

    local warrants = {}
    for i = 1, warrantCount do
        warrants[#warrants + 1] = i == 1 and 'Offener Haftbefehl' or 'Nicht erschienener Gerichtstermin'
    end

    return {
        id = U.uuid('npc'),
        name = randomName(seed),
        dob = randomDob(seed),
        licenseStatus = licenseStatus,
        warrants = warrants,
        intoxication = intoxication,
        nervousness = nervousness,
        aggression = aggression,
        behavior = behavior,
        hasWeapon = hasWeapon,
        hasContraband = hasContraband,
    }
end

local function makeVehicle(seed, plate, model, ownerName, force)
    local stolen = (force and force.stolen) or U.seedRoll(seed, 21, 1, 100) >= 88
    local insuranceRoll = U.seedRoll(seed, 22, 1, 100)
    local registrationRoll = U.seedRoll(seed, 23, 1, 100)
    return {
        id = U.uuid('veh'),
        plate = U.cleanString(plate or U.generatePlate(), 20),
        model = U.cleanString(model or 'unbekannt', 80),
        ownerName = ownerName,
        stolen = stolen,
        insurance = insuranceRoll >= 94 and 'none' or (insuranceRoll >= 82 and 'expired' or 'valid'),
        registration = stolen and 'stolen' or (registrationRoll >= 88 and 'expired' or 'valid'),
    }
end

local function publicStop(stop)
    if not stop then return nil end
    return {
        id = stop.id,
        calloutId = stop.calloutId,
        status = stop.status,
        behavior = stop.behavior,
        plate = stop.plate,
        profile = stop.profile,
        vehicle = stop.vehicle,
        checks = stop.checks or {},
        outcome = stop.outcome,
    }
end

function S.StartTrafficStop(source, payload)
    if S.RateLimited(source, 'traffic:start', Config.Security.eventRateLimitMs) then
        return { ok = false, error = 'rate_limited' }
    end
    local duty = S.GetDuty(source)
    if not duty then return { ok = false, error = 'not_on_duty' } end
    if duty.trafficStop then return { ok = false, error = 'traffic_stop_active' } end

    payload = payload or {}
    if payload.targetServerId and Config.Security.rejectPlayerTargets and not Config.Access.playerRpMode then
        return { ok = false, error = 'player_target_blocked' }
    end

    local coords = payload.coords or {}
    local ped = GetPlayerPed(source)
    if ped and ped ~= 0 and coords.x then
        local playerCoords = GetEntityCoords(ped)
        if U.distance({ x = playerCoords.x, y = playerCoords.y, z = playerCoords.z }, coords) > 85.0 then
            return { ok = false, error = 'too_far' }
        end
    end

    local calloutId = duty.currentCallout
    if calloutId then
        local active = S.State.callouts[calloutId]
        local allowed = active and (active.type == 'traffic_stop' or active.type == 'impaired_driver' or active.type == 'stolen_vehicle')
        if not allowed then return { ok = false, error = 'already_has_callout' } end
    end
    if not calloutId then
        local created = S.CreateCallout(source, 'traffic_stop', coords, {
            title = 'Verkehrskontrolle',
            data = { trafficStop = true },
        })
        if not created.ok then return created end
        calloutId = created.callout.id
    end

    local plate = U.cleanString(payload.plate or U.generatePlate(), 20)
    local model = U.cleanString(payload.model or 'unbekannt', 80)
    local seed = U.hashString(plate .. ':' .. model)
    local force = {
        fleeing = payload.forceFlee == true,
        stolen = payload.vehicleStolen == true,
        intoxicated = payload.intoxicated == true,
    }
    local profile = makeProfile(seed, force)
    local vehicle = makeVehicle(seed, plate, model, profile.name, force)
    profile.insurance = vehicle.insurance
    profile.registration = vehicle.registration
    profile.vehicleStolen = vehicle.stolen

    local stopId = U.uuid('stop')
    DB.insert(
        [[
            INSERT INTO clp_lspdfr_npc_profiles
            (id, identifier, callout_id, traffic_stop_id, name, dob, license_status, insurance_status, registration_status, behavior, intoxication, nervousness, aggression, has_weapon, has_contraband, warrant_count, warrants_json, meta_json)
            VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
        ]],
        {
            profile.id, duty.identifier, calloutId, stopId, profile.name, profile.dob, profile.licenseStatus,
            profile.insurance, profile.registration, profile.behavior, profile.intoxication, profile.nervousness,
            profile.aggression, profile.hasWeapon and 1 or 0, profile.hasContraband and 1 or 0,
            #profile.warrants, U.encode(profile.warrants), U.encode({ source = 'traffic_stop' }),
        }
    )
    DB.insert(
        [[
            INSERT INTO clp_lspdfr_vehicle_records
            (id, identifier, callout_id, traffic_stop_id, plate, model, owner_name, stolen, insurance_status, registration_status, flags_json)
            VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
        ]],
        {
            vehicle.id, duty.identifier, calloutId, stopId, vehicle.plate, vehicle.model, vehicle.ownerName,
            vehicle.stolen and 1 or 0, vehicle.insurance, vehicle.registration,
            U.encode({ stolen = vehicle.stolen, insurance = vehicle.insurance, registration = vehicle.registration }),
        }
    )
    DB.insert(
        [[
            INSERT INTO clp_lspdfr_traffic_stops
            (id, identifier, callout_id, npc_profile_id, vehicle_record_id, plate, status, behavior, coord_x, coord_y, coord_z, data_json)
            VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
        ]],
        {
            stopId, duty.identifier, calloutId, profile.id, vehicle.id, vehicle.plate,
            E.TrafficStopStatus.Initiated, profile.behavior, coords.x, coords.y, coords.z,
            U.encode({ vehicleNetId = payload.vehicleNetId, model = model }),
        }
    )
    DB.update('UPDATE clp_lspdfr_officers SET total_traffic_stops = total_traffic_stops + 1 WHERE identifier = ?', { duty.identifier })

    local stop = {
        id = stopId,
        source = source,
        identifier = duty.identifier,
        calloutId = calloutId,
        npcProfileId = profile.id,
        vehicleRecordId = vehicle.id,
        plate = vehicle.plate,
        status = E.TrafficStopStatus.Initiated,
        behavior = profile.behavior,
        profile = profile,
        vehicle = vehicle,
        checks = {},
        coords = coords,
        createdAt = os.time(),
    }
    S.State.trafficStops[stop.id] = stop
    duty.trafficStop = stop.id
    duty.patrolState = E.PatrolState.OnTrafficStop
    duty.radioStatus = E.DutyStatus.TrafficStop
    duty.availableForCalls = false

    S.Audit(source, 'traffic.start', 'traffic_stop', stop.id, { plate = vehicle.plate, behavior = profile.behavior })
    TriggerClientEvent('clp_lspdfr:client:syncTrafficStop', source, publicStop(stop))
    S.Sync(source)
    return { ok = true, trafficStop = publicStop(stop), state = S.GetPublicState(source) }
end

function S.CloseTrafficStop(source, stopId, outcome)
    local stop = S.State.trafficStops[stopId]
    if not stop then return { ok = false, error = 'no_traffic_stop' } end
    outcome = U.cleanString(outcome or 'released', 80)
    stop.status = E.TrafficStopStatus.Closed
    stop.outcome = outcome
    DB.update('UPDATE clp_lspdfr_traffic_stops SET status = ?, outcome = ?, ended_at = CURRENT_TIMESTAMP WHERE id = ?', { stop.status, outcome, stop.id })

    local duty = S.GetDuty(source or stop.source)
    if duty and duty.trafficStop == stop.id then
        duty.trafficStop = nil
        duty.patrolState = duty.currentCallout and E.PatrolState.OnCallout or E.PatrolState.Available
        duty.radioStatus = duty.currentCallout and E.DutyStatus.Busy or E.DutyStatus.Available
        duty.availableForCalls = duty.currentCallout == nil
    end
    TriggerClientEvent('clp_lspdfr:client:syncTrafficStop', stop.source, nil)
    S.State.trafficStops[stop.id] = nil
    return { ok = true, state = S.GetPublicState(stop.source) }
end

local function getStopForSource(source, stopId)
    local duty = S.GetDuty(source)
    if not duty then return nil, 'not_on_duty' end
    stopId = U.cleanString(stopId or duty.trafficStop, 100)
    local stop = stopId and S.State.trafficStops[stopId] or nil
    if not stop or stop.source ~= source then return nil, 'no_traffic_stop' end
    return stop, nil
end

function S.HandleTrafficAction(source, payload)
    if S.RateLimited(source, 'traffic:action', Config.Security.eventRateLimitMs) then
        return { ok = false, error = 'rate_limited' }
    end
    payload = payload or {}
    local stop, err = getStopForSource(source, payload.stopId)
    if not stop then return { ok = false, error = err } end
    local action = U.cleanString(payload.action, 80)

    if action == 'speak_driver' then
        stop.checks.spoken = true
        local lines = {
            cooperative = 'Fahrer bleibt ruhig und beantwortet Fragen.',
            nervous = 'Fahrer wirkt nervoes und vermeidet Blickkontakt.',
            aggressive = 'Fahrer reagiert gereizt.',
            intoxicated = 'Fahrer spricht verwaschen und riecht nach Alkohol.',
            wanted = 'Fahrer gibt widerspruechliche Angaben.',
            fleeing = 'Fahrer sucht sichtbar nach einer Fluchtmoeglichkeit.',
            hostile = 'Fahrer verhaelt sich bedrohlich.',
        }
        return { ok = true, trafficStop = publicStop(stop), message = lines[stop.behavior] or 'Fahrer antwortet.', state = S.GetPublicState(source) }
    elseif action == 'plate_check' then
        stop.checks.plate = true
        return { ok = true, trafficStop = publicStop(stop), vehicle = stop.vehicle, state = S.GetPublicState(source) }
    elseif action == 'id_check' or action == 'license_check' then
        stop.checks.identity = true
        return { ok = true, trafficStop = publicStop(stop), profile = stop.profile, state = S.GetPublicState(source) }
    elseif action == 'sobriety_test' then
        stop.checks.sobriety = true
        return { ok = true, trafficStop = publicStop(stop), result = { intoxication = stop.profile.intoxication, positive = stop.profile.intoxication >= 50 }, state = S.GetPublicState(source) }
    elseif action == 'search_vehicle' then
        stop.checks.search = true
        local found = {}
        if stop.profile.hasWeapon then found[#found + 1] = 'Waffe' end
        if stop.profile.hasContraband then found[#found + 1] = 'Betraeubungsmittel' end
        if #found == 0 then found[#found + 1] = 'Nichts Auffaelliges' end
        return { ok = true, trafficStop = publicStop(stop), result = { found = found }, state = S.GetPublicState(source) }
    elseif action == 'ticket' then
        local reason = U.cleanString(payload.reason or 'Verstoss', 160)
        local amount = U.clamp(payload.amount or 0, 0, 100000)
        DB.insert(
            'INSERT INTO clp_lspdfr_tickets (identifier, callout_id, traffic_stop_id, npc_profile_id, vehicle_record_id, plate, offender_name, amount, reason) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)',
            { stop.identifier, stop.calloutId, stop.id, stop.npcProfileId, stop.vehicleRecordId, stop.plate, stop.profile.name, amount, reason }
        )
        DB.update('UPDATE clp_lspdfr_officers SET total_tickets = total_tickets + 1 WHERE identifier = ?', { stop.identifier })
        S.Audit(source, 'traffic.ticket', 'traffic_stop', stop.id, { reason = reason, amount = amount })
        S.CloseTrafficStop(source, stop.id, 'ticket')
        if stop.calloutId then S.CompleteCallout(stop.calloutId, 'ticket', source) end
        return { ok = true, state = S.GetPublicState(source), message = _U('ticket_issued', reason, amount) }
    elseif action == 'warning' then
        S.CloseTrafficStop(source, stop.id, 'warning')
        if stop.calloutId then S.CompleteCallout(stop.calloutId, 'warning', source) end
        return { ok = true, state = S.GetPublicState(source), message = 'Verwarnung erteilt.' }
    elseif action == 'arrest' then
        local charges = payload.charges
        if type(charges) ~= 'table' then charges = { 'resisting' } end
        DB.insert(
            'INSERT INTO clp_lspdfr_arrests (identifier, callout_id, traffic_stop_id, npc_profile_id, offender_name, charges_json, sentence) VALUES (?, ?, ?, ?, ?, ?, ?)',
            { stop.identifier, stop.calloutId, stop.id, stop.npcProfileId, stop.profile.name, U.encode(charges), U.clamp(payload.sentence or 10, 0, 9999) }
        )
        DB.update('UPDATE clp_lspdfr_officers SET total_arrests = total_arrests + 1 WHERE identifier = ?', { stop.identifier })
        S.CloseTrafficStop(source, stop.id, 'arrest')
        if stop.calloutId then S.CompleteCallout(stop.calloutId, 'arrest', source) end
        return { ok = true, state = S.GetPublicState(source), message = _U('arrest_logged') }
    elseif action == 'tow' then
        S.RequestBackup(source, 'tow')
        S.CloseTrafficStop(source, stop.id, 'tow')
        if stop.calloutId then S.CompleteCallout(stop.calloutId, 'tow', source) end
        return { ok = true, state = S.GetPublicState(source) }
    elseif action == 'release' then
        S.CloseTrafficStop(source, stop.id, 'released')
        if stop.calloutId then S.CompleteCallout(stop.calloutId, 'released', source) end
        return { ok = true, state = S.GetPublicState(source), message = 'Fahrzeug freigegeben.' }
    elseif action == 'pursuit' then
        stop.status = E.TrafficStopStatus.Pursuit
        DB.update('UPDATE clp_lspdfr_traffic_stops SET status = ? WHERE id = ?', { stop.status, stop.id })
        TriggerClientEvent('clp_lspdfr:client:trafficPursuit', source, publicStop(stop))
        return { ok = true, trafficStop = publicStop(stop), state = S.GetPublicState(source) }
    end

    return { ok = false, error = 'unknown_action' }
end

S.RegisterApi('traffic:start', function(source, payload) return S.StartTrafficStop(source, payload or {}) end)
S.RegisterApi('traffic:action', function(source, payload) return S.HandleTrafficAction(source, payload or {}) end)
