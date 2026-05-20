local U = LSPDFR.Utils
local DB = LSPDFR.DB
local S = LSPDFR.Server
local E = LSPDFR.Enums

local function departmentById(id)
    for _, department in ipairs(Config.Departments) do
        if department.id == id then return department end
    end
    return Config.Departments[1]
end

local function makeCallsign(departmentId)
    local department = departmentById(departmentId)
    return ('%s-%03d'):format(department.callsignPrefix or 'UNIT', math.random(1, 999))
end

function S.EnsureOfficer(identifier, name)
    if not identifier then return nil end

    DB.query(
        [[
            INSERT INTO clp_lspdfr_officers (identifier, name, settings_json)
            VALUES (?, ?, ?)
            ON DUPLICATE KEY UPDATE name = VALUES(name)
        ]],
        { identifier, name or 'Beamter', U.encode({}) }
    )

    local officer = DB.single('SELECT * FROM clp_lspdfr_officers WHERE identifier = ? LIMIT 1', { identifier })
    if not officer then return nil end

    local rank, nextRank = U.nextRank(officer.xp)
    if rank and rank.id ~= officer.rank_id then
        DB.update('UPDATE clp_lspdfr_officers SET rank_id = ? WHERE identifier = ?', { rank.id, identifier })
        officer.rank_id = rank.id
    end

    officer.rank = rank
    officer.nextRank = nextRank
    officer.settings = U.decode(officer.settings_json, {})
    return officer
end

function S.OfficerPublic(officer)
    if not officer then return nil end
    return {
        identifier = officer.identifier,
        name = officer.name,
        department = officer.department,
        callsign = officer.callsign,
        rank_id = officer.rank_id,
        rank = officer.rank,
        nextRank = officer.nextRank,
        xp = tonumber(officer.xp) or 0,
        total_sessions = tonumber(officer.total_sessions) or 0,
        total_callouts = tonumber(officer.total_callouts) or 0,
        total_traffic_stops = tonumber(officer.total_traffic_stops) or 0,
        total_arrests = tonumber(officer.total_arrests) or 0,
        total_tickets = tonumber(officer.total_tickets) or 0,
        settings = officer.settings or {},
    }
end

function S.AddOfficerXP(identifier, amount, reason)
    amount = math.floor(tonumber(amount) or 0)
    if not identifier or amount <= 0 then return false end
    DB.update('UPDATE clp_lspdfr_officers SET xp = xp + ? WHERE identifier = ?', { amount, identifier })
    S.Audit(0, 'officer.xp', 'officer', identifier, { amount = amount, reason = reason or 'system' })
    return true
end

function S.StartDuty(source, options)
    if S.RateLimited(source, 'startDuty', Config.Security.eventRateLimitMs) then
        return { ok = false, error = 'rate_limited' }
    end
    if not S.ValidateAccess(source) then
        return { ok = false, error = 'no_permission' }
    end
    if S.State.officers[source] then
        return { ok = true, state = S.GetPublicState(source), message = _U('already_on_duty') }
    end

    local identifier, xPlayer = S.GetIdentifier(source)
    if not identifier then return { ok = false, error = 'no_player' } end

    options = options or {}
    local department = departmentById(U.cleanString(options.department or 'lspd', 40))
    local patrolZone = U.cleanString(options.patrolZone or 'city', 40)
    if not Config.Patrol.zones[patrolZone] then patrolZone = 'city' end

    local name = S.GetPlayerName(source, xPlayer)
    local officer = S.EnsureOfficer(identifier, name)
    local callsign = officer.callsign
    if not callsign or callsign == '' or officer.department ~= department.id then
        callsign = makeCallsign(department.id)
    end

    DB.update(
        'UPDATE clp_lspdfr_officers SET department = ?, callsign = ?, total_sessions = total_sessions + 1 WHERE identifier = ?',
        { department.id, callsign, identifier }
    )

    local sessionId = DB.insert(
        'INSERT INTO clp_lspdfr_sessions (identifier, source, department, callsign, patrol_zone, vehicle_model, meta_json) VALUES (?, ?, ?, ?, ?, ?, ?)',
        { identifier, source, department.id, callsign, patrolZone, U.cleanString(options.vehicleModel, 80), U.encode(options.meta or {}) }
    )

    S.State.officers[source] = {
        source = source,
        identifier = identifier,
        sessionId = sessionId,
        startedAt = os.time(),
        department = department.id,
        callsign = callsign,
        patrolZone = patrolZone,
        patrolState = E.PatrolState.Available,
        radioStatus = E.DutyStatus.Available,
        availableForCalls = true,
        currentCallout = nil,
        trafficStop = nil,
        lastAmbientOffer = -Config.Patrol.ambientOfferCooldownMs,
        lastManualOffer = -Config.Patrol.manualOfferCooldownMs,
    }

    S.Audit(source, 'duty.start', 'session', tostring(sessionId), { department = department.id, patrolZone = patrolZone, callsign = callsign })
    U.notify(source, _U('duty_started'), 'success')
    S.Sync(source)
    return { ok = true, state = S.GetPublicState(source) }
