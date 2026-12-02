.pragma library

.import "sprache.js" as T
.import "wetter.js" as W
.import "warnung.js" as Wa
.import "zusatz.js" as Z

// SPDX-FileCopyrightText: 2026 R.Bruns
// SPDX-License-Identifier: GPL-3.0-or-later

// Vorlesen: Text für die Sprachausgabe (main.qml, Qt TextToSpeech) und für Bildschirmleser.
// text(d, sp) stellt die Wetterlage in ganzen Sätzen zusammen; sprechbar(s, sp) schreibt Zeichen wie
// °, %, km/h, „14:00–20:00“ oder „27.10.“ so aus, dass die Sprachausgabe sie richtig vorliest.
//
// d: { ort, geladen, fehler, code, tag, temp, gemessen, gefuehlt, heuteMax, heuteMin, niederschlag,
//      wind, windRichtung, feuchte, regen, warnungen, andere, tage, fahrenheit, veraltet, stand, jetzt }
//    gruss: true = nach begruessung(); der Text beginnt dann mit „Luzern, …“ statt „Wetter in Luzern: …“
//    Temperaturen in °C, Wind in km/h; gefuehlt, windRichtung null = unbekannt; regen, tage, andere
//    leer = nicht vorlesen

function grad(celsius, fahrenheit) {
    return Math.round(fahrenheit ? celsius * 9 / 5 + 32 : celsius)
}

// „Montag“ (aus dem Datum des Tages, sonst der kurze Name des Anbieters)
function tagName(tag, sp) {
    return tag.datum ? W.langerTag(tag.datum, sp).split(",")[0] : String(tag.name || "")
}

// „Montag: Regen, 4 bis 8 Grad, Regenwahrscheinlichkeit 60 %, 3 mm“
function tagText(tag, fahrenheit, sp) {
    const teile = [W.beschreibung(tag.code, true, sp),
                   T.t(sp, "%1 bis %2 Grad", grad(tag.min, fahrenheit), grad(tag.max, fahrenheit))]
    if (tag.regen !== null && tag.regen !== undefined)
        teile.push(T.t(sp, "Regenwahrscheinlichkeit %1 %", tag.regen))
    if (tag.schnee !== null && tag.schnee !== undefined && tag.schnee >= 0.5)
        teile.push(T.t(sp, "Neuschnee %1 cm", Math.round(tag.schnee)))
    else if (tag.menge !== null && tag.menge !== undefined && tag.menge >= 0.5)
        teile.push(T.t(sp, "Niederschlag %1 mm", Math.round(tag.menge)))
    return tagName(tag, sp) + ": " + teile.join(", ")
}

// Eine Warnung als Satz: „Unwetterwarnung (rot): Orkanböen bis 120 km/h, bis 18:00, DWD“
function warnText(w, jetztMs, sp) {
    return Wa.meldungTitel(w, sp) + Wa.bisKmh(w, sp) + ", " + Wa.zeitraum(w, jetztMs, sp)
           + ", " + (w.amtlich ? Wa.quelleText(w, sp) : T.t(sp, "Vorhersage"))
}

function text(d, sp) {
    if (!d.geladen)
        return d.fehler || T.t(sp, "Noch keine Wetterdaten.")
    const f = d.fahrenheit, saetze = []
    saetze.push((d.gruss ? d.ort + ", " : T.t(sp, "Wetter in %1", d.ort) + ": ") + W.beschreibung(d.code, d.tag, sp) + ", "
                + T.t(sp, f ? "%1 Grad Fahrenheit" : "%1 Grad", grad(d.temp, f))
                + (d.gemessen ? " (" + T.t(sp, "gemessen") + ")" : "")
                + (d.gefuehlt !== null && d.gefuehlt !== undefined ? ", " + T.t(sp, "gefühlt %1 Grad", grad(d.gefuehlt, f)) : ""))
    saetze.push(T.t(sp, "Heute höchstens %1, tiefstens %2 Grad", grad(d.heuteMax, f), grad(d.heuteMin, f)))
    if (d.niederschlag >= 0)
        saetze.push(T.t(sp, "Regenwahrscheinlichkeit heute %1 %", d.niederschlag))
    saetze.push(T.t(sp, "Wind %1 km/h", Math.round(d.wind))
                + (d.windRichtung !== null && d.windRichtung !== undefined
                   ? " " + T.t(sp, "aus %1", W.himmelsrichtung(d.windRichtung, sp, true)) : "")
                + ", " + T.t(sp, "Luftfeuchtigkeit %1 %", d.feuchte))
    const regen = Z.regenText(d.regen, d.jetzt, sp)
    if (regen)
        saetze.push(regen)

    const warnungen = d.warnungen || []
    if (warnungen.length)
        for (const w of warnungen)
            saetze.push(warnText(w, d.jetzt, sp))
    else
        saetze.push(T.t(sp, "Keine Warnungen"))
    for (const x of d.andere || [])
        if (x && x.liste && x.liste.length)
            saetze.push(T.t(sp, "Für %1", x.ort.name) + ": " + warnText(x.liste[0], d.jetzt, sp))

    const tage = (d.tage || []).slice(0, 3)
    if (tage.length) {
        saetze.push(T.t(sp, "Die nächsten Tage"))
        for (const tag of tage)
            saetze.push(tagText(tag, f, sp))
    }
    if (d.veraltet)
        saetze.push(T.t(sp, "Achtung: keine aktuellen Daten, Stand %1", d.stand))
    return saetze.join(". ") + "."
}

