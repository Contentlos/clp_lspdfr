const appState = {
  config: {},
  state: null,
  activeCallout: null,
  trafficStop: null,
  markedVehicle: null,
  lastPlateCheck: null,
  dispatchOffer: null,
  records: null,
  personResults: [],
  plateResults: [],
  presets: [],
  creatorKinds: null,
  tab: 'dashboard',
};

const $ = (selector) => document.querySelector(selector);

function nui(name, payload = {}) {
  return fetch(`https://${GetParentResourceName()}/${name}`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json; charset=UTF-8' },
    body: JSON.stringify(payload),
  }).then((response) => response.json());
}

function api(action, payload = {}) {
  return nui('api', { action, payload });
}

function el(tag, attrs = {}, children = []) {
  const node = document.createElement(tag);
  for (const [key, value] of Object.entries(attrs)) {
    if (key === 'class') node.className = value;
    else if (key === 'text') node.textContent = value;
    else if (key.startsWith('on') && typeof value === 'function') node.addEventListener(key.slice(2), value);
    else if (value !== false && value !== null && value !== undefined) node.setAttribute(key, value);
  }
  for (const child of Array.isArray(children) ? children : [children]) {
    if (child === null || child === undefined) continue;
    node.appendChild(typeof child === 'string' ? document.createTextNode(child) : child);
  }
  return node;
}

function fmt(value) {
  if (value === null || value === undefined || value === '') return '-';
  return String(value);
}

function text(value) {
  const map = {
    valid: 'gueltig',
    suspended: 'gesperrt',
    none: 'nicht vorhanden',
    expired: 'abgelaufen',
    stolen: 'gestohlen',
    cooperative: 'kooperativ',
    nervous: 'nervoes',
    aggressive: 'aggressiv',
    intoxicated: 'beeinflusst',
    wanted: 'gesucht',
    armed: 'bewaffnet',
    fleeing: 'fluechtig',
    confused: 'verwirrt',
    hostile: 'feindlich',
    active: 'aktiv',
    closed: 'geschlossen',
    initiated: 'eingeleitet',
    pursuit: 'Verfolgung',
    ticket: 'Strafzettel',
    warning: 'Verwarnung',
    arrest: 'Festnahme',
    released: 'freigegeben',
    code4: 'Code 4',
    city: 'Stadtgebiet',
    county: 'County',
    highway: 'Autobahn',
    callout_type: 'Einsatztyp',
    callout_zone: 'Einsatzgebiet',
    npc_behavior: 'KI-Verhalten',
    backup_preset: 'Unterstuetzung',
    rank_preset: 'Raenge',
    ticket_reason: 'Strafzettelgruende',
    charge: 'Tatvorwurf',
    station: 'Dienststelle',
  };
  return map[value] || fmt(value);
}

function priority(value) {
  const p = Number(value);
  if (p === 1) return 'Prioritaet 1';
  if (p === 3) return 'Prioritaet 3';
  return 'Prioritaet 2';
}

function errorText(value) {
  const map = {
    empty_response: 'Keine Antwort vom Server.',
    rate_limited: 'Bitte kurz warten.',
    no_permission: 'Keine Berechtigung.',
    no_player: 'Spieler nicht gefunden.',
    not_on_duty: 'Du bist nicht im Dienst.',
    already_has_callout: 'Du hast bereits einen aktiven Einsatz.',
    traffic_stop_active: 'Du hast bereits eine Verkehrskontrolle.',
    no_traffic_stop: 'Keine aktive Verkehrskontrolle.',
    unit_unavailable: 'Einheit ist nicht verfuegbar.',
    no_dispatch_offer: 'Kein offener Funkauftrag.',
    offer_expired: 'Funkauftrag ist abgelaufen.',
    no_callouts: 'Keine Einsaetze verfuegbar.',
    no_active_callout: 'Kein aktiver Einsatz.',
    player_target_blocked: 'Spielerziele sind im Nur-KI-Modus blockiert.',
    too_far: 'Du bist zu weit entfernt.',
    bad_payload: 'Ungueltige Anfrage.',
    bad_kind: 'Ungueltiger Vorlagentyp.',
    missing_id: 'ID fehlt.',
    missing_query: 'Suchtext fehlt.',
    missing_plate: 'Kennzeichen fehlt.',
    missing_label: 'Bezeichnung fehlt.',
    server_error: 'Serverfehler.',
    unknown_action: 'Unbekannte Aktion.',
  };
  return map[value] || 'Aktion fehlgeschlagen.';
}