end

function S.EndDuty(source, reason)
    local duty = S.State.officers[source]
    if not duty then
        return { ok = true, state = S.GetPublicState(source), message = _U('not_on_duty') }
    end

    if duty.currentCallout and S.CompleteCallout then
        S.CompleteCallout(duty.currentCallout, reason == 'dropped' and 'abgebrochen' or 'dienst_beendet', source)
    end
    if duty.trafficStop and S.CloseTrafficStop then
        S.CloseTrafficStop(source, duty.trafficStop, reason or 'dienst_beendet')
    end

    local duration = math.max(0, os.time() - (duty.startedAt or os.time()))
    DB.update(
        'UPDATE clp_lspdfr_sessions SET ended_at = CURRENT_TIMESTAMP, duration = ?, status = ? WHERE id = ?',
        { duration, reason or 'ended', duty.sessionId }
    )

    S.Audit(source, 'duty.end', 'session', tostring(duty.sessionId), { reason = reason or 'ended', duration = duration })
    S.State.officers[source] = nil
    S.State.dispatchOffers[source] = nil
    U.notify(source, _U('duty_ended'), 'info')
    TriggerClientEvent('clp_lspdfr:client:cleanupDuty', source)
    return { ok = true, state = S.GetPublicState(source) }
end

function S.SetDutyStatus(source, radioStatus, patrolState, available)
    local duty = S.GetDuty(source)
    if not duty then return { ok = false, error = 'not_on_duty' } end
    duty.radioStatus = radioStatus or duty.radioStatus
    duty.patrolState = patrolState or duty.patrolState
    if available ~= nil then duty.availableForCalls = available == true end
    S.Sync(source)
    return { ok = true, state = S.GetPublicState(source) }
end

S.RegisterApi('duty:start', function(source, payload) return S.StartDuty(source, payload or {}) end)
S.RegisterApi('duty:end', function(source) return S.EndDuty(source) end)
S.RegisterApi('duty:status', function(source, payload)
    payload = payload or {}
    local status = U.cleanString(payload.radioStatus, 20)
    local available = payload.availableForCalls
    if status == E.DutyStatus.Available then
        return S.SetDutyStatus(source, E.DutyStatus.Available, E.PatrolState.Available, available ~= false)
    end
    if status == E.DutyStatus.Busy then
        return S.SetDutyStatus(source, E.DutyStatus.Busy, E.PatrolState.Busy, false)
    end
    return { ok = false, error = 'bad_payload' }
end)

S.RegisterApi('startDuty', function(source, payload) return S.StartDuty(source, payload or {}) end)
S.RegisterApi('endDuty', function(source) return S.EndDuty(source) end)
