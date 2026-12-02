#!/usr/bin/env python3
# SPDX-FileCopyrightText: 2026 R.Bruns
# SPDX-License-Identifier: GPL-3.0-or-later
"""Gezielter Testparcours für Tux-Wetter.

Prüft vor Releases oder nach Änderungen automatisch:
  1. Statische QML/JS-Checks (Klammerbalance, Reconnect-Endlosschleifen-Schutz,
     Kirigami-Bindings, Race-Condition-Guards, Übersetzungen, Icons, Paket-Stand)
  2. Isolierte Shell-Sandbox-Tests (bash -n, EOF-Verhalten, speechd.conf-Edge-Cases,
     sprechen.sh-Fallback, flock-Sperre, Pfad-Validierung)
  3. JavaScript-Unit-Tests für alle 11 JS-Module (falls node oder PySide6 verfügbar)
  4. System- & Laufzeit-Gesundheitscheck (/run/user, speech-dispatcher.log,
     Plasma-Journal auf Reconnect-Schleifen und QML-Fehler)

Aufruf:
  python3 Entwicklung/werkzeuge/testparcours.py          # Nur prüfen
  python3 Entwicklung/werkzeuge/testparcours.py --fix    # Sichere Probleme automatisch beheben
"""

from __future__ import annotations

import argparse
import hashlib
import json
import os
import pathlib
import re
import shutil
import subprocess
import sys
import tempfile
import xml.etree.ElementTree as ET
import zipfile

WERKZEUGE = pathlib.Path(__file__).resolve().parent
REPO = WERKZEUGE.parent.parent
PKG = REPO / "Entwicklung" / "package"
UI = PKG / "contents" / "ui"
CODE = PKG / "contents" / "code"
CONFIG = PKG / "contents" / "config"
ICONS = PKG / "contents" / "icons"
PROGRAMM = REPO / "Programm"


class Bericht:
    def __init__(self) -> None:
        self.ok = 0
        self.fail = 0
        self.warn = 0
        self.fix = 0
        self.skip = 0

    def abschnitt(self, titel: str) -> None:
        print(f"\n══ {titel} ══")

    def melde(self, status: str, name: str, detail: str = "") -> None:
        if status == "OK":
            self.ok += 1
        elif status == "FAIL":
            self.fail += 1
        elif status == "WARN":
            self.warn += 1
        elif status == "FIX":
            self.fix += 1
        elif status == "SKIP":
            self.skip += 1
        zusatz = f" — {detail}" if detail else ""
        print(f"  [{status:4s}] {name}{zusatz}")

    def pruefe(self, bedingung: bool, name: str, fehler: str = "") -> bool:
        if bedingung:
            self.melde("OK", name)
            return True
        self.melde("FAIL", name, fehler)
        return False


def sha256_bytes(daten: bytes) -> str:
    return hashlib.sha256(daten).hexdigest()


def klammern_pruefen(pfad: pathlib.Path) -> str | None:
    """Prüft {}, (), [] unter Berücksichtigung von Strings, Kommentaren und Regex-Literalen."""
    text = pfad.read_text(encoding="utf-8")
    stapel: list[tuple[str, int]] = []
    paare = {")": "(", "]": "[", "}": "{"}
    i, n, zeile = 0, len(text), 1
    letztes_token = ""
    while i < n:
        ch = text[i]
        if ch == "\n":
            zeile += 1
            i += 1
            continue
        # Zeilenkommentar
        if ch == "/" and i + 1 < n and text[i + 1] == "/":
            nl = text.find("\n", i)
            if nl < 0:
                break
            i = nl
            continue
        # Blockkommentar
        if ch == "/" and i + 1 < n and text[i + 1] == "*":
            ende = text.find("*/", i + 2)
            if ende < 0:
                return f"Unbeendeter Blockkommentar ab Zeile {zeile}"
            zeile += text[i:ende + 2].count("\n")
            i = ende + 2
            continue
        # Strings
        if ch in ("'", '"', "`"):
            quote = ch
            i += 1
            while i < n:
                c = text[i]
                if c == "\\":
                    if i + 1 < n and text[i + 1] == "\n":
                        zeile += 1
                    i += 2
                    continue
                if c == "\n":
                    zeile += 1
                if c == quote:
                    i += 1
                    break
                i += 1
            letztes_token = "STR"
            continue
        # Grobe Erkennung von JS-Regex-Literalen
        if ch == "/" and letztes_token in ("", "(", "[", "{", ",", ":", ";", "=", "!", "?", "&", "|", "return", "case"):
            j = i + 1
            in_klasse = False
            geschlossen = False
            while j < n and text[j] != "\n":
                c = text[j]
                if c == "\\":
                    j += 2
                    continue
                if c == "[":
                    in_klasse = True
                elif c == "]":
                    in_klasse = False
                elif c == "/" and not in_klasse:
                    geschlossen = True
                    j += 1
                    while j < n and text[j].isalpha():
                        j += 1
                    break
                j += 1
            if geschlossen:
                i = j
                letztes_token = "REGEX"
                continue
        if ch in "([{":
            stapel.append((ch, zeile))
            letztes_token = ch
        elif ch in ")]}":
            if not stapel or stapel[-1][0] != paare[ch]:
                offen = f"{stapel[-1][0]} (Z. {stapel[-1][1]})" if stapel else "nichts"
                return f"Unerwartetes '{ch}' in Zeile {zeile} (erwartet zu {offen})"
            stapel.pop()
            letztes_token = ch
        elif not ch.isspace():
            if ch.isalnum() or ch in "_$":
                k = i
                while k < n and (text[k].isalnum() or text[k] in "_$"):
                    k += 1
                letztes_token = text[i:k]
                i = k
                continue
            letztes_token = ch
        i += 1
    if stapel:
        c, z = stapel[-1]
        return f"Nicht geschlossenes '{c}' ab Zeile {z}"
    return None