// ── Stimme ──
// Qt liefert die Stimmen je Land (locale). Ein Land ohne Stimme (z. B. de_CH) darf nicht eingestellt
// werden: Qt meldet dann „Locale not available“ und die Sprachausgabe bleibt im Fehlerzustand. Darum
// nur die Länder der Sprache sp ausprobieren, für die es Stimmen gibt (das Land des Systems und die
// üblichen zuerst). systemOrt: Name der Systemsprache, z. B. "de_CH". Nur aufrufen, wenn tts nicht spricht.
function stimmen(tts, sp, systemOrt) {
    const alleOrte = tts.availableLocales().map(l => String(l.name))
    const verfuegbar = alleOrte.filter(n => n.substring(0, 2) === sp)
    const bevorzugt = [String(systemOrt)].concat(sp === "en" ? ["en_GB", "en_US"] : ["de_DE", "de_AT", "de_CH"])
    const orte = bevorzugt.filter((o, i) => verfuegbar.indexOf(o) >= 0 && bevorzugt.indexOf(o) === i)
                 .concat(verfuegbar.filter(o => bevorzugt.indexOf(o) < 0))
    const vorherLocale = tts.locale
    const liste = [], namen = {}
    for (const o of orte) {
        tts.locale = Qt.locale(o)
        for (const v of tts.availableVoices())
            if (v && v.locale && String(v.locale.name).substring(0, 2) === sp && !namen[v.name]) {
                namen[v.name] = true
                liste.push(v)
            }
    }
    if (orte.length && vorherLocale && alleOrte.indexOf(String(vorherLocale.name)) >= 0)
        tts.locale = vorherLocale
    return liste
}

// Natürliche Stimme von Piper? Ihre Namen haben die Form „de_DE-thorsten-high“
function natuerlich(name) {
    return /^[a-z]{2,3}_[A-Z]{2}-./.test(String(name))
}

// Über die Einstellungen direkt installierbare Piper-Stimmen (siehe contents/code/stimmen.sh;
// alle mit geprüfter SHA-256-Prüfsumme und gemeinfreier Lizenz CC0 / Public Domain)
const KATALOG = [
    { id: "de_DE-thorsten-high", name: "Thorsten", sp: "de", art: "Deutsch, männlich", mb: 114, lizenz: "CC0" },
    { id: "de_DE-kerstin-low", name: "Kerstin", sp: "de", art: "Deutsch, weiblich", mb: 63, lizenz: "CC0" },
    { id: "en_GB-cori-medium", name: "Cori", sp: "en", art: "Englisch (GB), weiblich", mb: 64, lizenz: "Public Domain" },
    { id: "en_US-joe-medium", name: "Joe", sp: "en", art: "Englisch (US), männlich", mb: 63, lizenz: "CC0" }
]

// Anzeigename einer Stimme: „de_DE-thorsten-high“ → „Thorsten“; andere Namen bleiben
function stimmenName(name) {
    if (!natuerlich(name))
        return String(name)
    return String(name).split("-")[1].split("_").map(w => w.charAt(0).toUpperCase() + w.substring(1)).join(" ")
}

// Vorstellung der Stimme: „Hallo, ich bin Ramona.“ (nur natürliche Stimmen haben einen Namen)
function vorstellung(stimme, sp) {
    return natuerlich(stimme) ? T.t(sp, "Hallo, ich bin %1.", stimmenName(stimme)) : T.t(sp, "Hallo.")
}

