local U = LSPDFR.Utils
local DB = LSPDFR.DB
local S = LSPDFR.Server

function S.AddEvidence(source, payload)
    local duty = S.GetDuty(source)
    if not duty then return { ok = false, error = 'not_on_duty' } end
    payload = payload or {}
    local label = U.cleanString(payload.label or 'Beweis', 160)
    if label == '' then return { ok = false, error = 'missing_label' } end
    local coords = payload.coords or {}
    local calloutId = U.cleanString(payload.calloutId or duty.currentCallout, 100)
    local trafficStopId = U.cleanString(payload.trafficStopId or duty.trafficStop, 100)

    DB.insert(
        [[
            INSERT INTO clp_lspdfr_evidence
            (identifier, callout_id, traffic_stop_id, label, evidence_type, coord_x, coord_y, coord_z, data_json)
            VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
        ]],
        {
            duty.identifier,
            calloutId ~= '' and calloutId or nil,
            trafficStopId ~= '' and trafficStopId or nil,
            label,
            U.cleanString(payload.evidenceType or 'notiz', 60),
            coords.x, coords.y, coords.z,
            U.encode(payload.data or {}),
        }
    )
    S.Audit(source, 'evidence.add', 'evidence', label, { calloutId = calloutId, trafficStopId = trafficStopId })
    U.notify(source, _U('evidence_added'), 'success')
    return { ok = true, state = S.GetPublicState(source) }
end

function S.CreateReport(source, payload)
    local duty = S.GetDuty(source)
    if not duty then return { ok = false, error = 'not_on_duty' } end
    payload = payload or {}
    local title = U.cleanString(payload.title or 'Einsatzbericht', 160)
    local summary = U.cleanString(payload.summary or '', 4000)
    DB.insert(
        'INSERT INTO clp_lspdfr_reports (identifier, callout_id, traffic_stop_id, title, summary, outcome) VALUES (?, ?, ?, ?, ?, ?)',
        {
            duty.identifier,
            U.cleanString(payload.calloutId or duty.currentCallout, 100),
            U.cleanString(payload.trafficStopId or duty.trafficStop, 100),
            title,
            summary,
            U.cleanString(payload.outcome or 'offen', 80),
        }
    )
    S.Audit(source, 'report.create', 'report', title, { outcome = payload.outcome })
    return { ok = true, state = S.GetPublicState(source), message = 'Bericht gespeichert.' }
end

S.RegisterApi('evidence:add', function(source, payload) return S.AddEvidence(source, payload or {}) end)
S.RegisterApi('reports:create', function(source, payload) return S.CreateReport(source, payload or {}) end)
