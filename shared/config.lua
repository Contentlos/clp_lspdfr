Config = {}

Config.Debug = false
Config.Locale = 'de'
Config.ResourceName = 'clp_lspdfr'

Config.Commands = {
    tablet = 'lspdfr',
}

Config.Keybinds = {
    tablet = 'F9',
    trafficStop = 'E',
    interact = 'E',
    acceptDispatch = 'Y',
    rejectDispatch = 'N',
    code4 = 'END',
    scanVehicle = 'LMENU',
    plateCheck = 'G',
    clearMarked = 'BACK',
}

Config.TrafficScanner = {
    enabled = true,
    scanKey = 'LMENU',
    stopKey = 'E',
    checkPlateKey = 'G',
    clearKey = 'BACK',
    maxDistance = 45.0,
    maxAngle = 35.0,
    updateMs = 350,
    requirePoliceVehicle = false,
    ignoreEmergencyVehicles = true,
    ignoreEmptyVehicles = true,
    ignoreDeadDrivers = true,
    drawMarker = true,
    drawPlateHud = true,
    markerType = 1,
    markerHeight = 1.0,
    markerSize = 1.0,
    markerColor = { r = 255, g = 200, b = 0, a = 140 },
    blipSprite = 225,
    blipColor = 5,
    markedExpireMs = 12000,
    rescanGraceMs = 250,
}

Config.TrafficStop = {
    pullOverTimeoutMs = 14000,
    minStopSpeed = 1.6,
    minStopDistance = 18.0,
    fleeChance = {
        wanted = 75,
        fleeing = 100,
        nervous = 15,
        intoxicated = 8,
        aggressive = 25,
        confused = 10,
        cooperative = 0,
        hostile = 65,
    },
    behaviorIndicators = {
        cooperative = { delayMs = 1500, indicators = true, slowFactor = 1.0 },
        nervous = { delayMs = 3500, indicators = true, slowFactor = 0.9 },
        intoxicated = { delayMs = 4200, indicators = false, slowFactor = 0.7 },
        confused = { delayMs = 5500, indicators = false, slowFactor = 0.6 },
        aggressive = { delayMs = 2000, indicators = true, slowFactor = 1.0 },
        hostile = { delayMs = 2200, indicators = false, slowFactor = 1.0 },
        wanted = { delayMs = 2400, indicators = false, slowFactor = 1.0 },
        fleeing = { delayMs = 0, indicators = false, slowFactor = 1.0 },
    },
    fallbackFreezeMs = 2500,
    approachDistance = 4.0,
    sirenSignalMs = 4000,
}

Config.Target = {
    enabled = true,
    resource = 'ox_target',
    stationRadius = 2.4,
    stationDistance = 2.8,
    vehicleDistance = 3.2,
    pedDistance = 2.6,
    stations = {
        { id = 'mission_row', label = 'Polizeiwache Mission Row', coords = vector3(441.22, -981.93, 30.69), department = 'lspd', patrolZone = 'city' },
        { id = 'vespucci', label = 'Polizeiwache Vespucci', coords = vector3(-1096.64, -809.72, 19.27), department = 'lspd', patrolZone = 'city' },
        { id = 'sandy', label = 'Sheriffbuero Sandy Shores', coords = vector3(1853.33, 3689.73, 34.27), department = 'bcso', patrolZone = 'county' },
        { id = 'paleto', label = 'Sheriffbuero Paleto Bay', coords = vector3(-447.68, 6013.86, 31.72), department = 'bcso', patrolZone = 'county' },
    },
}

Config.Access = {
    allowAllPlayers = true,
    playerRpMode = false,
    adminGroups = {
        owner = true,
        superadmin = true,
        admin = true,
    },
}

Config.Security = {
    maxActionDistance = 115.0,
    maxInteractionDistance = 5.5,
    nuiRateLimitMs = 250,
    eventRateLimitMs = 500,
    rejectPlayerTargets = true,
}