def paket_version() -> str:
    m = re.search(r'"Version":\s*"V?([0-9]+(?:\.[0-9]+)*)', (PKG / "metadata.json").read_text(encoding="utf-8"))
    return m.group(1) if m else "1.9"


def paket_neu_bauen(b: Bericht) -> bool:
    """Baut Tux-Wetter_v<VERSION>.plasmoid und erstellt Veröffentlichung.zip sauber neu."""
    version = paket_version()
    ziel = PROGRAMM / f"Tux-Wetter_v{version}.plasmoid"
    tmp_zip = ziel.with_suffix(".plasmoid.tmp")
    try:
        with zipfile.ZipFile(tmp_zip, "w", compression=zipfile.ZIP_DEFLATED) as zf:
            for rel_root in ("LICENSE", "metadata.json", "contents"):
                pfad = PKG / rel_root
                if pfad.is_file():
                    zf.write(pfad, rel_root)
                elif pfad.is_dir():
                    for datei in sorted(pfad.rglob("*")):
                        if datei.is_file():
                            zf.write(datei, datei.relative_to(PKG).as_posix())
        tmp_zip.replace(ziel)
        for alt in PROGRAMM.glob("Tux-Wetter_v*.plasmoid"):
            if alt != ziel:
                alt.unlink()

        veroeff = PROGRAMM / "Veröffentlichung.zip"
        tmp_veroeff = veroeff.with_suffix(".zip.tmp")
        with tempfile.TemporaryDirectory() as td:
            unter = pathlib.Path(td) / "Veröffentlichung"
            unter.mkdir()
            for eintrag in sorted(PROGRAMM.iterdir()):
                if eintrag.is_file() and eintrag.name not in (veroeff.name, tmp_veroeff.name):
                    shutil.copy2(eintrag, unter / eintrag.name)
            subprocess.run(
                ["zip", "-qr", str(tmp_veroeff), "Veröffentlichung"],
                cwd=td, check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL
            )
        tmp_veroeff.replace(veroeff)
        b.melde("FIX", f"{ziel.name} & Veröffentlichung.zip neu gebaut")
        return True
    except Exception as exc:
        if tmp_zip.exists():
            tmp_zip.unlink()
        b.melde("FAIL", "Paket-Neubau fehlgeschlagen", str(exc))
        return False


