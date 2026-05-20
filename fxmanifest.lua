fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'clp_lspdfr'
author 'CLP Development'
description 'Eigenstaendige KI-fokussierte Polizeiplattform im LSPDFR-Stil fuer ESX Legacy'
version '1.0.0'

shared_scripts {
    'shared/config.lua',
    'shared/enums.lua',
    'shared/callout_definitions.lua',
    'shared/locales.lua',
    'shared/utils.lua',
}

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'server/database.lua',
    'server/main.lua',
    'server/duty.lua',
    'server/dispatch.lua',
    'server/callouts.lua',
    'server/traffic.lua',
    'server/records.lua',
    'server/evidence.lua',
    'server/admin.lua',
    'server/exports.lua',
}

client_scripts {
    'client/main.lua',
    'client/blips.lua',
    'client/nui.lua',
    'client/duty.lua',
    'client/patrol.lua',
    'client/traffic_scanner.lua',
    'client/traffic_stop.lua',
    'client/npc_ai.lua',
    'client/callout_runtime.lua',
    'client/backup.lua',
    'client/interaction.lua',
}

ui_page 'html/index.html'

files {
    'html/index.html',
    'html/style.css',
    'html/script.js',
    'sql/install.sql',
}

dependencies {
    'es_extended',
    'oxmysql',
    'ox_target',
}

provide 'clp_lspdfr'
