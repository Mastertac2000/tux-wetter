// SPDX-FileCopyrightText: 2026 R.Bruns
// SPDX-License-Identifier: GPL-3.0-or-later

import QtQuick
import QtQuick.Layouts
import QtQuick.LocalStorage as Speicher
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.kirigami as Kirigami
import org.kde.notification
import "wetter.js" as W
import "anbieter.js" as A
import "warnung.js" as Wa
import "zusatz.js" as Z
import "sprache.js" as T
import "orte.js" as O
import "messung.js" as M
import "sicherung.js" as S
import "vorlesen.js" as V
import "update.js" as U

PlasmoidItem {
    id: root

    readonly property real breite: Plasmoid.configuration.latitude
    readonly property real laenge: Plasmoid.configuration.longitude
    readonly property bool fahrenheit: Plasmoid.configuration.useFahrenheit
    // Anzeigesprache: "de" oder "en" (Einstellung, sonst nach der Systemsprache)
    readonly property string sprache: T.aufloesen(Plasmoid.configuration.language, Qt.locale().name)

    // Text in der Anzeigesprache; t("Regen ab %1", "14:15")
    function t(text) {
        return T.t.apply(null, [sprache].concat(Array.prototype.slice.call(arguments)))
    }

    // Wetterdaten (immer in °C und km/h gespeichert)
    property bool geladen: false
    property string fehler: ""
    property date stand: new Date(0)
    property real temperatur: 0
    property int code: 0
    property bool tag: true
    property real wind: 0
    property var gefuehlt: null      // gefühlte Temperatur in °C (null = unbekannt)
    property var windRichtung: null  // woher der Wind kommt, in Grad
    property string sonnenAuf: ""
    property string sonnenUnter: ""
    property var uvAnbieter: null    // UV-Index vom Wetteranbieter, sonst aus den Zusatzdaten
    property var boeen: []         // Böen der nächsten 24 Stunden: [{ zeit, kmh }]

    // Zusatzdaten von Open-Meteo (für alle Anbieter): Regen der nächsten 2 Stunden, UV, Luft und Pollen
    property var regen: []           // [{ zeit, mm }] je Viertelstunde
    property var uvZusatz: null
    property var luft: null          // { eaqi, pollen } oder null
    property var mond: null          // { auf, unter, phase } von MET Norway
    property var ortZusatz: null     // { versatz, hoehe, datum, sonnenAuf, sonnenUnter } von Open-Meteo
    property var messung: null       // gemessene Temperatur der nächsten Station (siehe messung.js)
    readonly property var uv: uvAnbieter !== null ? uvAnbieter : uvZusatz
    // Angezeigte Temperatur: gemessen, wenn eingeschaltet und eine passende Station da ist, sonst das Modell
    readonly property bool gemessen: Plasmoid.configuration.measuredTemp && messung !== null
    readonly property real anzeigeTemp: gemessen ? messung.temp : temperatur
    // Sonnenzeiten vom Anbieter, sonst aus den Zusatzdaten
    readonly property string sonneAuf: sonnenAuf || (ortZusatz ? ortZusatz.sonnenAuf : "")
    readonly property string sonneUnter: sonnenUnter || (ortZusatz ? ortZusatz.sonnenUnter : "")
    property var amtlicheWarnungen: []  // amtliche Wetterwarnungen (nur Orte in CH, AT, DE)

    // Eingeschaltete Warnarten, z. B. { wind: true, gewitter: false, … }
    readonly property var warnartenAn: {
        const k = Plasmoid.configuration, an = {}
        for (const t of Wa.TYPEN)
            an[t.typ] = !!k[t.schalter]
        return an
    }
    // Alle Warnungen (je Warnart eine, die stärkste zuerst) aus amtlichen Warnungen und Vorhersage
    readonly property var warnungen: geladen
        ? Wa.alle(amtlicheWarnungen.filter(w => w.bis > jetzt),
                  Wa.ausVorhersage(boeen.filter(b => b.zeit >= jetzt - 3600000)), typ => warnartenAn[typ])
        : []
    readonly property var warnung: warnungen.length ? warnungen[0] : null      // die wichtigste, für die Karte
    readonly property var windWarnung: warnungen.find(w => w.typ === "wind") || null
    property int niederschlag: 0   // höchste Regenwahrscheinlichkeit heute in %
    property int feuchte: 0        // relative Luftfeuchtigkeit jetzt in %
    property real heuteMax: 0
    property real heuteMin: 0
    property string heuteDatum: ""
    property int heuteAb: 0        // Stunde, ab der heuteMax/heuteMin gelten (0 = ganzer Tag)
    property var stunden: []   // { zeit, temp, code, tag }
    property var tage: []      // { name, code, min, max }
    property real bereichMin: 0
    property real bereichMax: 1

    // Gemeinsamer Animationstakt aller Wettersymbole in Sekunden (monoton, immun gegen NTP-Zeitsprünge).
    // 25 Bilder pro Sekunde reichen für die langsamen Bewegungen.
    property double _letzterTakt: Date.now()
    property real animationsZeit: 0

    function grad(celsius) {
        return Math.round(fahrenheit ? celsius * 9 / 5 + 32 : celsius)
    }

    // Zeitpunkt der Daten: nur die Uhrzeit, bei Daten von einem früheren Tag mit Datum
    function standText() {
        if (!geladen || isNaN(stand.getTime()))
            return ""
        return stand.toDateString() === new Date(jetzt).toDateString()
               ? Qt.formatTime(stand, "HH:mm") : Qt.formatDateTime(stand, "dd.MM. HH:mm")
    }

    readonly property string anbieter: Plasmoid.configuration.provider
    readonly property string modell: Plasmoid.configuration.weatherModel
    readonly property string schluessel: anbieter === "openweathermap" ? Plasmoid.configuration.owmApiKey.trim()
                                       : anbieter === "weatherapi" ? Plasmoid.configuration.weatherApiKey.trim() : ""
    // ── Mehrere Orte: Liste aus den Einstellungen, auf Wunsch mit dem automatisch bestimmten Standort ──
    readonly property var orte: O.liste(Plasmoid.configuration.places)
    readonly property bool standortAn: Plasmoid.configuration.autoLocation
    // Standort (falls an) zuerst, dann die gespeicherten Orte
    readonly property var ortsListe: (standortAn ? [{ auto: true }] : []).concat(orte)
    // Welcher Eintrag gerade gezeigt wird; -1 = ein Ort, der nicht in der Liste steht
    readonly property int ortsIndex: O.index(orte, standortAn, Plasmoid.configuration.autoActive, breite, laenge)
    // Lässt sich umschalten? (mindestens ein anderer Ort als der gezeigte)
    readonly property bool mehrereOrte: ortsListe.length > 1 || (ortsListe.length === 1 && ortsIndex < 0)

    function ortWechseln(schritt) {
        const o = O.naechster(ortsListe, ortsIndex, schritt), k = Plasmoid.configuration
        if (!o)
            return
        if (o.auto) {
            k.autoActive = true
            // Den zuletzt bestimmten Standort gleich zeigen; die Bestimmung läuft danach neu
            try {
                const s = JSON.parse(k.autoPlace || "{}")
                if (typeof s.lat === "number" && isFinite(s.lat) && typeof s.lon === "number" && isFinite(s.lon))
                    ortSetzen(s.name, s.lat, s.lon)
            } catch (e) {}
            standortZeit = 0
            ortGeaendert.restart()
        } else {
            k.autoActive = false
            ortSetzen(o.name, o.lat, o.lon)
        }
    }

    function ortSetzen(name, b, l) {
        const k = Plasmoid.configuration
        k.locationName = name
        k.latitude = b
        k.longitude = l
    }

    // ── Abfrage-Timeout und sauberes Aufräumen laufender XHR-Verbindungen ──
    property var aktiveXhrs: []
    Component {
        id: fristVorlage
        Timer {
            property var ablauf
            onTriggered: {
                if (ablauf)
                    ablauf()
                destroy()
            }
        }
    }
    function xhrMitFrist(xhr, fristMs) {
        let aktiv = true
        const timer = fristVorlage.createObject(root, {
            interval: fristMs || 20000,
            ablauf: function () {
                if (!aktiv)
                    return
                aktiv = false
                aktiveXhrs = aktiveXhrs.filter(x => x.xhr !== xhr)
                if (xhr.readyState !== XMLHttpRequest.DONE)
                    xhr.abort()
            }
        })
        const fertig = () => {
            if (!aktiv)
                return
            aktiv = false
            aktiveXhrs = aktiveXhrs.filter(x => x.xhr !== xhr)
            if (timer) {
                timer.ablauf = null
                timer.stop()
                timer.destroy()
            }
        }
        aktiveXhrs.push({ xhr: xhr, fertig: fertig })
        if (timer)
            timer.start()
        return fertig
    }

    // ── Zwischenspeicher für MET Norway (Terms of Service: Expires & If-Modified-Since beachten) ──
    property var metnoCache: ({})
    function metnoGecacht(url) {
        if (String(url).indexOf("https://api.met.no/") !== 0)
            return null
        return metnoCache[url] || null
    }
    function metnoMerken(url, xhr, antwort) {
        if (String(url).indexOf("https://api.met.no/") !== 0)
            return
        const expText = xhr.getResponseHeader("Expires")
        const expMs = expText ? Date.parse(expText) : NaN
        const jetztMs = Date.now()
        // Mindestens 5 Minuten, höchstens 6 Stunden (falls Server-Uhr oder Header abweicht)
        const ablauf = isFinite(expMs) && expMs > jetztMs
                       ? Math.min(expMs, jetztMs + 6 * 3600000) : jetztMs + 5 * 60000
        const lm = xhr.getResponseHeader("Last-Modified") || (metnoCache[url] ? metnoCache[url].lastModified : "")
        const schluessel = Object.keys(metnoCache)
        if (schluessel.length >= 20 && !metnoCache[url])
            delete metnoCache[schluessel[0]]
        metnoCache[url] = { ablauf: ablauf, antwort: antwort, lastModified: lm }
    }

    // ── Gemeinsamer SQLite-Handle (spart wiederholtes openDatabaseSync) ──
    property var _db: null
    function db() {
        if (!_db)
            _db = Speicher.LocalStorage.openDatabaseSync("TuxWetter", "", "Letzte Wetterdaten", 100000)
        return _db
    }

    // ── Standort über die IP-Adresse (GeoJS), höchstens alle 10 Minuten ──
    property double standortZeit: 0
    property int standortNr: 0
    function standortBestimmen(dann) {
        const snr = ++standortNr
        const xhr = new XMLHttpRequest()
        const fristAus = xhrMitFrist(xhr, 15000)
        xhr.onreadystatechange = function () {
            if (xhr.readyState !== XMLHttpRequest.DONE)
                return
            fristAus()
            if (zerstoert || snr !== standortNr)
                return
            const k = Plasmoid.configuration
            if (!k.autoLocation || !k.autoActive)
                return
            try {
                if (xhr.status !== 200)
                    throw new Error("Status " + xhr.status)
                const s = O.ausGeoJs(JSON.parse(xhr.responseText), t("Aktueller Standort"))
                if (!s)
                    throw new Error("keine Koordinaten")
                standortZeit = Date.now()
                k.autoPlace = JSON.stringify(s)
                // Kleine Schwankungen der Ortung (unter 2 km) nicht als Ortswechsel werten
                if (O.km(breite, laenge, s.lat, s.lon) >= 2 || s.name !== k.locationName) {
                    const verschoben = s.lat !== breite || s.lon !== laenge
                    ortSetzen(s.name, s.lat, s.lon)
                    // Neue Koordinaten lösen über einstellungGeaendert() selbst eine Abfrage aus;
                    // dann() fragte sonst ein zweites Mal
                    if (verschoben && bereit)
                        return
                }
            } catch (e) {
                console.warn("Tux-Wetter: Standort nicht bestimmbar:", e)
                // Bei Fehler/Offline 5 Minuten warten statt jede Minute erneut anzufragen
                standortZeit = Date.now() - 5 * 60000
            }
            dann()
        }
        xhr.open("GET", "https://get.geojs.io/v1/ip/geo.json")
        xhr.send()
    }

    // Zählt die Abfragen, damit eine verspätete Antwort keine neuere überschreibt
    property int abfrageNr: 0
    property int warnAbfrageNr: 0
    property int orteWarnAbfrageNr: 0
    property bool zerstoert: false
    // Fehlgeschlagene Abfragen in Folge; bestimmt die Wartezeit bis zum nächsten Versuch
    property int fehlversuche: 0

    // Die Anbieter erneuern ihre Daten höchstens alle 15 Minuten; öfter abzufragen bringt nichts
    readonly property int intervallMinuten: Math.max(10, Plasmoid.configuration.updateInterval)
    // Uhr für den Hinweis auf veraltete Daten
    property double jetzt: Date.now()
    // Daten älter als zwei Aktualisierungen oder letzte Abfrage gescheitert
    readonly property bool veraltet: geladen && (fehler !== "" || isNaN(stand.getTime()) || jetzt - stand.getTime() > 2 * intervallMinuten * 60000)

    // ── Zwischenspeicher: die letzten Daten erscheinen beim Start sofort, bis frische da sind ──
    // Beim Anmelden ist das Netz oft erst einige Sekunden nach Plasma bereit.
    // Anbieter, Modell und Ort als Schlüssel. Direkt aus den Einstellungen gebildet: In den
    // on…Changed-Reaktionen wären abgeleitete Eigenschaften wie breite noch nicht nachgeführt.
    function schluesselJetzt() {
        const k = Plasmoid.configuration
        return [k.provider, k.weatherModel, k.latitude, k.longitude].join("|")
    }
    // Für welchen Anbieter, welches Modell und welchen Ort die angezeigten Daten gelten
    property string datenSchluessel: ""
    // Erst nach dem Start auf geänderte Einstellungen reagieren; beim Laden melden sie sich auch
    property bool bereit: false

    // ── Sicherung der Einstellungen (siehe sicherung.js) ──
    // Plasma löscht die Einstellungen mit dem Widget. Darum liegen sie zusätzlich im Speicher des Widgets,
    // je Widget die letzte Fassung. Ein neu hinzugefügtes Widget bietet die neueste Sicherung eines
    // anderen Widgets zur Übernahme an: angebot = { stand, einstellungen } oder null.
    property var angebot: null

    function sicherungTabelle(tx) {
        tx.executeSql("CREATE TABLE IF NOT EXISTS einstellungen (widget TEXT PRIMARY KEY, stand REAL, inhalt TEXT)")
    }

    function einstellungenSichern() {
        const k = Plasmoid.configuration
        if (!S.eingerichtet(n => k[n]))
            return
        // Wer selbst etwas einstellt, braucht das Angebot nicht mehr
        if (angebot !== null || !k.restoreChecked) {
            angebot = null
            k.restoreChecked = true
        }
        try {
            db().transaction(function (tx) {
                sicherungTabelle(tx)
                // Keine API-Schlüssel im Klartext in der lokalen SQLite-Auto-Sicherung speichern
                tx.executeSql("INSERT OR REPLACE INTO einstellungen VALUES (?, ?, ?)",
                              [String(Plasmoid.id), Date.now(), S.datei(n => k[n], false, Date.now())])
                // Ältere Sicherungszeilen ggf. von früher gespeicherten API-Schlüsseln bereinigen
                const alt = tx.executeSql("SELECT widget, inhalt FROM einstellungen")
                for (let i = 0; i < alt.rows.length; i++) {
                    const z = alt.rows.item(i)
                    const bereinigt = S.ohneGeheim(z.inhalt)
                    if (bereinigt !== null)
                        tx.executeSql("UPDATE einstellungen SET inhalt = ? WHERE widget = ?", [bereinigt, z.widget])
                }
                // Die zehn neuesten genügen
                tx.executeSql("DELETE FROM einstellungen WHERE widget NOT IN "
                              + "(SELECT widget FROM einstellungen ORDER BY stand DESC LIMIT 10)")
            })
        } catch (e) {
            console.warn("Tux-Wetter: Einstellungen nicht gesichert:", e)
        }
    }

    // Mehrere Änderungen kurz nacheinander (Einstellungsdialog) nur einmal sichern
    Timer {
        id: sicherungZeit
        interval: 3000
        onTriggered: root.einstellungenSichern()
    }

    // Beim Start: Ist das Widget neu (alles auf Standard) und gibt es die Sicherung eines anderen Widgets?
    function sicherungPruefen() {
        const k = Plasmoid.configuration
        if (k.restoreChecked || S.eingerichtet(n => k[n]))
            return einstellungenSichern()
        let zeile = null
        try {
            db().transaction(function (tx) {
                sicherungTabelle(tx)
                const r = tx.executeSql("SELECT stand, inhalt FROM einstellungen WHERE widget <> ? ORDER BY stand DESC LIMIT 1",
                                        [String(Plasmoid.id)])
                if (r.rows.length)
                    zeile = r.rows.item(0)
            })
        } catch (e) {
            console.warn("Tux-Wetter: Sicherung nicht lesbar:", e)
        }
        const s = zeile ? S.pruefen(zeile.inhalt) : null
        if (s && S.eingerichtet(n => s.einstellungen[n] !== undefined ? s.einstellungen[n] : S.STANDARD[n]))
            angebot = { stand: zeile.stand, einstellungen: s.einstellungen }
        else
            k.restoreChecked = true
    }

    function angebotAnnehmen() {
        if (!angebot)
            return
        const e = angebot.einstellungen, k = Plasmoid.configuration
        angebot = null
        for (const n in e)
            if (!S.gleich(k[n], e[n]))
                k[n] = e[n]
        if (e.autoLocation === true)
            k.autoActive = true
        else if (e.autoLocation === false)
            k.autoActive = false
        if (e.askUpdateOnStart === false && updateDialogOffen && updateDialogZustand === "fragen")
            updateDialogOffen = false
        k.restoreChecked = true
    }

    function angebotAblehnen() {
        angebot = null
        Plasmoid.configuration.restoreChecked = true
    }

    // ── Manuelle Update-Prüfung auf GitHub (keine automatische Hintergrund-Suche, kein Download) ──
    // Beim Start wird ein kleines Fenster direkt in der Wetterkarte eingeblendet, das fragt, ob nach
    // Updates gesucht werden soll. In den Einstellungen kann ebenfalls jederzeit manuell geprüft werden.
    readonly property string eigeneVersion: String(Plasmoid.metaData.version || "")
    property var neueVersion: null   // { version, url, name, text } oder null
    property bool updateDialogOffen: false
    // "fragen" | "suche" | "aktuell" | "neu" | "fehler"
    property string updateDialogZustand: "fragen"
    property var updateDialogVersion: null
    property string updateDialogFehler: ""
    property var _updateXhr: null

    function programmWert(name) {
        let wert = ""
        try {
            db().transaction(function (tx) {
                tx.executeSql("CREATE TABLE IF NOT EXISTS programm (name TEXT PRIMARY KEY, wert TEXT)")
                const r = tx.executeSql("SELECT wert FROM programm WHERE name = ?", [name])
                if (r.rows.length)
                    wert = r.rows.item(0).wert
            })
        } catch (e) {
            console.warn("Tux-Wetter: Speicher nicht lesbar:", e)
        }
        return wert
    }

    function programmSetzen(name, wert) {
        try {
            db().transaction(function (tx) {
                tx.executeSql("CREATE TABLE IF NOT EXISTS programm (name TEXT PRIMARY KEY, wert TEXT)")
                tx.executeSql("INSERT OR REPLACE INTO programm VALUES (?, ?)", [name, String(wert)])
            })
        } catch (e) {
            console.warn("Tux-Wetter: Speicher nicht beschreibbar:", e)
        }
    }

    function updateFehlerText(erg) {
        if (erg.fehlerCode === "limit")
            return t("GitHub-Anfragelimit erreicht. Bitte später erneut versuchen.")
        if (erg.fehlerCode === "http")
            return t("GitHub antwortet mit Fehler %1.", erg.status)
        if (erg.fehlerCode === "format")
            return t("Antwort von GitHub konnte nicht gelesen werden.")
        return t("Keine Verbindung zu GitHub möglich.")
    }

    function updateAbbrechen() {
        const x = _updateXhr
        _updateXhr = null
        if (x && x.readyState !== XMLHttpRequest.DONE) {
            try { x.abort() } catch (e) {}
        }
    }

    function updateFrageOeffnen() {
        updateAbbrechen()
        updateDialogZustand = "fragen"
        updateDialogVersion = null
        updateDialogFehler = ""
        updateDialogOffen = true
    }

    function updateDialogSchliessen() {
        updateAbbrechen()
        updateDialogOffen = false
        neueVersion = null
    }

    function updateManuellPruefen() {
        updateAbbrechen()
        updateDialogZustand = "suche"
        updateDialogVersion = null
        updateDialogFehler = ""
        updateDialogOffen = true

        const xhr = new XMLHttpRequest()
        _updateXhr = xhr
        const fristAus = xhrMitFrist(xhr, 15000)
        xhr.onreadystatechange = function () {
            if (xhr.readyState !== XMLHttpRequest.DONE)
                return
            fristAus()
            if (_updateXhr !== xhr)
                return
            _updateXhr = null

            const erg = U.auswerten(xhr.status, xhr.responseText, eigeneVersion)
            if (erg.zustand === "neu" && erg.release) {
                neueVersion = erg.release
                updateDialogVersion = erg.release
                updateDialogZustand = "neu"
            } else if (erg.zustand === "aktuell") {
                neueVersion = null
                updateDialogZustand = "aktuell"
            } else {
                updateDialogFehler = updateFehlerText(erg)
                updateDialogZustand = "fehler"
            }
        }
        xhr.open("GET", U.ADRESSE)
        xhr.setRequestHeader("Accept", "application/vnd.github+json")
        xhr.send()
    }

    function updateSeiteOeffnen() {
        const ziel = updateDialogVersion || neueVersion
        Qt.openUrlExternally(U.sicherUrl(ziel ? ziel.url : ""))
        updateDialogOffen = false
        neueVersion = null
    }

    // Einmalig kurz nach dem Start im Widget fragen, ob nach Updates gesucht werden soll (keine automatische Abfrage).
    // Bei mehreren Tux-Wetter-Widgets blendet nur eines die Abfrage ein.
    Timer {
        id: startUpdateFrage
        interval: 1000
        running: true
        repeat: false
        onTriggered: {
            if (!Plasmoid.configuration.askUpdateOnStart)
                return
            const zuletzt = Number(root.programmWert("startFrage") || 0)
            if (Date.now() - zuletzt < 15000)
                return
            root.programmSetzen("startFrage", Date.now())
            root.updateFrageOeffnen()
        }
    }

    function speicherTabelle(tx) {
        tx.executeSql("CREATE TABLE IF NOT EXISTS wetter (widget TEXT PRIMARY KEY, schluessel TEXT, stand REAL, inhalt TEXT)")
        // Zusatzdaten (Regen, UV, Luft, Mond, Messwert) je Widget und Ort, damit die Karte beim Start gleich vollständig ist
        tx.executeSql("CREATE TABLE IF NOT EXISTS zusatz (widget TEXT PRIMARY KEY, ort TEXT, stand REAL, inhalt TEXT)")
    }

    function zusatzSpeichern() {
        try {
            const inhalt = { regen: regen, uvZusatz: uvZusatz, ortZusatz: ortZusatz, luft: luft, luftOrt: luftOrt,
                             luftZeit: luftZeit, mond: mond, mondTag: mondTag, messung: messung, chStation: chStation }
            db().transaction(function (tx) {
                speicherTabelle(tx)
                const jetztMs = Date.now()
                tx.executeSql("INSERT OR REPLACE INTO zusatz VALUES (?, ?, ?, ?)",
                              [String(Plasmoid.id), breite + "|" + laenge, jetztMs, JSON.stringify(inhalt)])
                tx.executeSql("DELETE FROM zusatz WHERE stand < ?", [jetztMs - 7 * 86400000])
            })
        } catch (e) {
            console.warn("Tux-Wetter: Zwischenspeicher nicht beschreibbar:", e)
        }
    }

    // Kommen mehrere Zusatzdaten kurz nacheinander an, nur einmal speichern
    Timer {
        id: zusatzSpeicher
        interval: 3000
        onTriggered: root.zusatzSpeichern()
    }
    onRegenChanged: if (bereit) zusatzSpeicher.restart()
    onLuftChanged: if (bereit) zusatzSpeicher.restart()
    onMondChanged: if (bereit) zusatzSpeicher.restart()
    onMessungChanged: if (bereit) zusatzSpeicher.restart()

    function zwischenspeichern(d) {
        try {
            db().transaction(function (tx) {
                speicherTabelle(tx)
                tx.executeSql("INSERT OR REPLACE INTO wetter VALUES (?, ?, ?, ?)",
                              [String(Plasmoid.id), datenSchluessel, stand.getTime(), JSON.stringify(d)])
                tx.executeSql("DELETE FROM wetter WHERE stand < ?", [Date.now() - 7 * 86400000])
            })
        } catch (e) {
            console.warn("Tux-Wetter: Zwischenspeicher nicht beschreibbar:", e)
        }
    }

    function ausSpeicherLaden() {
        try {
            let zeile = null
            db().transaction(function (tx) {
                speicherTabelle(tx)
                const r = tx.executeSql("SELECT stand, inhalt FROM wetter WHERE widget = ? AND schluessel = ?",
                                        [String(Plasmoid.id), schluesselJetzt()])
                if (r.rows.length)
                    zeile = r.rows.item(0)
            })
            // Mehr als einen Tag alte Daten helfen nicht weiter
            if (zeile && Date.now() - zeile.stand < 24 * 3600000) {
                const daten = JSON.parse(zeile.inhalt)
                if (daten && Array.isArray(daten.tage))
                    uebernehmen(daten, schluesselJetzt(), new Date(zeile.stand))
            }
        } catch (e) {
            console.warn("Tux-Wetter: Zwischenspeicher nicht lesbar:", e)
        }
        try {
            zusatzLaden()
        } catch (e) {
            console.warn("Tux-Wetter: Zusatzspeicher nicht lesbar:", e)
        }
    }

    // Zusatzdaten vom selben Ort, höchstens 3 Stunden alt; der Messwert nur, solange er noch gilt
    function zusatzLaden() {
        let zeile = null
        db().transaction(function (tx) {
            speicherTabelle(tx)
            const r = tx.executeSql("SELECT stand, inhalt FROM zusatz WHERE widget = ? AND ort = ?",
                                    [String(Plasmoid.id), breite + "|" + laenge])
            if (r.rows.length)
                zeile = r.rows.item(0)
        })
        if (!zeile || Date.now() - zeile.stand > 3 * 3600000)
            return
        const k = Plasmoid.configuration
        const z = JSON.parse(zeile.inhalt)
        regen = z.regen || []
        uvZusatz = z.uvZusatz === undefined ? null : z.uvZusatz
        ortZusatz = z.ortZusatz || null
        luft = k.showDetails && k.airQuality ? (z.luft || null) : null
        luftOrt = z.luftOrt || ""
        luftZeit = z.luftZeit || 0
        mond = z.mond || null
        mondTag = z.mondTag || ""
        chStation = z.chStation || null
        messung = k.measuredTemp && z.messung && Date.now() - z.messung.zeit <= M.MAX_ALTER ? z.messung : null
    }

    function fehlgeschlagen(meldung, wiederholbar) {
        fehler = meldung
        if (wiederholbar)
            wiederholen.start()
    }

    // Amtliche Wetterwarnungen für einen Ort (Schweiz, Österreich, Deutschland; Fehler stören die Wetterdaten nicht).
    // In welchem Land der Ort liegt, wird einmal je Ort geprüft und gemerkt:
    // "Breite|Länge|geprüfte Länder|Land oder -|Zusatz", z. B. "…|CH|CH|840000" oder "…|CHDE|-|".
    // So gehen die Koordinaten von Orten ausserhalb dieser Länder nicht bei jeder Aktualisierung hinaus.
    // merk: die gemerkte Angabe; merken(neu) speichert sie; fertig(liste) erhält die Warnungen;
    // gilt() sagt, ob die Antwort noch gebraucht wird.
    function amtlichFuer(b, l, merk, merken, fertig, gilt) {
        const k = Plasmoid.configuration
        const kandidaten = Wa.TYPEN.some(t => k[t.schalter]) ? Wa.DIENSTE.filter(d => k[d.schalter] && Wa.inBox(d, b, l)) : []
        const ort = b + "|" + l
        const teile = String(merk || "").split("|")
        const gemerkt = teile.length === 5 && teile[0] + "|" + teile[1] === ort
        // keine Warnungen gewünscht, oder der Ort liegt in einem Land, dessen Warnungen ausgeschaltet sind
        if (!kandidaten.length || (gemerkt && teile[3] !== "-" && !kandidaten.some(d => d.land === teile[3])))
            return fertig([])
        if (gemerkt && teile[3] !== "-") {
            const dienst = Wa.dienst(teile[3])
            if (dienst)
                return warnungenFuer(dienst, b, l, teile[4], fertig, gilt)
        }
        const offen = kandidaten.filter(d => !(gemerkt && teile[2].indexOf(d.land) >= 0))
        if (!offen.length)
            return fertig([])
        landPruefen(offen, 0, gemerkt ? teile[2] : "", b, l, merken, fertig, gilt, false)
    }

    // Prüft der Reihe nach, ob der Ort in einem der Länder liegt, und merkt sich das Ergebnis.
    // Fällt ein Dienst vorübergehend aus (fehlerhaft), werden trotzdem die übrigen Länder geprüft
    // und ein negatives Ergebnis nicht dauerhaft gemerkt.
    function landPruefen(offen, i, geprueft, b, l, merken, fertig, gilt, fehlerhaft) {
        const ort = b + "|" + l
        if (i >= offen.length) {
            if (!fehlerhaft)
                merken(ort + "|" + geprueft + "|-|")
            return fertig([])
        }
        const d = offen[i]
        const xhr = new XMLHttpRequest()
        const fristAus = xhrMitFrist(xhr, 20000)
        xhr.onreadystatechange = function () {
            if (xhr.readyState !== XMLHttpRequest.DONE)
                return
            fristAus()
            if (!gilt())
                return
            // 404: GeoSphere kennt keine Gemeinde an diesem Punkt, der Ort liegt also nicht in Österreich
            if (xhr.status !== 200 && xhr.status !== 404) {
                console.warn("Tux-Wetter: Land für", d.name, "nicht prüfbar, Status", xhr.status)
                return landPruefen(offen, i + 1, geprueft, b, l, merken, fertig, gilt, true)
            }
            try {
                const antwort = xhr.status === 200 ? JSON.parse(xhr.responseText) : {}
                const ergebnis = d.pruefe(antwort)
                if (!ergebnis.drin)
                    return landPruefen(offen, i + 1, geprueft + d.land, b, l, merken, fertig, gilt, fehlerhaft)
                merken(ort + "|" + geprueft + d.land + "|" + d.land + "|" + ergebnis.zusatz)
                if (d.pruefIstAbfrage)
                    fertig(d.auswerten(antwort, Date.now()))
                else
                    warnungenFuer(d, b, l, ergebnis.zusatz, fertig, gilt)
            } catch (e) {
                console.warn("Tux-Wetter: Land für", d.name, "nicht lesbar:", e)
                landPruefen(offen, i + 1, geprueft, b, l, merken, fertig, gilt, true)
            }
        }
        xhr.open("GET", d.pruefAdresse(b, l, sprache))
        xhr.send()
    }

    // Parallele Abfragen derselben gecachten Warn-URL (z. B. MeteoAlarm Schweiz) bündeln
    property var warnInArbeit: ({})
    function warnungenFuer(d, b, l, zusatz, fertig, gilt) {
        const url = d.adresse(b, l, zusatz, sprache)
        // Antworten für alle Orte (Schweiz) nur alle paar Minuten neu laden
        const alt = d.zwischenspeichern ? Wa.gespeichert(url, d.zwischenspeichern, Date.now()) : null
        if (alt) {
            try {
                fertig(d.auswerten(alt, Date.now(), b, l, sprache))
            } catch (e) {
                console.warn("Tux-Wetter: Warnungen von", d.name, "nicht lesbar:", e)
            }
            return
        }
        const liefern = function (antwort) {
            if (!gilt())
                return
            try {
                fertig(d.auswerten(antwort, Date.now(), b, l, sprache))
            } catch (e) {
                console.warn("Tux-Wetter: Warnungen von", d.name, "nicht lesbar:", e)
            }
        }
        if (d.zwischenspeichern) {
            if (warnInArbeit[url]) {
                warnInArbeit[url].push(liefern)
                return
            }
            warnInArbeit[url] = [liefern]
        }
        const xhr = new XMLHttpRequest()
        const fristAus = xhrMitFrist(xhr, 20000)
        xhr.onreadystatechange = function () {
            if (xhr.readyState !== XMLHttpRequest.DONE)
                return
            fristAus()
            const wartende = d.zwischenspeichern ? (warnInArbeit[url] || []) : [liefern]
            if (d.zwischenspeichern)
                delete warnInArbeit[url]
            if (zerstoert)
                return
            if (!d.zwischenspeichern && !gilt())
                return
            if (xhr.status !== 200)
                return console.warn("Tux-Wetter: Warnungen von", d.name, "nicht abrufbar, Status", xhr.status)
            let antwort
            try {
                antwort = JSON.parse(xhr.responseText)
            } catch (e) {
                console.warn("Tux-Wetter: Warnungen von", d.name, "nicht lesbar:", e)
                return
            }
            if (d.zwischenspeichern)
                Wa.speichern(url, antwort, Date.now())
            for (const cb of wartende)
                cb(antwort)
        }
        xhr.open("GET", url)
        const kopf = d.kopf ? d.kopf(sprache) : {}
        for (const name in kopf)
            xhr.setRequestHeader(name, kopf[name])
        xhr.send()
    }

    // Der angezeigte Ort: gemerkt in warnArea
    function amtlichAbfragen(nr, sk) {
        const wnr = ++warnAbfrageNr
        amtlichFuer(breite, laenge, Plasmoid.configuration.warnArea, v => Plasmoid.configuration.warnArea = v,
                    liste => amtlicheWarnungen = liste,
                    () => !zerstoert && nr === abfrageNr && wnr === warnAbfrageNr && sk === schluesselJetzt())
    }

    // ── Warnungen für die anderen Orte der Ortsliste (nur amtliche) ──
    // Gemerkt wird das Land je Ort in warnAreas (JSON: { "Breite|Länge": "…" }).
    property var orteWarnungen: ({})     // { "Breite|Länge": [Warnungen] }
    function orteWarnungenAbfragen() {
        const onr = ++orteWarnAbfrageNr
        let merk = {}
        try {
            merk = JSON.parse(Plasmoid.configuration.warnAreas || "{}") || {}
        } catch (e) {}
        // Entfernte Orte aus dem Speicher und der Konfiguration aufräumen
        const gueltig = {}
        for (const o of orte)
            gueltig[o.lat + "|" + o.lon] = true
        const bereinigtWarn = {}
        let warnGeaendert = false
        for (const k in orteWarnungen) {
            if (gueltig[k])
                bereinigtWarn[k] = orteWarnungen[k]
            else
                warnGeaendert = true
        }
        if (warnGeaendert)
            orteWarnungen = bereinigtWarn
        let merkGeaendert = false
        for (const k in merk) {
            if (!gueltig[k]) {
                delete merk[k]
                merkGeaendert = true
            }
        }
        if (merkGeaendert)
            Plasmoid.configuration.warnAreas = JSON.stringify(merk)

        for (const o of orte) {
            if (O.gleich(o, breite, laenge))
                continue
            const schl = o.lat + "|" + o.lon
            amtlichFuer(o.lat, o.lon, merk[schl], function (v) {
                let m = {}
                try {
                    m = JSON.parse(Plasmoid.configuration.warnAreas || "{}") || {}
                } catch (e) {}
                m[schl] = v
                Plasmoid.configuration.warnAreas = JSON.stringify(m)
            }, function (liste) {
                const neu = Object.assign({}, orteWarnungen)
                neu[schl] = liste
                orteWarnungen = neu
            }, () => !zerstoert && onr === orteWarnAbfrageNr && orte.some(x => x.lat + "|" + x.lon === schl))
        }
    }
    // Je anderer Ort mit Warnungen: { ort, liste } (eingeschaltete Warnarten, noch gültig, stärkste zuerst)
    readonly property var andereWarnungen: orte.filter(o => !O.gleich(o, breite, laenge))
        .map(o => ({ ort: o, liste: Wa.alle((orteWarnungen[o.lat + "|" + o.lon] || []).filter(w => w.bis > jetzt), null,
                                            typ => warnartenAn[typ]) }))
        .filter(x => x.liste.length)
        .sort((a, b) => b.liste[0].stufe - a.liste[0].stufe)

    function ortZeigen(o) {
        standortNr++
        Plasmoid.configuration.autoActive = false
        ortSetzen(o.name, o.lat, o.lon)
    }

    // Eine Zusatzabfrage; fertig(antwort) nur, wenn sie noch zur aktuellen Abfrage und zum Ort passt
    // fehlschlag() (falls angegeben) bei einem Fehler; alsText: die Antwort nicht als JSON lesen (CSV)
    function zusatzHolen(url, was, fertig, nr, sk, kopf, fehlschlag, alsText) {
        const gecacht = !alsText ? metnoGecacht(url) : null
        if (gecacht && Date.now() < gecacht.ablauf) {
            try { fertig(gecacht.antwort) } catch (e) { if (fehlschlag) fehlschlag() }
            return
        }
        const xhr = new XMLHttpRequest()
        const fristAus = xhrMitFrist(xhr, 20000)
        xhr.onreadystatechange = function () {
            if (xhr.readyState !== XMLHttpRequest.DONE)
                return
            fristAus()
            if (zerstoert || nr !== abfrageNr || sk !== schluesselJetzt())
                return
            if (xhr.status === 304 && gecacht) {
                metnoMerken(url, xhr, gecacht.antwort)
                try { fertig(gecacht.antwort) } catch (e) { if (fehlschlag) fehlschlag() }
                return
            }
            if (xhr.status !== 200) {
                // 404 heisst bei den Messwerten „keine Station in der Nähe“ (Bright Sky): kein Fehler
                if (!(fehlschlag && xhr.status === 404))
                    console.warn("Tux-Wetter:", was, "nicht abrufbar, Status", xhr.status)
                return fehlschlag ? fehlschlag() : undefined
            }
            let d
            try {
                d = alsText ? xhr.responseText : JSON.parse(xhr.responseText)
            } catch (e) {
                console.warn("Tux-Wetter:", was, "nicht lesbar:", e)
                return fehlschlag ? fehlschlag() : undefined
            }
            if (!alsText)
                metnoMerken(url, xhr, d)
            // Auch die Auswertung absichern: Eine unerwartete Antwort darf die übrigen Daten nicht aufhalten
            try {
                fertig(d)
            } catch (e) {
                console.warn("Tux-Wetter:", was, "nicht auswertbar:", e)
                if (fehlschlag)
                    fehlschlag()
            }
        }
        xhr.open("GET", url)
        for (const name in kopf || {})
            xhr.setRequestHeader(name, kopf[name])
        if (gecacht && gecacht.lastModified)
            xhr.setRequestHeader("If-Modified-Since", gecacht.lastModified)
        xhr.send()
    }

    // Open-Meteo: Regen der nächsten 2 Stunden, UV-Index, Höhe und Zeitzone des Orts. Danach mit diesen
    // Angaben der Mond (MET Norway) und die gemessene Temperatur der nächsten Station.
    // Luftqualität und Pollen nur, wenn eingeschaltet.
    function zusatzAbfragen(nr, sk) {
        const k = Plasmoid.configuration
        if (k.showDetails || k.measuredTemp || anbieter === "metno")
            zusatzHolen(Z.regenAdresse(breite, laenge), "Regen der nächsten Stunden", function (d) {
                const z = Z.ausRegen(d)
                regen = z.regen
                uvZusatz = z.uv
                ortZusatz = z
                // Mondauf- und -untergang ändern sich nur täglich: einmal je Ort und Tag
                const mondSchluessel = breite + "|" + laenge + "|" + z.datum
                if (k.showDetails && z.datum && (mond === null || mondTag !== mondSchluessel))
                    zusatzHolen(Z.mondAdresse(breite, laenge, z.datum, z.versatz), "Mond", function (d) {
                        mond = Z.ausMond(d)
                        mondTag = mondSchluessel
                    }, nr, sk, { "User-Agent": A.kennung(eigeneVersion) })
                messungAbfragen(z.hoehe, nr, sk)
            }, nr, sk, {}, () => messungAbfragen(null, nr, sk))
        else
            messung = null
        // Luftqualität und Pollen gibt es stündlich: höchstens einmal je Stunde und Ort
        const luftSchluessel = breite + "|" + laenge
        if (k.showDetails && k.airQuality) {
            if (luft === null || luftOrt !== luftSchluessel || Date.now() - luftZeit > 55 * 60000)
                zusatzHolen(Z.luftAdresse(breite, laenge), "Luftqualität", function (d) {
                    luft = Z.ausLuft(d)
                    luftOrt = luftSchluessel
                    luftZeit = Date.now()
                }, nr, sk)
        } else {
            luft = null
        }
    }
    property string mondTag: ""       // Ort und Datum des geladenen Monds
    property string luftOrt: ""
    property double luftZeit: 0

    // Gemessene Temperatur: Schweiz (MeteoSchweiz), Österreich (GeoSphere), Deutschland (DWD über Bright Sky).
    // Alle Messnetze, in deren Gebiet der Ort liegt, werden gefragt; es gilt die nächste passende Station
    // (am Bodensee z. B. Bregenz statt einer Schweizer Station am anderen Ufer).
    property var geoSphereStationen: null   // Stationsliste von GeoSphere, einmal je Sitzung geholt
    property var chStation: null            // gemerkte nächste MeteoSchweiz-Station { ort, id, station, km }

    function messungAbfragen(hoehe, nr, sk) {
        if (!Plasmoid.configuration.measuredTemp) {
            messung = null
            return
        }
        const b = breite, l = laenge, quellen = []
        if (M.inBox(M.SCHWEIZ, b, l))
            quellen.push(function (weiter) {
                // Station bekannt: nur ihre Datei; liefert sie nichts (Ausfall), beim nächsten Mal neu suchen
                const ort = b + "|" + l
                if (chStation && chStation.ort === ort)
                    return zusatzHolen(M.meteoSchweizStationAdresse(chStation.id), "Messwerte MeteoSchweiz", function (text) {
                        const m = M.ausMeteoSchweizStation(text, chStation, Date.now())
                        if (!m)
                            chStation = null
                        weiter(m)
                    }, nr, sk, {}, function () {
                        chStation = null
                        weiter(null)
                    }, true)
                // Sonst die nächste Station in der Datei mit allen Stationen suchen und merken
                zusatzHolen(M.METEOSCHWEIZ_ADRESSE, "Messwerte MeteoSchweiz", function (d) {
                    const m = M.ausMeteoSchweiz(d, b, l, hoehe, Date.now())
                    chStation = m && m.id ? { ort: ort, id: m.id, station: m.station, km: m.km } : null
                    weiter(m)
                }, nr, sk, {}, () => weiter(null))
            })
        if (M.inBox(M.OESTERREICH, b, l))
            quellen.push(function (weiter) {
                const mitStationen = function (meta) {
                    const k = M.geoSphereKandidaten(meta, b, l, hoehe)
                    if (!k.length)
                        return weiter(null)
                    zusatzHolen(M.geoSphereAdresse(k), "Messwerte GeoSphere", d => weiter(M.ausGeoSphereMessung(d, k, Date.now())),
                                nr, sk, {}, () => weiter(null))
                }
                if (geoSphereStationen)
                    mitStationen(geoSphereStationen)
                else
                    zusatzHolen(M.GEOSPHERE_STATIONEN, "Stationen GeoSphere", function (meta) {
                        geoSphereStationen = meta
                        mitStationen(meta)
                    }, nr, sk, {}, () => weiter(null))
            })
        if (M.inBox(M.DEUTSCHLAND, b, l))
            quellen.push(weiter => zusatzHolen(M.brightSkyAdresse(b, l), "Messwerte DWD",
                                               d => weiter(M.ausBrightSky(d, hoehe, Date.now())), nr, sk, {}, () => weiter(null)))
        // Alle gleichzeitig; sobald alle geantwortet haben, gilt die nächste Station (oder keine)
        let offen = quellen.length, beste = null
        if (!offen)
            messung = null
        for (const q of quellen)
            q(function (m) {
                if (m && (!beste || m.km < beste.km))
                    beste = m
                if (--offen === 0)
                    messung = beste
            })
    }

    // nurWetter: Wiederholung nach einem Fehler; dann nur die Wetterdaten abfragen und Warnungen und
    // Zusatzdaten erst nachholen, wenn das Wetter wieder kommt (sonst ginge ohne Netz jede Minute alles hinaus)
    function aktualisieren(nurWetter) {
        // Automatischer Standort: zuerst den Ort bestimmen (höchstens alle 10 Minuten)
        if (standortAn && Plasmoid.configuration.autoActive && Date.now() - standortZeit > 10 * 60000)
            standortBestimmen(() => abfragen(nurWetter))
        else
            abfragen(nurWetter)
    }

    function abfragen(nurWetter) {
        const nr = ++abfrageNr
        const a = anbieter
        const sk = schluesselJetzt()
        const nebenbei = function () {
            amtlichAbfragen(nr, sk)
            orteWarnungenAbfragen()
            zusatzAbfragen(nr, sk)
        }
        if (!nurWetter)
            nebenbei()
        if (A.brauchtSchluessel(a) && !schluessel) {
            fehler = t("Bitte in den Einstellungen einen API-Schlüssel für %1 eintragen", A.anbieterName(a))
            geladen = false
            return
        }
        const adressen = A.adressen(a, modell, breite, laenge, schluessel, sprache, eigeneVersion)
        const antworten = []
        let offen = adressen.length
        let abgebrochen = false
        function antwortAbschliessen() {
            if (--offen > 0)
                return
            let d
            try {
                d = mitTagesverlauf(A.auswerten(a, antworten), sk)
                uebernehmen(d, sk)
            } catch (e) {
                root.fehlgeschlagen(root.t("Wetterdaten von %1 nicht lesbar: %2", A.anbieterName(a), e), true)
                return
            }
            fehler = ""
            fehlversuche = 0
            wiederholen.stop()
            zwischenspeichern(d)
            // Nach einer Wiederholung jetzt auch Warnungen und Zusatzdaten holen
            if (nurWetter)
                nebenbei()
        }
        adressen.forEach(function (eintrag, i) {
            const url = typeof eintrag === "string" ? eintrag : eintrag.url
            const optional = typeof eintrag === "object" && !!eintrag.optional
            const gecacht = metnoGecacht(url)
            if (gecacht && Date.now() < gecacht.ablauf) {
                antworten[i] = gecacht.antwort
                antwortAbschliessen()
                return
            }
            const xhr = new XMLHttpRequest()
            const fristAus = xhrMitFrist(xhr, 20000)
            xhr.onreadystatechange = function () {
                // Verspätete Antworten und solche zu inzwischen geänderten Einstellungen verwerfen
                if (xhr.readyState !== XMLHttpRequest.DONE)
                    return
                fristAus()
                if (zerstoert || nr !== abfrageNr || abgebrochen || sk !== schluesselJetzt())
                    return
                if (xhr.status === 304 && gecacht) {
                    metnoMerken(url, xhr, gecacht.antwort)
                    antworten[i] = gecacht.antwort
                } else if (xhr.status !== 200) {
                    if (optional) {
                        antworten[i] = null
                    } else {
                        abgebrochen = true
                        // Permanente Konfigurations-/API-Fehler (400/401/403/404) und Rate-Limit (429) nicht im Minutentakt wiederholen
                        root.fehlgeschlagen(A.fehlerText(a, xhr.status, xhr.responseText, root.sprache),
                                            xhr.status !== 400 && xhr.status !== 401 && xhr.status !== 403 && xhr.status !== 404 && xhr.status !== 429)
                        return
                    }
                } else {
                    try {
                        antworten[i] = JSON.parse(xhr.responseText)
                        metnoMerken(url, xhr, antworten[i])
                    } catch (e) {
                        if (optional) {
                            antworten[i] = null
                        } else {
                            abgebrochen = true
                            root.fehlgeschlagen(root.t("Wetterdaten nicht lesbar: %1", e), true)
                            return
                        }
                    }
                }
                antwortAbschliessen()
            }
            xhr.open("GET", url)
            for (const name in eintrag.kopf || {})
                xhr.setRequestHeader(name, eintrag.kopf[name])
            if (gecacht && gecacht.lastModified)
                xhr.setRequestHeader("If-Modified-Since", gecacht.lastModified)
            xhr.send()
        })
    }

    // Liefert der Anbieter für heute nur Werte ab jetzt (OpenWeatherMap), die früher am selben Tag
    // gesehenen Höchst- und Tiefstwerte behalten; um Mitternacht beginnt es neu
    function mitTagesverlauf(d, schluessel) {
        if (d.heuteAb > 0 && geladen && datenSchluessel === schluessel && heuteDatum === d.heuteDatum) {
            d.heuteMax = Math.max(d.heuteMax, heuteMax)
            d.heuteMin = Math.min(d.heuteMin, heuteMin)
            d.heuteAb = Math.min(d.heuteAb, heuteAb)
        }
        return d
    }

    // schluessel: Anbieter, Modell und Ort der Daten; zeitpunkt: wann sie abgefragt wurden
    // (aus dem Zwischenspeicher älter als jetzt)
    function uebernehmen(d, schluessel, zeitpunkt) {
        temperatur = d.temperatur
        code = d.code
        tag = d.tag
        wind = d.wind
        // Ältere Daten aus dem Zwischenspeicher kennen die folgenden Werte noch nicht
        gefuehlt = d.gefuehlt === undefined ? null : d.gefuehlt
        windRichtung = d.windRichtung === undefined ? null : d.windRichtung
        sonnenAuf = d.sonnenAuf || ""
        sonnenUnter = d.sonnenUnter || ""
        uvAnbieter = d.uv === undefined ? null : d.uv
        boeen = d.boeen || []
        feuchte = d.feuchte
        niederschlag = d.niederschlag
        heuteMax = d.heuteMax
        heuteMin = d.heuteMin
        heuteDatum = d.heuteDatum || ""
        heuteAb = d.heuteAb || 0
        stunden = d.stunden

        // Spanne der Temperaturbalken über alle Folgetage
        let lo = Infinity, hi = -Infinity
        for (const t of d.tage) {
            lo = Math.min(lo, t.min)
            hi = Math.max(hi, t.max)
        }
        const neuMin = isFinite(lo) ? lo : 0
        const neuMax = hi > lo ? hi : neuMin + 1
        // Reihenfolge so wählen, dass bereichMin und bereichMax nie vorübergehend gleich sind (Division durch 0)
        if (neuMin >= bereichMax) {
            bereichMax = neuMax
            bereichMin = neuMin
        } else {
            bereichMin = neuMin
            bereichMax = neuMax
        }
        tage = d.tage

        stand = zeitpunkt || new Date()
        jetzt = Date.now()
        datenSchluessel = schluessel
        geladen = true
    }

    Plasmoid.backgroundHints: PlasmaCore.Types.NoBackground
    preferredRepresentation: Plasmoid.formFactor === PlasmaCore.Types.Planar
                             || Plasmoid.formFactor === PlasmaCore.Types.MediaCenter
                             ? fullRepresentation : compactRepresentation

    toolTipMainText: T.ohneHtml(Plasmoid.configuration.locationName)
    toolTipSubText: geladen
        ? W.beschreibung(code, tag, sprache) + ", " + grad(anzeigeTemp) + (fahrenheit ? " °F" : " °C")
          + (gemessen ? " (" + t("gemessen") + ")" : "")
          + (gefuehlt !== null && Plasmoid.configuration.feelsLike ? " (" + t("gefühlt %1°", grad(gefuehlt)) + ")" : "")
          // Ohne Werte vom Morgen (OpenWeatherMap) gilt die Spanne auf der Karte erst ab dieser Stunde
          + (heuteAb >= 9 ? "\n" + t("Höchst/Tiefst heute %1° / %2°, erst ab %3 Uhr bekannt", grad(heuteMax), grad(heuteMin), heuteAb) : "")
          + (Plasmoid.configuration.showDetails && Z.regenText(regen, jetzt, sprache) ? "\n" + Z.regenText(regen, jetzt, sprache) : "")
          + warnungen.map(w => "\n⚠ " + Wa.langtext(w, jetzt, sprache)).join("")
          + andereWarnungen.map(x => "\n⚠ " + T.ohneHtml(x.ort.name) + ": " + Wa.kurztext(x.liste[0], jetzt, x.liste.length - 1, sprache)).join("")
          + "\n" + t("Stand: %1", standText()) + " · " + A.anbieterName(anbieter)
          + (fehler ? "\n" + T.ohneHtml(fehler) : "")
          + (neueVersion ? "\n⬆ " + t("Tux-Wetter %1 ist erschienen", T.ohneHtml(neueVersion.version)) : "")
        : (T.ohneHtml(fehler) || t("Lade Wetterdaten …"))

    Plasmoid.contextualActions: [
        PlasmaCore.Action {
            text: root.t("Jetzt aktualisieren")
            icon.name: "view-refresh"
            onTriggered: root.aktualisieren()
        },
        PlasmaCore.Action {
            text: root.liestVor ? root.t("Vorlesen beenden") : root.t("Wetter vorlesen")
            icon.name: root.liestVor ? "media-playback-stop" : "text-speak"
            visible: root.kannVorlesen
            onTriggered: root.vorlesen()
        },
        PlasmaCore.Action {
            text: root.t("Nächster Ort")
            icon.name: "go-next"
            visible: root.mehrereOrte
            onTriggered: root.ortWechseln(1)
        },
        PlasmaCore.Action {
            text: root.t("Vorheriger Ort")
            icon.name: "go-previous"
            visible: root.mehrereOrte
            onTriggered: root.ortWechseln(-1)
        }
    ]

    // ── Vorlesen für sehbehinderte Nutzer: Sprachausgabe über Qt TextToSpeech (speech-dispatcher) ──
    // Das Modul QtTextToSpeech ist nicht überall installiert (Paket qt6-qtspeech bzw.
    // qml6-module-qttexttospeech). Darum wird es erst zur Laufzeit geladen: Fehlt es, bleibt das
    // Widget heil und „Wetter vorlesen“ erscheint nicht im Menü.
    property var sprecher: null
    readonly property bool sprachAusgabeAus: Plasmoid.configuration.speechDisabled
    readonly property bool kannVorlesen: sprecher !== null && !sprachAusgabeAus
    readonly property bool liestVor: sprecher !== null && sprecher.spricht
    // Stimme in der Anzeigesprache (siehe V.stimmeSetzen); neu wählen, sobald die Sprachausgabe bereit
    // ist und nicht spricht
    property bool stimmeOffen: true
    property bool stimmeReconnectVersucht: false
    property bool sprecherNeuGeplant: false
    property bool vorlesenAusstehend: false
    // Gibt true zurück, wenn ein Neuaufbau über Qt.callLater(sprecherNeu) geplant wurde
    function stimmeEinstellen() {
        if (!sprecher || !stimmeOffen)
            return false
        if (sprecher.gestoert) {
            if (!stimmeReconnectVersucht) {
                stimmeReconnectVersucht = true
                sprecherNeuGeplant = true
                Qt.callLater(sprecherNeu)
                return true
            }
            // Auch nach Reconnect gestört: ausstehende Ansagen leeren (kein Deadlock für warnAnsageEinreihen)
            stoppPruefen.stop()
            ansageAktiv = false
            vorlesenAusstehend = false
            ausstehend = ""
            ansageSchlange = []
            return false
        }
        if (!sprecher.bereit)
            return false
        stimmeOffen = false
        const wunsch = Plasmoid.configuration.speechVoice
        const liste = V.stimmeSetzen(sprecher, sprache, Qt.locale().name, wunsch)
        // Wurde eben eine neue Stimme über die Einstellungen installiert, speech-dispatcher einmalig neu verbinden
        if (wunsch && !liste.some(v => v.name === wunsch)) {
            if (!stimmeReconnectVersucht) {
                stimmeReconnectVersucht = true
                sprecherNeuGeplant = true
                Qt.callLater(sprecherNeu)
                return true
            }
            return false
        }
        stimmeReconnectVersucht = false
        return false
    }
    function stimmeNeu() {
        stimmeOffen = true
        stimmeEinstellen()
    }
    onSpracheChanged: {
        stimmeNeu()
        if (bereit)
            warnungenNeu()
    }
    // Text, der gesprochen wird, sobald die Sprachausgabe (wieder) bereit ist; Warteschlange für mehrere Warnansagen
    property string ausstehend: ""
    property var ansageSchlange: []
    property bool ansageAktiv: false
    function sprecherAnlegen() {
        try {
            sprecher = Qt.createQmlObject("import QtQuick; import QtTextToSpeech; TextToSpeech { "
                                          + "readonly property bool spricht: state === TextToSpeech.Speaking; "
                                          + "readonly property bool bereit: state === TextToSpeech.Ready; "
                                          + "readonly property bool gestoert: state === TextToSpeech.Error }",
                                          root, "Vorlesen")
        } catch (e) {
            console.info("Tux-Wetter: Vorlesen nicht möglich (QtTextToSpeech nicht installiert?):", e)
            return
        }
        const s = sprecher
        s.rate = Qt.binding(() => Math.max(-1, Math.min(1, Plasmoid.configuration.speechRate / 100)))
        s.volume = Qt.binding(() => Math.max(0.1, Math.min(1, Plasmoid.configuration.speechVolume / 100)))
        // Erst nach der Zustandsmeldung reagieren: Die Stimmenwahl ändert den Zustand selbst wieder
        // (sonst Bindungsschleife für „bereit“); veraltete Instanzen nach sprecherNeu() ignorieren
        s.bereitChanged.connect(() => { if (sprecher === s) Qt.callLater(sprecherBereit) })
        s.gestoertChanged.connect(function () {
            if (sprecher === s && s.gestoert) {
                stoppPruefen.stop()
                ansageAktiv = false
                vorlesenAusstehend = false
                ausstehend = ""
                ansageSchlange = []
                console.warn("Tux-Wetter: Sprachausgabe gestört:", s.errorString())
            }
        })
        sprecherBereit()
    }
    // Sicherheits-Timer: wechselt Qt nach say() nicht in den Zustand Speaking (stummer Fehler),
    // darf ansageAktiv nicht dauerhaft blockieren
    Timer {
        id: ansageSchutz
        interval: 2000
        onTriggered: if (!root.liestVor) root.ansageAktiv = false
    }
    function sprecherBereit() {
        if (sprachAusgabeAus || sprecherNeuGeplant)
            return
        if (stimmeEinstellen())
            return
        if (!sprecher || !sprecher.bereit)
            return
        stoppPruefen.stop()
        if (vorlesenAusstehend) {
            vorlesenAusstehend = false
            vorlesenJetzt()
            return
        }
        if (ausstehend) {
            const text = ausstehend
            ausstehend = ""
            ansageAktiv = true
            ansageSchutz.restart()
            sprecher.say(text)
            return
        }
        if (ansageSchlange.length) {
            const naechster = ansageSchlange[0]
            ansageSchlange = ansageSchlange.slice(1)
            ansageAktiv = true
            ansageSchutz.restart()
            sprecher.say(naechster)
            return
        }
        ansageAktiv = false
    }
    // Sprachausgabe neu aufbauen, z. B. nach einem Neustart von speech-dispatcher (Verbindung weg)
    function sprecherNeu() {
        sprecherNeuGeplant = false
        console.warn("Tux-Wetter: Sprachausgabe wird neu verbunden")
        stoppPruefen.stop()
        if (sprecher)
            sprecher.destroy()
        sprecher = null
        ansageAktiv = false
        stimmeOffen = true
        sprecherAnlegen()
    }
    // Spricht text; ist die Sprachausgabe gestört, erst neu verbinden und dann sprechen
    function sprechen(text) {
        if (!sprecher || sprachAusgabeAus)
            return
        stoppPruefen.stop()
        if (sprecher.gestoert) {
            ausstehend = text
            return sprecherNeu()
        }
        if (stimmeEinstellen()) {
            ausstehend = text
            return
        }
        if (sprecher.gestoert) {
            ausstehend = text
            return sprecherNeu()
        }
        if (!sprecher.bereit) {
            ausstehend = text
            return
        }
        ansageAktiv = true
        ansageSchutz.restart()
        sprecher.say(text)
    }
    // Warnungs-Ansage einreihen, damit mehrere gleichzeitige Warnungen sich nicht abbrechen
    function warnAnsageEinreihen(text) {
        if (!sprecher || sprachAusgabeAus)
            return
        if (liestVor || ansageAktiv || ausstehend) {
            if (ansageSchlange.length < 5)
                ansageSchlange = ansageSchlange.concat([text])
            return
        }
        sprechen(text)
    }
    // Hängt die Sprachausgabe nach „Stopp“ noch im Sprechen fest, neu verbinden
    Timer {
        id: stoppPruefen
        interval: 1500
        onTriggered: if (root.liestVor) root.sprecherNeu()
    }
    function vorlesenStoppen() {
        ausstehend = ""
        vorlesenAusstehend = false
        ansageSchlange = []
        ansageAktiv = false
        if (sprecher && liestVor) {
            sprecher.stop()
            stoppPruefen.restart()
        }
    }
    function vorleseDaten() {
        const k = Plasmoid.configuration
        return { ort: k.locationName, geladen: geladen, fehler: fehler, code: code, tag: tag, temp: anzeigeTemp,
                 gemessen: gemessen, gefuehlt: k.feelsLike ? gefuehlt : null, heuteMax: heuteMax, heuteMin: heuteMin,
                 niederschlag: niederschlag, wind: wind, windRichtung: windRichtung, feuchte: feuchte,
                 regen: k.showDetails && k.rainNowcast ? regen : [], warnungen: warnungen, andere: andereWarnungen,
                 tage: k.speakForecast ? tage : [], fahrenheit: fahrenheit, veraltet: veraltet,
                 stand: geladen ? standText() : "", jetzt: Date.now() }
    }
    function vorlesenJetzt() {
        if (!sprecher || sprachAusgabeAus)
            return
        if (stimmeEinstellen()) {
            vorlesenAusstehend = true
            return
        }
        // Mit Begrüssung: „Hallo, ich bin Ramona. Dein Wetter für heute: Luzern, …“ (ohne Daten nur die Vorstellung)
        const d = vorleseDaten()
        d.gruss = Plasmoid.configuration.speakGreeting && geladen
        const stimmName = (sprecher.voice && sprecher.voice.name) ? sprecher.voice.name : ""
        const gruss = !Plasmoid.configuration.speakGreeting ? ""
                      : (d.gruss ? V.begruessung(stimmName, sprache)
                               : V.vorstellung(stimmName, sprache)) + " "
        sprechen(V.sprechbar(gruss + V.text(d, sprache), sprache))
    }
    // Liest das Wetter vor; ein zweiter Aufruf während des Vorlesens beendet es
    function vorlesen() {
        if (!sprecher || sprachAusgabeAus)
            return
        if (liestVor)
            return vorlesenStoppen()
        stoppPruefen.stop()
        ausstehend = ""
        ansageSchlange = []
        // Nach einem Neustart von speech-dispatcher erst neu verbinden, damit die Begrüssung den richtigen Namen nennt
        if (sprecher.gestoert) {
            vorlesenAusstehend = true
            return sprecherNeu()
        }
        if (!sprecher.bereit) {
            vorlesenAusstehend = true
            return
        }
        vorlesenJetzt()
    }
    // Das Tastenkürzel des Widgets (Einstellungen → Tastenkürzel) liest vor; in der Leiste öffnet es
    // wie gewohnt auch die Karte
    Connections {
        target: Plasmoid
        function onActivated() {
            if (!root.sprachAusgabeAus && Plasmoid.configuration.speakOnShortcut)
                root.vorlesen()
        }
    }

    // ── Desktop-Benachrichtigung bei einer neuen oder stärkeren Warnung ──
    // Gemerkt wird je Ort und Warnart (im gemeinsamen Speicher, damit zwei Widgets für denselben Ort
    // nicht doppelt melden und nach einem Neustart nicht erneut): die gemeldete Stufe und bis wann sie gilt.
    Component {
        id: meldungVorlage
        Notification {
            componentName: "plasma_workspace"
            eventId: "notification"
            iconName: "weather-storm"
            autoDelete: true
        }
    }

    // Meldet die Warnungen eines Orts, die neu oder stärker sind (name: Ortsname in der Meldung)
    // Zuletzt geprüfte Warnungen je Ort: Die Warnlisten werden alle 30 Sekunden neu berechnet; die
    // Datenbank wird nur gefragt, wenn sich an den fälligen Warnungen etwas geändert hat
    property var meldeStand: ({})
    function meldenFuer(name, b, l, liste) {
        const k = Plasmoid.configuration
        const faellig = liste.filter(w => w.stufe >= k.notifyLevel)
        const ort = b.toFixed(2) + "|" + l.toFixed(2)
        const stand = k.notifications ? faellig.map(w => [w.typ, w.stufe, w.von, w.bis, w.quelle].join(",")).join(";") : ""
        if (meldeStand[ort] === stand)
            return
        if (!k.notifications || !faellig.length) {
            meldeStand[ort] = stand
            return
        }
        const jetztMs = Date.now()
        const zuMelden = []   // erst nach erfolgreichem DB-Commit versenden (kein Spam bei SQLITE_FULL)
        const ansagen = []
        try {
            db().transaction(function (tx) {
                tx.executeSql("CREATE TABLE IF NOT EXISTS meldungen (ort TEXT, typ TEXT, stufe INTEGER, bis REAL, PRIMARY KEY (ort, typ))")
                tx.executeSql("DELETE FROM meldungen WHERE bis < ?", [jetztMs])
                for (const w of faellig) {
                    const typ = w.typ || "wind"
                    const r = tx.executeSql("SELECT stufe, bis FROM meldungen WHERE ort = ? AND typ = ?", [ort, typ])
                    const alt = r.rows.length ? r.rows.item(0) : null
                    if (!alt || alt.bis < jetztMs || w.stufe > alt.stufe) {
                        zuMelden.push(w)
                        ansagen.push(V.warnText(w, jetztMs, sprache))
                        tx.executeSql("INSERT OR REPLACE INTO meldungen VALUES (?, ?, ?, ?)", [ort, typ, w.stufe, w.bis])
                    } else if (w.bis > alt.bis) {
                        // Dieselbe Warnung dauert länger: nicht erneut melden, wenn die alte Zeit abläuft
                        tx.executeSql("UPDATE meldungen SET bis = ? WHERE ort = ? AND typ = ?", [w.bis, ort, typ])
                    }
                }
            })
            meldeStand[ort] = stand
        } catch (e) {
            console.warn("Tux-Wetter: Benachrichtigung nicht möglich:", e)
            return
        }
        const sicherName = T.ohneHtml(name)
        for (const w of zuMelden) {
            const n = meldungVorlage.createObject(root, { title: Wa.meldungTitel(w, sprache),
                                                        text: sicherName + ": "
                                                              + Wa.meldungText(w, jetztMs, sprache),
                                                        urgency: w.stufe >= 3 ? Notification.HighUrgency : Notification.NormalUrgency })
            if (n)
                n.sendEvent()
        }
        // Auf Wunsch die neuen Warnungen auch ansagen (mehrere Warnungen nacheinander, ohne laufendes Vorlesen abzubrechen)
        if (ansagen.length && !k.speechDisabled && k.speakWarnings && sprecher)
            warnAnsageEinreihen(V.sprechbar(t("Wetterwarnung für %1", name) + ". " + ansagen.join(". ") + ".", sprache))
    }
    onWarnungenChanged: if (geladen) meldenFuer(Plasmoid.configuration.locationName, breite, laenge, warnungen)
    // Die anderen Orte der Ortsliste, wenn gewünscht
    onAndereWarnungenChanged: {
        if (Plasmoid.configuration.notifyAllPlaces)
            for (const x of andereWarnungen)
                meldenFuer(x.ort.name, x.ort.lat, x.ort.lon, x.liste)
    }
    onOrteChanged: if (bereit) orteWarnungenAbfragen()

    Timer {
        interval: root.intervallMinuten * 60000
        running: true
        repeat: true
        onTriggered: root.aktualisieren()
    }

    // Nach einem Fehler (z.B. Netz beim Start noch nicht da) rasch erneut versuchen:
    // nach 3, 6, 12, 24, 48 und 60 Sekunden; danach übernimmt der reguläre Intervall-Timer
    Timer {
        id: wiederholen
        interval: Math.min(60000, 3000 * Math.pow(2, root.fehlversuche))
        onTriggered: {
            if (root.fehlversuche >= 6)
                return
            root.fehlversuche++
            root.aktualisieren(true)
        }
    }

    Timer {
        interval: 30000
        running: root.geladen
        repeat: true
        onTriggered: {
            const jetztMs = Date.now()
            root.jetzt = jetztMs
            // Nach Suspend/Resume pausiert der Haupt-Timer: überfällige Daten sofort nachladen
            if (root.stand && !isNaN(root.stand.getTime())
                && jetztMs - root.stand.getTime() > root.intervallMinuten * 60000 + 60000
                && !wiederholen.running && !ortGeaendert.running)
                root.aktualisieren()
        }
    }

    Timer {
        id: ortGeaendert
        interval: 300
        onTriggered: root.aktualisieren()
    }

    Timer {
        interval: 40
        repeat: true
        // Ohne Daten ist kein Wettersymbol zu sehen
        running: Plasmoid.configuration.animations && root.geladen
        onTriggered: {
            const jetztMs = Date.now()
            const dt = jetztMs - root._letzterTakt
            root._letzterTakt = jetztMs
            root.animationsZeit += (dt > 0 && dt < 1000) ? dt / 1000 : 0.04
        }
    }

    // Anbieter, Modell oder Ort geändert: nicht weiter Daten oder Fehler der alten Einstellung zeigen
    function einstellungGeaendert() {
        if (!bereit)
            return
        wiederholen.stop()
        if (datenSchluessel !== schluesselJetzt()) {
            geladen = false
            fehler = ""
            fehlversuche = 0
            amtlicheWarnungen = []
            regen = []
            uvZusatz = null
            luft = null
            mond = null
            ortZusatz = null
            messung = null
        }
        ortGeaendert.restart()
    }

    onBreiteChanged: einstellungGeaendert()
    onLaengeChanged: einstellungGeaendert()
    onModellChanged: einstellungGeaendert()
    onAnbieterChanged: einstellungGeaendert()
    onSchluesselChanged: {
        if (!bereit)
            return
        wiederholen.stop()
        fehlversuche = 0
        ortGeaendert.restart()
    }
    // Amtliche Warndienste geändert oder Sprache gewechselt: entprellt neu holen
    Timer {
        id: warnNeuZeit
        interval: 150
        onTriggered: {
            if (!root.bereit || root.zerstoert)
                return
            root.amtlichAbfragen(root.abfrageNr, root.schluesselJetzt())
            root.orteWarnungenAbfragen()
        }
    }
    function warnungenNeu() {
        if (!bereit)
            return
        warnNeuZeit.restart()
    }
    Connections {
        target: Plasmoid.configuration
        function onMeteoSwissWarningsChanged() { root.warnungenNeu() }
        function onGeoSphereWarningsChanged() { root.warnungenNeu() }
        function onDwdWarningsChanged() { root.warnungenNeu() }
        function onShowDetailsChanged() { if (root.bereit) root.zusatzAbfragen(root.abfrageNr, root.schluesselJetzt()) }
        function onAirQualityChanged() { if (root.bereit) root.zusatzAbfragen(root.abfrageNr, root.schluesselJetzt()) }
        function onMeasuredTempChanged() { if (root.bereit) root.zusatzAbfragen(root.abfrageNr, root.schluesselJetzt()) }
        // Standort ein- oder ausgeschaltet bzw. in der Ortsliste gewählt
        function onAutoLocationChanged() { root.standortGeaendert() }
        function onAutoActiveChanged() { root.standortGeaendert() }
        // Sprachausgabe ab- oder wieder angeschaltet
        function onSpeechDisabledChanged() {
            if (!root.bereit)
                return
            if (Plasmoid.configuration.speechDisabled) {
                root.vorlesenStoppen()
                if (root.sprecher) {
                    root.sprecher.destroy()
                    root.sprecher = null
                }
            } else if (!root.sprecher) {
                root.sprecherAnlegen()
            }
        }
        // Andere Stimme gewählt
        function onSpeechVoiceChanged() {
            if (root.bereit) {
                root.stimmeReconnectVersucht = false
                root.stimmeNeu()
            }
        }
        // Eine Einstellung des Benutzers geändert: Sicherung erneuern
        function onValueChanged(name, wert) {
            if (root.bereit && S.SCHLUESSEL.indexOf(name) >= 0)
                sicherungZeit.restart()
        }
    }

    function standortGeaendert() {
        if (!bereit)
            return
        standortNr++
        standortZeit = 0
        if ((standortAn && Plasmoid.configuration.autoActive) || !geladen)
            ortGeaendert.restart()
    }
    Component.onCompleted: {
        if (!Plasmoid.configuration.speechDisabled)
            sprecherAnlegen()
        ausSpeicherLaden()
        aktualisieren()
        bereit = true
        sicherungPruefen()
    }
    Component.onDestruction: {
        zerstoert = true
        abfrageNr++
        warnAbfrageNr++
        orteWarnAbfrageNr++
        standortNr++
        updateAbbrechen()
        const offen = aktiveXhrs.slice()
        aktiveXhrs = []
        for (const e of offen) {
            try { e.fertig() } catch (x) {}
            try { if (e.xhr.readyState !== XMLHttpRequest.DONE) e.xhr.abort() } catch (x) {}
        }
    }

    compactRepresentation: MouseArea {
        readonly property bool vertikal: Plasmoid.formFactor === PlasmaCore.Types.Vertical
        Layout.minimumWidth: vertikal ? Kirigami.Units.iconSizes.small : zeile.implicitWidth
        Layout.preferredWidth: vertikal ? -1 : zeile.implicitWidth
        Layout.minimumHeight: Kirigami.Units.iconSizes.small
        Layout.preferredHeight: vertikal ? zeile.implicitHeight : -1
        onClicked: root.expanded = !root.expanded

        // Für Bildschirmleser (Orca): Ort, Wetterlage, Temperatur und Warnungen
        Accessible.role: Accessible.Button
        Accessible.name: "Tux-Wetter, " + Plasmoid.configuration.locationName
        Accessible.description: root.geladen
            ? V.sprechbar(W.beschreibung(root.code, root.tag, root.sprache) + ", "
                          + root.t(root.fahrenheit ? "%1 Grad Fahrenheit" : "%1 Grad", root.grad(root.anzeigeTemp))
                          + root.warnungen.map(w => ". " + V.warnText(w, root.jetzt, root.sprache)).join(""), root.sprache)
            : (root.fehler || root.t("Lade Wetterdaten …"))
        Accessible.onPressAction: root.expanded = !root.expanded

        GridLayout {
            id: zeile
            anchors.fill: parent
            columns: parent.vertikal ? 1 : 2
            rowSpacing: 2
            columnSpacing: Kirigami.Units.smallSpacing

            WetterSymbol {
                id: leistenSymbol
                Layout.fillHeight: !zeile.parent.vertikal
                Layout.fillWidth: zeile.parent.vertikal
                Layout.preferredWidth: zeile.parent.vertikal ? -1 : height
                Layout.preferredHeight: zeile.parent.vertikal ? width : -1
                code: root.code
                tag: root.tag
                zeit: root.animationsZeit

                // Neue Version auf GitHub: grüner Kreis mit Pfeil nach oben unten links am Symbol
                // (unten rechts sitzt das Warndreieck); ein Klick öffnet die Karte mit dem Hinweis
                Canvas {
                    id: leistenUpdate
                    visible: root.neueVersion !== null
                    anchors.left: parent.left
                    anchors.bottom: parent.bottom
                    width: parent.width * 0.46
                    height: width
                    onVisibleChanged: requestPaint()
                    onWidthChanged: requestPaint()
                    onPaint: {
                        const c = getContext("2d"), b = width
                        c.reset()
                        c.lineWidth = Math.max(1, b * 0.08)
                        c.strokeStyle = "#1A1A1A"
                        c.fillStyle = "#2EA05A"
                        c.beginPath(); c.arc(b / 2, b / 2, b * 0.44, 0, 2 * Math.PI); c.fill(); c.stroke()
                        c.strokeStyle = "#FFFFFF"
                        c.lineWidth = Math.max(1.2, b * 0.12)
                        c.lineCap = "round"
                        c.lineJoin = "round"
                        c.beginPath(); c.moveTo(b / 2, b * 0.74); c.lineTo(b / 2, b * 0.28); c.stroke()
                        c.beginPath(); c.moveTo(b * 0.31, b * 0.46); c.lineTo(b / 2, b * 0.27); c.lineTo(b * 0.69, b * 0.46); c.stroke()
                    }
                }
                // Wetterwarnung: kleines Warndreieck in der Farbe der stärksten Warnung unten rechts am Symbol
                Canvas {
                    id: leistenWarnung
                    visible: root.warnung !== null
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    width: parent.width * 0.5
                    height: width
                    readonly property int stufe: root.warnung ? root.warnung.stufe : 0
                    onStufeChanged: requestPaint()
                    onWidthChanged: requestPaint()
                    onPaint: {
                        const c = getContext("2d"), b = width
                        c.reset()
                        if (!stufe)
                            return
                        c.lineJoin = "round"
                        c.lineWidth = Math.max(1, b * 0.08)
                        c.strokeStyle = "#1A1A1A"
                        c.fillStyle = Wa.FARBEN[stufe]
                        c.beginPath(); c.moveTo(b / 2, b * 0.08); c.lineTo(b * 0.95, b * 0.9); c.lineTo(b * 0.05, b * 0.9); c.closePath()
                        c.fill(); c.stroke()
                        c.fillStyle = Wa.SCHRIFT[stufe]
                        c.fillRect(b * 0.45, b * 0.36, b * 0.1, b * 0.3)
                        c.fillRect(b * 0.45, b * 0.72, b * 0.1, b * 0.1)
                    }
                }
            }
            Text {
                // Steht schon in der Beschreibung für Bildschirmleser (siehe oben)
                Accessible.ignored: true
                Layout.alignment: Qt.AlignCenter
                text: root.geladen ? root.grad(root.anzeigeTemp) + "°" : "–"
                color: Kirigami.Theme.textColor
                font.pixelSize: zeile.parent.vertikal
                    ? Math.max(10, Math.min(16, Math.round(zeile.width * 0.34)))
                    : Math.max(12, Math.round(zeile.height * 0.5))
            }
        }
    }

    fullRepresentation: Item {
        id: flaeche
        readonly property bool aufArbeitsflaeche: Plasmoid.formFactor === PlasmaCore.Types.Planar
                                                  || Plasmoid.formFactor === PlasmaCore.Types.MediaCenter
        // Plasma merkt sich Ort und Grösse auf der Arbeitsfläche je Bildschirmauflösung. Meldet der
        // Bildschirm beim Anmelden kurz eine andere Auflösung (Wayland mit Skalierung, Dock, zweiter
        // Monitor), stellt Plasma das Widget neu auf – in der Grösse, die es hier meldet. Darum
        // meldet es auf der Arbeitsfläche die zuletzt eingestellte Grösse (in der Leiste immer 560×436).
        Layout.preferredWidth: aufArbeitsflaeche && Plasmoid.configuration.lastWidth >= 240 ? Plasmoid.configuration.lastWidth : 560
        Layout.preferredHeight: aufArbeitsflaeche && Plasmoid.configuration.lastHeight >= 187 ? Plasmoid.configuration.lastHeight : 436
        Layout.minimumWidth: 240
        Layout.minimumHeight: 187
        // Erst merken, wenn Plasma nach dem Start fertig aufgestellt hat
        property bool bereit: false
        Timer {
            running: true
            interval: 15000
            // Auch ohne Ziehen einmal merken (z. B. Grösse aus einer älteren Version)
            onTriggered: {
                flaeche.bereit = true
                groesseMerken.restart()
            }
        }
        onWidthChanged: if (bereit) groesseMerken.restart()
        onHeightChanged: if (bereit) groesseMerken.restart()
        Timer {
            id: groesseMerken
            interval: 2000
            onTriggered: {
                const b = Math.round(flaeche.width), h = Math.round(flaeche.height)
                if (!flaeche.aufArbeitsflaeche || b < 240 || h < 187)
                    return
                if (Plasmoid.configuration.lastWidth !== b)
                    Plasmoid.configuration.lastWidth = b
                if (Plasmoid.configuration.lastHeight !== h)
                    Plasmoid.configuration.lastHeight = h
            }
        }

        // Die Karte behält immer das Seitenverhältnis der 700×545-Vorlage und sitzt mittig in der
        // Fläche, die beim Ziehen am Rand entsteht (Plasma kann das Ziehen selbst nicht einrasten)
        Karte {
            anchors.centerIn: parent
            width: Math.min(parent.width, parent.height * 700 / 545)
            height: width * 545 / 700
            wetter: root
        }
    }
}