function toast(message, kind = 'info') {
  const box = el('div', { class: `toast ${kind}`, text: message || '' });
  $('#toasts').appendChild(box);
  setTimeout(() => box.remove(), 4200);
}

function badge(label, tone = '') {
  return el('span', { class: `badge ${tone}`, text: label || '-' });
}

function metric(label, value) {
  return el('div', { class: 'metric' }, [el('span', { text: label }), el('strong', { text: fmt(value) })]);
}

function tableView(columns, rows) {
  if (!rows || rows.length === 0) return el('p', { class: 'hint', text: 'Keine Eintraege vorhanden.' });
  return el('div', { class: 'table-wrap' }, [
    el('table', {}, [
      el('thead', {}, [el('tr', {}, columns.map((col) => el('th', { text: col.label })))]),
      el('tbody', {}, rows.map((row) => el('tr', {}, columns.map((col) => {
        const raw = typeof col.value === 'function' ? col.value(row) : row[col.key];
        return el('td', { text: col.translate ? text(raw) : fmt(raw) });
      })))),
    ]),
  ]);
}

async function doApi(action, payload = {}, after) {
  const resp = await api(action, payload);
  if (resp.state) applyState(resp.state);
  if (resp.callout) appState.activeCallout = resp.callout;
  if (resp.trafficStop !== undefined) appState.trafficStop = resp.trafficStop;
  if (resp.offer !== undefined) appState.dispatchOffer = resp.offer;
  if (resp.message) toast(resp.message, resp.ok ? 'info' : 'error');
  if (resp.kinds) appState.creatorKinds = resp.kinds;
  if (!resp.ok) toast(errorText(resp.error), 'error');
  if (resp.ok && after) await after(resp);
  render();
  renderDispatchHud();
  return resp;
}

async function refreshRecords() {
  await doApi('records:list', {}, (resp) => { appState.records = resp; });
}

function applyState(state) {
  appState.state = state;
  appState.activeCallout = state && state.activeCallout;
  appState.trafficStop = state && state.trafficStop;
  appState.dispatchOffer = state && state.dispatchOffer;
}

function setTab(tab) {
  appState.tab = tab;
  document.querySelectorAll('.tabs button').forEach((button) => button.classList.toggle('active', button.dataset.tab === tab));
  render();
}

function dashboardView() {
  const state = appState.state || {};
  const officer = state.officer || {};
  const duty = state.duty || { active: false };
  return el('div', { class: 'grid' }, [
    el('section', { class: 'panel wide' }, [
      el('div', { class: 'row' }, [
        badge(duty.active ? 'Im Dienst' : 'Ausser Dienst', duty.active ? 'green' : 'red'),
        badge(duty.radioStatus || '10-7', 'amber'),
        badge(text(duty.patrolZone), ''),
      ]),
      el('h2', { text: officer.name || 'Beamter' }),
      el('p', { class: 'hint', text: `${officer.callsign || '-'} | ${officer.rank ? officer.rank.label : 'Anwaerter'}` }),
      el('div', { class: 'button-row' }, [
        el('button', { class: 'primary', text: 'Dienst starten', onclick: () => doApi('duty:start', { department: 'lspd', patrolZone: 'city' }) }),
        el('button', { text: 'Dienst beenden', onclick: () => doApi('duty:end') }),
        el('button', { class: 'success', text: '10-8 verfuegbar', onclick: () => doApi('duty:status', { radioStatus: '10-8', availableForCalls: true }) }),
        el('button', { text: '10-6 beschaeftigt', onclick: () => doApi('duty:status', { radioStatus: '10-6', availableForCalls: false }) }),
        el('button', { text: 'Akten laden', onclick: refreshRecords }),
      ]),
    ]),
    el('section', { class: 'panel third' }, [metric('XP', officer.xp || 0)]),
    el('section', { class: 'panel third' }, [metric('Einsaetze', officer.total_callouts || 0)]),
    el('section', { class: 'panel third' }, [metric('Kontrollen', officer.total_traffic_stops || 0)]),
    el('section', { class: 'panel third' }, [metric('Festnahmen', officer.total_arrests || 0)]),
    el('section', { class: 'panel third' }, [metric('Strafzettel', officer.total_tickets || 0)]),
    el('section', { class: 'panel third' }, [metric('Dienst-ID', duty.sessionId || '-')]),
  ]);
}

