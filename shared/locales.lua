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
    player_target_blocked = 'Spielerfahrzeuge sind im NPC-Modus blockiert.',
    traffic_stop_started = 'Verkehrskontrolle gestartet.',
    traffic_stop_no_vehicle = 'Kein KI-Fahrzeug im Sichtbereich.',
    traffic_stop_no_marked = 'Kein Fahrzeug markiert. Druecke ALT, um zu scannen.',
    traffic_stop_no_driver = 'Fahrzeug hat keinen Fahrer.',
    traffic_stop_dead_driver = 'Fahrer ist nicht ansprechbar.',
    traffic_stop_marked = 'Fahrzeug markiert: %s (%.1fm).',
    traffic_stop_cleared = 'Markierung aufgehoben.',
    traffic_stop_signal = 'Anhaltesignal gegeben.',
    traffic_stop_pulling_over = 'Fahrer faehrt rechts ran.',
    traffic_stop_stopped = 'Fahrzeug steht. Annaeherung moeglich.',
    traffic_stop_pursuit = 'Fahrer fluechtet! Verfolgung gestartet.',
    traffic_stop_timeout = 'Fahrer reagiert nicht. Fallback aktiv.',
    plate_check_running = 'Kennzeichenpruefung laeuft...',
    plate_check_result = 'Kennzeichen %s | Zulassung: %s | Versicherung: %s',
    plate_check_stolen = 'ACHTUNG: Fahrzeug ist als gestohlen gemeldet.',
    plate_check_bolo = 'BOLO-Treffer auf Fahrzeug %s.',
    plate_check_clear = 'Kein Eintrag im System.',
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
