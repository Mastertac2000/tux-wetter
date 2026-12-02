.pragma library

// SPDX-FileCopyrightText: 2026 R. Bruns
// SPDX-License-Identifier: GPL-3.0-or-later

// Sicherung der Einstellungen: Plasma löscht die Einstellungen eines Widgets, sobald es vom Desktop
// entfernt wird. Das Widget legt sie darum zusätzlich im eigenen Speicher ab (main.qml) und kann sie
// als Datei sichern und laden (ConfigGeneral.qml). Hier steht, welche Einstellungen dazugehören und
// wie eine Sicherung aussieht.

const FORMAT = "tux-wetter-einstellungen"

// Einstellungen des Benutzers mit ihrem Standardwert (wie in config/main.xml). Nicht dabei sind die
// Werte, die das Widget selbst setzt (Warngebiete, gemerkte Grösse, gewählter Standort).
const STANDARD = {
    locationName: "Luzern", latitude: 47.0505, longitude: 8.3064,
    provider: "openmeteo", weatherModel: "best_match", owmApiKey: "", weatherApiKey: "",
    windWarning: true, thunderWarning: true, rainWarning: true, snowWarning: true, iceWarning: true, heatWarning: true,
    dwdWarnings: true, meteoSwissWarnings: true, geoSphereWarnings: true,
    colorScheme: "violett", customColorStart: "#2B2763", customColorEnd: "#5A3AD4",
    useFahrenheit: false, updateInterval: 15, animations: true,
    glassEffect: false, glassTint: 45, glassDarken: 18, backgroundOpacity: 94,
    language: "auto", showDetails: true, feelsLike: true, rainNowcast: true, airQuality: true,
    notifications: true, notifyLevel: 2, notifyAllPlaces: true,
    places: "[]", autoLocation: false, measuredTemp: true, lightCard: false, checkUpdates: false, askUpdateOnStart: true,
    speechDisabled: false, speakOnShortcut: true, speakForecast: true, speakWarnings: false, speechRate: 0, speechVolume: 80, speechVoice: "", speakGreeting: true
}
const SCHLUESSEL = Object.keys(STANDARD)
// API-Schlüssel: nie in der automatischen SQLite-Sicherung, nur beim Datei-Export auf Wunsch
const GEHEIM = ["owmApiKey", "weatherApiKey"]

