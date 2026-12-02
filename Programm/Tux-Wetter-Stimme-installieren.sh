#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 R.Bruns
# SPDX-License-Identifier: GPL-3.0-or-later
#
# Natürliche Stimme „Thorsten“ für das Vorlesen in Tux-Wetter einrichten – zum Doppelklicken in
# Dolphin („Ausführen“). Ohne Root-Rechte, nur für den eigenen Benutzer:
#   - lädt die Sprachausgabe Piper (MIT-Lizenz) und die deutsche Stimme Thorsten (CC0) von den
#     offiziellen Seiten (GitHub, Hugging Face), etwa 140 MB, und prüft die Dateien (SHA-256),
#   - meldet Thorsten bei speech-dispatcher an (für Deutsch; andere Sprachen bleiben wie sie sind),
#   - spielt zur Probe einen Satz ab.
# Tux-Wetter wählt die Stimme danach von selbst („Automatisch“).
#
# Aufruf:  ./Tux-Wetter-Stimme-installieren.sh              einrichten
#          ./Tux-Wetter-Stimme-installieren.sh --entfernen   alles wieder entfernen

set -u
NAME="Tux-Wetter"
TITEL="$NAME – Stimme Thorsten"
ZIEL="${XDG_DATA_HOME:-$HOME/.local/share}/tux-wetter-stimme"
SPD="${XDG_CONFIG_HOME:-$HOME/.config}/speech-dispatcher"
MODUL="tuxwetter-piper"
STIMME="de_DE-thorsten-high"
ANFANG="# >>> Tux-Wetter: Stimme Thorsten (Piper) – von Tux-Wetter-Stimme-installieren.sh eingetragen"
ENDE="# <<< Tux-Wetter: Stimme Thorsten"
NEU_ANFANG="# >>> Tux-Wetter: Natürliche Stimmen (Piper) – von Tux-Wetter eingetragen"
NEU_ENDE="# <<< Tux-Wetter: Natürliche Stimmen"
ANGELEGT="# Tux-Wetter: Datei von Tux-Wetter-Stimme-installieren.sh angelegt"
NEU_ANGELEGT="# Tux-Wetter: Datei von Tux-Wetter angelegt"
# Nur für Tests: TUX_TEST=1 fragt nicht nach, spielt nichts ab und lässt Plasma in Ruhe
TEST="${TUX_TEST:-}"

PIPER_URL="https://github.com/rhasspy/piper/releases/download/2023.11.14-2"
STIMME_URL="https://huggingface.co/rhasspy/piper-voices/resolve/v1.0.0/de/de_DE/thorsten/high"
declare -A PRUEFSUMME=(
    [piper_linux_x86_64.tar.gz]=a50cb45f355b7af1f6d758c1b360717877ba0a398cc8cbe6d2a7a3a26e225992
    [piper_linux_aarch64.tar.gz]=fea0fd2d87c54dbc7078d0f878289f404bd4d6eea6e7444a77835d1537ab88eb
    [$STIMME.onnx]=9df1c43c61149ef9b39e618e2b861fbe41e1fcea9390b2dac62e8761573ea4f1
    [$STIMME.onnx.json]=6de734444e4c3f9e33b7ebe2746dbc19b71e85f613e79c65acf623200b99a76a
)

# ── Meldungen: als KDE-Dialog, sonst im Terminal ──
GRAFISCH=""
if [ -z "$TEST" ] && command -v kdialog >/dev/null && { [ -n "${WAYLAND_DISPLAY:-}" ] || [ -n "${DISPLAY:-}" ]; }; then
    GRAFISCH=1
fi
info() {
    echo "$1"
    [ -n "$GRAFISCH" ] && kdialog --title "$TITEL" --msgbox "$1" 2>/dev/null
    return 0
}
fehler() {
    echo "Fehler: $1" >&2
    [ -n "$GRAFISCH" ] && kdialog --title "$TITEL" --error "$1" 2>/dev/null
    exit 1
}
frage() {  # Ja = 0, Nein = 1
    if [ -n "$GRAFISCH" ]; then
        kdialog --title "$TITEL" --yesno "$1" 2>/dev/null
        return $?
    fi
    [ -n "$TEST" ] && { echo "$1 → ja (Test)"; return 0; }
    local antwort
    read -r -p "$1 [J/n] " antwort || return 1
    [ -z "$antwort" ] || [[ "$antwort" =~ ^[JjYy] ]]
}
hinweis() {  # kurze Meldung, die von selbst verschwindet
    echo "$1"
    [ -n "$GRAFISCH" ] && kdialog --title "$TITEL" --passivepopup "$1" 8 2>/dev/null 9>&- &
    return 0
}