# ══════════════════════════════════════════════════════════════════════════════
# MODUL 1: Statische Code-, QML-, Konsistenz- & Endlosschleifen-Prüfungen
# ══════════════════════════════════════════════════════════════════════════════
def modul_statisch(b: Bericht, fix: bool) -> None:
    b.abschnitt("1. Statische QML/JS- & Konsistenzprüfungen")

    # 1.1 Klammerbalance aller QML/JS-Dateien
    klammern_fehler = []
    for p in sorted(UI.glob("*.*")):
        if p.suffix in (".qml", ".js"):
            err = klammern_pruefen(p)
            if err:
                klammern_fehler.append(f"{p.name}: {err}")
    b.pruefe(not klammern_fehler, "Klammerbalance in allen QML/JS-Dateien", "; ".join(klammern_fehler))

    main_qml = (UI / "main.qml").read_text(encoding="utf-8")
    karte_qml = (UI / "Karte.qml").read_text(encoding="utf-8")
    cfg_qml = (UI / "ConfigGeneral.qml").read_text(encoding="utf-8")
    sym_qml = (UI / "WetterSymbol.qml").read_text(encoding="utf-8")

    # 1.2 Regression-Check: speech-dispatcher Reconnect-Endlosschleife & Qt.callLater-Guard (main.qml)
    hat_return_true = bool(re.search(r"function\s+stimmeEinstellen\(\).*?Qt\.callLater\(sprecherNeu\)\s*return\s+true", main_qml, re.S))
    hat_abbruch_in_bereit = bool(re.search(r"function\s+sprecherBereit\(\).*?if\s*\(sprachAusgabeAus\s*\|\|\s*sprecherNeuGeplant\)\s*return", main_qml, re.S))
    kein_fruehes_reset = not bool(re.search(r"function\s+sprecherBereit\(\)[^{]*\{[^}]*stimmeReconnectVersucht\s*=\s*false", main_qml, re.S))
    b.pruefe(
        hat_return_true and hat_abbruch_in_bereit and kein_fruehes_reset,
        "Sprachausgabe-Reconnect: Endlosschleifen- & Qt.callLater-Race-Schutz (main.qml)",
        "stimmeReconnectVersucht oder sprecherNeuGeplant fehlerhaft!"
    )

    # 1.3 stoppPruefen.stop(), In-Flight-Coalescing, Retry-Cap & Component.onDestruction-Schutz
    b.pruefe("stoppPruefen.stop()" in main_qml, "Sprachausgabe: stoppPruefen.stop() vorhanden")
    b.pruefe("warnInArbeit" in main_qml and "warnNeuZeit" in main_qml, "main.qml: MeteoAlarm-In-Flight-Bündelung & Warn-Debounce")
    b.pruefe("root.fehlversuche >= 6" in main_qml and "xhr.status !== 429" in main_qml, "main.qml: Retry-Limit gegen 1-Minuten-Request-Sturm")
    b.pruefe(
        bool(re.search(r"Component\.onDestruction:\s*\{[^}]*zerstoert\s*=\s*true[^}]*abfrageNr\+\+", main_qml, re.S)),
        "main.qml: Component.onDestruction setzt zerstoert=true & erhöht abfrageNr",
        "Abgebrochene XHRs könnten beim Abbau neue Anfragen starten"
    )
    b.pruefe(
        "warnAbfrageNr" in main_qml and "orteWarnAbfrageNr" in main_qml and "standortNr" in main_qml,
        "main.qml: Sequenznummern gegen Warnungs- und GeoJS-Race-Conditions"
    )
    b.pruefe(
        bool(re.search(r"compactRepresentation:\s*MouseArea\s*\{[^}]*GridLayout", main_qml, re.S)),
        "main.qml: compactRepresentation nutzt GridLayout für horizontale & vertikale Leisten ohne Binding-Loop"
    )

    # 1.4 Kirigami.InlineMessage mit showCloseButton muss visible-Binding wiederherstellen
    inline_bloecke = re.findall(r"Kirigami\.InlineMessage\s*\{[^}]*\}", cfg_qml, re.S)
    kaputte_inline = [i + 1 for i, blk in enumerate(inline_bloecke)
                      if "showCloseButton: true" in blk and "Qt.binding(" not in blk]
    b.pruefe(
        len(inline_bloecke) >= 3 and not kaputte_inline,
        f"ConfigGeneral.qml: alle {len(inline_bloecke)} InlineMessages erhalten visible-Binding nach ×-Klick",
        f"Qt.binding() fehlt bei InlineMessage #{kaputte_inline}"
    )

    # 1.5 Länderfilter & Cleanup in ConfigGeneral.qml
    b.pruefe(
        bool(re.search(r"if\s*\(land\)\s*\{[^}]*country_code", cfg_qml, re.S)),
        "ConfigGeneral.qml: Länderfilter läuft nur bei gesetztem Länderkürzel"
    )
    b.pruefe(
        bool(re.search(r"Component\.onDestruction:\s*\{[^}]*suchAbbrechen\(\)[^}]*disconnectSource", cfg_qml, re.S)),
        "ConfigGeneral.qml: onDestruction bricht Ortssuche ab & trennt Shell-Quellen"
    )
    b.pruefe(
        "S.datei(n => k[n], false," in main_qml and "S.ohneGeheim(" in main_qml,
        "Härtung: SQLite-Auto-Sicherung speichert keine Klartext-API-Schlüssel"
    )
    b.pruefe(
        "sichern.py" in cfg_qml and "printf '%s' \" + shellText(inhalt)" not in cfg_qml,
        "Härtung: Datei-Export übergibt keine Secrets in /proc/<pid>/cmdline"
    )

    # 1.6 Karte.qml & WetterSymbol.qml Guards
    b.pruefe("onBandFarbeChanged: requestPaint()" in karte_qml, "Karte.qml: Warndreieck malt bei Stufenwechsel neu")
    b.pruefe("tagDetailsTimer.restart()" in karte_qml, "Karte.qml: Tagesdetails-Timer startet bei Tagwechsel neu")
    b.pruefe("Math.max(1e-6," in karte_qml, "Karte.qml: Temperaturbalken-Spanne gegen Division durch 0 gesichert")
    b.pruefe("Math.max(0, zeit)" in sym_qml and "Math.max(0, symbol.zeit)" in sym_qml, "WetterSymbol.qml: Schutz gegen negative Animationszeit")

    # 1.7 config/main.xml ↔ sicherung.js Konsistenz
    xml_root = ET.parse(CONFIG / "main.xml").getroot()
    xml_keys = {e.attrib["name"] for e in xml_root.findall(".//{*}entry") if "name" in e.attrib}
    sich_txt = (UI / "sicherung.js").read_text(encoding="utf-8")
    # Interne Zustandsschlüssel, die bewusst nicht gesichert werden
    intern = {"autoPlace", "autoActive", "warnArea", "warnAreas", "restoreChecked", "lastWidth", "lastHeight"}
    fehlend_sich = sorted(k for k in (xml_keys - intern) if f"{k}:" not in sich_txt)
    b.pruefe(not fehlend_sich, "Konsistenz: config/main.xml ↔ sicherung.js", f"Fehlend in sicherung.js: {fehlend_sich}")

    # 1.8 Übersetzungsschlüssel in sprache.js prüfen (inkl. mehrzeiliger "+"-Verkettungen)
    sprache_txt = (UI / "sprache.js").read_text(encoding="utf-8")
    en_match = re.search(r"const\s+EN\s*=\s*\{(.*?)\n\}", sprache_txt, re.S)
    en_block = en_match.group(1) if en_match else sprache_txt
    en_keys = set(re.findall(r'"((?:[^"\\]|\\.)+)"\s*:', en_block))
    fehlende_en = []
    for p in sorted(UI.glob("*.*")):
        if p.name == "sprache.js" or p.suffix not in (".qml", ".js"):
            continue
        # Mehrzeilige String-Literale ("..." + "...") vor dem Prüfen zusammensetzen
        txt = re.sub(r'"\s*\+\s*"', "", p.read_text(encoding="utf-8"))
        for m in re.finditer(r'(?:^|[^A-Za-z0-9_])(?:seite\.|karte\.|root\.|T\.)?t\(\s*(?:(?:sp|sprache|uiSprache|karte\.sp|root\.sprache)\s*,\s*)?"((?:[^"\\]|\\.)+)"', txt):
            key = m.group(1)
            if key not in en_keys:
                fehlende_en.append(f"{p.name}: \"{key}\"")
    b.pruefe(not fehlende_en, "Konsistenz: alle t()-Texte in sprache.js (EN) vorhanden", ", ".join(fehlende_en[:5]))

    # 1.9 Icons existieren
    icon_namen = set(re.findall(r'"(clear-day|clear-night|partly-day|partly-night|cloudy|fog|drizzle|rain|showers-day|showers-night|snow|thunder)"', (UI / "wetter.js").read_text(encoding="utf-8")))
    icon_namen |= set(re.findall(r'icons/([a-z0-9_-]+)\.svg', sym_qml + karte_qml))
    fehlende_icons = sorted(n for n in icon_namen if not (ICONS / f"{n}.svg").is_file())
    b.pruefe(not fehlende_icons, f"Icons: alle {len(icon_namen)} referenzierten SVGs vorhanden", ", ".join(fehlende_icons))

    # 1.10 Synchronität Programm/ ↔ Entwicklung/werkzeuge/
    for skript in ("Tux-Wetter-installieren.sh", "Tux-Wetter-Stimme-installieren.sh"):
        p_prog = PROGRAMM / skript
        p_werk = WERKZEUGE / skript
        gleich = p_prog.exists() and p_werk.exists() and p_prog.read_bytes() == p_werk.read_bytes()
        if gleich:
            b.melde("OK", f"Synchron: Programm/{skript} == Entwicklung/werkzeuge/{skript}")
        elif fix and p_prog.exists():
            shutil.copy2(p_prog, p_werk)
            b.melde("FIX", f"Synchronisiert: Programm/{skript} → Entwicklung/werkzeuge/{skript}")
        else:
            b.melde("FAIL", f"Abweichung: Programm/{skript} != Entwicklung/werkzeuge/{skript}", "Mit --fix abgleichbar")

    # 1.11 Paket-Aktualität prüfen (Version muss zu metadata.json passen)
    soll_paket = PROGRAMM / f"Tux-Wetter_v{paket_version()}.plasmoid"
    paket_veraltet = False
    grund = ""
    if not soll_paket.exists():
        paket_veraltet, grund = True, f"{soll_paket.name} fehlt in Programm/"
    else:
        with zipfile.ZipFile(soll_paket, "r") as zf:
            for datei in sorted(PKG.rglob("*")):
                if not datei.is_file():
                    continue
                rel = datei.relative_to(PKG).as_posix()
                if rel not in zf.namelist():
                    paket_veraltet, grund = True, f"{rel} fehlt in {soll_paket.name}"
                    break
                if sha256_bytes(zf.read(rel)) != sha256_bytes(datei.read_bytes()):
                    paket_veraltet, grund = True, f"{rel} ist veraltet in {soll_paket.name}"
                    break
    if not paket_veraltet:
        b.melde("OK", f"Paket aktuell: {soll_paket.name} entspricht Entwicklung/package/")
    elif fix:
        paket_neu_bauen(b)
    else:
        b.melde("FAIL", "Plasmoid-Paket nicht aktuell", f"{grund} (mit --fix neu bauen)")