// Zulässige Zahlenbereiche und erlaubte Werte für Einstellungen aus externen Sicherungsdateien
const GRENZEN = {
    updateInterval: [10, 180],
    notifyLevel: [1, 4],
    glassTint: [0, 100],
    glassDarken: [0, 60],
    backgroundOpacity: [20, 100],
    speechRate: [-50, 50],
    speechVolume: [10, 100]
}
const ERLAUBT = {
    provider: ["openmeteo", "metno", "dwd", "openweathermap", "weatherapi"],
    weatherModel: ["best_match", "meteoswiss_icon_ch2", "icon_seamless", "ecmwf_ifs025", "gfs_seamless", "meteofrance_seamless"],
    colorScheme: ["violett", "blau", "petrol", "gruen", "bordeaux", "sonnenuntergang", "graphit", "nacht", "eigen"],
    language: ["auto", "de", "en"]
}
function ohneHtml(s) {
    return String(s).replace(/</g, "‹").replace(/>/g, "›").substring(0, 120)
}
function hexFarbe(s) {
    const t = String(s).trim()
    if (!/^#?([0-9a-f]{3}|[0-9a-f]{6}|[0-9a-f]{8})$/i.test(t))
        return null
    return (t.charAt(0) === "#" ? t : "#" + t).toUpperCase()
}

function gleich(a, b) {
    return typeof a === "number" && typeof b === "number" ? Math.abs(a - b) < 1e-6 : String(a) === String(b)
}

// Wurde an den Einstellungen etwas geändert? Ein frisch hinzugefügtes Widget hat überall den Standardwert.
// lies(name) liefert den Wert (Plasmoid.configuration[name] oder seite["cfg_" + name]).
function eingerichtet(lies) {
    return SCHLUESSEL.some(k => !gleich(lies(k), STANDARD[k]))
}

// Die Einstellungen als Objekt { name: wert }
function auslesen(lies, mitGeheim) {
    const e = {}
    for (const k of SCHLUESSEL)
        if (mitGeheim || GEHEIM.indexOf(k) < 0)
            e[k] = lies(k)
    return e
}

// Inhalt einer Sicherungsdatei; Zeichen ausserhalb von ASCII als \uXXXX, damit die Datei in jeder
// Kodierung gleich gelesen wird
function datei(lies, mitGeheim, jetzt) {
    const zeit = typeof jetzt === "number" && isFinite(jetzt) ? jetzt : Date.now()
    const inhalt = { format: FORMAT, version: 1, erstellt: new Date(zeit).toISOString(), einstellungen: auslesen(lies, mitGeheim) }
    return JSON.stringify(inhalt, null, 2).replace(/[\u0080-\uffff]/g, c => "\\u" + ("000" + c.charCodeAt(0).toString(16)).slice(-4))
}

// Prüft eine Sicherung (Text einer Datei oder Objekt aus dem Speicher) und liefert nur die bekannten
// Einstellungen mit passendem Typ; null, wenn es keine Tux-Wetter-Sicherung ist
function pruefen(quelle) {
    let d = quelle
    if (typeof quelle === "string") {
        try {
            d = JSON.parse(quelle)
        } catch (e) {
            return null
        }
    }
    if (!d || typeof d !== "object" || d.format !== FORMAT || !d.einstellungen || typeof d.einstellungen !== "object")
        return null
    const e = {}
    for (const k of SCHLUESSEL) {
        let v = d.einstellungen[k]
        if (v === undefined || v === null || typeof v !== typeof STANDARD[k])
            continue
        if (typeof v === "number") {
            if (!isFinite(v))
                continue
            if (GRENZEN[k])
                v = Math.max(GRENZEN[k][0], Math.min(GRENZEN[k][1], Math.round(v)))
        }
        if (ERLAUBT[k] && ERLAUBT[k].indexOf(v) < 0)
            continue
        if (k === "customColorStart" || k === "customColorEnd") {
            v = hexFarbe(v)
            if (!v)
                continue
        }
        if (k === "locationName")
            v = ohneHtml(v)
        if (k === "places") {
            try {
                const o = JSON.parse(v)
                if (!Array.isArray(o))
                    continue
                v = JSON.stringify(o.filter(x => x && x.name !== undefined && x.name !== null && typeof x.lat === "number" && isFinite(x.lat)
                                                 && Math.abs(x.lat) <= 90 && typeof x.lon === "number" && isFinite(x.lon)
                                                 && Math.abs(x.lon) <= 180)
                                    .map(x => ({ name: ohneHtml(x.name), lat: x.lat, lon: x.lon })))
            } catch (x) {
                continue
            }
        }
        e[k] = v
    }
    const hatLat = typeof e.latitude === "number", hatLon = typeof e.longitude === "number"
    if (hatLat !== hatLon || (hatLat && Math.abs(e.latitude) > 90) || (hatLon && Math.abs(e.longitude) > 180)) {
        delete e.latitude
        delete e.longitude
        delete e.locationName
    }
    return Object.keys(e).length ? { erstellt: d.erstellt || "", einstellungen: e } : null
}

// Entfernt ggf. ältere Klartext-API-Schlüssel aus einer gespeicherten Sicherung; gibt null zurück, wenn nichts zu ändern war
function ohneGeheim(text) {
    try {
        const d = JSON.parse(text)
        if (!d || typeof d !== "object" || !d.einstellungen || typeof d.einstellungen !== "object")
            return null
        let geaendert = false
        for (const k of GEHEIM) {
            if (k in d.einstellungen) {
                delete d.einstellungen[k]
                geaendert = true
            }
        }
        if (!geaendert)
            return null
        return JSON.stringify(d, null, 2).replace(/[\u0080-\uffff]/g, c => "\\u" + ("000" + c.charCodeAt(0).toString(16)).slice(-4))
    } catch (e) {
        return null
    }
}

// Anzahl Orte in der Ortsliste einer Sicherung
function anzahlOrte(e) {
    try {
        const o = JSON.parse(e.places || "[]")
        return Array.isArray(o) ? o.length : 0
    } catch (x) {
        return 0
    }
}
