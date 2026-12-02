#!/usr/bin/env node
// SPDX-FileCopyrightText: 2026 R.Bruns
// SPDX-License-Identifier: GPL-3.0-or-later
//
// JS-Unit-Tests für alle 11 JavaScript-Module von Tux-Wetter.
// Wird von testparcours.py automatisch gestartet (sofern node verfügbar ist),
// oder direkt per: node Entwicklung/werkzeuge/js_tests.cjs

"use strict";

const fs = require("fs");
const vm = require("vm");
const path = require("path");
const assert = require("assert");

const UI_DIR = path.resolve(__dirname, "..", "package", "contents", "ui");

function ladeQmlJs(datei, deps = {}) {
    let src = fs.readFileSync(path.join(UI_DIR, datei), "utf8");
    src = src.replace(/^\.pragma\s+library\s*$/gm, "");
    src = src.replace(/^\.import\s+.*$/gm, "");
    const sandbox = {
        console, Math, Date, JSON, Number, String, Array, Object, Boolean, RegExp, Error,
        isNaN, isFinite, parseInt, parseFloat, encodeURIComponent, decodeURIComponent,
        ...deps
    };
    const ctx = vm.createContext(sandbox);
    vm.runInContext(src, ctx, { filename: datei });
    return ctx;
}

const ergebnisse = [];
function test(name, fn) {
    try {
        fn();
        ergebnisse.push({ ok: true, name });
    } catch (e) {
        ergebnisse.push({ ok: false, name, fehler: e && e.message ? e.message : String(e) });
    }
}

const T = ladeQmlJs("sprache.js");
const W = ladeQmlJs("wetter.js", { T, Qt: { rgba: (r, g, b, a) => [r, g, b, a] } });
const Z = ladeQmlJs("zusatz.js", { T });
const Wa = ladeQmlJs("warnung.js", { T, W });
const M = ladeQmlJs("messung.js");
const V = ladeQmlJs("vorlesen.js", { T, W, Z, Wa });
const S = ladeQmlJs("sicherung.js");
const O = ladeQmlJs("orte.js");
const U = ladeQmlJs("update.js");
const F = ladeQmlJs("farben.js");
const A = ladeQmlJs("anbieter.js", { W, T });

// ── sprache.js ──
test("sprache.t: keine Platzhalter-Re-Substitution bei %20 im ersten Argument", () => {
    assert.strictEqual(T.t("de", "Pfad: %1, Wert: %2", "/tmp/a%20b", "OK"), "Pfad: /tmp/a%20b, Wert: OK");
});

// ── wetter.js ──
test("wetter.symbol: null und negative Codes liefern Fallback 'cloudy'", () => {
    assert.strictEqual(W.symbol(null, true), "cloudy");
    assert.strictEqual(W.symbol(-1, true), "cloudy");
    assert.strictEqual(W.symbol(0, true), "clear-day");
    assert.strictEqual(W.symbol(1, true), "partly-day");
    assert.strictEqual(W.symbol(2, false), "partly-night");
});
test("wetter: ungültiges Datum / NaN-Windrichtung liefern leeren String", () => {
    assert.strictEqual(W.kurzerTag("ungueltig", "de"), "");
    assert.strictEqual(W.langerTag("", "de"), "");
    assert.strictEqual(W.himmelsrichtung(NaN, "de", false), "");
});

// ── messung.js ──
test("messung.hoeheOk: null/undefined Stationshöhe wird nicht als 0 m gewertet", () => {
    assert.strictEqual(M.hoeheOk(null, 800), true);
    assert.strictEqual(M.hoeheOk(undefined, 800), true);
    assert.strictEqual(M.hoeheOk(100, 800), false);
    assert.strictEqual(M.hoeheOk(600, 800), true);
});
test("messung.ausBrightSky: nutzt fallback_source_ids.temperature und verwirft leere sources", () => {
    const jetzt = Date.now();
    const resFallback = M.ausBrightSky({
        weather: { temperature: 5, timestamp: new Date(jetzt).toISOString(), source_id: 1, fallback_source_ids: { temperature: 2 } },
        sources: [
            { id: 1, station_name: "TAL", height: 450, distance: 1000 },
            { id: 2, station_name: "GIPFEL", height: 1800, distance: 5000 }
        ]
    }, 450, jetzt);
    assert.strictEqual(resFallback, null);

    const resLeer = M.ausBrightSky({
        weather: { temperature: 12, timestamp: new Date(jetzt).toISOString(), source_id: 1 },
        sources: []
    }, 450, jetzt);
    assert.strictEqual(resLeer, null);
});
test("messung.ausMeteoSchweiz: verwirft leeren Wert '' und NaN-Koordinaten", () => {
    const jetzt = Date.now();
    const res = M.ausMeteoSchweiz({
        features: [
            { id: "BAD1", geometry: { coordinates: [NaN, NaN] }, properties: { value: 5, altitude: 450, reference_ts: new Date(jetzt).toISOString(), station_name: "Kaputt" } },
            { id: "BAD2", geometry: { coordinates: [2666000, 1211000] }, properties: { value: "", altitude: 450, reference_ts: new Date(jetzt).toISOString(), station_name: "Leer" } },
            { id: "LUZ", geometry: { coordinates: [2666000, 1211000] }, properties: { value: 9.5, altitude: 450, reference_ts: new Date(jetzt).toISOString(), station_name: "Luzern" } }
        ]
    }, 47.05, 8.30, 450, jetzt);
    assert.ok(res);
    assert.strictEqual(res.station, "Luzern");
    assert.strictEqual(res.temp, 9.5);
});

