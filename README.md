# CLP LSPDFR

Eigenstaendige, KI-fokussierte Polizeiplattform im LSPDFR-Stil fuer FiveM ESX Legacy.

## Voraussetzungen

- `es_extended`
- `oxmysql`
- `ox_target`

Die Resource ist standalone und braucht kein `clp_dispatch`, `clp_statenet`, `clp_target` oder qbcore.

## Struktur

- `shared/`: Config, Enums, deutsche Texte, Utils und szenariobasierte Einsatzdefinitionen.
- `server/`: Dienst, Funk, Einsaetze, Verkehrskontrollen, Akten, Beweise, Admin und Exports.
- `client/`: Dienststellen, Streife, Verkehrskontrollen, KI-Reaktionen, Einsatzruntime, Unterstuetzung, Blips und NUI-Bridge.
- `html/`: Vanilla-NUI-MDT ohne Build-Step.
- `sql/`: installierbares und migrationssicheres MySQL-Schema.

## Bedienung

- Dienst starten/beenden ueber ox_target an Dienststellen.
- `/lspdfr` und `F9` oeffnen das MDT als Ausweichbedienung.
- Verkehrskontrollen ueber ox_target an KI-Fahrzeugen oder die konfigurierte Taste.
- Funkauftraege laufen passiv im Streifendienst und koennen mit `Y` angenommen oder mit `N` abgelehnt werden.
- `END` meldet Code 4, wenn ein Einsatz oder eine Verkehrskontrolle aktiv ist.

## Aktuelle Kernfeatures

- Serverseitig autoritativer Dienststatus mit Session-Speicherung.
- Patrol-State mit 10-8/10-6, Funkangeboten, Cooldowns und Einsatzannahme.
- Szenariobasierte Callouts mit Phasen, Zieltext, Prioritaet, Gebiet und sauberem Abschluss.
- Verkehrskontrollen mit serverseitigem KI-Personenprofil, Fahrzeugakte, Kennzeichen-/Ausweis-/Lizenzpruefung, Test, Suche, Strafzettel, Verwarnung, Festnahme, Abschleppen und Freigabe.
- KI-Reaktionen fuer kooperative, nervoese, aggressive, beeinflusste, gesuchte, bewaffnete und fluechtende Personen.
- Unterstuetzung mit Streife, Code 3, Vorgesetztem, K9, Transport, Abschlepper, Rettung, Feuerwehr, SEK und Luftunterstuetzung.
- MDT mit Uebersicht, Funk, Verkehrskontrolle, Personensuche, Kennzeichen, Einsaetzen, Strafzetteln, Festnahmen, Beweisen, Beamtenprofil und Admin-Ersteller.
- Normalisierte Tabellen fuer Personen, Fahrzeuge, Verkehrskontrollen, Einsatzereignisse und Berichte.
- Spielerziele bleiben standardmaessig blockiert, solange `Config.Access.playerRpMode` nicht bewusst aktiviert wird.

## Start

```cfg
ensure clp_lspdfr
```

Beim Resource-Start wird `sql/install.sql` automatisch ausgefuehrt. Wenn der Datenbanknutzer keine Tabellen/Spalten erstellen darf, importiere die Datei manuell.

## Exporte

Die technischen Exportnamen bleiben absichtlich englisch, damit externe Scripts stabile Schnittstellen haben:

```lua
exports.clp_lspdfr:IsOfficerActive(source)
exports.clp_lspdfr:GetOfficerProfile(identifier)
exports.clp_lspdfr:StartDuty(source, options)
exports.clp_lspdfr:EndDuty(source)
exports.clp_lspdfr:RegisterCallout(definition)
exports.clp_lspdfr:CreateCallout(typeId, coords, options)
exports.clp_lspdfr:CompleteCallout(calloutId, outcome)
exports.clp_lspdfr:AddOfficerXP(identifier, amount, reason)
exports.clp_lspdfr:StartTrafficStop(source, vehicleNetId)
exports.clp_lspdfr:RequestBackup(source, backupType)
```