function dispatchView() {
  const offer = appState.dispatchOffer;
  const callout = appState.activeCallout;
  if (!offer && !callout) {
    return el('div', { class: 'grid' }, [
      el('section', { class: 'panel wide' }, [
        el('h2', { text: 'Funk' }),
        el('p', { class: 'hint', text: '10-8 setzen oder manuell einen Funkauftrag anfragen.' }),
        el('button', { class: 'primary', text: 'Funkauftrag anfragen', onclick: () => doApi('dispatch:request') }),
      ]),
    ]);
  }
  if (offer) {
    return el('div', { class: 'grid' }, [
      el('section', { class: 'panel wide' }, [
        el('div', { class: 'row' }, [badge('[FUNK]', 'green'), badge(priority(offer.priority), 'amber')]),
        el('h2', { text: offer.title }),
        el('p', { class: 'hint', text: `${offer.locationLabel} | ${offer.objective}` }),
        el('div', { class: 'button-row' }, [
          el('button', { class: 'success', text: 'Annehmen', onclick: () => doApi('dispatch:accept', { offerId: offer.id }) }),
          el('button', { class: 'danger', text: 'Ablehnen', onclick: () => doApi('dispatch:reject') }),
        ]),
      ]),
    ]);
  }
  return el('div', { class: 'grid' }, [
    el('section', { class: 'panel wide' }, [
      el('div', { class: 'row' }, [badge('[EINSATZ]', 'green'), badge(priority(callout.priority), 'amber'), badge(callout.phaseLabel || text(callout.phase), '')]),
      el('h2', { text: callout.title }),
      el('p', { class: 'hint', text: `${callout.locationLabel || callout.zoneLabel || '-'} | ${callout.objective || '-'}` }),
      el('div', { class: 'button-row' }, [
        el('button', { text: 'Naechste Phase', onclick: () => doApi('callout:phase', { calloutId: callout.id }) }),
        el('button', { text: '10-32 Unterstuetzung', onclick: () => doApi('callout:backup', { backupType: 'code3' }) }),
        el('button', { text: 'EMS', onclick: () => doApi('callout:backup', { backupType: 'ems' }) }),
        el('button', { class: 'success', text: 'Code 4', onclick: () => doApi('callout:code4', { outcome: 'code4' }) }),
        el('button', { class: 'danger', text: 'Abbrechen', onclick: () => doApi('callout:cancel') }),
      ]),
    ]),
  ]);
}

function markedVehiclePanel() {
  const marked = appState.markedVehicle;
  const plate = appState.lastPlateCheck;
  const sections = [
    el('h2', { text: 'Markiertes Fahrzeug' }),
    marked
      ? el('div', { class: 'list' }, [
          row('Kennzeichen', marked.plate || '-'),
          row('Modell', marked.model || '-'),
          row('Entfernung', marked.distance != null ? `${Number(marked.distance).toFixed(1)} m` : '-'),
        ])
      : el('p', { class: 'hint', text: 'Druecke ALT, um das naechste KI-Fahrzeug vor dir zu markieren.' }),
    el('div', { class: 'button-row' }, [
      el('button', { class: 'primary', text: 'Naechstes scannen', onclick: () => nui('api', { action: 'scanner:mark', payload: {} }) }),
      el('button', { text: 'Kennzeichen pruefen', disabled: !marked, onclick: () => doApi('traffic:plateCheck', {}, (resp) => { appState.lastPlateCheck = resp.profile; }) }),
      el('button', { class: 'success', text: 'Verkehrskontrolle starten', disabled: !marked || !!appState.trafficStop, onclick: () => doApi('traffic:start', {}) }),
      el('button', { class: 'danger', text: 'Markierung loeschen', disabled: !marked, onclick: () => nui('api', { action: 'scanner:clear', payload: {} }) }),
    ]),
  ];
  if (plate) {
    const flags = plate.flags || [];
    sections.push(el('div', { class: 'list' }, [
      row('Halter', plate.ownerName || '-'),
      row('Zulassung', text(plate.registrationStatus || plate.registration)),
      row('Versicherung', text(plate.insuranceStatus || plate.insurance)),
      row('Gestohlen', plate.stolen ? 'ja' : 'nein'),
      row('BOLO', plate.bolo ? 'ja' : 'nein'),
      row('Flags', flags.length ? flags.join(', ') : 'keine'),
      row('Letzte Sichtung', plate.lastSeen ? new Date(plate.lastSeen * 1000).toLocaleString('de-DE') : '-'),
    ]));
  }
  return el('section', { class: 'panel wide' }, sections);
}

