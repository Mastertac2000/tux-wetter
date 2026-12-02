#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 R.Bruns
# SPDX-License-Identifier: GPL-3.0-or-later
#
# Natürliche Stimmen (Piper) für Tux-Wetter verwalten – wird aus den Widget-Einstellungen aufgerufen.
# Ohne Root-Rechte, nur für den eigenen Benutzer unter ~/.local/share/tux-wetter-stimme.
#
# Aufruf:
#   bash stimmen.sh status
#   bash stimmen.sh installieren <stimmen-id>
#   bash stimmen.sh entfernen <stimmen-id>

set -u
ZIEL="${XDG_DATA_HOME:-$HOME/.local/share}/tux-wetter-stimme"
SPD="${XDG_CONFIG_HOME:-$HOME/.config}/speech-dispatcher"
MODUL="tuxwetter-piper"
ANFANG="# >>> Tux-Wetter: Natürliche Stimmen (Piper) – von Tux-Wetter eingetragen"
ENDE="# <<< Tux-Wetter: Natürliche Stimmen"
# Ältere Markierungen von Tux-Wetter-Stimme-installieren.sh ebenfalls sauber erkennen
ALT_ANFANG="# >>> Tux-Wetter: Stimme Thorsten (Piper) – von Tux-Wetter-Stimme-installieren.sh eingetragen"
ALT_ENDE="# <<< Tux-Wetter: Stimme Thorsten"
ANGELEGT="# Tux-Wetter: Datei von Tux-Wetter angelegt"
ALT_ANGELEGT="# Tux-Wetter: Datei von Tux-Wetter-Stimme-installieren.sh angelegt"

PIPER_URL="https://github.com/rhasspy/piper/releases/download/2023.11.14-2"
HF_BASIS="https://huggingface.co/rhasspy/piper-voices/resolve/v1.0.0"

# Erlaubte Stimmen (nur gemeinfreie CC0-/Public-Domain-Stimmen mit geprüfter SHA-256-Prüfsumme)
STIMMEN_LISTE=(
    "de_DE-thorsten-high"
    "de_DE-kerstin-low"
    "en_GB-cori-medium"
    "en_US-joe-medium"
)

declare -A PFAD=(
    [de_DE-thorsten-high]="de/de_DE/thorsten/high"
    [de_DE-kerstin-low]="de/de_DE/kerstin/low"
    [en_GB-cori-medium]="en/en_GB/cori/medium"
    [en_US-joe-medium]="en/en_US/joe/medium"
)
declare -A SPRACHE=(
    [de_DE-thorsten-high]="de"
    [de_DE-kerstin-low]="de"
    [en_GB-cori-medium]="en"
    [en_US-joe-medium]="en"
)
declare -A VARIANTE=(
    [de_DE-thorsten-high]="MALE1"
    [de_DE-kerstin-low]="FEMALE1"
    [en_GB-cori-medium]="FEMALE1"
    [en_US-joe-medium]="MALE1"
)
declare -A LIZENZ=(
    [de_DE-thorsten-high]="CC0 (gemeinfrei) – https://github.com/thorstenMueller/Thorsten-Voice"
    [de_DE-kerstin-low]="CC0 (gemeinfrei) – https://github.com/rhasspy/dataset-voice-kerstin"
    [en_GB-cori-medium]="Public Domain (LibriVox) – https://librivox.org"
    [en_US-joe-medium]="CC0 (gemeinfrei) – https://github.com/NabuCasa/voice-datasets"
)
declare -A SHA_ONNX=(
    [de_DE-thorsten-high]="9df1c43c61149ef9b39e618e2b861fbe41e1fcea9390b2dac62e8761573ea4f1"
    [de_DE-kerstin-low]="d352a7641892cebf2903859af94e9ba81a141110215fe3943bcda7f7da401b7a"
    [en_GB-cori-medium]="1899f98e5fb8310154f3c2973f4b8a929ba7245e722b3d3a85680b833d95f10d"
    [en_US-joe-medium]="58afce0321b8d9c46d7cdf9c16500cc55a793b4220212dba6b70fb788b3baf06"
)
declare -A SHA_JSON=(
    [de_DE-thorsten-high]="6de734444e4c3f9e33b7ebe2746dbc19b71e85f613e79c65acf623200b99a76a"
    [de_DE-kerstin-low]="56e708556b7b9b7a53c4f8957e021421e69f11a600962bba554cffbe72cf2d47"
    [en_GB-cori-medium]="e262c16d7f192f69d4edd6b4ef8a5915379e67495fcc402f1ab15eeb33da3d36"
    [en_US-joe-medium]="3d6d5410b3795cb1950595247ef8f06190719e6fdbfa3a2356d8ec368e1aad33"
)
declare -A SHA_PIPER=(
    [piper_linux_x86_64.tar.gz]="a50cb45f355b7af1f6d758c1b360717877ba0a398cc8cbe6d2a7a3a26e225992"
    [piper_linux_aarch64.tar.gz]="fea0fd2d87c54dbc7078d0f878289f404bd4d6eea6e7444a77835d1537ab88eb"
)