// Begrüssung vor dem Wetter: „Hallo, ich bin Thorsten. Dein Wetter für heute:“ (danach text() mit gruss)
function begruessung(stimme, sp) {
    return vorstellung(stimme, sp) + " " + T.t(sp, "Dein Wetter für heute:")
}

// Stellt die Stimme ein: wunsch = Name einer Stimme oder "" (automatisch). Gibt es natürliche Stimmen,
// kommen nur sie in Frage (wie in der Auswahl der Einstellungen); sonst alle Stimmen der Sprache.
// Ohne passenden Wunsch die erste. Gibt die Stimmen der Sprache zurück.
function stimmeSetzen(tts, sp, systemOrt, wunsch) {
    const vorherLocale = tts.locale
    const liste = stimmen(tts, sp, systemOrt)
    const natuerliche = liste.filter(x => natuerlich(x.name))
    const wahl = natuerliche.length ? natuerliche : liste
    const v = wahl.find(x => x.name === wunsch) || wahl[0]
    if (v) {
        if (v.locale)
            tts.locale = v.locale
        tts.voice = v
    } else if (vorherLocale) {
        tts.locale = vorherLocale
    }
    return liste
}

const MONATE = ["Januar", "Februar", "März", "April", "Mai", "Juni", "Juli", "August", "September",
                "Oktober", "November", "Dezember"]

// Zeichen ausschreiben, die die Sprachausgabe falsch oder gar nicht liest
function sprechbar(s, sp) {
    const en = sp === "en"
    s = String(s)
        // Zeitspannen „14:00–20:00“, „heute 22:00–morgen 06:00“ und Zahlenbereiche „4–8“
        .replace(/(\d)\s*[–—]\s*(\d|morgen\b|tomorrow\b|heute\b|today\b)/gi, (m, a, b) => a + (en ? " to " : " bis ") + b)
        .replace(/\s*[–—]\s*/g, ", ")
        .replace(/km\/h/g, en ? "kilometres per hour" : "Kilometer pro Stunde")
        .replace(/(\d)\s*°\s*C\b/g, en ? "$1 degrees Celsius" : "$1 Grad Celsius")
        .replace(/(\d)\s*°\s*F\b/g, en ? "$1 degrees Fahrenheit" : "$1 Grad Fahrenheit")
        .replace(/(\d)\s*°/g, en ? "$1 degrees" : "$1 Grad")
        .replace(/(\d)\s*%/g, en ? "$1 percent" : "$1 Prozent")
        .replace(/(\d)\s*mm\b/g, en ? "$1 millimetres" : "$1 Millimeter")
        .replace(/(\d)\s*cm\b/g, en ? "$1 centimetres" : "$1 Zentimeter")
        .replace(/\s*·\s*/g, ", ")
        .replace(/\s*[\r\n]+\s*/g, ". ")
    if (!en) {
        // „27.10.“ → „27. Oktober“, „27.10.2026“ → „27. Oktober 2026“, „14:00“ → „14 Uhr“
        s = s.replace(/\b(\d{1,2})\.(\d{1,2})\.(\d{4})?(?!\d)/g, (m, t, mo, j) => {
                 if (+t < 1 || +t > 31 || +mo < 1 || +mo > 12)
                     return m
                 return +t + ". " + MONATE[mo - 1] + (j ? " " + j : "")
             })
             .replace(/(^|[^:\d])(\d{1,2}):(\d{2})(?![:\d])/g, (m, pre, h, mi) =>
                 +h <= 24 && +mi <= 59 ? pre + (+h + " Uhr" + (+mi ? " " + +mi : "")) : m)
    }
    // Zeichen, mit denen eine Shell etwas anfangen könnte, nie an die Sprachausgabe geben (Texte von
    // Wetterdiensten und Ortsnamen kommen von aussen; speech-dispatcher reicht sie an einen Shell-Befehl weiter).
    // Apostrophe werden durch das typografische ’ ersetzt (klingt gleich, für die Shell harmlos); Klammern/Semikolon als Pause.
    s = s.replace(/'/g, "’")
         .replace(/[;()]/g, ", ")
         .replace(/[$`\\"|<>&{}\[\]*?~#!]/g, " ")
    // Doppelte Satzzeichen und überflüssige Leerzeichen aus zusammengesetzten Texten
    return s.replace(/\s+,/g, ",").replace(/,\s*,+/g, ",").replace(/\.(\s*\.)+/g, ".").replace(/,\s*\./g, ".").replace(/,\s*:/g, ":").replace(/\s{2,}/g, " ").trim()
}