# speech-dispatcher beenden; er startet bei der nächsten Anfrage von selbst mit der neuen Einstellung
spd_neu() {
    pkill -u "$(id -u)" -x speech-dispatch 2>/dev/null
    pkill -u "$(id -u)" -f '^/usr/bin/speech-dispatcher' 2>/dev/null
    sleep 1
}

# Plasma neu laden, damit Tux-Wetter die Stimmen neu einliest
plasma_neu() {
    [ -n "$TEST" ] && return
    if systemctl --user is-active --quiet plasma-plasmashell 2>/dev/null; then
        systemctl --user restart plasma-plasmashell
    elif pgrep -u "$(id -u)" -x plasmashell >/dev/null; then
        kquitapp6 plasmashell 2>/dev/null
        local gestoppt=""
        for _ in $(seq 1 40); do
            if ! pgrep -u "$(id -u)" -x plasmashell >/dev/null; then
                gestoppt=1
                break
            fi
            sleep 0.5
        done
        if [ -n "$gestoppt" ]; then
            if command -v kstart >/dev/null; then
                (setsid kstart plasmashell >/dev/null 2>&1 9>&- &)
            else
                (setsid plasmashell >/dev/null 2>&1 9>&- &)
            fi
        fi
    fi
}

sperren() {
    command -v flock >/dev/null || return 0
    local lock="${XDG_RUNTIME_DIR:-/tmp}/tux-wetter-stimmen-$(id -u).lock"
    exec 9>"$lock" || fehler "Sperrdatei nicht anlegbar."
    flock -n 9 || fehler "Ein anderer Vorgang für die Stimmen läuft bereits. Bitte kurz warten."
}

entsperren() {
    exec 9>&- 2>/dev/null || true
}

# Den Block von Tux-Wetter sicher aus speechd.conf entfernen (erkennt alte und neue Markierungen).
# Die Datei selbst wird nur gelöscht, wenn dieses Skript/Tux-Wetter sie angelegt hat und der Benutzer sie nicht verändert hat.
block_entfernen_paar() {
    local datei="$1" anfang="$2" ende="$3"
    if grep -qxF "$anfang" "$datei" && grep -qxF "$ende" "$datei"; then
        local tmp_b
        tmp_b="$(mktemp "$(dirname "$datei")/.speechd.tmp.XXXXXX")" || return 1
        if awk -v anfang="$anfang" -v ende="$ende" '
            $0 == anfang { drin = 1; next }
            drin && $0 == ende { drin = 0; next }
            !drin { print }
        ' "$datei" > "$tmp_b"; then
            mv -f "$tmp_b" "$datei"
        else
            rm -f "$tmp_b"
            return 1
        fi
    fi
}
block_entfernen() {
    local datei="$SPD/speechd.conf"
    [ -f "$datei" ] || return 0
    block_entfernen_paar "$datei" "$ANFANG" "$ENDE" || return 1
    block_entfernen_paar "$datei" "$NEU_ANFANG" "$NEU_ENDE" || return 1
    if grep -qxF "$ANGELEGT" "$datei" || grep -qxF "$NEU_ANGELEGT" "$datei"; then
        local ohne_marker
        ohne_marker="$(mktemp)" || return 1
        grep -vxF "$ANGELEGT" "$datei" | grep -vxF "$NEU_ANGELEGT" > "$ohne_marker" || true
        local syskonf=""
        [ -f /etc/speech-dispatcher/speechd.conf ] && syskonf="/etc/speech-dispatcher/speechd.conf"
        if [ ! -s "$ohne_marker" ] || { [ -n "$syskonf" ] && cmp -s "$ohne_marker" "$syskonf"; }; then
            rm -f "$datei"
        fi
        rm -f "$ohne_marker"
    fi
}

