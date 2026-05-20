local S = LSPDFR.Server

exports('IsOfficerActive', function(source)
    return S.GetDuty(source) ~= nil
end)

exports('GetOfficerProfile', function(identifier)
    local officer = S.EnsureOfficer(identifier, 'Beamter')
    return S.OfficerPublic(officer)
end)

exports('StartDuty', function(source, options)
    return S.StartDuty(source, options or {})
end)

exports('EndDuty', function(source)
    return S.EndDuty(source)
end)

exports('RegisterCallout', function(definition)
    local normalized, err = S.NormalizeCalloutDefinition(definition)
    if not normalized then return false, err end
    S.State.calloutTypes[normalized.id] = normalized
    return true, normalized.id
end)

exports('CreateCallout', function(typeId, coords, options)
    options = options or {}
    local source = tonumber(options.source)
    if not source then return { ok = false, error = 'missing_source' } end
    return S.CreateCallout(source, typeId, coords, options)
end)

exports('CompleteCallout', function(calloutId, outcome)
    return S.CompleteCallout(calloutId, outcome or 'code4')
end)

exports('AddOfficerXP', function(identifier, amount, reason)
    return S.AddOfficerXP(identifier, amount, reason)
end)

exports('StartTrafficStop', function(source, vehicleNetId)
    return S.StartTrafficStop(source, { vehicleNetId = vehicleNetId })
end)

exports('RequestBackup', function(source, backupType)
    return S.RequestBackup(source, backupType or 'patrol')
end)
