#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 R.Bruns
# SPDX-License-Identifier: GPL-3.0-or-later
#
# Tux-Wetter installieren oder aktualisieren – zum Doppelklicken in Dolphin („Ausführen“).
# Erledigt alles, was sonst im Terminal nötig wäre:
#   - installiert das Widget neu oder spielt eine neue Version ein (auch ohne „… existiert schon“),
#   - stellt Widgets mit einer älteren Kennung um (Einstellungen, Position und Grösse bleiben),
#   - lädt Plasma neu und legt das Widget auf Wunsch gleich auf den Desktop.
# Die Datei Tux-Wetter_v….plasmoid muss im selben Ordner liegen.

set -u
KENNUNG="ch.tuxwetter"
NAME="Tux-Wetter"
ORDNER="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
APPLETSRC="${XDG_CONFIG_HOME:-$HOME/.config}/plasma-org.kde.plasma.desktop-appletsrc"
# Nur für Tests: TUX_TEST=1 lässt Plasma in Ruhe (kein Neuladen, kein Widget anlegen)
TEST="${TUX_TEST:-}"

# ── Meldungen: als KDE-Dialog, sonst im Terminal ──
GRAFISCH=""
if [ -z "$TEST" ] && command -v kdialog >/dev/null && { [ -n "${WAYLAND_DISPLAY:-}" ] || [ -n "${DISPLAY:-}" ]; }; then
    GRAFISCH=1
fi
info() {
    echo "$1"
    [ -n "$GRAFISCH" ] && kdialog --title "$NAME" --msgbox "$1" 2>/dev/null
    return 0
}
fehler() {
    echo "Fehler: $1" >&2
    [ -n "$GRAFISCH" ] && kdialog --title "$NAME" --error "$1" 2>/dev/null
    exit 1
}
frage() {  # Ja = 0, Nein = 1
    if [ -n "$GRAFISCH" ]; then
        kdialog --title "$NAME" --yesno "$1" 2>/dev/null
        return $?
    fi
    [ -n "$TEST" ] && { echo "$1 → ja (Test)"; return 0; }
    local antwort
    read -r -p "$1 [J/n] " antwort || return 1
    [ -z "$antwort" ] || [[ "$antwort" =~ ^[JjYy] ]]
}

# ── Voraussetzungen ──
command -v kpackagetool6 >/dev/null || fehler "$NAME braucht KDE Plasma 6. Das Programm kpackagetool6 fehlt; mit Plasma 5 läuft das Widget nicht."
PAKET="$(ls -1 "$ORDNER"/Tux-Wetter_v*.plasmoid 2>/dev/null | sort -V | tail -1)"
[ -n "$PAKET" ] || fehler "Die Datei Tux-Wetter_v….plasmoid wurde nicht gefunden. Sie muss im selben Ordner liegen wie dieses Programm."
VERSION="$(basename "$PAKET" .plasmoid)"; VERSION="${VERSION#Tux-Wetter_v}"

LISTE="$(kpackagetool6 -t Plasma/Applet -l 2>/dev/null)"
INSTALLIERT=""; grep -qx "$KENNUNG" <<< "$LISTE" && INSTALLIERT=1
# Ältere Kennungen: ch.<name>.tuxwetter, ganz früher ch.<name>.glaswetter
ALTE="$(grep -xE 'ch\.[a-z]+\.(tuxwetter|glaswetter)' <<< "$LISTE" || true)"
ALTE_WIDGETS=0
[ -f "$APPLETSRC" ] && ALTE_WIDGETS="$(grep -cE '^plugin=ch\.[a-z]+\.(tuxwetter|glaswetter)$' "$APPLETSRC" || true)"

if [ -n "$INSTALLIERT" ]; then
    TEXT="$NAME ist schon installiert. Jetzt auf V$VERSION (KDE-Version) aktualisieren?"
elif [ -n "$ALTE" ] || [ "$ALTE_WIDGETS" -gt 0 ]; then
    TEXT="Eine ältere Fassung von $NAME ist installiert. Jetzt auf V$VERSION (KDE-Version) umsteigen? Widgets, Position und Einstellungen bleiben erhalten."
else
    TEXT="$NAME V$VERSION (KDE-Version) jetzt installieren?"
fi
frage "$TEXT

Der Desktop verschwindet dabei kurz und kommt gleich wieder; offene Programme bleiben offen." || exit 0

# ── Installieren oder aktualisieren ──
if [ -n "$INSTALLIERT" ]; then
    AUSGABE="$(kpackagetool6 -t Plasma/Applet -u "$PAKET" 2>&1)" || fehler "Aktualisieren hat nicht geklappt:
$AUSGABE"
else
    AUSGABE="$(kpackagetool6 -t Plasma/Applet -i "$PAKET" 2>&1)" || fehler "Installieren hat nicht geklappt:
$AUSGABE"
fi
echo "$AUSGABE"

# ── Plasma beenden und starten ──
DIENST=""
[ -z "$TEST" ] && systemctl --user is-active --quiet plasma-plasmashell 2>/dev/null && DIENST=1
plasma_stopp() {
    [ -n "$TEST" ] && return 0
    if [ -n "$DIENST" ]; then systemctl --user stop plasma-plasmashell; else kquitapp6 plasmashell 2>/dev/null; fi
    # warten, bis Plasma wirklich beendet ist (höchstens 20 Sekunden)
    for _ in $(seq 1 40); do pgrep -u "$(id -u)" -x plasmashell >/dev/null || return 0; sleep 0.5; done
    return 1
}
plasma_start() {
    [ -n "$TEST" ] && return 0
    if [ -n "$DIENST" ]; then
        systemctl --user start plasma-plasmashell
    elif command -v kstart >/dev/null; then
        (setsid kstart plasmashell >/dev/null 2>&1 &)
    else
        (setsid plasmashell >/dev/null 2>&1 &)
    fi
}