gibt_es() {
    local f
    for f in "$@"; do [ -e "$f" ] && return 0; done
    return 1
}

json_text() {
    printf '%s' "$1" | sed 's/\\/\\\\/g; s/"/\\"/g' | tr '\n' ' '
}

voraussetzungen_fehler() {
    case "$(uname -m)" in
        x86_64|aarch64|arm64) ;;
        *) printf 'arch:%s' "$(uname -m)"; return 0 ;;
    esac
    if ! command -v curl >/dev/null && ! command -v wget >/dev/null; then
        printf 'download'; return 0
    fi
    if ! command -v sha256sum >/dev/null; then
        printf 'sha256sum'; return 0
    fi
    if ! command -v speech-dispatcher >/dev/null; then
        printf 'speechd'; return 0
    fi
    if ! gibt_es /usr/lib*/speech-dispatcher-modules/sd_generic /usr/lib/*/speech-dispatcher-modules/sd_generic /usr/libexec/speech-dispatcher-modules/sd_generic; then
        printf 'sd_generic'; return 0
    fi
    if ! command -v pw-play >/dev/null && ! command -v paplay >/dev/null && ! command -v aplay >/dev/null; then
        printf 'player'; return 0
    fi
    return 1
}

status_ausgeben() {
    local fehler=""
    fehler="$(voraussetzungen_fehler || true)"
    local piper="false"
    [ -x "$ZIEL/piper/piper" ] && piper="true"
    local arr="" s
    for s in "${STIMMEN_LISTE[@]}"; do
        if [ -f "$ZIEL/stimmen/$s.onnx" ] && [ -f "$ZIEL/stimmen/$s.onnx.json" ]; then
            [ -n "$arr" ] && arr="$arr,"
            arr="$arr\"$s\""
        fi
    done
    local ok="true"
    [ -n "$fehler" ] && ok="false"
    printf '{"ok":%s,"fehler":"%s","piper":%s,"installiert":[%s]}\n' \
        "$ok" "$(json_text "$fehler")" "$piper" "$arr"
}

abbruch() {
    printf '%s\n' "$1" >&2
    exit 1
}

ist_gueltig() {
    local s
    for s in "${STIMMEN_LISTE[@]}"; do
        [ "$s" = "$1" ] && return 0
    done
    return 1
}

laden() {
    if command -v curl >/dev/null; then
        curl -fL --retry 2 --connect-timeout 20 -sS -o "$1" "$2"
    else
        wget -q -O "$1" "$2"
    fi
}

laden_pruefen() {
    local ziel="$1" url="$2" soll="$3" name="$4"
    laden "$ziel" "$url" || abbruch "Herunterladen fehlgeschlagen: $name"
    local ist
    ist="$(sha256sum "$ziel" | cut -d' ' -f1)"
    [ "$ist" = "$soll" ] || abbruch "Prüfsumme stimmt nicht für $name"
}

spd_neu() {
    pkill -u "$(id -u)" -x speech-dispatch 2>/dev/null || true
    pkill -u "$(id -u)" -f '^/usr/bin/speech-dispatcher' 2>/dev/null || true
    sleep 1
}

block_entfernen_paar() {
    local datei="$1" anfang="$2" ende="$3"
    if grep -qxF "$anfang" "$datei" && grep -qxF "$ende" "$datei"; then
        local tmp_b
        tmp_b="$(mktemp "$(dirname "$datei")/.speechd.tmp.XXXXXX")" || return 1
        if awk -v a="$anfang" -v e="$ende" '
            $0 == a { drin = 1; next }
            drin && $0 == e { drin = 0; next }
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
    block_entfernen_paar "$datei" "$ALT_ANFANG" "$ALT_ENDE" || return 1
    if grep -qxF "$ANGELEGT" "$datei" || grep -qxF "$ALT_ANGELEGT" "$datei"; then
        local ohne_marker
        ohne_marker="$(mktemp)" || return 1
        grep -vxF "$ANGELEGT" "$datei" | grep -vxF "$ALT_ANGELEGT" > "$ohne_marker" || true
        local syskonf=""
        [ -f /etc/speech-dispatcher/speechd.conf ] && syskonf="/etc/speech-dispatcher/speechd.conf"
        if [ ! -s "$ohne_marker" ] || { [ -n "$syskonf" ] && cmp -s "$ohne_marker" "$syskonf"; }; then
            rm -f "$datei"
        fi
        rm -f "$ohne_marker"
    fi
}

sprechen_schreiben() {
    local ziel_skript="$1"
    cat > "$ziel_skript" <<'EOF'
#!/bin/bash
# Piper für speech-dispatcher (Modul sd_generic). $1 Stimme, $2 Tempo -1…1, $3 Lautstärke -1…1
Z="$(cd "$(dirname "$0")" && pwd)"
name="$(basename -- "${1:-}")"
stimme="$Z/stimmen/$name.onnx"
if [ -z "$name" ] || [ ! -f "$stimme" ]; then
    stimme="$(ls -1 "$Z"/stimmen/*.onnx 2>/dev/null | head -1)"
fi
[ -f "$stimme" ] || exit 1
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
    chmod +x "$ziel_skript"
}

lizenzen_schreiben() {
    {
        echo "Eingerichtet von Tux-Wetter am $(date +%Y-%m-%d)"
        echo ""
        echo "Piper (Sprachausgabe)   MIT-Lizenz          https://github.com/rhasspy/piper"
        echo "  enthält espeak-ng     GPL-3.0-or-later    https://github.com/espeak-ng/espeak-ng"
        echo "  und ONNX Runtime      MIT-Lizenz          https://github.com/microsoft/onnxruntime"
        echo "Modelle                 https://huggingface.co/rhasspy/piper-voices"
        local s
        for s in "${STIMMEN_LISTE[@]}"; do
            if [ -f "$ZIEL/stimmen/$s.onnx" ]; then
                echo "  $s: ${LIZENZ[$s]}"
            fi
        done
    } > "$ZIEL/LIZENZEN.txt"
}

speechd_konfigurieren() {
    local vorhanden=() hat_de="" hat_en="" s
    for s in "${STIMMEN_LISTE[@]}"; do
        if [ -f "$ZIEL/stimmen/$s.onnx" ] && [ -f "$ZIEL/stimmen/$s.onnx.json" ]; then
            vorhanden+=("$s")
            [ "${SPRACHE[$s]}" = "de" ] && hat_de=1
            [ "${SPRACHE[$s]}" = "en" ] && hat_en=1
        fi
    done

    if [ "${#vorhanden[@]}" -eq 0 ]; then
        block_entfernen || abbruch "speechd.conf liess sich nicht bereinigen"
        rm -f "$SPD/modules/$MODUL.conf"
        rmdir "$SPD/modules" "$SPD" 2>/dev/null || true
        rm -rf "$ZIEL"
        return 0
    fi

    case "$ZIEL" in
        *\'*|*\"*|*\\*|*\$*|*\`*|*$'\n'*) abbruch "Pfad enthält unzulässige Zeichen: $ZIEL" ;;
    esac
    lizenzen_schreiben
    mkdir -p "$SPD/modules"
    {
        cat <<EOF
# Piper mit natürlichen Stimmen für Tux-Wetter (von Tux-Wetter angelegt)
Debug 0
GenericExecuteSynth "printf %s \'\$DATA\' | \'$ZIEL/sprechen.sh\' \'\$VOICE\' \'\$RATE\' \'\$VOLUME\'"
GenericCmdDependency "$ZIEL/piper/piper"
GenericStripPunctChars "\$\`\\\\\"\';|&<>()[]{}*?~#!"
GenericDefaultCharset "utf-8"
EOF
        [ -n "$hat_de" ] && echo "GenericLanguage \"de\" \"de\" \"utf-8\""
        [ -n "$hat_en" ] && echo "GenericLanguage \"en\" \"en\" \"utf-8\""
        cat <<EOF
GenericRateAdd 0
GenericRateMultiply 1
GenericVolumeAdd 0
GenericVolumeMultiply 1
EOF
        for s in "${vorhanden[@]}"; do
            echo "AddVoice \"${SPRACHE[$s]}\" \"${VARIANTE[$s]}\" \"$s\""
        done
        echo "DefaultVoice \"${vorhanden[0]}\""
    } > "$SPD/modules/$MODUL.conf"

    local konf="$SPD/speechd.conf"
    block_entfernen || abbruch "speechd.conf liess sich nicht bereinigen"
    if [ ! -f "$konf" ]; then
        if [ -f /etc/speech-dispatcher/speechd.conf ]; then
            # LogLevel 1 verhindert, dass speech-dispatcher.log auf /run/user im Langzeitbetrieb vollläuft
            { echo "$ANGELEGT"; sed -E 's/^[[:space:]]*LogLevel[[:space:]]+[0-9]+/LogLevel 1/' /etc/speech-dispatcher/speechd.conf; } > "$konf"
        else
            { echo "$ANGELEGT"; echo "LogLevel 1"; } > "$konf"
        fi
    fi

    local block
    block="$(mktemp)" || abbruch "Temporäre Datei nicht anlegbar"
    {
        echo "$ANFANG"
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
        # Bestehende LanguageDefaultModule-Einträge des Benutzers (z. B. ein eigenes piper-Modul) nicht überschreiben
        if [ -n "$hat_de" ] && ! grep -qE '^[[:space:]]*LanguageDefaultModule[[:space:]]+("de"|de)([[:space:]]|$)' "$konf"; then
            echo "LanguageDefaultModule \"de\" \"$MODUL\""
        fi
        if [ -n "$hat_en" ] && ! grep -qE '^[[:space:]]*LanguageDefaultModule[[:space:]]+("en"|en)([[:space:]]|$)' "$konf"; then
            echo "LanguageDefaultModule \"en\" \"$MODUL\""
        fi
        echo "$ENDE"
    } > "$block"

    if grep -qE '^[[:space:]]*Include' "$konf"; then
        local tmp_k
        tmp_k="$(mktemp "$SPD/.speechd.tmp.XXXXXX")" || { rm -f "$block"; abbruch "Temporäre Datei nicht anlegbar"; }
        if awk -v block="$block" '!fertig && /^[[:space:]]*Include/ { while ((getline z < block) > 0) print z; fertig = 1 } { print }' \
            "$konf" > "$tmp_k"; then
            mv -f "$tmp_k" "$konf"
        else
            rm -f "$tmp_k" "$block"
            abbruch "speechd.conf liess sich nicht aktualisieren"
        fi
    else
        [ -s "$konf" ] && [ "$(tail -c 1 "$konf" | wc -l)" -eq 0 ] && printf '\n' >> "$konf"
        cat "$block" >> "$konf"
    fi
    rm -f "$block"
}

TMP_ARBEIT=""
aufraeumen() {
    [ -n "${TMP_ARBEIT:-}" ] && rm -rf "$TMP_ARBEIT"
}
trap aufraeumen EXIT
trap 'aufraeumen; exit 130' INT
trap 'aufraeumen; exit 143' TERM

sperren() {
    command -v flock >/dev/null || return 0
    local lock="${XDG_RUNTIME_DIR:-/tmp}/tux-wetter-stimmen-$(id -u).lock"
    exec 9>"$lock" || abbruch "Sperrdatei nicht anlegbar"
    flock -n 9 || abbruch "Ein anderer Vorgang für die Stimmen läuft bereits"
}

entsperren() {
    exec 9>&- 2>/dev/null || true
}

installieren() {
    local id="$1"
    ist_gueltig "$id" || abbruch "Unbekannte Stimme: $id"
    sperren
    local vor_fehler=""
    vor_fehler="$(voraussetzungen_fehler || true)"
    [ -z "$vor_fehler" ] || abbruch "Voraussetzung fehlt: $vor_fehler"

    TMP_ARBEIT="$(mktemp -d)" || abbruch "Temporärer Ordner nicht anlegbar"
    local tmp="$TMP_ARBEIT"

    # Alle Downloads und Prüfungen zuerst im temporären Ordner erledigen; erst wenn alles
    # vollständig und geprüft ist, ins Zielverzeichnis übernehmen
    local piper_neu=""
    if [ ! -x "$ZIEL/piper/piper" ]; then
        local paket
        case "$(uname -m)" in
            x86_64) paket="piper_linux_x86_64.tar.gz" ;;
            aarch64|arm64) paket="piper_linux_aarch64.tar.gz" ;;
            *) abbruch "Nicht unterstützte Architektur: $(uname -m)" ;;
        esac
        laden_pruefen "$tmp/$paket" "$PIPER_URL/$paket" "${SHA_PIPER[$paket]}" "$paket"
        mkdir -p "$tmp/entpackt"
        tar -xzf "$tmp/$paket" -C "$tmp/entpackt" || abbruch "Piper liess sich nicht entpacken"
        [ -x "$tmp/entpackt/piper/piper" ] || abbruch "Nach dem Entpacken fehlt das Programm piper"
        piper_neu=1
    fi

    local url_basis="$HF_BASIS/${PFAD[$id]}"
    laden_pruefen "$tmp/$id.onnx" "$url_basis/$id.onnx?download=true" "${SHA_ONNX[$id]}" "$id.onnx"
    laden_pruefen "$tmp/$id.onnx.json" "$url_basis/$id.onnx.json?download=true" "${SHA_JSON[$id]}" "$id.onnx.json"
    laden "$tmp/MODEL_CARD" "$url_basis/MODEL_CARD?download=true" || true

    mkdir -p "$ZIEL/stimmen" || abbruch "Ordner $ZIEL lässt sich nicht anlegen"
    if [ -n "$piper_neu" ]; then
        local piper_tmp="$ZIEL/piper.neu.$$" piper_alt="$ZIEL/piper.alt.$$"
        rm -rf "$piper_tmp" "$piper_alt"
        cp -a "$tmp/entpackt/piper" "$piper_tmp" || { rm -rf "$piper_tmp"; abbruch "Piper liess sich nicht einrichten"; }
        if [ -d "$ZIEL/piper" ]; then
            mv "$ZIEL/piper" "$piper_alt" || { rm -rf "$piper_tmp"; abbruch "Piper liess sich nicht einrichten"; }
        fi
        if mv "$piper_tmp" "$ZIEL/piper"; then
            rm -rf "$piper_alt"
        else
            [ -d "$piper_alt" ] && mv "$piper_alt" "$ZIEL/piper"
            rm -rf "$piper_tmp"
            abbruch "Piper liess sich nicht einrichten"
        fi
    fi
    sprechen_schreiben "$ZIEL/sprechen.sh"
    mv -f "$tmp/$id.onnx" "$tmp/$id.onnx.json" "$ZIEL/stimmen/" || abbruch "Stimme liess sich nicht speichern"
    [ -f "$tmp/MODEL_CARD" ] && mv -f "$tmp/MODEL_CARD" "$ZIEL/stimmen/$id.MODEL_CARD" || true

    speechd_konfigurieren
    entsperren
    spd_neu
    status_ausgeben
}

entfernen() {
    local id="$1"
    ist_gueltig "$id" || abbruch "Unbekannte Stimme: $id"
    sperren
    rm -f "$ZIEL/stimmen/$id.onnx" "$ZIEL/stimmen/$id.onnx.json" "$ZIEL/stimmen/$id.MODEL_CARD"
    speechd_konfigurieren
    entsperren
    spd_neu
    status_ausgeben
}

case "${1:-status}" in
    status) status_ausgeben ;;
    installieren) installieren "${2:-}" ;;
    entfernen) entfernen "${2:-}" ;;
    *) abbruch "Unbekannte Aktion: ${1:-}" ;;
esac