Config.Patrol = {
    pulseIntervalMs = 45000,
    offerChance = 38,
    manualOfferCooldownMs = 10000,
    ambientOfferCooldownMs = 120000,
    offerExpireMs = 45000,
    zones = {
        city = { label = 'Stadtgebiet', weight = 45 },
        highway = { label = 'Autobahn', weight = 25 },
        county = { label = 'County', weight = 30 },
    },
}

Config.SpawnBudgets = {
    perOfficerEntities = 24,
    globalEntities = 220,
    cleanupDistance = 750.0,
}

Config.Accounts = {
    ticketAccount = 'bank',
}

Config.Ranks = {
    { id = 'cadet', label = 'Anwaerter', minXp = 0 },
    { id = 'officer', label = 'Beamter I', minXp = 250 },
    { id = 'officer_ii', label = 'Beamter II', minXp = 750 },
    { id = 'sergeant', label = 'Wachtmeister', minXp = 1600 },
    { id = 'lieutenant', label = 'Leutnant', minXp = 3200 },
    { id = 'captain', label = 'Hauptmann', minXp = 6500 },
}

Config.Departments = {
    { id = 'lspd', label = 'Polizei Los Santos', callsignPrefix = 'LSPD', color = '#2563eb' },
    { id = 'bcso', label = 'Sheriffbuero Blaine County', callsignPrefix = 'BCSO', color = '#b45309' },
    { id = 'sahp', label = 'Autobahnpolizei San Andreas', callsignPrefix = 'SAHP', color = '#dc2626' },
}

Config.Vehicles = {
    patrol = { preferred = { 'polcharger18', 'polbuffals', 'polbmwm3', 'polbmwm7' }, fallback = { 'police', 'police2', 'police3' } },
    supervisor = { preferred = { 'unmarkedjl', 'umkbuffals', 'umkbuffals2' }, fallback = { 'fbi', 'police4' } },
    k9 = { preferred = { 'polk9', 'polcharger18' }, fallback = { 'police2' } },
    unmarked = { preferred = { 'unmarkedjl', 'umkbuffals', 'umkbuffals2', 'umkbuffals3' }, fallback = { 'fbi', 'fbi2' } },
    bike = { preferred = { 'polbike' }, fallback = { 'policeb' } },
    swat = { preferred = { 'sw_bearcat', 'poldurango' }, fallback = { 'riot', 'police4' } },
    air = { preferred = { 'polheli', 'polmav', 'fibheli' }, fallback = { 'polmav' } },
    transport = { preferred = { 'USMSRumpo', 'sw_sprinter' }, fallback = { 'policet' } },
    tow = { preferred = {}, fallback = { 'towtruck', 'towtruck2' } },
    ems = { preferred = { 'ambulance1', 'Ambulance_Dodge_RAM', 'RoyalDodgeRAMems' }, fallback = { 'ambulance' } },
    fire = { preferred = {}, fallback = { 'firetruk' } },
}

Config.BackupTypes = {
    patrol = { label = 'Streife', vehicle = 'patrol', units = 1, armed = false, code = 'Code 2' },
    code3 = { label = 'Code 3 Einheit', vehicle = 'patrol', units = 2, armed = true, code = 'Code 3' },
    supervisor = { label = 'Vorgesetzter', vehicle = 'supervisor', units = 1, armed = false, code = 'Code 2' },
    k9 = { label = 'K9-Einheit', vehicle = 'k9', units = 1, armed = false, code = 'Code 2', dog = true },
    transport = { label = 'Gefangenentransport', vehicle = 'transport', units = 1, armed = false, code = 'Code 2' },
    tow = { label = 'Abschleppdienst', vehicle = 'tow', units = 1, armed = false, code = 'Code 2' },
    ems = { label = 'Rettungsdienst', vehicle = 'ems', units = 2, armed = false, code = 'Code 2' },
    fire = { label = 'Feuerwehr', vehicle = 'fire', units = 2, armed = false, code = 'Code 2' },
    swat = { label = 'SEK', vehicle = 'swat', units = 4, armed = true, code = 'Code 3' },
    air = { label = 'Luftunterstuetzung', vehicle = 'air', units = 1, armed = false, code = 'Code 3' },
}

