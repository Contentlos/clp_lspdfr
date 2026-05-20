LSPDFR = LSPDFR or {}
LSPDFR.DB = {}

local DB = LSPDFR.DB

function DB.query(sql, params)
    return MySQL.query.await(sql, params or {})
end

function DB.single(sql, params)
    return MySQL.single.await(sql, params or {})
end

function DB.scalar(sql, params)
    return MySQL.scalar.await(sql, params or {})
end

function DB.insert(sql, params)
    return MySQL.insert.await(sql, params or {})
end

function DB.update(sql, params)
    return MySQL.update.await(sql, params or {})
end

function DB.columnExists(tableName, columnName)
    local result = DB.scalar(
        [[
            SELECT COUNT(*)
            FROM INFORMATION_SCHEMA.COLUMNS
            WHERE TABLE_SCHEMA = DATABASE()
              AND TABLE_NAME = ?
              AND COLUMN_NAME = ?
        ]],
        { tableName, columnName }
    )
    return (tonumber(result) or 0) > 0
end

function DB.ensureColumn(tableName, columnName, alterSql)
    if not DB.columnExists(tableName, columnName) then
        DB.query(alterSql)
    end
end

local function splitSqlStatements(sql)
    local statements = {}
    local buffer = {}

    for line in (sql .. '\n'):gmatch('(.-)\n') do
        local trimmed = line:gsub('^%s+', ''):gsub('%s+$', '')
        if trimmed ~= '' and not trimmed:match('^%-%-') then
            buffer[#buffer + 1] = line
            if trimmed:sub(-1) == ';' then
                local statement = table.concat(buffer, '\n')
                statement = statement:gsub(';%s*$', '')
                if statement:gsub('%s+', '') ~= '' then
                    statements[#statements + 1] = statement
                end
                buffer = {}
            end
        end
    end

    return statements
end

function DB.migrate()
    local sql = LoadResourceFile(GetCurrentResourceName(), 'sql/install.sql')
    if not sql or sql == '' then
        print('[clp_lspdfr] sql/install.sql fehlt')
        return false
    end

    for _, statement in ipairs(splitSqlStatements(sql)) do
        DB.query(statement)
    end

    DB.ensureColumn('clp_lspdfr_officers', 'department', "ALTER TABLE clp_lspdfr_officers ADD COLUMN department VARCHAR(40) NOT NULL DEFAULT 'lspd' AFTER name")
    DB.ensureColumn('clp_lspdfr_officers', 'callsign', "ALTER TABLE clp_lspdfr_officers ADD COLUMN callsign VARCHAR(40) NULL AFTER department")
    DB.ensureColumn('clp_lspdfr_officers', 'total_traffic_stops', "ALTER TABLE clp_lspdfr_officers ADD COLUMN total_traffic_stops INT NOT NULL DEFAULT 0 AFTER total_callouts")
    DB.ensureColumn('clp_lspdfr_sessions', 'department', "ALTER TABLE clp_lspdfr_sessions ADD COLUMN department VARCHAR(40) NULL AFTER source")
    DB.ensureColumn('clp_lspdfr_sessions', 'callsign', "ALTER TABLE clp_lspdfr_sessions ADD COLUMN callsign VARCHAR(40) NULL AFTER department")
    DB.ensureColumn('clp_lspdfr_sessions', 'patrol_zone', "ALTER TABLE clp_lspdfr_sessions ADD COLUMN patrol_zone VARCHAR(40) NULL AFTER callsign")
    DB.ensureColumn('clp_lspdfr_callouts', 'phase', "ALTER TABLE clp_lspdfr_callouts ADD COLUMN phase VARCHAR(80) NULL AFTER priority")
    DB.ensureColumn('clp_lspdfr_callouts', 'objective', "ALTER TABLE clp_lspdfr_callouts ADD COLUMN objective VARCHAR(220) NULL AFTER phase")
    DB.ensureColumn('clp_lspdfr_callouts', 'location_label', "ALTER TABLE clp_lspdfr_callouts ADD COLUMN location_label VARCHAR(120) NULL AFTER zone_id")
    DB.ensureColumn('clp_lspdfr_callouts', 'coord_x', "ALTER TABLE clp_lspdfr_callouts ADD COLUMN coord_x DOUBLE NULL AFTER location_label")
    DB.ensureColumn('clp_lspdfr_callouts', 'coord_y', "ALTER TABLE clp_lspdfr_callouts ADD COLUMN coord_y DOUBLE NULL AFTER coord_x")
    DB.ensureColumn('clp_lspdfr_callouts', 'coord_z', "ALTER TABLE clp_lspdfr_callouts ADD COLUMN coord_z DOUBLE NULL AFTER coord_y")
    DB.ensureColumn('clp_lspdfr_tickets', 'traffic_stop_id', "ALTER TABLE clp_lspdfr_tickets ADD COLUMN traffic_stop_id VARCHAR(80) NULL AFTER callout_id")
    DB.ensureColumn('clp_lspdfr_tickets', 'npc_profile_id', "ALTER TABLE clp_lspdfr_tickets ADD COLUMN npc_profile_id VARCHAR(80) NULL AFTER traffic_stop_id")
    DB.ensureColumn('clp_lspdfr_tickets', 'vehicle_record_id', "ALTER TABLE clp_lspdfr_tickets ADD COLUMN vehicle_record_id VARCHAR(80) NULL AFTER npc_profile_id")
    DB.ensureColumn('clp_lspdfr_arrests', 'traffic_stop_id', "ALTER TABLE clp_lspdfr_arrests ADD COLUMN traffic_stop_id VARCHAR(80) NULL AFTER callout_id")
    DB.ensureColumn('clp_lspdfr_arrests', 'npc_profile_id', "ALTER TABLE clp_lspdfr_arrests ADD COLUMN npc_profile_id VARCHAR(80) NULL AFTER traffic_stop_id")
    DB.ensureColumn('clp_lspdfr_evidence', 'traffic_stop_id', "ALTER TABLE clp_lspdfr_evidence ADD COLUMN traffic_stop_id VARCHAR(80) NULL AFTER callout_id")
    DB.ensureColumn('clp_lspdfr_evidence', 'evidence_type', "ALTER TABLE clp_lspdfr_evidence ADD COLUMN evidence_type VARCHAR(60) NOT NULL DEFAULT 'notiz' AFTER label")
    DB.ensureColumn('clp_lspdfr_evidence', 'coord_x', "ALTER TABLE clp_lspdfr_evidence ADD COLUMN coord_x DOUBLE NULL AFTER evidence_type")
    DB.ensureColumn('clp_lspdfr_evidence', 'coord_y', "ALTER TABLE clp_lspdfr_evidence ADD COLUMN coord_y DOUBLE NULL AFTER coord_x")
    DB.ensureColumn('clp_lspdfr_evidence', 'coord_z', "ALTER TABLE clp_lspdfr_evidence ADD COLUMN coord_z DOUBLE NULL AFTER coord_y")

    DB.query(
        'INSERT INTO clp_lspdfr_settings (setting_key, setting_value) VALUES (?, ?) ON DUPLICATE KEY UPDATE setting_value = VALUES(setting_value)',
        { 'schema_version', '2' }
    )

    print('[clp_lspdfr] Datenbankschema bereit')
    return true
end

function DB.health()
    local ok, result = pcall(function()
        return DB.scalar('SELECT COUNT(*) FROM clp_lspdfr_officers')
    end)
    return {
        ok = ok,
        officers = ok and (tonumber(result) or 0) or 0,
        error = ok and nil or tostring(result),
    }
end