function trafficView() {
  const stop = appState.trafficStop;
  if (!stop) {
    return el('div', { class: 'grid' }, [
      markedVehiclePanel(),
      el('section', { class: 'panel wide' }, [
        el('h2', { text: 'Keine aktive Verkehrskontrolle' }),
        el('p', { class: 'hint', text: 'Markiere ein KI-Fahrzeug (ALT) und druecke E, um die Kontrolle zu starten.' }),
        el('p', { class: 'hint', text: 'Tastatur: ALT scannen | G Kennzeichen | E Kontrolle starten | BACKSPACE loeschen' }),
      ]),
    ]);
  }
  const profile = stop.profile || {};
  const vehicle = stop.vehicle || {};
  const flags = (vehicle.flags && vehicle.flags.length) ? vehicle.flags : (stop.vehicle && stop.vehicle.flags) || [];
  const checks = stop.checks || {};
  const reasonOptions = (appState.config.ticketReasons || []).map((reason) => el('option', { value: reason.id, text: `${reason.label} ($${reason.amount})`, 'data-amount': reason.amount, 'data-label': reason.label }));
  const chargeBoxes = (appState.config.charges || []).map((charge) =>
    el('label', { class: 'check' }, [el('input', { type: 'checkbox', class: 'chargeBox', value: charge.id }), el('span', { text: charge.label })])
  );
  return el('div', { class: 'grid' }, [
    markedVehiclePanel(),
    el('section', { class: 'panel wide' }, [
      el('div', { class: 'row' }, [
        badge('10-11', 'green'),
        badge(text(stop.behavior), 'amber'),
        badge(text(stop.state || stop.status), ''),
        vehicle.stolen ? badge('GESTOHLEN', 'red') : null,
        vehicle.bolo ? badge('BOLO', 'red') : null,
      ].filter(Boolean)),
      el('h2', { text: stop.plate || '-' }),
      el('p', { class: 'hint', text: `${profile.name || '-'} | ${profile.dob || '-'}${profile.age ? ' | ' + profile.age + 'J.' : ''}` }),
      el('div', { class: 'button-row' }, [
        el('button', { text: 'Run Plate', onclick: () => doApi('traffic:plateCheck', { plate: stop.plate }, (resp) => { appState.lastPlateCheck = resp.profile; }) }),
        el('button', { text: 'Start Stop', disabled: true }),
        el('button', { text: 'Request Backup', onclick: () => doApi('traffic:action', { action: 'request_backup', backupType: 'code3' }) }),
        el('button', { text: 'Ask for ID', onclick: () => doApi('traffic:action', { action: 'ask_id' }) }),
        el('button', { text: 'Run Driver Check', onclick: () => doApi('traffic:action', { action: 'driver_check' }) }),
        el('button', { text: 'Breathalyzer', onclick: () => doApi('traffic:action', { action: 'breathalyzer' }) }),
        el('button', { text: 'Drug Test', onclick: () => doApi('traffic:action', { action: 'drug_test' }) }),
        el('button', { text: 'Search Vehicle', onclick: () => doApi('traffic:action', { action: 'search_vehicle' }) }),
      ]),
    ]),
    el('section', { class: 'panel' }, [
      el('h3', { text: 'Person' }),
      el('div', { class: 'list' }, [
        row('Name', profile.name),
        row('Geburtsdatum', profile.dob),
        row('Alter', profile.age),
        row('Fuehrerschein', text(profile.licenseStatus)),
        row('Haftbefehl-Status', text(profile.warrantStatus || (profile.warrantCount > 0 ? 'active' : 'none'))),
        row('Verhalten', text(profile.behaviorProfile || stop.behavior)),
        row('Bewaffnet', profile.armed ? 'ja' : 'nein'),
        row('Schmuggelware', profile.contraband ? 'ja' : 'nein'),
        row('Alkohol/Drogen', profile.intoxication != null ? `${profile.intoxication}%` : '-'),
        row('Nervositaet', profile.nervousness != null ? `${profile.nervousness}%` : '-'),
        row('Aggression', profile.aggression != null ? `${profile.aggression}%` : '-'),
        row('Haftbefehle', profile.warrants && profile.warrants.length ? profile.warrants.join(', ') : '-'),
      ]),
    ]),
    el('section', { class: 'panel' }, [
      el('h3', { text: 'Fahrzeug' }),
      el('div', { class: 'list' }, [
        row('Kennzeichen', vehicle.plate || stop.plate),
        row('Modell', vehicle.model),
        row('Halter', vehicle.ownerName),
        row('Versicherung', text(vehicle.insuranceStatus || vehicle.insurance)),
        row('Zulassung', text(vehicle.registrationStatus || vehicle.registration)),
        row('Gestohlen', vehicle.stolen ? 'ja' : 'nein'),
        row('BOLO', vehicle.bolo ? 'ja' : 'nein'),
        row('Flags', flags.length ? flags.join(', ') : 'keine'),
      ]),
    ]),
    el('section', { class: 'panel' }, [
      el('h3', { text: 'Checks' }),
      el('div', { class: 'list' }, [
        row('Gespraech', checks.spoken ? 'ja' : 'nein'),
        row('Kennzeichen', checks.plate ? 'ja' : 'nein'),
        row('Identitaet', checks.identity ? 'ja' : 'nein'),
        row('Nuechternheit', checks.sobriety ? 'ja' : 'nein'),
        row('Drogentest', checks.drugs ? 'ja' : 'nein'),
        row('Durchsuchung', checks.search ? 'ja' : 'nein'),
      ]),
    ]),
    el('section', { class: 'panel wide' }, [
      el('h3', { text: 'Massnahmen' }),
      el('div', { class: 'field-row' }, [
        el('select', { id: 'ticketReason' }, reasonOptions),
        el('button', { text: 'Issue Ticket', onclick: () => {
          const selected = $('#ticketReason').selectedOptions[0];
          if (!selected) return toast('Strafzettelgrund waehlen.', 'error');
          doApi('traffic:action', { action: 'ticket', stopId: stop.id, reason: selected.dataset.label || selected.value, amount: Number(selected.dataset.amount || 0) });
        } }),
        el('button', { text: 'Issue Warning', onclick: () => doApi('traffic:action', { action: 'warning', stopId: stop.id }) }),
        el('button', { text: 'Tow', onclick: () => doApi('traffic:action', { action: 'tow', stopId: stop.id }) }),
        el('button', { class: 'success', text: 'Release', onclick: () => doApi('traffic:action', { action: 'release', stopId: stop.id }) }),
      ]),
      el('h4', { text: 'Festnahme' }),
      el('div', { class: 'checks' }, chargeBoxes),
      el('button', { class: 'danger', text: 'Arrest', onclick: () => {
        const charges = Array.from(document.querySelectorAll('.chargeBox:checked')).map((box) => box.value);
        doApi('traffic:action', { action: 'arrest', stopId: stop.id, charges });
      } }),
    ]),
  ]);
}