# ══════════════════════════════════════════════════════════════════════════════
# MODUL 2: Isolierte Shell-Sandbox-Tests
# ══════════════════════════════════════════════════════════════════════════════
def modul_shell(b: Bericht) -> None:
    b.abschnitt("2. Shell-Skript- & Sandbox-Tests")

    skripte = [
        CODE / "stimmen.sh",
        PROGRAMM / "Tux-Wetter-installieren.sh",
        PROGRAMM / "Tux-Wetter-Stimme-installieren.sh",
    ]
    for s in skripte:
        res = subprocess.run(["bash", "-n", str(s)], capture_output=True, text=True)
        b.pruefe(res.returncode == 0, f"bash -n {s.relative_to(REPO)}", res.stderr.strip())

    # 2.1 stimmen.sh status liefert gültiges JSON (in leerer Sandbox)
    with tempfile.TemporaryDirectory(prefix="tux-test-shell-") as td:
        env = os.environ.copy()
        env["XDG_CONFIG_HOME"] = os.path.join(td, "config")
        env["XDG_DATA_HOME"] = os.path.join(td, "data")
        env["XDG_RUNTIME_DIR"] = os.path.join(td, "run")
        os.makedirs(env["XDG_RUNTIME_DIR"], exist_ok=True)

        r_status = subprocess.run(["bash", str(CODE / "stimmen.sh"), "status"], env=env, capture_output=True, text=True)
        try:
            daten = json.loads(r_status.stdout)
            json_ok = r_status.returncode == 0 and isinstance(daten, dict) and "installiert" in daten and "ok" in daten
        except Exception:
            json_ok = False
        b.pruefe(json_ok, "stimmen.sh status liefert gültiges JSON", r_status.stderr.strip() or r_status.stdout[:120])

        # 2.2 speechd.conf ohne Newline + de-CH LanguageDefaultModule + doppelte Aufrufe
        spd_dir = pathlib.Path(env["XDG_CONFIG_HOME"]) / "speech-dispatcher"
        ziel_dir = pathlib.Path(env["XDG_DATA_HOME"]) / "tux-wetter-stimme"
        (ziel_dir / "stimmen").mkdir(parents=True)
        (ziel_dir / "stimmen" / "de_DE-thorsten-high.onnx").write_bytes(b"dummy")
        (ziel_dir / "stimmen" / "de_DE-thorsten-high.onnx.json").write_text('{"audio":{"sample_rate":22050}}')
        spd_dir.mkdir(parents=True)
        # Absichtlich KEIN abschließendes Newline und de-CH statt de!
        (spd_dir / "speechd.conf").write_text('LogLevel 1\nLanguageDefaultModule "de-CH" "other"', encoding="utf-8")

        # Isolierter Aufruf der Funktionen aus stimmen.sh (mit überschriebenem spd_neu/status)
        test_cmd = f'''
set -u
source <(sed '$d' "{CODE / 'stimmen.sh'}" | sed '/^case /,$d')
spd_neu() {{ :; }}
speechd_konfigurieren
speechd_konfigurieren
'''
        r_cfg = subprocess.run(["bash", "-c", test_cmd], env=env, capture_output=True, text=True)
        konf_text = (spd_dir / "speechd.conf").read_text(encoding="utf-8") if (spd_dir / "speechd.conf").exists() else ""
        zeilen = konf_text.splitlines()
        b.pruefe(
            r_cfg.returncode == 0
            and 'LanguageDefaultModule "de-CH" "other"' in zeilen
            and 'LanguageDefaultModule "de" "tuxwetter-piper"' in zeilen
            and konf_text.count("# >>> Tux-Wetter: Natürliche Stimmen") == 1,
            "stimmen.sh: speechd.conf ohne Newline, de-CH-Regex & keine Duplikate",
            r_cfg.stderr.strip() or f"Inhalt:\n{konf_text}"
        )

        # 2.2b flock-Sperre verhindert parallele Läufe
        if shutil.which("flock"):
            lock_datei = pathlib.Path(env["XDG_RUNTIME_DIR"]) / f"tux-wetter-stimmen-{os.getuid()}.lock"
            lock_cmd = f'''
set -u
source <(sed '/^case /,$d' "{CODE / 'stimmen.sh'}")
sperren
'''
            p_hold = subprocess.Popen(["flock", str(lock_datei), "sleep", "3"])
            try:
                import time
                time.sleep(0.15)
                r_lock = subprocess.run(["bash", "-c", lock_cmd], env=env, capture_output=True, text=True)
                b.pruefe(r_lock.returncode != 0, "stimmen.sh: flock-Sperre blockiert parallelen zweiten Lauf")
            finally:
                p_hold.terminate()
                p_hold.wait(timeout=3)

        # 2.3 Pfad-Validierung weist verbotene Zeichen ab
        env_bad = env.copy()
        env_bad["XDG_DATA_HOME"] = os.path.join(td, "bad$path")
        (pathlib.Path(env_bad["XDG_DATA_HOME"]) / "tux-wetter-stimme" / "stimmen").mkdir(parents=True)
        (pathlib.Path(env_bad["XDG_DATA_HOME"]) / "tux-wetter-stimme" / "stimmen" / "de_DE-thorsten-high.onnx").write_bytes(b"x")
        (pathlib.Path(env_bad["XDG_DATA_HOME"]) / "tux-wetter-stimme" / "stimmen" / "de_DE-thorsten-high.onnx.json").write_text("{}")
        r_bad = subprocess.run(["bash", "-c", test_cmd], env=env_bad, capture_output=True, text=True)
        b.pruefe(r_bad.returncode != 0, "stimmen.sh: Pfad mit '$' wird sicher abgewiesen")

        # 2.4 sprechen.sh-Fallback bei fehlendem Thorsten (aber vorhandener anderer Stimme)
        (ziel_dir / "stimmen" / "de_DE-thorsten-high.onnx").unlink()
        (ziel_dir / "stimmen" / "de_DE-kerstin-low.onnx").write_bytes(b"k")
        (ziel_dir / "stimmen" / "de_DE-kerstin-low.onnx.json").write_text('{"audio":{"sample_rate":16000}}')
        (ziel_dir / "piper").mkdir(exist_ok=True)
        fake_piper = ziel_dir / "piper" / "piper"
        fake_piper.write_text("#!/bin/bash\necho \"MODEL:$2\" >&2\nexit 0\n")
        fake_piper.chmod(0o755)
        gen_cmd = f'''
set -u
source <(sed '/^case /,$d' "{CODE / 'stimmen.sh'}")
sprechen_schreiben "{ziel_dir / 'sprechen.sh'}"
'''
        subprocess.run(["bash", "-c", gen_cmd], env=env, check=True)
        # Prüfen, dass sprechen.sh ohne Thorsten sauber auf kerstin zurückfällt (und ohne Stimmen mit Exit 1 endet)
        spr_txt = (ziel_dir / "sprechen.sh").read_text(encoding="utf-8")
        b.pruefe(
            'ls -1 "$Z"/stimmen/*.onnx' in spr_txt and '[ -f "$stimme" ] || exit 1' in spr_txt,
            "sprechen.sh: dynamischer Stimmen-Fallback & Exit 1 ohne Modelle"
        )

        # 2.5 frage() bei EOF (</dev/null) bricht mit Nein ab (in beiden Installern)
        for skript in ("Tux-Wetter-installieren.sh", "Tux-Wetter-Stimme-installieren.sh"):
            eof_cmd = f'''
GRAFISCH=""
TEST=""
eval "$(awk '/^frage\\(\\)/,/^\\}}/' "{PROGRAMM / skript}")"
frage "Testfrage?"
'''
            r_eof = subprocess.run(["bash", "-c", eof_cmd], stdin=subprocess.DEVNULL, capture_output=True, text=True)
            b.pruefe(r_eof.returncode != 0, f"{skript}: frage() wertet EOF als Abbruch/Nein")

        # 2.6 FD-9-Leak-Schutz & LogLevel 1 in Stimmen-Skripten
        st_inst_txt = (PROGRAMM / "Tux-Wetter-Stimme-installieren.sh").read_text(encoding="utf-8")
        st_sh_txt = (CODE / "stimmen.sh").read_text(encoding="utf-8")
        b.pruefe(
            "entsperren" in st_inst_txt and "9>&-" in st_inst_txt and "entsperren" in st_sh_txt,
            "Stimmen-Skripte: flock-FD 9 wird vor Kindprozessen sauber geschlossen"
        )
        b.pruefe(
            "LogLevel 1" in st_inst_txt and "LogLevel 1" in st_sh_txt,
            "Stimmen-Skripte: neu angelegte speechd.conf nutzt LogLevel 1 gegen Log-Wachstum"
        )

        # 2.7 End-to-End-Sandbox-Test für sichern.py (SQLite → 0600-Zieldatei + sofortiges Löschen)
        import sqlite3, stat
        db_dir = pathlib.Path(env["XDG_DATA_HOME"]) / "plasmashell" / "QML" / "OfflineStorage" / "Databases"
        db_dir.mkdir(parents=True, exist_ok=True)
        db_file = db_dir / (hashlib.md5(b"TuxWetter").hexdigest() + ".sqlite")
        con = sqlite3.connect(str(db_file))
        con.execute("CREATE TABLE IF NOT EXISTS export_tmp (id TEXT PRIMARY KEY, inhalt TEXT)")
        muster = '{"format":"tux-wetter-einstellungen","einstellungen":{"owmApiKey":"SECRET-TEST-KEY"}}'
        con.execute("INSERT INTO export_tmp VALUES (?, ?)", ("test-id-1", muster))
        con.commit()
        con.close()

        ziel_export = pathlib.Path(td) / "export.json"
        r_exp = subprocess.run(
            ["python3", str(CODE / "sichern.py"), "test-id-1", str(ziel_export), "1"],
            env=env, capture_output=True, text=True
        )
        con = sqlite3.connect(str(db_file))
        rest = con.execute("SELECT COUNT(*) FROM export_tmp WHERE id = ?", ("test-id-1",)).fetchone()[0]
        con.close()
        modus = stat.S_IMODE(ziel_export.stat().st_mode) if ziel_export.exists() else 0
        b.pruefe(
            r_exp.returncode == 0 and ziel_export.exists() and ziel_export.read_text(encoding="utf-8") == muster
            and modus == 0o600 and rest == 0,
            "sichern.py: atomarer Export mit 0600-Rechten & sofortiger Löschung aus export_tmp",
            r_exp.stderr.strip() or f"mode={oct(modus)}, rest={rest}"
        )


