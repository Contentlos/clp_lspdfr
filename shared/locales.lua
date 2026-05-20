Locales = {}

Locales.de = {
    duty_started = 'Dienst gestartet.',
    duty_ended = 'Dienst beendet.',
    already_on_duty = 'Du bist bereits im Dienst.',
    not_on_duty = 'Du bist nicht im Dienst.',
    no_permission = 'Keine Berechtigung.',
    callout_created = 'Neuer Einsatz: %s',
    callout_completed = 'Einsatz abgeschlossen.',
    callout_cancelled = 'Einsatz abgebrochen.',
    no_active_callout = 'Kein aktiver Einsatz.',
    no_traffic_stop = 'Keine aktive Verkehrskontrolle.',
    backup_requested = 'Unterstuetzung angefordert: %s',
    player_target_blocked = 'Diese Aktion ist im Nur-KI-Modus fuer Spieler blockiert.',
    traffic_stop_started = 'Verkehrskontrolle gestartet.',
    traffic_stop_no_vehicle = 'Kein geeignetes KI-Fahrzeug vor dir.',
    ticket_issued = 'Strafzettel ausgestellt: %s ($%s)',
    arrest_logged = 'Festnahme protokolliert.',
    evidence_added = 'Beweis hinzugefuegt.',
    health_ok = 'CLP LSPDFR laeuft.',
}

function _U(key, ...)
    local locale = Config and Config.Locale or 'de'
    local value = Locales[locale] and Locales[locale][key] or key
    if select('#', ...) > 0 then
        return string.format(value, ...)
    end
    return value
end