// ── warnung.js ──
test("warnung.ausMeteoAlarm: Einzelobjekt für info/parameter & kein False-Positive bei 'teilweise'", () => {
    const jetzt = Date.now();
    const res = Wa.ausMeteoAlarm({
        warnings: [{
            alert: {
                status: "Actual", msgType: "Alert", identifier: "id-1",
                info: {
                    language: "de-CH", event: "Teilweise starker Schneefall", severity: "Moderate",
                    onset: new Date(jetzt - 1000).toISOString(), expires: new Date(jetzt + 3600000).toISOString(),
                    parameter: [
                        { valueName: "awareness_type", value: "2; snow-ice" },
                        { valueName: "awareness_level", value: "2; yellow" }
                    ],
                    area: { polygon: ["46.0,7.0 48.0,7.0 48.0,9.5 46.0,9.5 46.0,7.0"] }
                }
            }
        }]
    }, jetzt, 47.05, 8.30, "de");
    assert.strictEqual(res.length, 1);
    assert.strictEqual(res[0].typ, "schnee");
});
test("warnung.ausGeoSphere: ignoriert null/Stufe 0 und extrahiert km/h nicht bei Schnee", () => {
    const jetzt = Date.now();
    const s = Math.floor(jetzt / 1000);
    const res = Wa.ausGeoSphere({
        properties: {
            warnings: [
                null,
                { properties: { warntypid: 3, warnstufeid: 0, text: "Keine Warnung", rawinfo: { start: s - 60, end: s + 3600 } } },
                { properties: { warntypid: 3, warnstufeid: 2, text: "Schneeverwehungen bei 70 km/h", rawinfo: { start: s - 60, end: s + 3600 } } },
                { properties: { warntypid: 1, warnstufeid: 2, text: "Sturmböen bis 85 km/h", rawinfo: { start: s - 60, end: s + 3600 } } }
            ]
        }
    }, jetzt);
    assert.strictEqual(res.length, 2);
    assert.strictEqual(res[0].kmh, 0);
    assert.strictEqual(res[1].kmh, 85);
});

// ── vorlesen.js ──
test("vorlesen.sprechbar: Datum mit Jahr, Tageswechsel-Spanne, Nicht-Daten und Ellipsen", () => {
    const out = V.sprechbar("Gültig bis 27.10.2026 18:00. 27.10.26 und 1.2.3. heute 22:00–morgen 06:00. Wert 0.5. Zeile \nText. Achtung... 99:99", "de");
    assert.ok(out.includes("27. Oktober 2026 18 Uhr"), out);
    assert.ok(out.includes("27.10.26"), out);
    assert.ok(out.includes("1.2.3"), out);
    assert.ok(out.includes("heute 22 Uhr bis morgen 6 Uhr"), out);
    assert.ok(out.includes("0.5."), out);
    assert.ok(!out.includes(" . "), out);
    assert.ok(!out.includes(".."), out);
    assert.ok(out.includes("99:99"), out);
});
test("vorlesen.stimmen: stellt tts.locale wieder her und überspringt Stimmen ohne locale", () => {
    const origLocale = { name: "de_CH" };
    const tts = {
        locale: origLocale,
        availableLocales: () => [{ name: "de_DE" }],
        availableVoices: () => [{ name: "kaputt", locale: null }, { name: "de_DE-thorsten-high", locale: { name: "de_DE" } }]
    };
    const liste = V.stimmen(tts, "de", "de_CH");
    assert.strictEqual(liste.length, 1);
    assert.strictEqual(tts.locale, origLocale);
});

// ── sicherung.js ──
test("sicherung.pruefen: verwirft halbes Koordinatenpaar + locationName und name:null in places", () => {
    const res = S.pruefen(JSON.stringify({
        format: "tux-wetter-einstellungen", version: 1,
        einstellungen: {
            latitude: 47.05, locationName: "Luzern", temperatureUnit: "F",
            places: JSON.stringify([{ name: null, lat: 47, lon: 8 }, { name: "Bern", lat: 46.9, lon: 7.4 }])
        }
    }));
    assert.strictEqual(res.einstellungen.latitude, undefined);
    assert.strictEqual(res.einstellungen.locationName, undefined);
    assert.strictEqual(JSON.parse(res.einstellungen.places).length, 1);
    const bereinigt = S.ohneGeheim(JSON.stringify({ format: "tux-wetter-einstellungen", einstellungen: { owmApiKey: "secret", weatherApiKey: "secret2", locationName: "Bern" } }));
    assert.ok(bereinigt && !bereinigt.includes("secret") && bereinigt.includes("Bern"));
});

