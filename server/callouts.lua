local U = LSPDFR.Utils
local DB = LSPDFR.DB
local S = LSPDFR.Server
local E = LSPDFR.Enums

function S.NormalizeCalloutDefinition(definition)
    if type(definition) ~= 'table' then return nil, 'bad_definition' end
    local id = U.cleanString(definition.id, 80)
    if id == '' then return nil, 'missing_id' end
    local normalized = U.copy(definition)
    normalized.id = id
    normalized.label = U.cleanString(normalized.label or id, 160)
    normalized.category = U.cleanString(normalized.category or 'patrol', 40)
    normalized.priority = tonumber(normalized.priority) or 2
    normalized.weight = tonumber(normalized.weight) or 1
    normalized.rewardXp = tonumber(normalized.rewardXp) or 50
    normalized.phases = type(normalized.phases) == 'table' and normalized.phases or {
        { id = 'dispatch', label = 'Funkmeldung', objective = 'Einsatz annehmen.' },
        { id = 'code4', label = 'Code 4', objective = 'Lage beenden.' },
    }
    return normalized
end

function S.LogCalloutEvent(calloutId, identifier, eventType, message, data)
    DB.insert(
        'INSERT INTO clp_lspdfr_callout_events (callout_id, identifier, event_type, message, data_json) VALUES (?, ?, ?, ?, ?)',
        { calloutId, identifier, eventType, message, U.encode(data or {}) }
    )
end

function S.CreateCallout(source, typeId, coords, options)
    options = options or {}
    local duty = S.GetDuty(source)
    if not duty then return { ok = false, error = 'not_on_duty' } end
    if duty.currentCallout and not options.allowWhileActive then
        return { ok = false, error = 'already_has_callout' }
    end

    typeId = U.cleanString(typeId or options.type or 'suspicious_person', 80)
    local definition = S.State.calloutTypes[typeId]
    if not definition then return { ok = false, error = 'no_callouts' } end

    if S.TableCount(S.State.callouts) * Config.SpawnBudgets.perOfficerEntities >= Config.SpawnBudgets.globalEntities then
        return { ok = false, error = 'global_spawn_budget' }
    end

    local zone = options.zone or S.ChooseZone(coords, duty.patrolZone)
    local calloutCoords = coords or S.RandomCoords(zone)
    local firstPhase = definition.phases and definition.phases[1] or nil
    local calloutId = U.uuid('callout')
    local callout = {
        id = calloutId,
        source = source,
        identifier = duty.identifier,
        type = definition.id,
        title = options.title or definition.label,
        category = definition.category,
        priority = definition.priority,
        phaseIndex = 1,
        phase = firstPhase and firstPhase.id or 'dispatch',
        phaseLabel = firstPhase and firstPhase.label or 'Funkmeldung',
        objective = firstPhase and firstPhase.objective or 'Einsatz annehmen.',
        zoneId = zone and zone.id or nil,
        zoneLabel = zone and zone.label or nil,
        locationLabel = options.locationLabel or (zone and zone.label) or 'Unbekannt',
        coords = calloutCoords,
        scenario = definition.phases,
        spawn = definition.spawn or {},
        data = options.data or {},
        evidence = {},
        backup = {},
        xp = definition.rewardXp,
        status = 'active',
        createdAt = os.time(),
    }

    S.State.callouts[callout.id] = callout
    S.State.calloutBySource[source] = callout.id
    duty.currentCallout = callout.id
    duty.patrolState = E.PatrolState.OnCallout
    duty.radioStatus = E.DutyStatus.Busy
    duty.availableForCalls = false

    DB.insert(
        [[
            INSERT INTO clp_lspdfr_callouts
            (id, identifier, type, title, status, priority, phase, objective, zone_id, location_label, coord_x, coord_y, coord_z, data_json)
            VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
        ]],
        {
            callout.id, callout.identifier, callout.type, callout.title, callout.status, callout.priority,
            callout.phase, callout.objective, callout.zoneId, callout.locationLabel,
            callout.coords.x, callout.coords.y, callout.coords.z, U.encode(callout.data),
        }
    )
    DB.update('UPDATE clp_lspdfr_officers SET total_callouts = total_callouts + 1 WHERE identifier = ?', { duty.identifier })
    S.LogCalloutEvent(callout.id, duty.identifier, 'dispatch', callout.title, { phase = callout.phase })
    S.Audit(source, 'callout.create', 'callout', callout.id, { type = callout.type, zone = callout.zoneId })

    TriggerClientEvent('clp_lspdfr:client:syncActiveCallout', source, callout)
    U.notify(source, _U('callout_created', callout.title), 'info')
    return { ok = true, callout = callout, state = S.GetPublicState(source) }
end