function row(label, value) {
  return el('div', { class: 'list-item' }, [el('span', { text: label }), el('strong', { text: fmt(value) })]);
}

function searchView(kind) {
  const isPlate = kind === 'plate';
  const results = isPlate ? appState.plateResults : appState.personResults;
  const action = isPlate ? 'records:plate' : 'records:person';
  const inputId = isPlate ? 'plateQuery' : 'personQuery';
  return el('div', { class: 'grid' }, [
    el('section', { class: 'panel wide' }, [
      el('h2', { text: isPlate ? 'Kennzeichenabfrage' : 'Personensuche' }),
      el('div', { class: 'field-row' }, [
        el('input', { id: inputId, placeholder: isPlate ? 'Kennzeichen' : 'Name oder Geburtsdatum' }),
        el('button', { class: 'primary', text: 'Suchen', onclick: () => doApi(action, { [isPlate ? 'plate' : 'query']: $(`#${inputId}`).value }, (resp) => {
          if (isPlate) appState.plateResults = resp.results || [];
          else appState.personResults = resp.results || [];
        }) }),
      ]),
    ]),
    el('section', { class: 'panel wide' }, [
      tableView(isPlate
        ? [{ label: 'Kennzeichen', key: 'plate' }, { label: 'Modell', key: 'model' }, { label: 'Halter', key: 'owner_name' }, { label: 'Gestohlen', value: (r) => r.stolen ? 'ja' : 'nein' }, { label: 'Versicherung', key: 'insurance_status', translate: true }, { label: 'Zulassung', key: 'registration_status', translate: true }]
        : [{ label: 'Name', key: 'name' }, { label: 'Geburtsdatum', key: 'dob' }, { label: 'Fuehrerschein', key: 'license_status', translate: true }, { label: 'Verhalten', key: 'behavior', translate: true }, { label: 'Haftbefehle', key: 'warrant_count' }],
      results),
    ]),
  ]);
}