# ══════════════════════════════════════════════════════════════════════════════
# MODUL 3: JavaScript-Unit-Tests (alle 11 JS-Module)
# ══════════════════════════════════════════════════════════════════════════════
def modul_js(b: Bericht) -> None:
    b.abschnitt("3. JavaScript-Unit-Tests (alle 11 Module)")
    node = shutil.which("node") or shutil.which("nodejs")
    js_suite = WERKZEUGE / "js_tests.cjs"
    if not js_suite.exists():
        b.melde("FAIL", "js_tests.cjs fehlt", str(js_suite))
        return
    if node:
        res = subprocess.run([node, str(js_suite)], capture_output=True, text=True)
        for zeile in res.stdout.splitlines():
            if zeile.startswith("OK   "):
                b.melde("OK", zeile[5:])
            elif zeile.startswith("FAIL "):
                b.melde("FAIL", zeile[5:])
        if res.returncode != 0 and not any(z.startswith("FAIL ") for z in res.stdout.splitlines()):
            b.melde("FAIL", "js_tests.cjs abgebrochen", res.stderr.strip())
    else:
        b.melde("SKIP", "JS-Unit-Tests (kein node im PATH)", "Für volle JS-Ausführung: node installieren und erneut starten")


# ══════════════════════════════════════════════════════════════════════════════
# MODUL 4: System- & Laufzeit-Gesundheitscheck (Live-Szenario!)
# ══════════════════════════════════════════════════════════════════════════════
def modul_system(b: Bericht, fix: bool) -> None:
    b.abschnitt("4. System- & Laufzeit-Gesundheitscheck")

    uid = os.getuid()
    run_dir = pathlib.Path(f"/run/user/{uid}")
    if run_dir.exists():
        nutzung = shutil.disk_usage(run_dir)
        prozent = (nutzung.used / nutzung.total * 100.0) if nutzung.total else 0.0
        mb_belegt = nutzung.used / (1024 * 1024)
        if prozent >= 80:
            b.melde("FAIL", f"{run_dir} fast voll ({prozent:.1f} %, {mb_belegt:.0f} MB)", "Flatpak/Flameshot gefährdet!")
        elif prozent >= 50:
            b.melde("WARN", f"{run_dir} erhöht belegt ({prozent:.1f} %, {mb_belegt:.0f} MB)")
        else:
            b.melde("OK", f"{run_dir} frei ({prozent:.1f} % belegt, {mb_belegt:.1f} MB)")

        spd_log = run_dir / "speech-dispatcher" / "log" / "speech-dispatcher.log"
        if spd_log.exists():
            groesse_mb = spd_log.stat().st_size / (1024 * 1024)
            if groesse_mb > 50:
                if fix:
                    try:
                        with open(spd_log, "r+b") as f:
                            f.truncate(0)
                        b.melde("FIX", f"Überlaufendes speech-dispatcher.log geleert (war {groesse_mb:.1f} MB)")
                    except Exception as exc:
                        b.melde("FAIL", f"speech-dispatcher.log zu groß ({groesse_mb:.1f} MB)", str(exc))
                else:
                    b.melde("FAIL", f"speech-dispatcher.log zu groß ({groesse_mb:.1f} MB)", "Mit --fix leeren und Ursache prüfen!")
            else:
                b.melde("OK", f"speech-dispatcher.log im Normalbereich ({groesse_mb:.1f} MB)")
        else:
            b.melde("OK", "Kein übergroßes speech-dispatcher.log vorhanden")
    else:
        b.melde("SKIP", f"{run_dir} nicht sichtbar (Sandbox?)")

    # Plasma-Journal der letzten 10 Minuten auf Reconnect-Schleifen & Tux-Wetter-Fehler prüfen
    if shutil.which("journalctl"):
        r_j = subprocess.run(
            ["journalctl", "--user", "-u", "plasma-plasmashell", "--since", "10 minutes ago", "--no-pager"],
            capture_output=True, text=True
        )
        if r_j.returncode == 0:
            zeilen = r_j.stdout.splitlines()
            reconnects = [z for z in zeilen if "Tux-Wetter: Sprachausgabe wird neu verbunden" in z]
            qml_fehler = [z for z in zeilen if "ch.tuxwetter" in z and ("Error" in z or "TypeError" in z or "ReferenceError" in z)]
            b.pruefe(
                len(reconnects) <= 3,
                f"Plasma-Journal: keine Sprachausgabe-Reconnect-Schleife ({len(reconnects)} in 10 Min.)",
                f"{len(reconnects)} Reconnects in den letzten 10 Minuten erkannt!"
            )
            b.pruefe(
                not qml_fehler,
                "Plasma-Journal: keine QML/JS-Fehler von ch.tuxwetter (letzte 10 Min.)",
                qml_fehler[-1] if qml_fehler else ""
            )
        else:
            b.melde("SKIP", "journalctl nicht lesbar", r_j.stderr.strip())
    else:
        b.melde("SKIP", "journalctl nicht installiert")


def main() -> int:
    parser = argparse.ArgumentParser(description="Testparcours für Tux-Wetter")
    parser.add_argument("--fix", action="store_true", help="Sichere Probleme automatisch beheben (Skripte synchronisieren, Paket neu bauen, übergroßes Log leeren)")
    args = parser.parse_args()

    b = Bericht()
    print(f"Tux-Wetter Testparcours ({REPO})")
    modul_statisch(b, fix=args.fix)
    modul_shell(b)
    modul_js(b)
    modul_system(b, fix=args.fix)

    print("\n════════════════════════════════════════════════")
    print(f"Ergebnis: {b.ok} OK · {b.fix} FIX · {b.warn} WARN · {b.skip} SKIP · {b.fail} FAIL")
    print("════════════════════════════════════════════════")
    return 1 if b.fail else 0


if __name__ == "__main__":
    sys.exit(main())