Config.CalloutZones = {
    { id = 'ls_city', patrolZone = 'city', label = 'Los Santos', coords = vector3(233.2, -860.5, 29.9), radius = 2600.0, weight = 50 },
    { id = 'highway', patrolZone = 'highway', label = 'Autobahn', coords = vector3(1112.7, 2690.6, 38.0), radius = 3600.0, weight = 20 },
    { id = 'sandy', patrolZone = 'county', label = 'Sandy Shores', coords = vector3(1853.2, 3689.2, 34.2), radius = 1700.0, weight = 25 },
    { id = 'paleto', patrolZone = 'county', label = 'Paleto Bay', coords = vector3(-174.4, 6219.2, 31.5), radius = 1500.0, weight = 15 },
}

Config.Peds = {
    suspects = {
        'a_m_m_business_01', 'a_m_y_business_02', 'a_f_y_business_01', 'a_m_m_skater_01',
        'a_m_y_stlat_01', 'a_f_y_hipster_02', 'g_m_y_mexgoon_02', 'g_m_y_ballaorig_01',
    },
    officers = { 's_m_y_cop_01', 's_f_y_cop_01', 's_m_y_hwaycop_01' },
    medics = { 's_m_m_paramedic_01' },
    firefighters = { 's_m_y_fireman_01' },
}

Config.NpcProfiles = {
    firstNames = { 'Alex', 'Ben', 'Chris', 'Daniel', 'Elias', 'Jan', 'Luca', 'Mara', 'Nina', 'Sofia', 'Tina', 'Milan', 'Noah', 'Lea' },
    lastNames = { 'Becker', 'Fischer', 'Koenig', 'Meyer', 'Schneider', 'Wagner', 'Weber', 'Wolf', 'Zimmer', 'Kowalski', 'Brandt' },
    behaviors = {
        cooperative = 26,
        nervous = 20,
        intoxicated = 13,
        wanted = 12,
        aggressive = 10,
        fleeing = 8,
        confused = 7,
        armed = 3,
        hostile = 1,
    },
}

Config.TicketReasons = {
    { id = 'speeding', label = 'Geschwindigkeit', amount = 450 },
    { id = 'reckless', label = 'Ruecksichtsloses Fahren', amount = 900 },
    { id = 'red_light', label = 'Rote Ampel', amount = 250 },
    { id = 'no_license', label = 'Keine Fahrerlaubnis', amount = 1200 },
    { id = 'vehicle_defect', label = 'Fahrzeugmaengel', amount = 300 },
    { id = 'registration', label = 'Zulassung ungueltig', amount = 650 },
    { id = 'insurance', label = 'Versicherung ungueltig', amount = 750 },
}

Config.Charges = {
    { id = 'resisting', label = 'Widerstand', severity = 'misdemeanor' },
    { id = 'dui', label = 'Fahren unter Einfluss', severity = 'misdemeanor' },
    { id = 'stolen_vehicle', label = 'Fahrzeugdiebstahl', severity = 'felony' },
    { id = 'illegal_weapon', label = 'Illegale Waffe', severity = 'felony' },
    { id = 'assault', label = 'Koerperverletzung', severity = 'felony' },
    { id = 'warrant', label = 'Offener Haftbefehl', severity = 'felony' },
}

Config.Creator = {
    allowRuntimeCallouts = true,
    presetKinds = {
        station = true,
        callout_zone = true,
        callout_type = true,
        npc_behavior = true,
        backup_preset = true,
        rank_preset = true,
        ticket_reason = true,
        charge = true,
    },
}