# Gibt es mindestens eine der Dateien? (Suchmuster einzeln prüfen; ls schlüge fehl, sobald eines
# nichts findet, auch wenn ein anderes passt)
gibt_es() {
    local f
    for f in "$@"; do [ -e "$f" ] && return 0; done
    return 1
}

# LIZENZEN.txt dynamisch für alle vorhandenen Stimmen schreiben (kompatibel mit stimmen.sh)
lizenzen_schreiben() {
    {
        echo "Eingerichtet von Tux-Wetter am $(date +%Y-%m-%d)"
        echo ""
        echo "Piper (Sprachausgabe)   MIT-Lizenz          https://github.com/rhasspy/piper"
        echo "  enthält espeak-ng     GPL-3.0-or-later    https://github.com/espeak-ng/espeak-ng"
        echo "  und ONNX Runtime      MIT-Lizenz          https://github.com/microsoft/onnxruntime"
        echo "Modelle                 https://huggingface.co/rhasspy/piper-voices"
        local f base
        for f in "$ZIEL"/stimmen/*.onnx; do
            [ -f "$f" ] || continue
            base="$(basename "$f" .onnx)"
            case "$base" in
                de_DE-thorsten-high) echo "  $base: CC0 (gemeinfrei), https://github.com/thorstenMueller/Thorsten-Voice" ;;
                de_DE-kerstin-low)   echo "  $base: CC0 (gemeinfrei)" ;;
                en_GB-cori-medium)   echo "  $base: Public Domain" ;;
                en_US-joe-medium)    echo "  $base: CC0 (gemeinfrei)" ;;
                *)                   echo "  $base" ;;
            esac
        done
        echo ""
        echo "Entfernen: Tux-Wetter-Stimme-installieren.sh --entfernen"
    } > "$ZIEL/LIZENZEN.txt"
}

# speech-dispatcher für alle in $ZIEL/stimmen vorhandenen Piper-Stimmen konfigurieren
# (kompatibel mit stimmen.sh aus den Widget-Einstellungen; andere Stimmen bleiben erhalten)
speechd_konfigurieren() {
    case "$ZIEL" in
        *\'*|*\"*|*\\*|*\$*|*\`*|*$'\n'*) fehler "Pfad enthält unzulässige Zeichen: $ZIEL" ;;
    esac
    local vorhanden=() hat_de="" hat_en="" f base sp var
    # Bekannte Stimmen in fester Reihenfolge zuerst (Thorsten als DefaultVoice), danach ggf. weitere de/en-Stimmen
    local bekannt
    for bekannt in de_DE-thorsten-high de_DE-kerstin-low en_GB-cori-medium en_US-joe-medium; do
        if [ -f "$ZIEL/stimmen/$bekannt.onnx" ] && [ -f "$ZIEL/stimmen/$bekannt.onnx.json" ]; then
            vorhanden+=("$bekannt")
            case "$bekannt" in
                de_*) hat_de=1 ;;
                en_*) hat_en=1 ;;
            esac
        fi
    done
    for f in "$ZIEL"/stimmen/*.onnx; do
        [ -f "$f" ] && [ -f "$f.json" ] || continue
        base="$(basename "$f" .onnx)"
        case "$base" in
            de_DE-thorsten-high|de_DE-kerstin-low|en_GB-cori-medium|en_US-joe-medium) continue ;;
            de_*) hat_de=1; vorhanden+=("$base") ;;
            en_*) hat_en=1; vorhanden+=("$base") ;;
        esac
    done
    if [ "${#vorhanden[@]}" -eq 0 ]; then
        block_entfernen || fehler "speechd.conf liess sich nicht bereinigen."
        rm -f "$SPD/modules/$MODUL.conf"
        rmdir "$SPD/modules" "$SPD" 2>/dev/null || true
        rm -rf "$ZIEL"
        return 0
    fi
    lizenzen_schreiben
    mkdir -p "$SPD/modules"
    {
        cat <<EOF
# Piper mit natürlichen Stimmen für Tux-Wetter (von Tux-Wetter-Stimme-installieren.sh angelegt)
Debug 0
GenericExecuteSynth "printf %s \'\$DATA\' | \'$ZIEL/sprechen.sh\' \'\$VOICE\' \'\$RATE\' \'\$VOLUME\'"
GenericCmdDependency "$ZIEL/piper/piper"
# Sicherheit: speech-dispatcher setzt den Text in einen Shell-Befehl ein. Alle Zeichen, mit denen die
# Shell etwas anfangen kann, werden vorher durch Leerzeichen ersetzt; sonst liessen sich über einen
# vorgelesenen Text (Warnung, Ortsname, Webseite mit Orca) Befehle einschleusen.
GenericStripPunctChars "\$\`\\\\\"\';|&<>()[]{}*?~#!"
# Umlaute als UTF-8 an Piper geben (sonst wandelt speech-dispatcher sie in Latin-1 um)
GenericDefaultCharset "utf-8"
EOF
        [ -n "$hat_de" ] && echo 'GenericLanguage "de" "de" "utf-8"'
        [ -n "$hat_en" ] && echo 'GenericLanguage "en" "en" "utf-8"'
        cat <<EOF
GenericRateAdd 0
GenericRateMultiply 1
GenericVolumeAdd 0
GenericVolumeMultiply 1
EOF
        for base in "${vorhanden[@]}"; do
            sp="${base%%_*}"
            case "$base" in
                *kerstin*|*cori*) var="FEMALE1" ;;
                *) var="MALE1" ;;
            esac
            echo "AddVoice \"$sp\" \"$var\" \"$base\""
        done
        echo "DefaultVoice \"${vorhanden[0]}\""
    } > "$SPD/modules/$MODUL.conf"

    local konf="$SPD/speechd.conf" syskonf="" block tmp_k
    [ -f /etc/speech-dispatcher/speechd.conf ] && syskonf="/etc/speech-dispatcher/speechd.conf"
    block_entfernen || fehler "speechd.conf liess sich nicht bereinigen."
    if [ ! -f "$konf" ]; then
        if [ -n "$syskonf" ]; then
            # LogLevel 1 verhindert, dass speech-dispatcher.log auf /run/user im Langzeitbetrieb vollläuft
            { echo "$ANGELEGT"; sed -E 's/^[[:space:]]*LogLevel[[:space:]]+[0-9]+/LogLevel 1/' "$syskonf"; } > "$konf"
        else
            { echo "$ANGELEGT"; echo "LogLevel 1"; } > "$konf"
        fi
    fi
    block="$(mktemp)" || fehler "Temporäre Datei nicht anlegbar."
    {
        echo "$NEU_ANFANG"
        if ! grep -qE '^[[:space:]]*AddModule' "$konf"; then
            local m standard=""
            for m in espeak-ng espeak festival flite pico; do
                if gibt_es /usr/lib*/speech-dispatcher-modules/sd_$m /usr/lib/*/speech-dispatcher-modules/sd_$m /usr/libexec/speech-dispatcher-modules/sd_$m; then
                    echo "AddModule \"$m\" \"sd_$m\" \"$m.conf\""
                    if ! grep -qE '^[[:space:]]*DefaultModule' "$konf" && [ -z "$standard" ]; then
                        standard="$m"
                        echo "DefaultModule $m"
                    fi
                fi
            done
        fi
        echo "AddModule \"$MODUL\" \"sd_generic\" \"$MODUL.conf\""
        if [ -n "$hat_de" ] && ! grep -qE '^[[:space:]]*LanguageDefaultModule[[:space:]]+("de"|de)([[:space:]]|$)' "$konf"; then
            echo "LanguageDefaultModule \"de\" \"$MODUL\""
        fi
        if [ -n "$hat_en" ] && ! grep -qE '^[[:space:]]*LanguageDefaultModule[[:space:]]+("en"|en)([[:space:]]|$)' "$konf"; then
            echo "LanguageDefaultModule \"en\" \"$MODUL\""
        fi
        echo "$NEU_ENDE"
    } > "$block"
    if grep -qE '^[[:space:]]*Include' "$konf"; then
        tmp_k="$(mktemp "$SPD/.speechd.tmp.XXXXXX")" || { rm -f "$block"; fehler "Temporäre Datei nicht anlegbar."; }
        if awk -v block="$block" '!fertig && /^[[:space:]]*Include/ { while ((getline z < block) > 0) print z; fertig = 1 } { print }' \
            "$konf" > "$tmp_k"; then
            mv -f "$tmp_k" "$konf"
        else
            rm -f "$tmp_k" "$block"
            fehler "speechd.conf liess sich nicht aktualisieren."
        fi
    else
        [ -s "$konf" ] && [ "$(tail -c 1 "$konf" | wc -l)" -eq 0 ] && printf '\n' >> "$konf"
        cat "$block" >> "$konf"
    fi
    rm -f "$block"
}

# ════ Entfernen ════
if [ "${1:-}" = "--entfernen" ]; then
    frage "Die Stimme Thorsten für $NAME entfernen? Andere installierte Stimmen bleiben erhalten." || exit 0
    sperren
    rm -f "$ZIEL/stimmen/$STIMME.onnx" "$ZIEL/stimmen/$STIMME.onnx.json" "$ZIEL/stimmen/$STIMME.MODEL_CARD"
    speechd_konfigurieren
    entsperren
    spd_neu
    if frage "Entfernt. Plasma jetzt neu laden, damit $NAME die Änderung übernimmt? (Der Desktop verschwindet kurz.)"; then
        plasma_neu
    fi
    info "Die Stimme Thorsten ist entfernt."
    exit 0
fi

# ════ Voraussetzungen ════
case "$(uname -m)" in
    x86_64) PAKET="piper_linux_x86_64.tar.gz" ;;
    aarch64|arm64) PAKET="piper_linux_aarch64.tar.gz" ;;
    *) fehler "Piper gibt es nur für 64-Bit-PCs (x86_64) und ARM64. Dieser Rechner ist: $(uname -m)." ;;
esac
if command -v curl >/dev/null; then LADEN() { curl -fL --retry 2 --connect-timeout 20 -sS -o "$1" "$2"; }
elif command -v wget >/dev/null; then LADEN() { wget -q -O "$1" "$2"; }
else fehler "Zum Herunterladen fehlt curl oder wget."; fi
command -v sha256sum >/dev/null || fehler "Das Programm sha256sum fehlt (Paket coreutils)."

# speech-dispatcher (die Sprachausgabe des Systems) und sein allgemeines Modul
if ! command -v speech-dispatcher >/dev/null || ! command -v spd-say >/dev/null; then
    fehler "Es fehlt speech-dispatcher, die Sprachausgabe des Systems. Bitte zuerst installieren:

  Fedora:              sudo dnf install speech-dispatcher speech-dispatcher-utils
  Fedora Atomic/Bazzite: rpm-ostree install speech-dispatcher speech-dispatcher-utils (dann neu starten)
  Debian/Ubuntu:       sudo apt install speech-dispatcher
  Arch:                sudo pacman -S speech-dispatcher

Danach dieses Programm noch einmal starten."
fi
gibt_es /usr/lib*/speech-dispatcher-modules/sd_generic /usr/lib/*/speech-dispatcher-modules/sd_generic /usr/libexec/speech-dispatcher-modules/sd_generic || fehler "Im installierten speech-dispatcher fehlt das Modul sd_generic. Es gehört normalerweise zum Paket speech-dispatcher."
SYSTEMKONF="$(ls /etc/speech-dispatcher/speechd.conf 2>/dev/null | head -1)"

# Abspielen: PipeWire, PulseAudio oder ALSA
SPIELER="$(command -v pw-play || command -v paplay || command -v aplay || true)"
[ -n "$SPIELER" ] || fehler "Zum Abspielen fehlt pw-play (PipeWire), paplay (PulseAudio) oder aplay (ALSA)."

# Qt-Sprachausgabe für Tux-Wetter (ohne sie erscheint der Lautsprecher-Knopf nicht)
QT_FEHLT=""
if ! gibt_es /usr/lib*/qt6/qml/QtTextToSpeech /usr/lib/*/qt6/qml/QtTextToSpeech \
   || ! gibt_es /usr/lib*/qt6/plugins/texttospeech/*speechd* /usr/lib/*/qt6/plugins/texttospeech/*speechd*; then
    QT_FEHLT="

Achtung: Die Qt-Sprachausgabe für $NAME scheint zu fehlen; ohne sie zeigt $NAME keinen Lautsprecher-Knopf. Bitte zusätzlich installieren:
  Fedora:              sudo dnf install qt6-qtspeech qt6-qtspeech-speechd
  Fedora Atomic/Bazzite: rpm-ostree install qt6-qtspeech qt6-qtspeech-speechd
  Debian/Ubuntu:       sudo apt install qml6-module-qttexttospeech qt6-speech-speechd-plugin
  Arch:                sudo pacman -S qt6-speech"
fi

frage "Die natürliche Stimme „Thorsten“ für das Vorlesen in $NAME einrichten?

Dafür werden etwa 140 MB heruntergeladen: die Sprachausgabe Piper (GitHub, MIT-Lizenz) und die Stimme Thorsten (Hugging Face, CC0). Alles bleibt in deinem Benutzerordner; Root-Rechte sind nicht nötig.$QT_FEHLT" || exit 0

# ════ Herunterladen und prüfen ════
sperren
TMP="$(mktemp -d)" || fehler "Temporärer Ordner liess sich nicht anlegen."
trap 'rm -rf "$TMP"' EXIT
hinweis "Lade Piper und die Stimme Thorsten herunter (etwa 140 MB) …"
laden_pruefen() {  # Datei-Name, Adresse
    LADEN "$TMP/$1" "$2" || fehler "Herunterladen fehlgeschlagen: $2
Bitte die Internetverbindung prüfen und es noch einmal versuchen."
    local soll="${PRUEFSUMME[$1]}" ist
    ist="$(sha256sum "$TMP/$1" | cut -d' ' -f1)"
    [ "$ist" = "$soll" ] || fehler "Die Datei $1 ist nicht die erwartete (Prüfsumme stimmt nicht). Aus Sicherheitsgründen wird nichts eingerichtet."
}
laden_pruefen "$PAKET" "$PIPER_URL/$PAKET"
laden_pruefen "$STIMME.onnx" "$STIMME_URL/$STIMME.onnx?download=true"
laden_pruefen "$STIMME.onnx.json" "$STIMME_URL/$STIMME.onnx.json?download=true"
LADEN "$TMP/MODEL_CARD" "$STIMME_URL/MODEL_CARD?download=true" || true

# ════ Einrichten ════
# Erst vollständig im temporären Ordner aufbauen, damit bei einem Fehler eine vorhandene Installation bleibt
NEU="$TMP/neu"
mkdir -p "$NEU/stimmen" || fehler "Der Arbeitsordner lässt sich nicht anlegen."
tar -xzf "$TMP/$PAKET" -C "$NEU" || fehler "Piper liess sich nicht entpacken."
[ -x "$NEU/piper/piper" ] || fehler "Nach dem Entpacken fehlt das Programm piper."
mv "$TMP/$STIMME.onnx" "$TMP/$STIMME.onnx.json" "$NEU/stimmen/" || fehler "Stimme liess sich nicht vorbereiten."
[ -f "$TMP/MODEL_CARD" ] && mv "$TMP/MODEL_CARD" "$NEU/stimmen/$STIMME.MODEL_CARD" || true

# Startskript für speech-dispatcher: liest den Text von stdin und spielt ihn ab
cat > "$NEU/sprechen.sh" <<'EOF'
#!/bin/bash
# Piper für speech-dispatcher (Modul sd_generic). $1 Stimme, $2 Tempo -1…1, $3 Lautstärke -1…1
Z="$(cd "$(dirname "$0")" && pwd)"
name="$(basename -- "${1:-}")"
stimme="$Z/stimmen/$name.onnx"
if [ -z "$name" ] || [ ! -f "$stimme" ]; then
    stimme="$(ls -1 "$Z"/stimmen/*.onnx 2>/dev/null | head -1)"
fi
[ -f "$stimme" ] || exit 1
# Tempo +1 = anderthalbmal so schnell, -1 = halb so schnell
laenge=$(LC_ALL=C awk -v r="${2:-0}" 'BEGIN { r += 0; printf "%.3f", (r >= 0 ? 1 / (1 + 0.5 * r) : 1 - r) }')
lautstaerke=$(LC_ALL=C awk -v v="${3:-0}" 'BEGIN { v += 0; x = (v + 1) / 2; if (x < 0.05) x = 0.05; if (x > 1) x = 1; printf "%.2f", x }')
rate=$(grep -o '"sample_rate": *[0-9]*' "$stimme.json" | head -1 | grep -o '[0-9]*$'); rate="${rate:-22050}"
if command -v pw-play >/dev/null; then
    spielen() { pw-play --raw --rate "$rate" --channels 1 --format s16 --volume "$lautstaerke" -; }
elif command -v paplay >/dev/null; then
    spielen() { paplay --raw --rate="$rate" --channels=1 --format=s16le --volume="$(LC_ALL=C awk -v x="$lautstaerke" 'BEGIN { printf "%d", x * 65536 }')"; }
else
    spielen() { aplay -q -t raw -r "$rate" -f S16_LE -c 1 -; }
fi
"$Z/piper/piper" --model "$stimme" --length_scale "$laenge" --sentence_silence 0.25 --output-raw 2>/dev/null | spielen
EOF
chmod +x "$NEU/sprechen.sh"
# Bestehende andere Stimmen in $ZIEL/stimmen behalten; nur Piper und Thorsten sicher aktualisieren
mkdir -p "$ZIEL/stimmen" || fehler "Der Ordner $ZIEL lässt sich nicht anlegen."
PIPER_TMP="$ZIEL/piper.neu.$$"
PIPER_ALT="$ZIEL/piper.alt.$$"
rm -rf "$PIPER_TMP" "$PIPER_ALT"
cp -a "$NEU/piper" "$PIPER_TMP" || { rm -rf "$PIPER_TMP"; fehler "Piper liess sich nicht einrichten."; }
if [ -d "$ZIEL/piper" ]; then
    mv "$ZIEL/piper" "$PIPER_ALT" || { rm -rf "$PIPER_TMP"; fehler "Piper liess sich nicht einrichten."; }
fi
if mv "$PIPER_TMP" "$ZIEL/piper"; then
    rm -rf "$PIPER_ALT"
else
    [ -d "$PIPER_ALT" ] && mv "$PIPER_ALT" "$ZIEL/piper"
    rm -rf "$PIPER_TMP"
    fehler "Piper liess sich nicht einrichten."
fi
mv -f "$NEU/stimmen/$STIMME.onnx" "$NEU/stimmen/$STIMME.onnx.json" "$ZIEL/stimmen/" || fehler "Stimme liess sich nicht speichern."
[ -f "$NEU/stimmen/$STIMME.MODEL_CARD" ] && mv -f "$NEU/stimmen/$STIMME.MODEL_CARD" "$ZIEL/stimmen/" || true
mv -f "$NEU/sprechen.sh" "$ZIEL/sprechen.sh" || fehler "Startskript liess sich nicht speichern."

speechd_konfigurieren
entsperren
spd_neu

# ════ Probe ════
PROBE="Hallo, ich bin Thorsten. Ab jetzt lese ich dir in Tux-Wetter das Wetter vor."
if [ -n "$TEST" ]; then
    echo "Probe übersprungen (Test)"
else
    timeout 60 spd-say -w -o "$MODUL" -l de "$PROBE" 2>/dev/null 9>&- || true
fi

if frage "Thorsten ist eingerichtet – hast du ihn eben gehört?

Damit $NAME die neue Stimme kennt, muss Plasma neu geladen werden. Jetzt neu laden? (Der Desktop verschwindet kurz; offene Programme bleiben offen.)"; then
    plasma_neu
fi
info "Fertig! $NAME liest jetzt mit Thorsten vor: Lautsprecher oben rechts auf der Karte.

In den Einstellungen von $NAME unter „Vorlesen“ lassen sich Stimme, Tempo und Lautstärke ändern.
Entfernen: dieses Programm mit --entfernen starten.$QT_FEHLT"
