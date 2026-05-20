local U = LSPDFR.Utils
local DB = LSPDFR.DB
local S = LSPDFR.Server

function S.LoadCreatorPresets()
    S.State.calloutTypes = U.copy(Config.CalloutTypes)
    local rows = DB.query('SELECT id, kind, label, enabled, data_json FROM clp_lspdfr_creator_presets WHERE enabled = 1', {})
    for _, row in ipairs(rows or {}) do
        if row.kind == 'callout_type' then
            local data = U.decode(row.data_json, nil)
            local normalized = S.NormalizeCalloutDefinition and S.NormalizeCalloutDefinition(data)
            if normalized then
                S.State.calloutTypes[normalized.id] = normalized
            end
        end
    end
    U.debug('Ersteller-Daten neu geladen')
end

local function listPresets(source)
    if not S.IsAdmin(source) then return { ok = false, error = 'no_permission' } end
    local rows = DB.query('SELECT id, kind, label, enabled, data_json, updated_by, updated_at FROM clp_lspdfr_creator_presets ORDER BY updated_at DESC LIMIT 100', {})
    for _, row in ipairs(rows or {}) do
        row.enabled = row.enabled == 1 or row.enabled == true
        row.data = U.decode(row.data_json, {})
    end
    return { ok = true, presets = rows or {}, kinds = Config.Creator.presetKinds }
end

local function savePreset(source, payload)
    if not S.IsAdmin(source) then return { ok = false, error = 'no_permission' } end
    payload = payload or {}
    local kind = U.cleanString(payload.kind, 60)
    local id = U.cleanString(payload.id, 80)
    local label = U.cleanString(payload.label or id, 160)
    if id == '' then return { ok = false, error = 'missing_id' } end
    if not Config.Creator.presetKinds[kind] then return { ok = false, error = 'bad_kind' } end
    if kind == 'callout_type' then
        local normalized, err = S.NormalizeCalloutDefinition(payload.data or {})
        if not normalized then return { ok = false, error = err or 'bad_definition' } end
        payload.data = normalized
    end
    local identifier = S.GetIdentifier(source)
    DB.query(
        [[
            INSERT INTO clp_lspdfr_creator_presets (id, kind, label, enabled, data_json, updated_by)
            VALUES (?, ?, ?, ?, ?, ?)
            ON DUPLICATE KEY UPDATE kind = VALUES(kind), label = VALUES(label), enabled = VALUES(enabled), data_json = VALUES(data_json), updated_by = VALUES(updated_by)
        ]],
        { id, kind, label, payload.enabled == false and 0 or 1, U.encode(payload.data or {}), identifier }
    )
    S.Audit(source, 'admin.preset.save', 'creator_preset', id, { kind = kind, label = label })
    S.LoadCreatorPresets()
    return listPresets(source)
end

local function togglePreset(source, payload)
    if not S.IsAdmin(source) then return { ok = false, error = 'no_permission' } end
    local id = U.cleanString(payload and payload.id, 80)
    if id == '' then return { ok = false, error = 'missing_id' } end
    DB.update('UPDATE clp_lspdfr_creator_presets SET enabled = ? WHERE id = ?', { payload.enabled == false and 0 or 1, id })
    S.Audit(source, 'admin.preset.toggle', 'creator_preset', id, { enabled = payload.enabled ~= false })
    S.LoadCreatorPresets()
    return listPresets(source)
end

S.RegisterApi('admin:listPresets', function(source) return listPresets(source) end)
S.RegisterApi('admin:savePreset', function(source, payload) return savePreset(source, payload or {}) end)
S.RegisterApi('admin:togglePreset', function(source, payload) return togglePreset(source, payload or {}) end)
S.RegisterApi('admin:reloadPresets', function(source)
    if not S.IsAdmin(source) then return { ok = false, error = 'no_permission' } end
    S.LoadCreatorPresets()
    S.Audit(source, 'admin.preset.reload', 'creator_preset', 'runtime', {})
    return listPresets(source)
end)