function recordsView(type) {
  const records = appState.records;
  if (!records) {
    return el('div', { class: 'grid' }, [
      el('section', { class: 'panel wide' }, [
        el('h2', { text: 'Akten' }),
        el('p', { class: 'hint', text: 'Noch keine Akten geladen.' }),
        el('button', { class: 'primary', text: 'Akten laden', onclick: refreshRecords }),
      ]),
    ]);
  }
  const configs = {
    callouts: { title: 'Einsaetze', rows: records.callouts, cols: [{ label: 'Titel', key: 'title' }, { label: 'Status', key: 'status', translate: true }, { label: 'Phase', key: 'phase' }, { label: 'Ausgang', key: 'outcome', translate: true }] },
    tickets: { title: 'Strafzettel', rows: records.tickets, cols: [{ label: 'Person', key: 'offender_name' }, { label: 'Kennzeichen', key: 'plate' }, { label: 'Grund', key: 'reason' }, { label: 'Betrag', key: 'amount' }] },
    arrests: { title: 'Festnahmen', rows: records.arrests, cols: [{ label: 'Person', key: 'offender_name' }, { label: 'Strafe', key: 'sentence' }, { label: 'Datum', key: 'created_at' }] },
    evidence: { title: 'Beweise', rows: records.evidence, cols: [{ label: 'Bezeichnung', key: 'label' }, { label: 'Typ', key: 'evidence_type' }, { label: 'Datum', key: 'created_at' }] },
  };
  const cfg = configs[type];
  return el('div', { class: 'grid' }, [
    el('section', { class: 'panel wide' }, [
      el('div', { class: 'row' }, [el('h2', { text: cfg.title }), el('button', { text: 'Neu laden', onclick: refreshRecords })]),
      tableView(cfg.cols, cfg.rows || []),
    ]),
  ]);
}

function evidenceView() {
  return el('div', { class: 'grid' }, [
    el('section', { class: 'panel wide' }, [
      el('h2', { text: 'Beweise und Berichte' }),
      el('div', { class: 'field-row' }, [
        el('input', { id: 'evidenceLabel', placeholder: 'Beweis-Bezeichnung' }),
        el('button', { class: 'primary', text: 'Beweis speichern', onclick: () => doApi('evidence:add', { label: $('#evidenceLabel').value || 'Beweis', evidenceType: 'notiz' }) }),
      ]),
      el('div', { class: 'field-row' }, [
        el('input', { id: 'reportSummary', placeholder: 'Kurzbericht' }),
        el('button', { text: 'Bericht speichern', onclick: () => doApi('reports:create', { title: 'Einsatzbericht', summary: $('#reportSummary').value || '' }) }),
      ]),
    ]),
    el('section', { class: 'panel wide' }, [
      el('div', { class: 'row' }, [el('h2', { text: 'Gespeicherte Beweise' }), el('button', { text: 'Akten laden', onclick: refreshRecords })]),
      tableView([{ label: 'Bezeichnung', key: 'label' }, { label: 'Typ', key: 'evidence_type' }, { label: 'Datum', key: 'created_at' }], appState.records ? appState.records.evidence || [] : []),
    ]),
  ]);
}

