local U = LSPDFR.Utils
local DB = LSPDFR.DB
local S = LSPDFR.Server

local function identifierOrError(source)
    local identifier = S.GetIdentifier(source)
    if not identifier then return nil, { ok = false, error = 'no_player' } end
    return identifier, nil
end

local function decodeRows(rows, fields)
    for _, row in ipairs(rows or {}) do
        for _, field in ipairs(fields or {}) do
            row[field:gsub('_json$', '')] = U.decode(row[field], {})
        end
    end
    return rows
end

function S.GetRecords(source)
    local identifier, err = identifierOrError(source)
    if not identifier then return err end

    local callouts = DB.query('SELECT id, type, title, status, priority, phase, objective, location_label, outcome, xp_awarded, started_at, ended_at FROM clp_lspdfr_callouts WHERE identifier = ? ORDER BY started_at DESC LIMIT 40', { identifier })
    local trafficStops = DB.query('SELECT id, callout_id, plate, status, behavior, outcome, started_at, ended_at FROM clp_lspdfr_traffic_stops WHERE identifier = ? ORDER BY started_at DESC LIMIT 40', { identifier })
    local tickets = DB.query('SELECT id, callout_id, traffic_stop_id, plate, offender_name, amount, reason, created_at FROM clp_lspdfr_tickets WHERE identifier = ? ORDER BY created_at DESC LIMIT 40', { identifier })
    local arrests = DB.query('SELECT id, callout_id, traffic_stop_id, offender_name, charges_json, sentence, created_at FROM clp_lspdfr_arrests WHERE identifier = ? ORDER BY created_at DESC LIMIT 40', { identifier })
    local evidence = DB.query('SELECT id, callout_id, traffic_stop_id, label, evidence_type, created_at FROM clp_lspdfr_evidence WHERE identifier = ? ORDER BY created_at DESC LIMIT 40', { identifier })
    local reports = DB.query('SELECT id, callout_id, traffic_stop_id, title, summary, outcome, created_at FROM clp_lspdfr_reports WHERE identifier = ? ORDER BY created_at DESC LIMIT 40', { identifier })

    return {
        ok = true,
        callouts = callouts or {},
        trafficStops = trafficStops or {},
        tickets = tickets or {},
        arrests = decodeRows(arrests or {}, { 'charges_json' }),
        evidence = evidence or {},
        reports = reports or {},
    }
end

function S.SearchPerson(source, payload)
    local query = U.cleanString(payload and payload.query, 80)
    if query == '' then return { ok = false, error = 'missing_query' } end
    local rows = DB.query(
        [[
            SELECT id, name, dob, license_status, insurance_status, registration_status, behavior,
                   intoxication, nervousness, aggression, has_weapon, has_contraband, warrant_count, warrants_json, created_at
            FROM clp_lspdfr_npc_profiles
            WHERE name LIKE ? OR dob = ?
            ORDER BY created_at DESC
            LIMIT 25
        ]],
        { '%' .. query .. '%', query }
    )
    return { ok = true, results = decodeRows(rows or {}, { 'warrants_json' }) }
end

function S.SearchPlate(source, payload)
    local plate = U.cleanString(payload and payload.plate, 20):upper()
    if plate == '' then return { ok = false, error = 'missing_plate' } end
    local rows = DB.query(
        [[
            SELECT id, plate, model, owner_name, stolen, insurance_status, registration_status, flags_json, created_at
            FROM clp_lspdfr_vehicle_records
            WHERE plate LIKE ?
            ORDER BY created_at DESC
            LIMIT 25
        ]],
        { '%' .. plate .. '%' }
    )
    return { ok = true, results = decodeRows(rows or {}, { 'flags_json' }) }
end

S.RegisterApi('records', function(source) return S.GetRecords(source) end)
S.RegisterApi('records:list', function(source) return S.GetRecords(source) end)
S.RegisterApi('records:person', function(source, payload) return S.SearchPerson(source, payload or {}) end)
S.RegisterApi('records:plate', function(source, payload) return S.SearchPlate(source, payload or {}) end)