// ── orte.js ──
test("orte.ausGeoJs: verwirft null, leere Strings und ungültige Koordinatenbereiche", () => {
    assert.strictEqual(O.ausGeoJs(null, "X"), null);
    assert.strictEqual(O.ausGeoJs({ latitude: "", longitude: "8.3" }, "X"), null);
    assert.strictEqual(O.ausGeoJs({ latitude: null, longitude: "8.3" }, "X"), null);
    assert.strictEqual(O.ausGeoJs({ latitude: "95", longitude: "8.3" }, "X"), null);
    assert.strictEqual(O.ausGeoJs({ latitude: "47.05", longitude: "8.3", city: "Luzern" }, "X").name, "Luzern");
});

// ── zusatz.js ──
test("zusatz: kurze Regendaten melden nicht 'über 2 Std.'; luftText/uvText bei NaN leer", () => {
    const jetzt = Date.now();
    const kurz = [{ zeit: jetzt, mm: 1.0 }, { zeit: jetzt + 15 * 60000, mm: 1.0 }];
    assert.ok(!Z.regenText(kurz, jetzt, "de").includes("über 2 Std."));
    assert.ok(!Z.regenKurz(kurz, jetzt, "de").includes("über 2 Std."));
    assert.strictEqual(Z.luftText(NaN, "de"), "");
    assert.strictEqual(Z.uvText(undefined, "de"), "");
    assert.ok(!Z.mondAdresse(47, 8, "2026-12-02", undefined).includes("NaN"));
});

// ── update.js ──
test("update: leere eigene Version meldet kein Update, Tags mit Präfix & HTTP 429 erkannt", () => {
    assert.strictEqual(U.versionNeuer("v1.0", ""), false);
    assert.deepStrictEqual(Array.from(U.versionZahlen("kde6-v1.8")), [1, 8]);
    assert.strictEqual(U.auswerten(429, "", "1.8").fehlerCode, "limit");
});

// ── farben.js ──
test("farben.verlauf & verlaufHell: behält Alpha-Kanal bei #AARRGGBB", () => {
    const v = F.verlauf("eigen", "#802B2763", "#805A3AD4");
    assert.strictEqual(v[1].slice(0, 3), "#80");
    const vh = F.verlaufHell("eigen", "#802B2763", "#805A3AD4");
    assert.strictEqual(vh[0].slice(0, 3), "#80");
});

// ── anbieter.js ──
test("anbieter.ausMetNorway: filtert vergangene Cache-Stunden heraus", () => {
    const stunde = Math.floor(Date.now() / 3600000) * 3600000;
    const alt = new Date(stunde - 3 * 3600000).toISOString();
    const jetzt = new Date(stunde).toISOString();
    const naechste = new Date(stunde + 3600000).toISOString();
    const res = A.ausMetNorway({
        properties: {
            timeseries: [
                { time: alt, data: { instant: { details: { air_temperature: -99, wind_speed: 1, relative_humidity: 50 } }, next_1_hours: { summary: { symbol_code: "clearsky_day" }, details: { precipitation_amount: 0 } } } },
                { time: jetzt, data: { instant: { details: { air_temperature: 12, wind_speed: 2, relative_humidity: 60 } }, next_1_hours: { summary: { symbol_code: "clearsky_day" }, details: { precipitation_amount: 0 } } } },
                { time: naechste, data: { instant: { details: { air_temperature: 13, wind_speed: 2, relative_humidity: 60 } }, next_1_hours: { summary: { symbol_code: "clearsky_day" }, details: { precipitation_amount: 0 } } } }
            ]
        }
    }, null);
    assert.strictEqual(res.temperatur, 12);
});
test("anbieter.ausWeatherApi: crasht nicht bei fehlendem hour und wind hat Fallback 0", () => {
    const res = A.ausWeatherApi({
        location: { localtime_epoch: Math.floor(Date.now() / 1000) },
        current: { temp_c: 10, condition: { code: 1000 }, is_day: 1, humidity: 50 },
        forecast: {
            forecastday: [{
                date: "2026-12-02",
                day: { maxtemp_c: 12, mintemp_c: 4, daily_chance_of_rain: 0, daily_chance_of_snow: 0, condition: { code: 1000 } },
                astro: { sunrise: "No sunrise", sunset: "04:00 PM" }
            }]
        }
    });
    assert.strictEqual(res.wind, 0);
    assert.strictEqual(res.sonnenAuf, "");
    assert.strictEqual(res.sonnenUnter, "");
});

const fehler = ergebnisse.filter(r => !r.ok);
for (const r of ergebnisse) {
    console.log((r.ok ? "OK   " : "FAIL ") + r.name + (r.fehler ? " — " + r.fehler : ""));
}
console.log(`\nJS-Tests: ${ergebnisse.length - fehler.length}/${ergebnisse.length} bestanden`);
process.exit(fehler.length ? 1 : 0);