function officerView() {
  const officer = (appState.state && appState.state.officer) || {};
  return el('div', { class: 'grid' }, [
    el('section', { class: 'panel wide' }, [
      el('h2', { text: officer.name || 'Beamter' }),
      el('div', { class: 'list' }, [
        row('Dienstnummer', officer.callsign),
        row('Dienststelle', officer.department),
        row('Rang', officer.rank && officer.rank.label),
        row('XP', officer.xp),
        row('Naechster Rang', officer.nextRank && officer.nextRank.label),
      ]),
    ]),
  ]);
}

function adminView() {
  const isAdmin = appState.state && appState.state.admin;
  if (!isAdmin) return el('div', { class: 'grid' }, [el('section', { class: 'panel wide' }, [el('h2', { text: 'Verwaltung' }), el('p', { class: 'hint', text: 'Dieser Bereich ist fuer die Serververwaltung reserviert.' })])]);
  const template = { id: 'eigener_einsatz', label: 'Eigener Einsatz', category: 'patrol', priority: 2, weight: 10, rewardXp: 75, phases: [{ id: 'dispatch', label: 'Funkmeldung', objective: 'Einsatz annehmen.' }, { id: 'code4', label: 'Code 4', objective: 'Lage beenden.' }] };
  const list = appState.presets.length ? appState.presets.map((preset) => el('div', { class: 'list-item' }, [
    el('div', {}, [el('strong', { text: preset.label }), el('p', { class: 'hint', text: `${text(preset.kind)} | ${preset.id}` })]),
    el('button', { text: preset.enabled ? 'Deaktivieren' : 'Aktivieren', onclick: () => doApi('admin:togglePreset', { id: preset.id, enabled: !preset.enabled }, (resp) => { appState.presets = resp.presets || []; }) }),
  ])) : [el('p', { class: 'hint', text: 'Keine Vorlagen geladen.' })];
  return el('div', { class: 'grid' }, [
    el('section', { class: 'panel wide' }, [
      el('div', { class: 'button-row' }, [
        el('button', { class: 'primary', text: 'Vorlagen laden', onclick: () => doApi('admin:listPresets', {}, (resp) => { appState.presets = resp.presets || []; }) }),
        el('button', { text: 'Neu laden', onclick: () => doApi('admin:reloadPresets', {}, (resp) => { appState.presets = resp.presets || []; }) }),
      ]),
    ]),
    el('section', { class: 'panel' }, [
      el('h2', { text: 'Vorlage speichern' }),
      el('label', {}, [el('span', { text: 'Typ' }), el('select', { id: 'presetKind' }, Object.keys(appState.creatorKinds || appState.config.creatorKinds || { callout_type: true, station: true }).map((kind) => el('option', { value: kind, text: text(kind) })))]),
      el('label', {}, [el('span', { text: 'ID' }), el('input', { id: 'presetId', value: template.id })]),
      el('label', {}, [el('span', { text: 'Bezeichnung' }), el('input', { id: 'presetLabel', value: template.label })]),
      el('label', {}, [el('span', { text: 'JSON-Daten' }), el('textarea', { id: 'presetJson' }, JSON.stringify(template, null, 2))]),
      el('button', { class: 'success', text: 'Speichern', onclick: () => {
        let data;
        try { data = JSON.parse($('#presetJson').value || '{}'); } catch { toast('JSON ist ungueltig', 'error'); return; }
        doApi('admin:savePreset', { kind: $('#presetKind').value, id: $('#presetId').value, label: $('#presetLabel').value, enabled: true, data }, (resp) => { appState.presets = resp.presets || []; });
      } }),
    ]),
    el('section', { class: 'panel' }, [el('h2', { text: 'Gespeicherte Vorlagen' }), el('div', { class: 'list' }, list)]),
  ]);
}