function S.AdvanceCalloutPhase(source, calloutId)
    local duty = S.GetDuty(source)
    local callout = calloutId and S.State.callouts[calloutId] or (duty and duty.currentCallout and S.State.callouts[duty.currentCallout])
    if not duty or not callout or callout.source ~= source then return { ok = false, error = 'no_active_callout' } end

    local nextIndex = math.min((callout.phaseIndex or 1) + 1, #(callout.scenario or {}))
    callout.phaseIndex = nextIndex
    local phase = callout.scenario[nextIndex]
    if phase then
        callout.phase = phase.id
        callout.phaseLabel = phase.label
        callout.objective = phase.objective
    end
    DB.update('UPDATE clp_lspdfr_callouts SET phase = ?, objective = ? WHERE id = ?', { callout.phase, callout.objective, callout.id })
    S.LogCalloutEvent(callout.id, duty.identifier, 'phase', callout.phaseLabel, { objective = callout.objective })
    TriggerClientEvent('clp_lspdfr:client:syncActiveCallout', source, callout)
    return { ok = true, callout = callout, state = S.GetPublicState(source) }
end

function S.CompleteCallout(calloutId, outcome, sourceOverride)
    local callout = S.State.callouts[calloutId]
    if not callout then return { ok = false, error = 'no_active_callout' } end
    local source = sourceOverride or callout.source
    local duty = S.GetDuty(source)
    outcome = U.cleanString(outcome or 'code4', 80)

    DB.update(
        'UPDATE clp_lspdfr_callouts SET status = ?, outcome = ?, xp_awarded = ?, ended_at = CURRENT_TIMESTAMP WHERE id = ?',
        { 'closed', outcome, callout.xp or 0, callout.id }
    )
    S.LogCalloutEvent(callout.id, callout.identifier, 'code4', 'Lage beendet', { outcome = outcome })
    S.AddOfficerXP(callout.identifier, callout.xp or 0, 'callout:' .. callout.type)

    if duty then
        duty.currentCallout = nil
        duty.patrolState = E.PatrolState.Available
        duty.radioStatus = E.DutyStatus.Available
        duty.availableForCalls = true
    end

    S.State.calloutBySource[source] = nil
    S.State.callouts[callout.id] = nil
    TriggerClientEvent('clp_lspdfr:client:cleanupCallout', source, callout.id, outcome)
    U.notify(source, _U('callout_completed'), 'success')
    S.Sync(source)
    return { ok = true, state = S.GetPublicState(source) }
end

function S.RequestBackup(source, backupType)
    local duty = S.GetDuty(source)
    if not duty then return { ok = false, error = 'not_on_duty' } end
    backupType = U.cleanString(backupType or 'patrol', 40)
    local backup = Config.BackupTypes[backupType] or Config.BackupTypes.patrol
    local requestId = U.uuid('backup')
    local callout = duty.currentCallout and S.State.callouts[duty.currentCallout] or nil

    S.State.backupRequests[requestId] = {
        id = requestId,
        source = source,
        identifier = duty.identifier,
        calloutId = callout and callout.id or nil,
        backupType = backupType,
        state = E.BackupState.Requested,
        createdAt = os.time(),
    }
    if callout then
        callout.backup[#callout.backup + 1] = { id = requestId, type = backupType, label = backup.label, state = E.BackupState.Requested }
    end
    S.Audit(source, 'backup.request', 'backup', requestId, { type = backupType, callout = callout and callout.id or nil })
    TriggerClientEvent('clp_lspdfr:client:backupRequested', source, requestId, backupType, backup, callout)
    U.notify(source, _U('backup_requested', backup.label), 'info')
    return { ok = true, state = S.GetPublicState(source), backupId = requestId }
end

function S.HandleCalloutAction(source, payload)
    if S.RateLimited(source, 'calloutAction', Config.Security.eventRateLimitMs) then
        return { ok = false, error = 'rate_limited' }
    end
    local duty = S.GetDuty(source)
    if not duty then return { ok = false, error = 'not_on_duty' } end
    local action = U.cleanString(payload and payload.action, 80)
    local calloutId = U.cleanString(payload and payload.calloutId or duty.currentCallout, 100)
    local callout = calloutId and S.State.callouts[calloutId] or nil
    if not callout or callout.source ~= source then return { ok = false, error = 'no_active_callout' } end

    if payload and payload.coords and U.distance(payload.coords, callout.coords) > Config.Security.maxActionDistance then
        return { ok = false, error = 'too_far' }
    end

    if action == 'phase' or action == 'arrive' or action == 'accept' then
        return S.AdvanceCalloutPhase(source, callout.id)
    elseif action == 'request_backup' then
        return S.RequestBackup(source, payload and payload.backupType or 'patrol')
    elseif action == 'complete' or action == 'code4' then
        return S.CompleteCallout(callout.id, payload and payload.outcome or 'code4', source)
    elseif action == 'cancel' then
        return S.CompleteCallout(callout.id, 'abgebrochen', source)
    end

    return { ok = false, error = 'unknown_action' }
end

S.RegisterApi('callout:phase', function(source, payload) return S.AdvanceCalloutPhase(source, payload and payload.calloutId) end)
S.RegisterApi('callout:code4', function(source, payload)
    local duty = S.GetDuty(source)
    return duty and duty.currentCallout and S.CompleteCallout(duty.currentCallout, payload and payload.outcome or 'code4', source) or { ok = false, error = 'no_active_callout' }
end)
S.RegisterApi('callout:cancel', function(source)
    local duty = S.GetDuty(source)
    return duty and duty.currentCallout and S.CompleteCallout(duty.currentCallout, 'abgebrochen', source) or { ok = false, error = 'no_active_callout' }
end)
S.RegisterApi('callout:backup', function(source, payload) return S.RequestBackup(source, payload and payload.backupType or 'patrol') end)
S.RegisterApi('calloutAction', function(source, payload) return S.HandleCalloutAction(source, payload or {}) end)
S.RegisterApi('requestCallout', function(source, payload)
    local duty = S.GetDuty(source)
    if not duty then return { ok = false, error = 'not_on_duty' } end
    local offer = S.CreateDispatchOffer(source, payload and payload.coords, true)
    if not offer then return { ok = false, error = 'no_callouts' } end
    return S.AcceptDispatchOffer(source, { offerId = offer.id })
end)
