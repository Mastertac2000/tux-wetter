.pragma library

// SPDX-FileCopyrightText: 2026 R.Bruns
// SPDX-License-Identifier: GPL-3.0-or-later

// Manuelle Update-Prüfung gegen GitHub Releases (keine automatische Hintergrund-Abfrage,
// kein automatischer Download). Gemeinsam genutzt von main.qml (Start-Fenster) und ConfigGeneral.qml.

const ADRESSE = "https://api.github.com/repos/Mastertac2000/tux-wetter/releases/latest"
const RELEASES_SEITE = "https://github.com/Mastertac2000/tux-wetter/releases"

// "V1.9 (KDE-Version)" → [1, 9]; bevorzugt Versionsangabe mit v/V-Präfix oder Punkt
function versionZahlen(v) {
    const s = String(v || "")
    const m = s.match(/(?:^|[^a-zA-Z0-9])v(\d+(?:\.\d+)*)/i) || s.match(/(\d+(?:\.\d+)+)/) || s.match(/(\d+)/)
    return m ? m[1].split(".").map(Number) : []
}

// Ist Version a neuer als b?
function versionNeuer(a, b) {
    const x = versionZahlen(a), y = versionZahlen(b)
    if (!x.length || !y.length)
        return false
    for (let i = 0; i < Math.max(x.length, y.length); i++) {
        const d = (x[i] || 0) - (y[i] || 0)
        if (d !== 0)
            return d > 0
    }
    return false
}

function ohneHtml(s) {
    return String(s === undefined || s === null ? "" : s).replace(/</g, "‹").replace(/>/g, "›")
}

function sicherUrl(rawUrl) {
    const u = String(rawUrl || "")
    return u.indexOf("https://github.com/Mastertac2000/tux-wetter/") === 0 ? u : RELEASES_SEITE
}

// Wertet die HTTP-Antwort von GitHub aus.
// Rückgabe: { zustand: "neu"|"aktuell"|"fehler", release: { version, url, name, text }|null, fehlerCode: string, status: number }
function auswerten(status, responseText, eigeneVersion) {
    if (status === 0)
        return { zustand: "fehler", release: null, fehlerCode: "netz", status: 0 }
    if (status === 403 || status === 429)
        return { zustand: "fehler", release: null, fehlerCode: "limit", status: status }
    if (status === 404)
        return { zustand: "aktuell", release: null, fehlerCode: "", status: 404 }
    if (status !== 200)
        return { zustand: "fehler", release: null, fehlerCode: "http", status: status }

    let j
    try {
        j = JSON.parse(responseText)
    } catch (e) {
        return { zustand: "fehler", release: null, fehlerCode: "format", status: status }
    }
    if (!j || !j.tag_name || j.draft || j.prerelease)
        return { zustand: "aktuell", release: null, fehlerCode: "", status: status }

    const release = {
        version: ohneHtml(String(j.tag_name)),
        url: sicherUrl(j.html_url),
        name: ohneHtml(String(j.name || j.tag_name)),
        text: ohneHtml(String(j.body || "").replace(/\r/g, "").substring(0, 1500))
    }
    if (versionNeuer(release.version, eigeneVersion))
        return { zustand: "neu", release: release, fehlerCode: "", status: status }
    return { zustand: "aktuell", release: release, fehlerCode: "", status: status }
}