# ── Umstieg von einer älteren Kennung: Widgets in der Plasma-Konfiguration umschreiben ──
if [ "$ALTE_WIDGETS" -gt 0 ]; then
    if ! plasma_stopp; then
        pgrep -u "$(id -u)" -x plasmashell >/dev/null || plasma_start
        fehler "Plasma liess sich nicht rechtzeitig beenden; die alten Widgets wurden sicherheitshalber nicht umgestellt."
    fi
    SICHERUNG="$APPLETSRC.vor-$KENNUNG-$(date +%Y%m%d-%H%M%S)"
    cp -p "$APPLETSRC" "$SICHERUNG" || { plasma_start; fehler "Die Plasma-Einstellungen konnten nicht gesichert werden; es wurde nichts umgestellt."; }
    sed -i -E "s/^plugin=ch\.[a-z]+\.(tuxwetter|glaswetter)\$/plugin=$KENNUNG/" "$APPLETSRC" || { plasma_start; fehler "Die Plasma-Einstellungen liessen sich nicht umschreiben. Sicherung: $SICHERUNG"; }
    plasma_start
    echo "Umgestellt: $ALTE_WIDGETS Widget(s); Sicherung: $SICHERUNG"
else
    if plasma_stopp; then
        plasma_start
    elif [ -n "$DIENST" ]; then
        systemctl --user restart plasma-plasmashell
    elif ! pgrep -u "$(id -u)" -x plasmashell >/dev/null; then
        plasma_start
    fi
fi
# Alte Fassung(en) entfernen
while IFS= read -r alt; do
    [ -n "$alt" ] || continue
    kpackagetool6 -t Plasma/Applet -r "$alt" >/dev/null 2>&1 && echo "Alte Fassung $alt entfernt"
done <<< "$ALTE"

# ── Widget auf den Desktop legen, falls noch keines da ist ──
VORHANDEN=0
[ -f "$APPLETSRC" ] && VORHANDEN="$(grep -cx "plugin=$KENNUNG" "$APPLETSRC" || true)"
QDBUS="$(command -v qdbus-qt6 || command -v qdbus6 || command -v qdbus || true)"
HINWEIS="Den Ort wählen: Rechtsklick auf das Widget → „$NAME einrichten …“ → bei „Ort suchen“ den Ort eingeben."
# Hinweis auf die natürliche Stimme, wenn das Stimmen-Programm daneben liegt und die Stimme noch fehlt
if [ -f "$ORDNER/Tux-Wetter-Stimme-installieren.sh" ] && [ ! -d "${XDG_DATA_HOME:-$HOME/.local/share}/tux-wetter-stimme" ]; then
    HINWEIS="$HINWEIS

Vorlesen: Der Lautsprecher oben rechts auf der Karte liest das Wetter vor. Für eine natürliche Stimme doppelt auf „Tux-Wetter-Stimme-installieren.sh“ klicken."
fi
if [ -n "$TEST" ]; then
    echo "Test: Widgets vorhanden: $VORHANDEN"
elif [ "$VORHANDEN" -eq 0 ] && frage "$NAME ist installiert. Soll es gleich auf den Desktop gelegt werden?"; then
    ANGELEGT=""
    if [ -n "$QDBUS" ]; then
        # warten, bis Plasma wieder bereit ist (höchstens 30 Sekunden)
        for _ in $(seq 1 60); do "$QDBUS" org.kde.plasmashell /PlasmaShell >/dev/null 2>&1 && break; sleep 0.5; done
        sleep 2
        if ERGEBNIS="$("$QDBUS" org.kde.plasmashell /PlasmaShell org.kde.PlasmaShell.evaluateScript "
            var d = desktopsForActivity(currentActivity())[0] || desktops()[0];
            var r = screenGeometry(d.screen);
            var w = d.addWidget('$KENNUNG', Math.max(0, r.width - 620), 60, 560, 436);
            print(w ? 'ok' : 'nein');" 2>/dev/null)" && grep -qx 'ok' <<< "$ERGEBNIS"; then
            ANGELEGT=1
        fi
    fi
    if [ -n "$ANGELEGT" ]; then
        info "Fertig! $NAME V$VERSION (KDE-Version) liegt oben rechts auf dem Desktop.

$HINWEIS"
    else
        info "$NAME V$VERSION (KDE-Version) ist installiert. Bitte von Hand auf den Desktop legen: Rechtsklick auf den Desktop → „Miniprogramme hinzufügen …“ → „$NAME“ auf den Desktop ziehen.

$HINWEIS"
    fi
    exit 0
fi
info "Fertig! $NAME ist jetzt V$VERSION (KDE-Version).$( [ "$ALTE_WIDGETS" -gt 0 ] && printf '\n\nDie Widgets wurden umgestellt; Einstellungen, Position und Grösse sind geblieben.' )$( [[ "$HINWEIS" == *Vorlesen* ]] && printf '\n\n%s' "${HINWEIS#*$'\n\n'}" )"
