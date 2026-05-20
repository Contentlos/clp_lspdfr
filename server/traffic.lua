local U = LSPDFR.Utils
local DB = LSPDFR.DB
local S = LSPDFR.Server
local E = LSPDFR.Enums

local PLATE_CACHE = {}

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

local function ageFromDob(dob)
    if not dob then return nil end
    local year = tonumber(dob:sub(1, 4))
    if not year then return nil end
    local now = os.date('*t')
    return (now.year or 0) - year
end

local function makeDriverProfile(seed, force)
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

    local name = randomName(seed)
    local dob = randomDob(seed)
    local warrantStatus = warrantCount > 0 and 'active' or 'none'

    return {
        id = U.uuid('npc'),
        name = name,
        age = ageFromDob(dob),
        dob = dob,
        licenseStatus = licenseStatus,
        warrants = warrants,
        warrantStatus = warrantStatus,
        warrantCount = warrantCount,
        intoxication = intoxication,
        nervousness = nervousness,
        aggression = aggression,
        behavior = behavior,
        behaviorProfile = behavior,
        armed = hasWeapon,
        hasWeapon = hasWeapon,
        contraband = hasContraband,
        hasContraband = hasContraband,
    }
end

local function flagsFromVehicle(vehicle, profile)
    local flags = {}
    if not vehicle then return flags end
    local registration = vehicle.registrationStatus or vehicle.registration
    local insurance = vehicle.insuranceStatus or vehicle.insurance
    if vehicle.stolen then flags[#flags + 1] = 'stolen_vehicle' end
    if registration == 'expired' then flags[#flags + 1] = 'expired_registration' end
    if registration == 'fake' then flags[#flags + 1] = 'fake_plate' end
    if insurance == 'none' or insurance == 'expired' then flags[#flags + 1] = 'no_insurance' end
    if vehicle.bolo then flags[#flags + 1] = 'bolo_vehicle' end
    if profile and (profile.warrantCount or 0) > 0 then flags[#flags + 1] = 'wanted_owner' end
    return flags
end

local function makeVehicleProfile(seed, plate, model, ownerName, force)
    local stolen = (force and force.stolen) or U.seedRoll(seed, 21, 1, 100) >= 88
    local insuranceRoll = U.seedRoll(seed, 22, 1, 100)
    local registrationRoll = U.seedRoll(seed, 23, 1, 100)
    local boloRoll = U.seedRoll(seed, 24, 1, 100)
    local fakeRoll = U.seedRoll(seed, 25, 1, 100)

    local registration
    if stolen then registration = 'stolen'
    elseif fakeRoll >= 96 then registration = 'fake'
    elseif registrationRoll >= 86 then registration = 'expired'
    else registration = 'valid' end

    local insurance
    if insuranceRoll >= 94 then insurance = 'none'
    elseif insuranceRoll >= 82 then insurance = 'expired'
    else insurance = 'valid' end

    return {
        id = U.uuid('veh'),
        plate = U.cleanString(plate or U.generatePlate(), 20),
        model = U.cleanString(model or 'unbekannt', 80),
        ownerName = ownerName,
        registrationStatus = registration,
        insuranceStatus = insurance,
        stolen = stolen,
        bolo = boloRoll >= 92,
        lastSeen = os.time(),
        notes = nil,
    }
end

local function persistProfiles(stopId, calloutId, duty, profile, vehicle)
    DB.insert(
        [[
            INSERT INTO clp_lspdfr_npc_profiles
            (id, identifier, callout_id, traffic_stop_id, name, dob, license_status, insurance_status, registration_status, behavior, intoxication, nervousness, aggression, has_weapon, has_contraband, warrant_count, warrants_json, meta_json)
            VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
        ]],
        {
            profile.id, duty.identifier, calloutId, stopId, profile.name, profile.dob, profile.licenseStatus,
            vehicle.insuranceStatus, vehicle.registrationStatus, profile.behavior, profile.intoxication, profile.nervousness,
            profile.aggression, profile.hasWeapon and 1 or 0, profile.hasContraband and 1 or 0,
            profile.warrantCount or #profile.warrants, U.encode(profile.warrants), U.encode({ source = 'traffic_stop' }),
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
            vehicle.stolen and 1 or 0, vehicle.insuranceStatus, vehicle.registrationStatus,
            U.encode({
                stolen = vehicle.stolen,
                insurance = vehicle.insuranceStatus,
                registration = vehicle.registrationStatus,
                bolo = vehicle.bolo,
                flags = flagsFromVehicle(vehicle, profile),
            }),
        }
    )
end

local function publicVehicle(vehicle, profile)
    if not vehicle then return nil end
    return {
        id = vehicle.id,
        plate = vehicle.plate,
        model = vehicle.model,
        ownerName = vehicle.ownerName,
        registrationStatus = vehicle.registrationStatus,
        insuranceStatus = vehicle.insuranceStatus,
        stolen = vehicle.stolen,
        bolo = vehicle.bolo,
        flags = flagsFromVehicle(vehicle, profile),
        lastSeen = vehicle.lastSeen,
        notes = vehicle.notes,
        registration = vehicle.registrationStatus,
        insurance = vehicle.insuranceStatus,
    }
end

local function publicDriver(profile)
    if not profile then return nil end
    return {
        id = profile.id,
        name = profile.name,
        age = profile.age,
        dob = profile.dob,
        licenseStatus = profile.licenseStatus,
        warrantStatus = profile.warrantStatus,
        warrants = profile.warrants or {},
        warrantCount = profile.warrantCount or #(profile.warrants or {}),
        intoxication = profile.intoxication,
        nervousness = profile.nervousness,
        aggression = profile.aggression,
        armed = profile.armed,
        contraband = profile.contraband,
        behaviorProfile = profile.behaviorProfile or profile.behavior,
        behavior = profile.behavior,
        insurance = profile.insurance,
        registration = profile.registration,
    }
end

local function publicStop(stop)
    if not stop then return nil end
    return {
        id = stop.id,
        calloutId = stop.calloutId,
        status = stop.status,
        state = stop.state,
        behavior = stop.behavior,
        plate = stop.plate,
        profile = publicDriver(stop.profile),
        vehicle = publicVehicle(stop.vehicle, stop.profile),
        checks = stop.checks or {},
        outcome = stop.outcome,
    }
end

local function plateProfileFromCache(plate, model)
    plate = U.cleanString(plate or '', 20):upper()
    if plate == '' then plate = U.generatePlate() end
    local cached = PLATE_CACHE[plate]
    if cached then return cached end
    local seed = U.hashString(plate .. ':' .. tostring(model or 'unknown'))
    local profile = makeDriverProfile(seed)
    local vehicle = makeVehicleProfile(seed, plate, model, profile.name)
    profile.insurance = vehicle.insuranceStatus
    profile.registration = vehicle.registrationStatus
    local payload = { plate = plate, profile = profile, vehicle = vehicle, seed = seed, generatedAt = os.time() }
    PLATE_CACHE[plate] = payload
    return payload
end

function S.RunPlateCheck(source, payload)
    if S.RateLimited(source, 'traffic:plateCheck', Config.Security.eventRateLimitMs) then
        return { ok = false, error = 'rate_limited' }
    end
    local duty = S.GetDuty(source)
    if not duty then return { ok = false, error = 'not_on_duty' } end

    payload = payload or {}
    local plate = U.cleanString(payload.plate or '', 20):upper()
    if plate == '' then return { ok = false, error = 'missing_plate' } end

    local model = U.cleanString(payload.model or payload.modelLabel or 'unbekannt', 80)
    local cached = plateProfileFromCache(plate, model)
    local vehicle = cached.vehicle
    local profile = cached.profile

    local existing = DB.single('SELECT id, model, owner_name, stolen, insurance_status, registration_status, flags_json FROM clp_lspdfr_vehicle_records WHERE plate = ? ORDER BY created_at DESC LIMIT 1', { plate })
    if existing then
        vehicle.model = existing.model or vehicle.model
        vehicle.ownerName = existing.owner_name or vehicle.ownerName
        vehicle.registrationStatus = existing.registration_status or vehicle.registrationStatus
        vehicle.insuranceStatus = existing.insurance_status or vehicle.insuranceStatus
        vehicle.stolen = (tonumber(existing.stolen) or 0) == 1 or vehicle.stolen
        local flags = U.decode(existing.flags_json, {})
        if flags.bolo ~= nil then vehicle.bolo = flags.bolo end
        if flags.notes then vehicle.notes = flags.notes end
    end

    S.Audit(source, 'traffic.plate_check', 'plate', plate, { stolen = vehicle.stolen, bolo = vehicle.bolo })
    return {
        ok = true,
        plate = plate,
        profile = publicVehicle(vehicle, profile),
        driver = publicDriver(profile),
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
        if U.distance({ x = playerCoords.x, y = playerCoords.y, z = playerCoords.z }, coords) > 95.0 then
            return { ok = false, error = 'too_far' }
        end
    end

    local calloutId = duty.currentCallout
    if calloutId then
        local active = S.State.callouts[calloutId]
        local allowed = active and (active.type == 'traffic_stop' or active.type == 'impaired_driver' or active.type == 'stolen_vehicle')
        if not allowed then return { ok = false, error = 'already_has_callout' } end
    end
    if not calloutId and S.CreateCallout then
        local created = S.CreateCallout(source, 'traffic_stop', coords, {
            title = 'Verkehrskontrolle',
            data = { trafficStop = true },
        })
        if not created.ok then return created end
        calloutId = created.callout.id
    end

    local plate = U.cleanString(payload.plate or U.generatePlate(), 20)
    local model = U.cleanString(payload.modelLabel or payload.model or 'unbekannt', 80)
    local force = {
        fleeing = payload.forceFlee == true,
        stolen = payload.vehicleStolen == true,
        intoxicated = payload.intoxicated == true,
    }
    local cached = plateProfileFromCache(plate, model)
    local profile = cached.profile
    local vehicle = cached.vehicle
    if force.fleeing then profile.behavior = 'fleeing' end
    if force.wanted then profile.behavior = 'wanted' end
    if force.stolen then vehicle.stolen = true end
    profile.insurance = vehicle.insuranceStatus
    profile.registration = vehicle.registrationStatus
    profile.vehicleStolen = vehicle.stolen

    local stopId = U.uuid('stop')
    persistProfiles(stopId, calloutId, duty, profile, vehicle)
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
        state = 'marked',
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

function S.UpdateStopState(source, payload)
    if S.RateLimited(source, 'traffic:state', math.floor((Config.Security.eventRateLimitMs or 500) / 2)) then
        return { ok = false, error = 'rate_limited' }
    end
    payload = payload or {}
    local duty = S.GetDuty(source)
    if not duty then return { ok = false, error = 'not_on_duty' } end
    local stop = duty.trafficStop and S.State.trafficStops[duty.trafficStop] or nil
    if not stop then return { ok = false, error = 'no_traffic_stop' } end

    local state = U.cleanString(payload.state or '', 60)
    if state == '' then return { ok = false, error = 'bad_payload' } end
    stop.state = state

    local statusMap = {
        marked = E.TrafficStopStatus.Initiated,
        signal_given = E.TrafficStopStatus.Initiated,
        pulling_over = E.TrafficStopStatus.PullingOver,
        stopped = E.TrafficStopStatus.Contact,
        approach = E.TrafficStopStatus.Contact,
        interaction = E.TrafficStopStatus.Investigating,
        pursuit = E.TrafficStopStatus.Pursuit,
        released = E.TrafficStopStatus.Released,
        arrested = E.TrafficStopStatus.Arrested,
        completed = E.TrafficStopStatus.Closed,
    }
    if statusMap[state] then
        stop.status = statusMap[state]
        DB.update('UPDATE clp_lspdfr_traffic_stops SET status = ? WHERE id = ?', { stop.status, stop.id })
    end

    TriggerClientEvent('clp_lspdfr:client:syncTrafficStop', source, publicStop(stop))
    return { ok = true, trafficStop = publicStop(stop), state = S.GetPublicState(source) }
end

function S.CloseTrafficStop(source, stopId, outcome)
    local stop = S.State.trafficStops[stopId]
    if not stop then return { ok = false, error = 'no_traffic_stop' } end
    outcome = U.cleanString(outcome or 'released', 80)
    stop.status = E.TrafficStopStatus.Closed
    stop.state = 'completed'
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

    if action == 'speak_driver' or action == 'ask_id' then
        stop.checks.spoken = true
        stop.state = 'interaction'
        local lines = {
            cooperative = 'Fahrer bleibt ruhig und beantwortet Fragen.',
            nervous = 'Fahrer wirkt nervoes und vermeidet Blickkontakt.',
            aggressive = 'Fahrer reagiert gereizt.',
            intoxicated = 'Fahrer spricht verwaschen und riecht nach Alkohol.',
            wanted = 'Fahrer gibt widerspruechliche Angaben.',
            fleeing = 'Fahrer sucht sichtbar nach einer Fluchtmoeglichkeit.',
            hostile = 'Fahrer verhaelt sich bedrohlich.',
            confused = 'Fahrer wirkt orientierungslos.',
        }
        return { ok = true, trafficStop = publicStop(stop), message = lines[stop.behavior] or 'Fahrer antwortet.', state = S.GetPublicState(source) }
    elseif action == 'plate_check' then
        stop.checks.plate = true
        return { ok = true, trafficStop = publicStop(stop), vehicle = publicVehicle(stop.vehicle, stop.profile), state = S.GetPublicState(source) }
    elseif action == 'id_check' or action == 'license_check' or action == 'driver_check' then
        stop.checks.identity = true
        return { ok = true, trafficStop = publicStop(stop), profile = publicDriver(stop.profile), state = S.GetPublicState(source) }
    elseif action == 'sobriety_test' or action == 'breathalyzer' then
        stop.checks.sobriety = true
        return { ok = true, trafficStop = publicStop(stop), result = { intoxication = stop.profile.intoxication, positive = stop.profile.intoxication >= 50 }, state = S.GetPublicState(source) }
    elseif action == 'drug_test' then
        stop.checks.drugs = true
        return { ok = true, trafficStop = publicStop(stop), result = { positive = (stop.profile.contraband == true) or stop.profile.intoxication >= 65 }, state = S.GetPublicState(source) }
    elseif action == 'search_vehicle' then
        stop.checks.search = true
        local found = {}
        if stop.profile.hasWeapon then found[#found + 1] = 'Waffe' end
        if stop.profile.hasContraband then found[#found + 1] = 'Betaeubungsmittel' end
        if #found == 0 then found[#found + 1] = 'Nichts Auffaelliges' end
        return { ok = true, trafficStop = publicStop(stop), result = { found = found }, state = S.GetPublicState(source) }
    elseif action == 'request_backup' then
        if S.RequestBackup then S.RequestBackup(source, U.cleanString(payload.backupType or 'code3', 40)) end
        return { ok = true, trafficStop = publicStop(stop), state = S.GetPublicState(source) }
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
        if stop.calloutId and S.CompleteCallout then S.CompleteCallout(stop.calloutId, 'ticket', source) end
        return { ok = true, state = S.GetPublicState(source), message = _U('ticket_issued', reason, amount) }
    elseif action == 'warning' then
        S.CloseTrafficStop(source, stop.id, 'warning')
        if stop.calloutId and S.CompleteCallout then S.CompleteCallout(stop.calloutId, 'warning', source) end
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
        if stop.calloutId and S.CompleteCallout then S.CompleteCallout(stop.calloutId, 'arrest', source) end
        return { ok = true, state = S.GetPublicState(source), message = _U('arrest_logged') }
    elseif action == 'tow' then
        if S.RequestBackup then S.RequestBackup(source, 'tow') end
        S.CloseTrafficStop(source, stop.id, 'tow')
        if stop.calloutId and S.CompleteCallout then S.CompleteCallout(stop.calloutId, 'tow', source) end
        return { ok = true, state = S.GetPublicState(source) }
    elseif action == 'release' then
        S.CloseTrafficStop(source, stop.id, 'released')
        if stop.calloutId and S.CompleteCallout then S.CompleteCallout(stop.calloutId, 'released', source) end
        return { ok = true, state = S.GetPublicState(source), message = 'Fahrzeug freigegeben.' }
    elseif action == 'pursuit' then
        stop.status = E.TrafficStopStatus.Pursuit
        stop.state = 'pursuit'
        DB.update('UPDATE clp_lspdfr_traffic_stops SET status = ? WHERE id = ?', { stop.status, stop.id })
        TriggerClientEvent('clp_lspdfr:client:trafficPursuit', source, publicStop(stop))
        return { ok = true, trafficStop = publicStop(stop), state = S.GetPublicState(source) }
    end

    return { ok = false, error = 'unknown_action' }
end

S.RegisterApi('traffic:start', function(source, payload) return S.StartTrafficStop(source, payload or {}) end)
S.RegisterApi('traffic:action', function(source, payload) return S.HandleTrafficAction(source, payload or {}) end)
S.RegisterApi('traffic:plateCheck', function(source, payload) return S.RunPlateCheck(source, payload or {}) end)
S.RegisterApi('traffic:state', function(source, payload) return S.UpdateStopState(source, payload or {}) end)

RegisterNetEvent('clp_lspdfr:server:runPlateCheck', function(payload)
    local src = source
    local result = S.RunPlateCheck(src, payload or {})
    if result and result.ok then
        TriggerClientEvent('clp_lspdfr:client:plateCheckResult', src, result)
    elseif result then
        U.notify(src, 'Kennzeichenpruefung fehlgeschlagen.', 'error')
    end
end)

RegisterNetEvent('clp_lspdfr:server:startTrafficStop', function(payload)
    if S.StartTrafficStop then S.StartTrafficStop(source, payload or {}) end
end)