function renderDispatchHud() {
  const hud = $('#dispatchHud');
  const offer = appState.dispatchOffer;
  const callout = appState.activeCallout;
  if (!offer && !callout) {
    hud.classList.add('hidden');
    hud.innerHTML = '';
    return;
  }
  hud.classList.remove('hidden');
  hud.innerHTML = '';
  const title = offer ? offer.title : callout.title;
  const location = offer ? offer.locationLabel : (callout.locationLabel || callout.zoneLabel || '-');
  const objective = offer ? offer.objective : callout.objective;
  hud.appendChild(el('div', {}, [
    el('strong', { text: offer ? '[FUNK] 10-32 verfuegbar?' : '[EINSATZ]' }),
    el('p', { text: `${title} | ${location} | ${priority(offer ? offer.priority : callout.priority)}` }),
    el('p', { class: 'hint', text: objective || '-' }),
    el('p', { class: 'hint', text: offer ? 'Y annehmen | N ablehnen' : 'END Code 4 | Tablet fuer Optionen' }),
  ]));
}

function render() {
  const connection = $('#connection');
  const ready = appState.state && appState.state.ready;
  connection.textContent = ready ? 'Verbunden' : 'Nicht verbunden';
  connection.classList.toggle('online', !!ready);

  let content;
  if (appState.tab === 'dispatch') content = dispatchView();
  else if (appState.tab === 'traffic') content = trafficView();
  else if (appState.tab === 'person') content = searchView('person');
  else if (appState.tab === 'plate') content = searchView('plate');
  else if (appState.tab === 'callouts') content = recordsView('callouts');
  else if (appState.tab === 'tickets') content = recordsView('tickets');
  else if (appState.tab === 'arrests') content = recordsView('arrests');
  else if (appState.tab === 'evidence') content = evidenceView();
  else if (appState.tab === 'officer') content = officerView();
  else if (appState.tab === 'admin') content = adminView();
  else content = dashboardView();

  const view = $('#view');
  view.innerHTML = '';
  view.appendChild(content);
}

function renderScannerHud() {
  let hud = document.getElementById('scannerHud');
  const marked = appState.markedVehicle;
  if (!marked) {
    if (hud) hud.remove();
    return;
  }
  if (!hud) {
    hud = el('div', { id: 'scannerHud', class: 'scanner-hud' });
    document.body.appendChild(hud);
  }
  hud.innerHTML = '';
  hud.appendChild(el('strong', { text: 'MARKIERT' }));
  hud.appendChild(el('p', { text: marked.plate || '-' }));
  hud.appendChild(el('p', { class: 'hint', text: `${marked.model || ''} | ${marked.distance != null ? Number(marked.distance).toFixed(1) + ' m' : ''}` }));
}

window.addEventListener('message', (event) => {
  const data = event.data || {};
  if (data.action === 'config') {
    appState.config = data.config || {};
  } else if (data.action === 'sync') {
    appState.activeCallout = data.activeCallout || null;
    appState.trafficStop = data.trafficStop || null;
    appState.markedVehicle = data.markedVehicle || null;
    appState.dispatchOffer = data.dispatchOffer || null;
    if (data.state) applyState(data.state);
    render();
    renderDispatchHud();
    renderScannerHud();
  } else if (data.action === 'scanner') {
    appState.markedVehicle = data.marked || null;
    renderScannerHud();
    if (appState.tab === 'traffic') render();
  } else if (data.action === 'scanner:plate') {
    appState.lastPlateCheck = data.profile || null;
    if (appState.tab === 'traffic') render();
  } else if (data.action === 'open') {
    document.body.classList.remove('closed');
    if (data.tab) appState.tab = data.tab;
    setTab(appState.tab);
  } else if (data.action === 'close') {
    document.body.classList.add('closed');
  } else if (data.action === 'toast') {
    toast(data.message, data.kind);
  } else if (data.action === 'dispatch') {
    appState.dispatchOffer = data.offer || null;
    appState.activeCallout = data.activeCallout || appState.activeCallout;
    renderDispatchHud();
  }
});

document.querySelectorAll('.tabs button').forEach((button) => {
  button.addEventListener('click', () => setTab(button.dataset.tab));
});

document.querySelector('[data-action="close"]').addEventListener('click', () => nui('close'));
document.addEventListener('keydown', (event) => {
  if (event.key === 'Escape') nui('close');
});

render();
