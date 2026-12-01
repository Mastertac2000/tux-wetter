#!/usr/bin/env python3
# SPDX-FileCopyrightText: 2026 R. Bruns
# SPDX-License-Identifier: GPL-3.0-or-later
"""Erzeugt die ausführliche Anleitung von Tux-Wetter in zwei Fassungen:
  - Programm/Anleitung-2-Ausfuehrlich.md        öffentlich, ohne persönliche Daten
  - Entwicklung/Sicherung/Anleitung-2-Ausfuehrlich.md   mit Kapitel zur Sicherung und Auszug aus wiederherstellen.sh
Aufruf: python3 anleitung_erzeugen.py
Die persönlichen Werte der Sicherung liest das Programm erst beim Erzeugen aus wiederherstellen.sh;
in dieser Datei selbst stehen keine."""
import pathlib, re

WURZEL = pathlib.Path(__file__).resolve().parent.parent.parent      # Ordner Tux-Wetter
PAKET = WURZEL / "Entwicklung/package"
SICHERUNG = WURZEL / "Entwicklung/Sicherung"
# In metadata.json steht die Version als „V1.7 (KDE-Version)“ (so zeigt sie Plasma unter „Über“); hier nur die Zahl
VERSION = re.search(r'"Version": "V?([0-9]+(?:\.[0-9]+)*)', (PAKET / "metadata.json").read_text()).group(1)
DATEI = f"Tux-Wetter_v{VERSION}.plasmoid"


def kapitel(nr, titel):
    return f'<a id="k{nr}"></a>\n\n## {nr}. {titel}\n'


def anleitung(mit_sicherung):
    teile = []
    t = teile.append

    # ─────────────────────────────── Kopf ───────────────────────────────
    t(f"""# Tux-Wetter V{VERSION} (KDE-Version) – Ausführliche Anleitung

Erstellt 2026 von R. Bruns · Lizenz GPL-3.0-or-later

> **Haftungsausschluss:** Tux-Wetter ist freie Software und wird ohne jede Gewährleistung
> bereitgestellt (GPL-3.0-or-later, Abschnitte 15 und 16). Alle Wetterdaten, Vorhersagen und Warnungen
> stammen von den genannten Diensten und können falsch, unvollständig oder veraltet sein. Die Warnungen
> im Widget **ersetzen keine amtliche Unwetterwarnung**; massgebend sind die Warnungen und Anweisungen
> der Wetterdienste und Behörden.

Tux-Wetter ist ein Wetter-Widget für den KDE-Plasma-Desktop. Es zeigt das aktuelle Wetter, die
nächsten Stunden und fünf Tage Vorschau auf einer Karte im Glas-Look – mit Warnungen, gemessener
Temperatur und vielen Zusatzinfos. Es spricht Deutsch und Englisch.

> **Schnell starten:** Installieren ([Kapitel 3](#k3)), Ort suchen ([Kapitel 4](#k4)) – fertig.
> Alles Weitere kann man später nachlesen.

---

<a id="neu"></a>

## Neu in Version {VERSION}

**Neu**

- **Vorlesen für sehbehinderte Menschen:** Ein Klick auf den **Lautsprecher** oben rechts auf der Karte
  liest das Wetter vor – Ort, Wetterlage, Temperatur, Höchst- und Tiefstwert, Regen, Wind, Warnungen und
  auf Wunsch die nächsten drei Tage. Ebenso über das Rechtsklick-Menü (**Wetter vorlesen**) und ein
  eigenes Tastenkürzel. Neue Warnungen lassen sich zusammen mit der Benachrichtigung ansagen
  ([Kapitel 10](#k10)).
- **Natürliche Stimme Thorsten:** Das neue Programm `Tux-Wetter-Stimme-installieren.sh` richtet mit einem
  Doppelklick die freie Stimme Thorsten ein – ohne Administratorrechte ([Kapitel 10](#k10)).
- **Bildschirmleser:** Die Karte hat Beschreibungen für Bildschirmleser wie Orca, z. B. „14 Uhr:
  Bedeckt, 7 Grad“; Tage, Warnband und Ortswechsel lassen sich auch damit bedienen.
- **Mein Standort in der Ortsliste:** Der automatisch bestimmte Standort steht jetzt als erster Eintrag
  in der Ortsliste der Einstellungen und lässt sich dort mit ✕ ausschalten ([Kapitel 8](#k8)).

**Verbessert**

- **Übersichtlichere Einstellungen:** Alle Abschnitte mit Trennlinie und Überschrift, Erklärtexte
  einheitlich klein und grau, neuer Abschnitt **Vorlesen** ([Kapitel 11](#k11)).

**Behoben**

- WeatherAPI.com: Vor 10 Uhr morgens zeigte die Karte die Stundenwerte der vergangenen Nacht.
- Open-Meteo: Fehlte die Regenwahrscheinlichkeit des Tages, blieb die Karte leer bzw. zeigte 0 %;
  jetzt steht „–“.
- Wird der gerade gezeigte Ort aus der Liste entfernt oder der Standort ausgeschaltet, springt die
  Karte zum nächsten Ort, statt den alten Ort mit „‹ – ›“ stehen zu lassen.
- Die Warnung vor schlecht lesbaren Farben erschien auch bei der hellen Karte, wo sie nicht passt.
- Texte von Wetterdiensten und der Ortung werden nie mehr als HTML gedeutet.
- Nach einem Netzfehler fragt der nächste Versuch nur das Wetter ab, Warnungen und Zusatzdaten erst
  danach; ein Ortswechsel durch die Standortbestimmung fragt nicht mehr doppelt ab.

---

## Inhalt

[Neu in Version {VERSION}](#neu)

**Teil 1 · Loslegen**

1. [Das kann Tux-Wetter](#k1)
2. [Voraussetzungen](#k2)
3. [Installieren](#k3)
4. [In zwei Minuten eingerichtet](#k4)

**Teil 2 · Benutzen**

5. [Die Karte](#k5)
6. [Bedienen](#k6)
7. [Wetterwarnungen](#k7)
8. [Mehrere Orte und Standort](#k8)
9. [Tux-Wetter in der Leiste](#k9)
10. [Vorlesen und Bildschirmleser](#k10)

**Teil 3 · Einstellen**

11. [Die Einstellungen](#k11)
12. [Den Wetteranbieter wählen](#k12)

**Teil 4 · Hintergrund**

13. [Woher die Daten kommen](#k13)
14. [Datenschutz](#k14)
15. [{"Sicherung und Wiederherstellung" if mit_sicherung else "Sichern, aktualisieren, entfernen"}](#k15)

**Teil 5 · Hilfe**

16. [Meldungen auf der Karte](#k16)
17. [Häufige Fragen](#k17)
18. [Begriffe](#k18)

---

# Teil 1 · Loslegen

""")

    # ───────────────────────────── Kapitel 1 ─────────────────────────────
    t(kapitel(1, "Das kann Tux-Wetter") + f"""
**Wetter**
- aktuelles Wetter mit Temperatur, Wetterlage, Höchst- und Tiefstwert, gefühlter Temperatur
- Wind mit Richtungspfeil, Regenwahrscheinlichkeit, Luftfeuchtigkeit
- die nächsten 6 Stunden und 5 Tage Vorschau, je Tag mit Regen bzw. Neuschnee
- Klick auf einen Tag: Temperaturkurve über 24 Stunden
- in der Schweiz, in Österreich und in Deutschland die **gemessene** Temperatur der nächsten Wetterstation

**Infozeile**
- Sonnenauf- und -untergang, Mondphase, UV-Index, Luftqualität, Pollen
- Regen der nächsten 2 Stunden, z. B. „Regen: ab 14:15“

**Warnungen**
- vor Wind, Gewitter, Starkregen, Schnee, Glätte und Frost sowie Hitze
- amtlich von MeteoSchweiz, GeoSphere Austria und dem Deutschen Wetterdienst
- auf Wunsch als Desktop-Benachrichtigung, auch für weitere gespeicherte Orte

**Bedienung und Aussehen**
- mehrere Orte in einem Widget, Standort auf Wunsch automatisch
- 5 Wetteranbieter, 3 davon ohne Anmeldung
- Glas-Look, helle oder deckende Karte, 8 Farbschemen oder eigene Farben
- animierte Wettersymbole, Deutsch und Englisch
- läuft auch in einer Leiste am Bildschirmrand

---

""")

    # ───────────────────────────── Kapitel 2 ─────────────────────────────
    t(kapitel(2, "Voraussetzungen") + """
> **Kurz gesagt:** KDE Plasma 6 und eine Internetverbindung. Administratorrechte sind nicht nötig.

| Was | Mindestens |
|---|---|
| KDE Plasma | Version 6 |
| Qt | Version 6.8 (kommt mit Plasma) |
| Internet | ja, die Wetterdaten kommen live |
| Konto | nicht nötig (für zwei der fünf Anbieter ein kostenloser Schlüssel, [Kapitel 12](#k12)) |
| Vorlesen (freiwillig) | Qt-Sprachausgabe und speech-dispatcher, auf den meisten Systemen schon da ([Kapitel 10](#k10)) |

**Passt zum Beispiel auf:** Fedora 41 und neuer (auch Bazzite und Aurora), Arch Linux mit
EndeavourOS, CachyOS und Manjaro, openSUSE Tumbleweed, KDE neon, Kubuntu 25.04 und neuer, Debian 13.

**Passt nicht auf** Systeme mit Plasma 5, etwa Kubuntu 24.04 LTS oder Debian 12.

> **Hinweis:** Getestet wurde mit Plasma 6.7 und Qt 6.11 auf Bazzite (Fedora). Die übrigen Systeme
> erfüllen die Voraussetzungen, wurden aber nicht eigens geprüft.

Die eigenen Versionen zeigen diese Befehle im Terminal:

```bash
plasmashell --version
qtpaths6 --qt-version
```

---

""")

    # ───────────────────────────── Kapitel 3 ─────────────────────────────
    weg_c = """
### Weg C: mit den gesicherten Einstellungen

Das Skript `wiederherstellen.sh` aus dem Ordner **Sicherung** installiert das Widget, lädt Plasma neu
und legt die Widgets mit deinen Einstellungen in die Leiste und auf den Desktop
([Kapitel 15](#k15)):

```bash
bash /pfad/zum/Ordner/Sicherung/wiederherstellen.sh
```
""" if mit_sicherung else ""
    t(kapitel(3, "Installieren") + f"""
> **Kurz gesagt:** Doppelklick auf `Tux-Wetter-installieren.sh` – das Programm erledigt den Rest.

### Am einfachsten: mit dem Installationsprogramm

1. `Veröffentlichung.zip` entpacken: Rechtsklick → **Entpacken** → **Hierher entpacken**.
2. Im Ordner **Veröffentlichung** doppelt auf `Tux-Wetter-installieren.sh` klicken und **Ausführen** wählen.
3. Die Fragen mit **Ja** beantworten. Der Desktop verschwindet kurz und kommt gleich wieder.
4. Auf Wunsch legt das Programm das Widget gleich oben rechts auf den Desktop.

Das Programm erkennt selbst, ob Tux-Wetter neu installiert, auf eine neue Version aktualisiert oder von
einer älteren Version mit anderer Kennung umgestellt werden muss. Beim Umstellen sichert es vorher die
Plasma-Einstellungen; Widgets, Position und Einstellungen bleiben.

> **Bietet Dolphin nur „Öffnen“ an?** Dann Rechtsklick auf `Tux-Wetter-installieren.sh` → **Eigenschaften** →
> **Berechtigungen** → **Ausführbar** anhaken. Oder im Terminal im Ordner: `bash Tux-Wetter-installieren.sh`

**Natürliche Stimme (freiwillig):** Wer sich das Wetter vorlesen lässt, klickt danach doppelt auf
`Tux-Wetter-Stimme-installieren.sh`. Es richtet die Stimme Thorsten ein ([Kapitel 10](#k10)).

### Weg A: mit der Maus

1. Rechtsklick auf den Desktop → **Miniprogramme hinzufügen oder verwalten …**
2. Oben **Neue Miniprogramme holen …** → **Miniprogramm aus lokaler Datei installieren …**
3. Die Datei `{DATEI}` auswählen.
4. In der Liste **Tux-Wetter** suchen und auf den Desktop ziehen.

> **Achtung:** Dieser Weg geht nur bei der **ersten** Installation. Ist Tux-Wetter schon installiert,
> meldet Plasma „… existiert schon“. Eine neue Version spielt man mit einem Befehl im Terminal ein
> ([Kapitel 15](#k15)). Das Widget dafür **nicht** vom Desktop löschen.

### Weg B: im Terminal

1. In **Dolphin** den Ordner mit `{DATEI}` öffnen.
2. Rechtsklick auf eine freie Stelle → **Terminal hier öffnen**.
3. Eingeben:
   ```bash
   kpackagetool6 -t Plasma/Applet -i {DATEI}
   systemctl --user restart plasma-plasmashell
   ```
4. Weiter wie bei Weg A, Schritt 4.

Der zweite Befehl lädt Plasma neu: Der Desktop verschwindet kurz und kommt gleich wieder, offene
Programme bleiben offen.

> **Tipp:** Klappt der Neustart nicht, stattdessen `kquitapp6 plasmashell; kstart plasmashell` eingeben.
{weg_c}
---

""")

    # ───────────────────────────── Kapitel 4 ─────────────────────────────
    t(kapitel(4, "In zwei Minuten eingerichtet") + """
> **Kurz gesagt:** Ort suchen, Treffer anklicken, OK.

1. Rechtsklick auf das Widget → **Tux-Wetter einrichten …**
2. Bei **Ort suchen** den Ort eingeben und **Suchen** klicken.
3. Den passenden Treffer anklicken.
4. Mit **OK** bestätigen.

Fertig. Die Daten kommen von **Open-Meteo**, dafür braucht es kein Konto.

> **Achtung:** Nicht ins Feld **Angezeigter Name** tippen, um den Ort zu ändern. Es ändert nur die
> Beschriftung; das Wetter kommt weiter vom bisherigen Ort.

**Die Suche ist grosszügig.** Sie findet auch:

| Eingabe | findet |
|---|---|
| Zuerich, Muenchen | Zürich, München (ae/oe/ue statt Umlauten) |
| Neuchâtel, Bolzano, New York | Namen in der Landessprache oder auf Englisch |
| 8400, 80331 | Postleitzahlen |
| Schondra (DE), Luzern, CH | mit Länderkürzel: nur Orte in diesem Land |

**Gleich ausprobieren:**
- Weitere Orte speichern und umschalten: [Kapitel 8](#k8)
- Farben und Glas-Effekt anpassen: [Kapitel 11](#k11)
- Englisch einstellen: [Kapitel 11](#k11), Abschnitt Anzeige

---

# Teil 2 · Benutzen

""")

    # ───────────────────────────── Kapitel 5 ─────────────────────────────
    t(kapitel(5, "Die Karte") + """
> **Kurz gesagt:** Oben das Wetter jetzt, in der Mitte die nächsten Stunden und die Infozeile, unten
> fünf Tage Vorschau. Über fast allen Werten erscheint beim Darüberfahren ein Tooltip mit Einzelheiten.

```
┌──────────────────────────────────────────────────────────────────┐
│ [Symbol]  Luzern                                       ‹ 2/3 ›   │  ┐
│           17 °C   Wind 12 km/h ➚  Regen 20 %   Feuchte 81 %      │  │ Kopf
│              °F                    Überwiegend sonnig            │  │
│                                     gefühlt 15°   13° / 3°       │  ┘
│           ▲ Sturmböen bis 75 km/h · bis 18:00 · DWD              │    Warnband
│  09:00   10:00   11:00   12:00   13:00   14:00                   │  ┐
│  [Symbole der nächsten sechs Stunden]                            │  │ Stunden
│   14°     15°     17°     19°     21°     23°                    │  ┘
│ ↑07:12 ↓17:58 ◐ UV: 3 Luft: gut Pollen: keine    Regen: ab 14:15 │    Infozeile
│ ──────────────────────────────────────────────────────────────   │
│  Fr   [Symbol]  60% · 4 mm   3°  ════════════════        13°     │  ┐ Vorschau
│  Sa   [Symbol]  10%          4°     ════════════         10°     │  ┘
│                       ! Stand 20:25                              │    nur bei alten Daten
└──────────────────────────────────────────────────────────────────┘
```

### Kopf

| Anzeige | Bedeutung |
|---|---|
| Grosses Symbol | das aktuelle Wetter, animiert |
| Ortsname | frei wählbar; lange Namen werden kleiner und dann gekürzt |
| ‹ 2/3 › | nur mit mehreren Orten: der wievielte Ort gezeigt wird ([Kapitel 8](#k8)) |
| Grosse Zahl | die aktuelle Temperatur – gemessen oder aus der Vorhersage (siehe unten) |
| °C / °F | die gewählte Einheit ist hell; ein Klick schaltet um |
| Wind | in km/h, bei einer Windwarnung in der Warnfarbe |
| Pfeil neben dem Wind | wohin der Wind weht; woher er kommt, steht im Tooltip |
| Regen (Schirm) | höchste Regenwahrscheinlichkeit **für heute** |
| Feuchte (Tropfen) | Luftfeuchtigkeit **jetzt** |
| Wetterlage | in Worten, z. B. „Leichte Regenschauer“ |
| gefühlt 15° | wie warm es sich mit Wind und Luftfeuchtigkeit anfühlt |
| 13° / 3° | Höchst- und Tiefstwert für heute |

**Gemessen oder vorhergesagt?** In der Schweiz, in Österreich und in Deutschland zeigt die grosse
Zahl den Messwert der nächsten Wetterstation. Der Tooltip nennt Station, Uhrzeit und Entfernung,
z. B. „Gemessen um 13:00 an der Station Luzern (MeteoSchweiz), 2 km entfernt“, und zum Vergleich den
Wert der Vorhersage. Anderswo steht der Wert der Vorhersage.

### Warnband

Gilt eine Warnung, erscheint unter der Temperatur ein farbiges Band, z. B.
„Sturmböen bis 75 km/h · bis 18:00 · DWD“. Alles dazu in [Kapitel 7](#k7).

### Stunden und Tagesdetails

- Die Zeile zeigt die nächsten sechs Stunden (bei OpenWeatherMap in 3-Stunden-Schritten).
- **Klick auf einen Tag der Vorschau:** Statt der Stunden erscheint die Temperaturkurve dieses Tages
  über 24 Stunden, darüber alle 3 Stunden Uhrzeit, Symbol und Temperatur. Die Infozeile nennt den Tag.
- **Zurück:** den Tag nochmals anklicken oder eine Minute warten.

### Infozeile

| Anzeige | Bedeutung |
|---|---|
| ↑ 07:12 ↓ 17:58 | Sonnenauf- und -untergang |
| Mondscheibe | die Mondphase; im Tooltip Mondauf- und -untergang |
| UV: 3 | höchster UV-Index von heute |
| Luft: gut | Luftqualität |
| Pollen: keine | stärkste Pollenbelastung; die Arten stehen im Tooltip |
| Regen: ab 14:15 | Regen der nächsten 2 Stunden; die Mengen je Viertelstunde im Tooltip |

Der Regen kann lauten: „ab 14:15“, „bis 13:30“, „noch über 2 Std.“ oder „keiner bis 16:00“.
Die Stufen von UV, Luft und Pollen erklärt [Kapitel 13](#k13).

### Vorschau

| Anzeige | Bedeutung |
|---|---|
| Fr | der Wochentag |
| 60% · 4 mm | Regenwahrscheinlichkeit und Menge; bei Neuschnee z. B. „8 cm“ mit Flocke |
| 3° ═══ 13° | Tiefst- und Höchstwert; der Balken zeigt die Spanne (cyan = kühl, orange = warm) |

### Hinweis „Stand …“

Erscheint unten links nur, wenn die Daten nicht mehr aktuell sind ([Kapitel 16](#k16)).

### Quellenangabe

Unten rechts steht klein, woher die Daten kommen, z. B. „Daten: Open-Meteo.com“ oder „Datenbasis:
Deutscher Wetterdienst · Open-Meteo.com“. Die Wetterdienste verlangen diese Angabe. Ein Klick auf einen
Namen öffnet die Seite des Dienstes; beim Darüberfahren erscheinen alle Quellen mit ihren Lizenzen
([Kapitel 13](#k13)).

### Animationen

Die Sonne dreht und pulsiert, der Mond schimmert, bei klarer Nacht funkeln Sterne, Wolken ziehen,
Regen und Schnee fallen, Blitze zucken. Abschalten lässt sich das in den Einstellungen.

### Grösse ändern

1. Rechtsklick auf den Desktop → **Bearbeitungsmodus starten**
2. Am Rand des Widgets ziehen.

Die Karte behält ihre Form und sitzt mittig in der Fläche. Kleinste Grösse: 240 × 187 Pixel.

---

""")

    # ───────────────────────────── Kapitel 6 ─────────────────────────────
    t(kapitel(6, "Bedienen") + """
> **Kurz gesagt:** Klicken schaltet um, Darüberfahren zeigt Einzelheiten, der Rechtsklick öffnet das Menü.

### Klicken

| Wo | Was passiert |
|---|---|
| Lautsprecher oben rechts | Wetter vorlesen; nochmals klicken beendet ([Kapitel 10](#k10)) |
| **°C** oder **°F** | Einheit umschalten |
| Ortsname | Daten sofort neu laden |
| **‹** oder **›** | vorheriger bzw. nächster Ort ([Kapitel 8](#k8)) |
| Warndreieck neben ‹ › | den Ort mit der Warnung zeigen |
| Tag der Vorschau | Tagesdetails ein- und ausblenden |
| Warnband | amtliche Warnseite im Browser öffnen |

**Mausrad** über der Karte: durch die gespeicherten Orte blättern.

### Darüberfahren

| Wo | Was erscheint |
|---|---|
| Grosse Temperatur | gemessen oder vorhergesagt, mit Station |
| Windpfeil | woher der Wind kommt |
| Werte der Infozeile | Einzelheiten zu Sonne, Mond, UV, Luft, Pollen, Regen |
| Regen und Schnee der Vorschau | Wahrscheinlichkeit, Menge, Neuschnee |
| Warnband | alle Warnungen ausführlich |
| Höchst-/Tiefstwert | bei OpenWeatherMap: ab wann sie gelten ([Kapitel 12](#k12)) |
| „Stand …“ | warum die Daten nicht aktuell sind |

### Rechtsklick

| Eintrag | Wirkung |
|---|---|
| **Jetzt aktualisieren** | Daten sofort neu laden |
| **Wetter vorlesen** / **Vorlesen beenden** | Wetter vorlesen ([Kapitel 10](#k10)) |
| **Nächster Ort** / **Vorheriger Ort** | Ort wechseln (nur mit Ortsliste) |
| **Tux-Wetter einrichten …** | Einstellungen öffnen |

---

""")

    # ───────────────────────────── Kapitel 7 ─────────────────────────────
    t(kapitel(7, "Wetterwarnungen") + """
> **Kurz gesagt:** Ein farbiges Band warnt vor Wetter in den nächsten 24 Stunden. Die Farbe zeigt die
> Stufe, ein Klick öffnet die amtliche Warnseite.

> **Wichtig:** Die Warnungen im Widget ersetzen keine amtliche Unwetterwarnung. Sie können verspätet
> ankommen oder fehlen, etwa ohne Internetverbindung. Massgebend sind die Warnungen der Wetterdienste
> und die Anweisungen der Behörden.

### Die Stufen

| Farbe | Bedeutung | beim Wind (Böen ab) |
|---|---|---|
| Gelb | Wetterwarnung | Windböen, 50 km/h |
| Orange | markante Warnung | Sturmböen, 62 km/h |
| Rot | Unwetterwarnung | schwere Sturmböen, 89 km/h |
| Violett | extremes Unwetter | Orkanböen, 118 km/h |

### Die Warnarten

| Warnart | Woher | Beispiel im Band |
|---|---|---|
| Wind | überall aus der Vorhersage, dazu amtlich | „Sturmböen bis 75 km/h · bis 18:00 · DWD“ |
| Gewitter | amtlich | „Starkes Gewitter · heute 15:00–19:00 · DWD“ |
| Starkregen | amtlich | „Regen, Gefahrenstufe 3 · bis 22:00 · MeteoSchweiz“ |
| Schnee | amtlich | „Schneewarnung · heute 21:00–morgen 06:00 · GeoSphere“ |
| Glätte und Frost | amtlich | „Frost · heute 22:00–morgen 09:00 · DWD“ |
| Hitze | amtlich | „Hitzewarnung · bis 20:00 · GeoSphere“ |

**Amtlich** heisst: von den Wetterdiensten dieser Länder, also nur für Orte dort.

| Land | Wetterdienst |
|---|---|
| Schweiz und Liechtenstein | MeteoSchweiz, über MeteoAlarm (EUMETNET) |
| Österreich | GeoSphere Austria |
| Deutschland | Deutscher Wetterdienst (DWD) |

### So liest man das Band

- Es zeigt die **stärkste** Warnung; bei gleicher Stufe die frühere.
- „· +2“ am Ende: Es gibt zwei weitere – alle stehen im Tooltip.
- Bei einer Windwarnung färbt sich auch der Windwert.
- **Klick:** öffnet die Warnseite des Wetterdienstes im Browser.
- In der **Leiste** steht ein kleines Warndreieck in der Warnfarbe am Symbol.

### Windwarnung aus zwei Quellen

- **Vorhersage:** die höchste Böe der nächsten 24 Stunden – überall auf der Welt.
- **Amtlich:** hat Vorrang. Sagt die Vorhersage stärkere Böen voraus, nennt der Tooltip sie zusätzlich.
- MeteoSchweiz nennt die Böen nach Höhenlage, z. B. „oberhalb von 600 m 70–90 km/h“ – das steht im
  Tooltip. Die Gefahrenstufen 2 bis 5 von MeteoSchweiz erscheinen als Gelb bis Violett.

> **Hinweis:** Die amtlichen Wetterdienste warnen manchmal schon bei knapp unter 50 km/h, etwa weil sie
> Böen in höheren Lagen einrechnen.

### Benachrichtigung

Kommt eine Warnung ab der eingestellten Stufe neu dazu (Standard: **Orange**), erscheint eine
Desktop-Benachrichtigung, z. B. „Unwetterwarnung (rot): Glatteis“ mit Ort, Zeitraum und Wetterdienst.

- Jede Warnung kommt **nur einmal** – erneut nur, wenn sie stärker wird oder nach ihrem Ende eine neue kommt.
- Das gilt auch nach einem Neustart und für mehrere Widgets mit demselben Ort.
- Auf Wunsch auch für die anderen Orte der Ortsliste ([Kapitel 8](#k8)).

### Gut zu wissen

- Jede Warnart und jedes Land lässt sich in den Einstellungen einzeln abschalten ([Kapitel 11](#k11)).
- Das Land eines Orts prüft das Widget einmal; danach fragt es nur dessen Wetterdienst.
- Alle amtlichen Warnungen kommen aus offenen Daten: GeoSphere Austria und DWD über ihre offiziellen
  Schnittstellen, MeteoSchweiz über **MeteoAlarm**, das Warnportal der europäischen Wetterdienste
  (EUMETNET). Ändert sich eine Schnittstelle, warnt das Widget dort nur noch vor Wind aus der Vorhersage.
- Für die Schweiz lädt das Widget alle Schweizer Warnungen auf einmal (etwa 1 MB, höchstens alle
  20 Minuten) und prüft selbst anhand der Warngebiete, ob der Ort betroffen ist. So geht der Ort nicht
  hinaus.
- Titel und Text der Schweizer Warnungen erscheinen im Wortlaut von MeteoSchweiz, auf Englisch in der
  englischen Fassung. MeteoAlarm kennt nur Gelb, Orange und Rot; die höchste Schweizer Stufe 5 zeigt
  das Widget trotzdem violett an.

> **Wichtig:** Die Warnungen sind ein Hinweis und ersetzen keine offizielle Unwetterwarnung.

---

""")

    # ───────────────────────────── Kapitel 8 ─────────────────────────────
    t(kapitel(8, "Mehrere Orte und Standort") + """
> **Kurz gesagt:** Orte in die Ortsliste aufnehmen und auf der Karte umschalten. Warnungen an den
> anderen Orten zeigt ein Warndreieck.

### Orte speichern

In den Einstellungen, Abschnitt **Ort**:

- **+** neben einem Suchtreffer nimmt den Ort in die Liste auf.
- **Angezeigten Ort hinzufügen** nimmt den gerade gezeigten Ort auf.
- In der **Ortsliste** ist der gezeigte Ort fett. Mit den Pfeilen sortieren, mit **✕** entfernen
  (danach **OK** oder **Anwenden**). Wird der gezeigte Ort entfernt, zeigt die Karte den nächsten.

### Umschalten

- Auf der Karte mit **‹** und **›** neben dem Ortsnamen,
- mit dem **Mausrad** über der Karte,
- oder per Rechtsklick → **Nächster Ort** / **Vorheriger Ort** (so auch in der Leiste).

### Warnungen der anderen Orte

- Für alle gespeicherten Orte holt das Widget die **amtlichen** Warnungen.
- Gilt eine, steht neben ‹ › ein **Warndreieck** in deren Farbe. Der Tooltip nennt Ort und Warnung,
  ein Klick zeigt den Ort.
- Auf Wunsch kommt auch eine Benachrichtigung, z. B. „Wetterwarnung (orange): Sturmböen – Bern:
  Sturmböen bis 70 km/h, bis 21:00 (MeteoSchweiz)“.

### Standort automatisch

Mit **Standort: Automatisch bestimmen** ermittelt das Widget den ungefähren Ort über die IP-Adresse,
höchstens alle 10 Minuten. Der Standort steht dann als **Mein Standort** zuoberst in der Ortsliste,
auf der Karte als „1/…“. Das **✕** in dieser Zeile schaltet ihn wieder aus.

> **Hinweis:** Die Ortung über die IP-Adresse ist ungenau. Sie liefert meist den Ort des
> Internetanbieters in der Nähe – mit einem VPN sogar ein anderes Land. Für genaue Werte den Ort lieber
> suchen.

> **Tipp:** Statt einer Ortsliste kann man Tux-Wetter auch mehrmals auf den Desktop legen – jedes
> Widget mit eigenem Ort.

---

""")

    # ───────────────────────────── Kapitel 9 ─────────────────────────────
    t(kapitel(9, "Tux-Wetter in der Leiste") + """
> **Kurz gesagt:** Klein mit Symbol und Temperatur; ein Klick öffnet die ganze Karte.

1. Rechtsklick auf die Leiste → **Bedienelemente hinzufügen …**
2. **Tux-Wetter** in die Leiste ziehen.

**Darüberfahren** zeigt ein Infofenster mit:
- Ort, Wetterlage und Temperatur (mit „gemessen“ bzw. gefühlter Temperatur)
- Regen der nächsten 2 Stunden
- Warnungen, auch der anderen Orte der Ortsliste
- Uhrzeit der Daten, Wetterdienst und gegebenenfalls eine Fehlermeldung
- eine neue Version von Tux-Wetter, falls es eine gibt

Bei einer Warnung steht ein kleines Warndreieck in der Warnfarbe am Symbol (unten rechts). Gibt es eine
neue Version, zeigt ein grüner Kreis mit Pfeil nach oben unten links am Symbol darauf hin; ein Klick
öffnet die Karte mit dem Hinweis ([Kapitel 15](#k15)).

> **Hinweis:** Der Glas-Effekt wirkt in der Leiste nicht.

---

""")

    # ───────────────────────────── Kapitel 10 ─────────────────────────────
    t(kapitel(10, "Vorlesen und Bildschirmleser") + """
> **Kurz gesagt:** Ein Klick auf den **Lautsprecher** oben rechts auf der Karte liest das Wetter vor.
> Für eine natürliche Stimme einmal `Tux-Wetter-Stimme-installieren.sh` ausführen.

### Vorlesen starten

| Wie | Was passiert |
|---|---|
| **Lautsprecher** oben rechts auf der Karte | liest vor; während des Vorlesens steht dort ein Stopp-Zeichen, ein Klick beendet |
| Rechtsklick → **Wetter vorlesen** | wie der Lautsprecher, auch in der Leiste |
| **Tastenkürzel** | in den Einstellungen links unter **Tastenkürzel** festlegen, z. B. Meta+W; ein zweiter Druck beendet |

Vorgelesen werden: Ort, Wetterlage und Temperatur (mit gefühlter Temperatur), Höchst- und Tiefstwert,
Regenwahrscheinlichkeit, Wind mit Richtung, Luftfeuchtigkeit, Regen der nächsten 2 Stunden, alle
Warnungen (auch der anderen Orte) und auf Wunsch die nächsten drei Tage. Zum Beispiel:

> „Hallo, ich bin Thorsten. Dein Wetter für heute: Luzern, bedeckt, 7 Grad, gefühlt 4 Grad. Heute
> höchstens 9, tiefstens 3 Grad. Regenwahrscheinlichkeit heute 40 Prozent. Wind 12 Kilometer pro
> Stunde aus West …“

Zeichen wie °, %, km/h oder 14:00–20:00 schreibt das Widget dafür aus („14 Uhr bis 20 Uhr“).

### Voraussetzung

Das Vorlesen braucht die **Qt-Sprachausgabe** und **speech-dispatcher**. Auf den meisten Systemen mit
Plasma 6 sind sie schon installiert. Fehlen sie, zeigt die Karte keinen Lautsprecher; alles andere
funktioniert wie gewohnt.

| System | Nachinstallieren |
|---|---|
| Fedora | `sudo dnf install qt6-qtspeech qt6-qtspeech-speechd speech-dispatcher` |
| Bazzite, Aurora (Fedora Atomic) | `rpm-ostree install qt6-qtspeech qt6-qtspeech-speechd speech-dispatcher`, danach neu starten |
| Debian, Kubuntu | `sudo apt install qml6-module-qttexttospeech qt6-speech-speechd-plugin speech-dispatcher` |
| Arch Linux | `sudo pacman -S qt6-speech speech-dispatcher` |

Danach Plasma neu laden (oder ab- und wieder anmelden).

### Natürliche Stimme Thorsten

Ohne weiteres liest die Standardstimme des Systems vor – meist espeak-ng, die eher nach Roboter klingt.
Deutlich natürlicher ist die freie Stimme **Thorsten**:

1. Im Ordner **Veröffentlichung** doppelt auf `Tux-Wetter-Stimme-installieren.sh` klicken → **Ausführen**.
2. Die Frage mit **Ja** beantworten. Das Programm lädt etwa 140 MB herunter: die Sprachausgabe
   **Piper** (von GitHub) und die Stimme **Thorsten** (von Hugging Face). Es prüft die Dateien und
   richtet sie nur für den eigenen Benutzer ein – Administratorrechte sind nicht nötig.
3. Zur Probe sagt Thorsten einen Satz. Danach lädt das Programm auf Wunsch Plasma neu.

Tux-Wetter nimmt Thorsten danach von selbst. Thorsten spricht nur Deutsch; auf Englisch liest weiter die
Standardstimme. Auch andere Programme, die speech-dispatcher nutzen (z. B. Orca), sprechen Deutsch
dann mit Thorsten.

**Entfernen:** im Terminal im selben Ordner `bash Tux-Wetter-Stimme-installieren.sh --entfernen`.

> **Lizenzen:** Piper steht unter der MIT-Lizenz, die Stimme Thorsten (von Thorsten Müller) ist
> gemeinfrei (CC0). Beides läuft ganz auf dem eigenen Rechner; beim Vorlesen geht kein Text ins Internet.

### Einstellungen

Im Abschnitt **Vorlesen** der Einstellungen ([Kapitel 11](#k11)):

| Feld | Was es bewirkt |
|---|---|
| **Mit dem Tastenkürzel des Widgets vorlesen** | das Tastenkürzel liest vor (Standard: an) |
| **Mit „Hallo, ich bin …“ beginnen** | Begrüssung mit dem Namen der Stimme |
| **Die nächsten drei Tage mit vorlesen** | auch die Vorschau vorlesen |
| **Neue Warnungen … ansagen** | neue Warnungen zusammen mit der Benachrichtigung vorlesen (Standard: aus) |
| **Stimme** und **Probe hören** | Stimme wählen und gleich anhören |
| **Tempo**, **Lautstärke** | langsamer oder schneller, leiser oder lauter |

### Bildschirmleser

Für Bildschirmleser wie **Orca** hat die Karte Beschreibungen: Temperatur, Wind, Regen, jede Stunde
(„14 Uhr: Bedeckt, 7 Grad“) und jeder Tag der Vorschau werden als ganzer Satz gelesen. Lautsprecher,
Tage der Vorschau, Warnband, ‹ › und °C/°F lassen sich auch über den Bildschirmleser auslösen.
Orca einschalten: **Systemeinstellungen** → **Barrierefreiheit** → **Bildschirmleser**.

---

# Teil 3 · Einstellen

""")

    # ───────────────────────────── Kapitel 12 ─────────────────────────────
    t(kapitel(11, "Die Einstellungen") + """
> **Kurz gesagt:** Rechtsklick auf das Widget → **Tux-Wetter einrichten …** öffnet die Einstellungen.
> Die Seite ist in Abschnitte gegliedert; Änderungen mit **OK** oder **Anwenden** übernehmen.

### Ort

| Feld | Was es bewirkt |
|---|---|
| **Ort suchen** | weltweit suchen, Treffer anklicken ([Kapitel 4](#k4)) |
| **+** neben einem Treffer | Ort in die Ortsliste aufnehmen |
| **Angezeigter Name** | nur die Beschriftung auf der Karte, z. B. „Zuhause“ |
| **Koordinaten** | Lage des Orts, nur zur Anzeige |
| **Ortsliste** | gespeicherte Orte, zuoberst **Mein Standort**, falls eingeschaltet ([Kapitel 8](#k8)) |
| **Standort** | Ort automatisch über die IP-Adresse bestimmen |

### Wetterdaten

| Feld | Was es bewirkt |
|---|---|
| **Wetteranbieter** | Open-Meteo, MET Norway, Deutscher Wetterdienst (MOSMIX), OpenWeatherMap oder WeatherAPI.com ([Kapitel 12](#k12)) |
| **Wettermodell** | nur bei Open-Meteo: welches Vorhersagemodell |
| **API-Schlüssel** | nur bei OpenWeatherMap und WeatherAPI.com |
| **Aktualisieren alle** | 10 bis 180 Minuten |

> **Tipp:** Häufiger als alle 15 Minuten lohnt sich nicht: Die Wetterdienste erneuern ihre Daten
> selten öfter, die Vorhersagen sogar nur alle 1–3 Stunden.

### Anzeige

| Feld | Was es bewirkt |
|---|---|
| **Sprache** | Automatisch (Deutsch bei deutscher Systemsprache, sonst Englisch), Deutsch oder English |
| **Einheit** | Fahrenheit statt Celsius |
| **Animation** | Wettersymbole bewegen sich |
| **Zusätzlich zeigen** | je an/aus: gefühlte Temperatur · gemessene Temperatur · Infozeile · Regen der nächsten 2 Stunden · Luftqualität und Pollen |

### Warnungen

| Feld | Was es bewirkt |
|---|---|
| **Warnen vor** | jede Warnart einzeln an/aus |
| **Amtliche Warnungen** | jedes Land einzeln an/aus; Schweiz über MeteoAlarm |
| **Benachrichtigung** | an/aus und ab welcher Stufe (Gelb, Orange, Rot, Violett) |
| **auch für die anderen Orte der Ortsliste** | Benachrichtigung auch für die gespeicherten Orte |

### Vorlesen

| Feld | Was es bewirkt |
|---|---|
| **Vorlesen** | Tastenkürzel, Begrüssung, nächste Tage und Ansage neuer Warnungen je an/aus |
| **Stimme** | Stimme wählen; **Probe hören** spielt sie vor |
| **Tempo**, **Lautstärke** | Sprechtempo −50 bis +50 %, Lautstärke 10–100 % |

Mehr dazu in [Kapitel 10](#k10).

### Aussehen

| Feld | Was es bewirkt |
|---|---|
| **Farbschema** | Violett (Standard), Blau, Petrol, Grün, Bordeaux, Sonnenuntergang, Graphit, Nacht oder Eigene Farben; darunter eine Vorschau |
| **Eigene Farben** | zwei Farben, oben links und unten rechts |
| **Helle Karte** | dunkle Schrift auf heller Karte, für helle Hintergrundbilder |
| **Glas-Effekt** | das Hintergrundbild scheint verschwommen durch |
| **Tönung Glas** | 0–100 %: wie stark die Farbe über dem Bild liegt |
| **Abdunklung Glas** | 0–60 %: dunkelt das Bild ab, damit die Schrift lesbar bleibt |
| **Deckkraft Hintergrund** | 20–100 %, nur ohne Glas-Effekt |

> **Tipp:** Bei zu hellen eigenen Farben warnt die Seite, weil weisse Schrift darauf schlecht lesbar
> ist. Der Glas-Effekt wirkt am schönsten mit einem Foto als Hintergrundbild.

### Sicherung

| Feld | Was es bewirkt |
|---|---|
| **In Datei sichern …** | schreibt alle Einstellungen in eine Datei, z. B. `Tux-Wetter-Einstellungen.json` |
| **Aus Datei laden …** | holt die Einstellungen aus so einer Datei |
| **API-Schlüssel mitsichern** | nimmt die API-Schlüssel in die Datei auf (standardmässig aus) |
| **Automatisch gesichert** | die Sicherungen, die das Widget selbst angelegt hat, mit Datum und Ort; **Laden** holt die gewählte |

Geladene Einstellungen gelten erst nach **OK** oder **Anwenden** – vorher lässt sich mit **Abbrechen**
alles verwerfen ([Kapitel 15](#k15)).

### Neue Versionen

| Feld | Was es bewirkt |
|---|---|
| **Update-Hinweis** | einmal am Tag bei GitHub nach einer neueren Version fragen und sie auf der Karte melden (Standard: an) |

Nach einem neuen Ort, Modell oder Anbieter lädt das Widget sofort neue Daten; bis dahin steht
„Lade Wetterdaten …“ auf der Karte.

---

""")

    # ───────────────────────────── Kapitel 13 ─────────────────────────────
    t(kapitel(12, "Den Wetteranbieter wählen") + """
> **Kurz gesagt:** Open-Meteo ist voreingestellt und für die meisten am besten. MET Norway und der
> Deutsche Wetterdienst sind gute Alternativen ohne Anmeldung.

| | Open-Meteo | MET Norway | DWD (MOSMIX) | OpenWeatherMap | WeatherAPI.com |
|---|---|---|---|---|---|
| Anmeldung | nein | nein | nein | kostenloser Schlüssel | kostenloser Schlüssel |
| Stundenwerte | stündlich | stündlich, ab Tag 3 alle 6 Std. | stündlich | alle 3 Stunden | stündlich |
| Vorschau | 5 Tage | 5 Tage | 5 Tage | 4–5 Tage | 2 Tage (die ersten 14 Tage: 5) |
| Besonderheit | 6 Modelle wählbar | siehe unten | siehe unten | siehe unten | – |

### Open-Meteo: die Modelle

| Modell | Geeignet für |
|---|---|
| Automatisch | **empfohlen** – wählt das beste Modell für den Ort |
| MeteoSchweiz ICON-CH2 | Schweiz und Umgebung, sehr genau; 4–5 Tage |
| Deutscher Wetterdienst ICON | Mitteleuropa |
| ECMWF IFS | Europa und weltweit |
| NOAA GFS | weltweit |
| Météo-France | 3–4 Tage, ohne Regenwahrscheinlichkeit (zeigt 0 %) |

### MET Norway

Der Wetterdienst Norwegens (bekannt von yr.no), ohne Anmeldung, für Europa sehr gut.
Ausserhalb Skandinaviens fehlen Böen und Regenwahrscheinlichkeit:

- Auf der Karte steht „–%“, in der Vorschau nur die Regenmenge.
- Die Windwarnung aus der Vorhersage entfällt; amtliche Warnungen kommen weiterhin.

### Deutscher Wetterdienst (MOSMIX)

Die Stationsvorhersage des DWD: für über 5000 Orte weltweit, sehr dicht in Deutschland, Österreich und
der Schweiz. Das Widget nimmt die nächste Vorhersagestation; die Werte sind auf ihren Standort
abgestimmt und darum oft genauer als ein reines Wettermodell. Abgerufen werden die freien DWD-Daten
über **Bright Sky** (brightsky.dev), das sie als einfache Abfrage anbietet – ohne Anmeldung und ohne
Schlüssel. Zugangsdaten beim DWD, z. B. für die WarnWetter-App oder pc_met, braucht es dafür nicht.

- Liegt keine Station im Umkreis von 50 km, meldet das Widget das; dann einen anderen Anbieter wählen.
- Luftfeuchtigkeit und gefühlte Temperatur berechnet das Widget aus Taupunkt und Wind.
- Ausserhalb Europas fehlen bei manchen Stationen Regenwahrscheinlichkeit und Böen („–%“).
- Ein DWD-Modell gibt es auch bei Open-Meteo (**Deutscher Wetterdienst ICON**). Das ist das reine
  Rechenmodell; MOSMIX ist die daraus abgeleitete Vorhersage für die Station.

### OpenWeatherMap

Der kostenlose Zugang liefert keine Werte für den ganzen heutigen Tag. Das Widget merkt sich darum
die Höchst- und Tiefstwerte, die es im Lauf des Tages sieht. Wurde der Rechner erst später
eingeschaltet, sagt der Tooltip über 13° / 3° z. B. „Höchst/Tiefst heute erst ab 18 Uhr bekannt“.

### API-Schlüssel holen

**OpenWeatherMap**
1. Auf https://home.openweathermap.org/users/sign_up ein Konto anlegen.
2. Den Link in der Bestätigungsmail anklicken.
3. Unter **API keys** den Schlüssel kopieren.

> **Geduld:** Ein neuer Schlüssel funktioniert oft erst nach 10 Minuten bis 2 Stunden. Bis dahin
> meldet das Widget „ungültig oder noch nicht freigeschaltet“.

**WeatherAPI.com**
1. Auf https://www.weatherapi.com/signup.aspx ein Konto anlegen.
2. Im **Dashboard** den Schlüssel kopieren. Er funktioniert sofort.

Den Schlüssel in den Einstellungen bei **API-Schlüssel** einfügen und **OK** klicken. Jeder Anbieter
behält seinen eigenen Schlüssel, auch wenn man wechselt.

---

# Teil 4 · Hintergrund

""")

    # ───────────────────────────── Kapitel 14 ─────────────────────────────
    t(kapitel(13, "Woher die Daten kommen") + """
> **Kurz gesagt:** Das Wetter kommt vom gewählten Anbieter, die Zusatzwerte immer von denselben
> kostenlosen Diensten.

| Wert | Quelle |
|---|---|
| Wetter und Vorhersage | der gewählte Anbieter (DWD über Bright Sky) |
| Regen der nächsten 2 Stunden, Luft, Pollen | Open-Meteo |
| UV-Index | der Anbieter, sonst Open-Meteo |
| Mond | MET Norway |
| gemessene Temperatur | MeteoSchweiz, GeoSphere Austria bzw. DWD (über Bright Sky) |
| Warnungen | MeteoSchweiz, GeoSphere Austria, DWD |
| Ortssuche | Open-Meteo |

**Lizenzen:** Die Daten von Open-Meteo, MET Norway, MeteoSchweiz, GeoSphere Austria und dem DWD stehen
unter **CC BY 4.0**, die von OpenWeather unter **CC BY-SA 4.0**. Die Ortsnamen der Suche stammen von
GeoNames (CC BY 4.0), die Ortsprüfung in der Schweiz von © swisstopo. Luft und Pollen enthalten veränderte
Informationen des Copernicus Atmosphere Monitoring Service; weder die Europäische Kommission noch das ECMWF
sind für ihre Verwendung verantwortlich. Das Widget bereitet die Daten auf: Es rechnet
Einheiten um, fasst Stundenwerte zu Tageswerten zusammen und berechnet z. B. die gefühlte Temperatur.
Darum steht beim DWD „Datenbasis“ statt „Quelle“. Alle Angaben mit Links stehen in den Einstellungen
unter **Datenquellen und Lizenz** und im Tooltip der Quellenangabe auf der Karte.

### Die Stufen der Zusatzwerte

| Wert | Stufen |
|---|---|
| UV-Index | 0–2 niedrig · 3–5 mässig · 6–7 hoch · 8–10 sehr hoch · ab 11 extrem |
| Luft | gut · recht gut · mässig · schlecht · sehr schlecht · extrem schlecht (Europäischer Luftqualitätsindex, weltweit) |
| Pollen | keine · gering · mässig · stark · sehr stark (Birke, Gräser, Erle, Beifuss, Ambrosia, Olive; nur Europa) |
| Regen | ab 0,1 mm in der Viertelstunde gilt es als Regen |

### Gemessene Temperatur

- Es gilt die **nächste** Station bis 25 km Entfernung und höchstens 300 m Höhenunterschied.
- Der Wert darf höchstens 75 Minuten alt sein, sonst gilt die Vorhersage.
- Liegt ein Ort im Gebiet mehrerer Länder (z. B. am Bodensee), gewinnt die nächste Station aller Messnetze.

### Im Hintergrund

- **Sofort Daten beim Anmelden:** Das Widget zeigt gleich die zuletzt bekannten Werte (höchstens
  einen Tag alt) samt Mond, Luft, Regen und gültigem Messwert, und holt frische, sobald das
  Internet bereit ist.
- **Ohne Netz:** neuer Versuch nach 3, 6, 12, 24 und 48 Sekunden, danach jede Minute.
- **Nie der falsche Ort:** Nach einem Wechsel verschwinden die alten Werte, bis die neuen da sind.
- **Richtige Uhrzeiten** auch über die Zeitumstellung; alle Zeiten sind Ortszeit.
- **Sparsam:** Mondzeiten einmal am Tag, Luft und Pollen höchstens stündlich, in der Schweiz nur
  die Messwerte der nächsten Station. Wer Strom sparen möchte, schaltet die Animationen aus.

---

""")

    # ───────────────────────────── Kapitel 15 ─────────────────────────────
    t(kapitel(14, "Datenschutz") + """
> **Kurz gesagt:** Hinaus gehen nur die Koordinaten der Orte, und nur an die
> Wetterdienste, die die Daten liefern. Dazu fragt das Widget einmal am Tag bei GitHub nach einer
> neuen Version, ohne Ort. Alles Zusätzliche lässt sich abschalten.

| Wer | bekommt | wofür |
|---|---|---|
| der gewählte Wetteranbieter | Koordinaten | Wetter und Vorhersage |
| Open-Meteo | Koordinaten, bei der Suche den Suchbegriff | Regen, UV, Luft, Pollen, Ortssuche |
| MET Norway | Koordinaten | Mond |
| swisstopo | Koordinaten, einmal je Ort | prüfen, ob der Ort in der Schweiz liegt |
| MeteoAlarm | nichts (lädt alle Schweizer Warnungen) | Warnungen von MeteoSchweiz |
| GeoSphere Austria, DWD | Koordinaten | Warnungen (und Prüfung des Landes) |
| Bright Sky | Koordinaten | gemessene Temperatur in Deutschland; Vorhersage beim Anbieter DWD |
| GeoJS | nur die eigene IP-Adresse | nur mit **Standort: Automatisch bestimmen** |
| GitHub | keinen Ort, nur die übliche Anfrage (IP-Adresse), einmal am Tag | Hinweis auf neue Versionen; abschaltbar unter **Neue Versionen** |
| GitHub, Hugging Face | keinen Ort, nur die übliche Anfrage, einmalig | nur beim Einrichten der Stimme Thorsten mit `Tux-Wetter-Stimme-installieren.sh` |

- Für die gemessene Temperatur in der Schweiz und in Österreich gehen **keine genauen Koordinaten**
  hinaus: Das Widget lädt zunächst die Stationsliste ohne Ortsangabe und fragt danach nur das
  Kürzel der nächsten Station (MeteoSchweiz) bzw. die Kennungen der bis zu drei nächsten Stationen
  (GeoSphere Austria) ab; daraus lässt sich grob die Region ableiten.
- Die Warnungen der anderen Orte der Ortsliste werden wie beim angezeigten Ort abgefragt.
- **Vorlesen** geschieht ganz auf dem eigenen Rechner; der Text geht nirgends hin.
- Die **API-Schlüssel** speichert Plasma unverschlüsselt in der Einstellungsdatei ([Kapitel 15](#k15)),
  ebenso die automatische Sicherung des Widgets. Diese Dateien nicht weitergeben – und eine
  Sicherungsdatei mit **API-Schlüssel mitsichern** auch nicht.

---

""")

    # ───────────────────────────── Kapitel 16 ─────────────────────────────
    speicherorte = """
### Wo was gespeichert wird

| Was | Ort |
|---|---|
| das Widget | `~/.local/share/plasma/plasmoids/ch.tuxwetter/` |
| Einstellungen, API-Schlüssel, Ortsliste | `~/.config/plasma-org.kde.plasma.desktop-appletsrc` |
| zuletzt geholte Daten, gemeldete Warnungen, automatische Sicherung der Einstellungen | `~/.local/share/plasmashell/QML/OfflineStorage/` |
| Stimme Thorsten (falls eingerichtet) | `~/.local/share/tux-wetter-stimme/` und `~/.config/speech-dispatcher/` |

`~` steht für den eigenen Benutzerordner, z. B. `/home/anna`.
"""
    aktualisieren = f"""
### Neue Version einspielen

Gibt es eine neue Version, meldet das Widget das selbst auf der Karte (ausser der Hinweis ist unter
**Neue Versionen** abgeschaltet). **Download-Seite öffnen** führt zur Seite bei GitHub; dort
`Veröffentlichung.zip` oder die einzelnen Dateien herunterladen. Das Widget lädt nichts selbst herunter.

Die Einstellungen bleiben erhalten. Am einfachsten: Doppelklick auf `Tux-Wetter-installieren.sh` aus dem Ordner der neuen
Version ([Kapitel 3](#k3)). Oder im Terminal im Ordner mit der neuen Datei (Weg B):

```bash
kpackagetool6 -t Plasma/Applet -u {DATEI}
systemctl --user restart plasma-plasmashell
```

> **Achtung:** Über **Miniprogramm aus lokaler Datei installieren …** lässt sich eine neue Version
> nicht einspielen; Plasma meldet „… existiert schon“. Das Widget dann **nicht** vom Desktop löschen
> und keine Ordner umbenennen, sondern den Befehl oben nehmen.

### Einstellungen sichern und übernehmen

Wird das Widget vom Desktop entfernt, löscht Plasma seine Einstellungen. Tux-Wetter sichert sie darum
selbst, bei jeder Änderung:

- **Neues Widget:** Legt man später wieder ein Tux-Wetter auf den Desktop, erscheint auf der Karte
  **Frühere Einstellungen gefunden** mit Datum und Ort. **Übernehmen** stellt alles wieder her, auch
  Ortsliste, Farben und API-Schlüssel. **Nein, neu einrichten** fragt nicht mehr.
- **Später:** Einstellungen → **Sicherung** → **Automatisch gesichert** zeigt die letzten Sicherungen.
  Eine wählen, **Laden**, dann **OK**.
- **Anderer Rechner:** Einstellungen → **Sicherung** → **In Datei sichern …**; auf dem neuen Rechner
  **Aus Datei laden …** und **OK**. Ohne **API-Schlüssel mitsichern** bleiben die Schlüssel draussen;
  dann auf dem neuen Rechner neu eintragen.

> **Gut zu wissen:** Die automatische Sicherung liegt im Benutzerordner
> ([Wo was gespeichert wird](#k15)). Bei einer Neuinstallation des ganzen Systems ist sie weg – dafür
> die Sicherung in eine Datei nehmen und die Datei aufbewahren.

### Entfernen

- **Nur vom Desktop nehmen:** Rechtsklick auf das Widget → **Tux-Wetter entfernen**. Es bleibt
  installiert und lässt sich wieder hinzufügen.
- **Ganz entfernen**, im Terminal:

```bash
kpackagetool6 -t Plasma/Applet -r ch.tuxwetter
```
"""
    if mit_sicherung:
        skript = (SICHERUNG / "wiederherstellen.sh").read_text()
        auszug = skript[skript.index("# Für beide Widgets gleich"):skript.index("\nQDBUS=")].rstrip()
        t(kapitel(15, "Sicherung und Wiederherstellung") + f"""
> **Kurz gesagt:** Der Ordner **Sicherung** holt das Widget mit deinen Einstellungen nach einer
> Neuinstallation mit einem einzigen Befehl zurück.

| Datei | Inhalt |
|---|---|
| `{DATEI}` | das Widget |
| `wiederherstellen.sh` | installiert das Widget und legt es mit den gesicherten Einstellungen an |
| `LIES-MICH.txt` | Kurzübersicht der gesicherten Einstellungen |
| `Anleitung-1-…`, `Anleitung-2-…` | diese Anleitungen |

> **Wichtig:** Den Ordner auf einen USB-Stick oder in die Cloud kopieren – sonst geht er bei einer
> Neuinstallation mit dem System verloren.

### Wiederherstellen

1. Den Ordner **Sicherung** auf den Rechner kopieren.
2. Ein Terminal öffnen und ausführen:
   ```bash
   bash /pfad/zum/Ordner/Sicherung/wiederherstellen.sh
   ```
3. Der Desktop flackert kurz, während Plasma neu lädt. Offene Programme bleiben offen.
4. Die API-Schlüssel in den Einstellungen neu eintragen – sie werden bewusst nicht gesichert.

### Gesicherte Werte anpassen

Die Werte stehen oben im Skript und lassen sich mit einem Texteditor ändern. Gesichert sind zwei
Widgets: eines in der unteren Leiste (Werte mit `L_`) und eines auf dem Desktop (Werte mit `D_`).

```bash
{auszug}
```

- **Leiste:** `LEISTE=ja` hängt ein Widget am Ende der unteren Leiste an; an die gewünschte Stelle
  zieht man es im Bearbeitungsmodus. Ohne untere Leiste und mit `DESKTOP=nein` kommt es auf den Desktop.
- **Desktop:** `DESKTOP=ja` legt ein Widget an die Position `X`, `Y` in der Grösse `W` × `H`.
- **Nur eines von beiden:** den anderen Wert auf `nein` setzen.
- **Position:** passt zum Bildschirm, auf dem gesichert wurde; auf kleineren Bildschirmen `X` und `Y`
  verkleinern. Plasma verschiebt beim Anlegen manchmal leicht – dann von Hand zurechtziehen.
- **Orte und Anbieter:** Jedes Widget hat eigene Werte (`L_ORT`, `D_ORT` mit Breite und Länge,
  `L_ANBIETER`, `D_ANBIETER`).
- **Modelle:** gültig sind `best_match`, `meteoswiss_icon_ch2`, `icon_seamless`, `ecmwf_ifs025`,
  `gfs_seamless` und `meteofrance_seamless`.
{aktualisieren}{speicherorte}
---

# Teil 5 · Hilfe

""")
    else:
        t(kapitel(15, "Sichern, aktualisieren, entfernen") + f"""
> **Kurz gesagt:** Neue Versionen mit `kpackagetool6 -u` einspielen, nicht über das Menü. Die
> Einstellungen sichert das Widget selbst; für einen neuen Rechner in eine Datei sichern.

### Auf einen neuen Rechner: neu einrichten

Am einfachsten mit **In Datei sichern …** und **Aus Datei laden …** (siehe oben). Ohne Datei dauert
es etwa eine Minute. Vorher notieren:

| Einstellung | Wo zu finden |
|---|---|
| Orte | **Angezeigter Name** und **Ortsliste**; die Orte auf dem neuen System neu suchen |
| Wetterdienst | **Wetteranbieter** und **Wettermodell** |
| Anzeige und Warnungen | Abschnitte **Anzeige** und **Warnungen** |
| Aussehen | **Farbschema** (bei eigenen Farben die zwei Farben), **Helle Karte**, **Glas-Effekt** mit Tönung und Abdunklung bzw. **Deckkraft** |
| API-Schlüssel | im Benutzerkonto beim Anbieter |

> **Tipp:** API-Schlüssel in einem Passwortmanager aufbewahren. Sie lassen sich auch jederzeit beim
> Anbieter wieder abrufen: bei OpenWeatherMap unter **API keys**, bei WeatherAPI.com im **Dashboard**.

### Für Fortgeschrittene: den ganzen Desktop übertragen

Plasma speichert alle Widgets und Leisten in einer Datei:
`~/.config/plasma-org.kde.plasma.desktop-appletsrc`. Die Befehle in einem Terminal ausführen
(es bleibt offen, während Plasma kurz beendet ist):

1. Auf dem neuen System zuerst das Widget installieren ([Kapitel 3](#k3)).
2. Die dortige Datei sichern:
   ```bash
   cp ~/.config/plasma-org.kde.plasma.desktop-appletsrc ~/.config/plasma-org.kde.plasma.desktop-appletsrc.vorher
   ```
3. Plasma beenden – der Desktop verschwindet, das Terminal bleibt:
   ```bash
   systemctl --user stop plasma-plasmashell
   ```
4. Die Datei vom alten Rechner an dieselbe Stelle kopieren.
5. Plasma wieder starten:
   ```bash
   systemctl --user start plasma-plasmashell
   ```

So kommen alle Widgets samt Einstellungen und API-Schlüsseln mit – am besten zwischen ähnlichen
Rechnern mit gleicher Bildschirmanordnung.

> **Falls etwas schiefgeht:** Plasma beenden, die Datei `….vorher` zurückkopieren und Plasma wieder starten.
{aktualisieren}{speicherorte}
---

# Teil 5 · Hilfe

""")

    # ───────────────────────────── Kapitel 17 ─────────────────────────────
    t(kapitel(16, "Meldungen auf der Karte") + """
> **Kurz gesagt:** Die meisten Meldungen lösen sich von selbst. Bei Schlüssel-Meldungen den
> API-Schlüssel prüfen.

| Meldung | Bedeutung | Was tun |
|---|---|---|
| Lade Wetterdaten … | Daten werden geholt | kurz warten |
| Keine Wetterdaten (keine Verbindung) | kein Internet, oder es ist nach dem Anmelden noch nicht bereit | nichts – das Widget versucht es selbst erneut |
| Bitte … einen API-Schlüssel … eintragen | der Anbieter braucht einen Schlüssel | Schlüssel eintragen ([Kapitel 12](#k12)) |
| API-Schlüssel … ungültig oder noch nicht freigeschaltet | falsch kopiert, E-Mail nicht bestätigt oder Schlüssel zu neu | Schlüssel prüfen; bei OpenWeatherMap bis zu 2 Stunden warten |
| … verweigert die Abfrage: … | z. B. Monatskontingent aufgebraucht oder Schlüssel gesperrt | Meldung lesen, eventuell Anbieter wechseln |
| Keine Wetterdaten (Fehler …) | Störung beim Wetterdienst | nichts – wird wiederholt; hält es an, Anbieter wechseln |
| Wetterdaten von … nicht lesbar | unerwartete Antwort des Dienstes | wie oben |
| Keine Vorhersagestation des DWD in der Nähe (bis 50 km) | beim Anbieter DWD liegt keine Station nahe genug | einen anderen Wetteranbieter wählen ([Kapitel 12](#k12)) |
| Das gewählte Wettermodell deckt diesen Ort nicht ab | z. B. MeteoSchweiz ICON-CH2 ausserhalb des Alpenraums | ein anderes Wettermodell wählen ([Kapitel 12](#k12)) |

### „Stand …“ unten auf der Karte

Erscheint, wenn die Daten älter als zwei Aktualisierungen sind oder die letzte Abfrage nicht
geklappt hat (dann mit „· keine aktuellen Daten“). Die Karte zeigt so lange die letzten Werte; die
Ursache steht im Tooltip. Bei Daten von einem früheren Tag steht das Datum dabei, z. B. „Stand 23.10. 20:25“.

---

""")

    # ───────────────────────────── Kapitel 18 ─────────────────────────────
    t(kapitel(17, "Häufige Fragen") + """
**Das Widget erscheint nach der Installation nicht in der Liste.**
Plasma neu laden: `systemctl --user restart plasma-plasmashell`

**Beim Installieren einer neuen Version meldet Plasma „… existiert schon“.**
Über das Menü lässt sich eine neue Version nicht einspielen. Stattdessen im Terminal
`kpackagetool6 -t Plasma/Applet -u """ + DATEI + """` und danach `systemctl --user restart plasma-plasmashell`
([Kapitel 15](#k15)). Das Widget nicht vom Desktop löschen.

**Nach dem Löschen und neu Hinzufügen sind meine Einstellungen weg.**
Ein neu hinzugefügtes Widget bietet an, die früheren Einstellungen zu übernehmen. Wurde das abgelehnt:
Einstellungen → **Sicherung** → **Automatisch gesichert** → **Laden** → **OK**.

**Beim Anmelden steht kurz „Stand … · keine aktuellen Daten“.**
Normal: Bis das Internet bereit ist, zeigt das Widget die letzten Werte. Nach wenigen Sekunden kommen frische.

**Die Temperatur weicht von anderen Wetter-Apps ab.**
Tux-Wetter zeigt in der Schweiz, in Österreich und in Deutschland den Messwert der nächsten Station,
viele Apps den Wert einer Vorhersage – oft 1–2 °C Unterschied. Wer den Vorhersagewert sehen möchte,
schaltet **Gemessene Temperatur** aus.

**Ich habe den Ort geändert, aber das Wetter stimmt nicht.**
Wahrscheinlich wurde nur der **Angezeigte Name** geändert. Den Ort bei **Ort suchen** suchen und den
Treffer anklicken.

**Kann ich mehrere Orte anzeigen?**
Ja: über die Ortsliste in einem Widget ([Kapitel 8](#k8)) oder mit mehreren Widgets.

**Der automatische Standort zeigt einen Nachbarort.**
Die Ortung über die IP-Adresse kennt meist nur den Ort des Internetanbieters. Den Ort lieber suchen.

**Wie stelle ich Englisch ein?**
Einstellungen → Abschnitt **Anzeige** → **Sprache** → **English**.

**Die Regenwahrscheinlichkeit zeigt 0 % oder „–%“.**
0 % stimmt bei trockenem Wetter; das Modell Météo-France liefert den Wert nie. „–%“ erscheint bei
MET Norway ausserhalb Skandinaviens und beim DWD bei manchen Stationen ausserhalb Europas.

**Gibt es beim DWD einen API-Schlüssel oder Zugangsdaten?**
Nein, das braucht es nicht: Die Vorhersagedaten des DWD sind frei. Zugänge wie für die
WarnWetter-App, pc_met oder FeWIS gelten nur für diese Angebote und lassen sich im Widget nicht nutzen.

**Die Vorschau zeigt weniger als fünf Tage.**
Manche Anbieter und Modelle reichen nicht so weit ([Kapitel 12](#k12)).

**Die Infozeile zeigt keine Pollen.**
Pollendaten gibt es nur für Europa; ausserhalb der Blütezeit steht „keine“.

**Der Glas-Effekt ist nicht zu sehen.**
Er wirkt nur direkt auf dem Desktop und am besten mit einem Foto als Hintergrundbild. Die
**Tönung Glas** nicht zu hoch stellen.

---

""")

    # ───────────────────────────── Kapitel 19 ─────────────────────────────
    t(kapitel(18, "Begriffe") + """
| Begriff | Bedeutung |
|---|---|
| Widget / Miniprogramm | ein kleines Programm auf dem Desktop oder in einer Leiste |
| KDE Plasma | die Desktop-Oberfläche, auf der Tux-Wetter läuft |
| Qt | die Programmbibliothek unter Plasma; sie kommt mit Plasma |
| Leiste | die Kontrollleiste am Bildschirmrand, z. B. mit Startmenü und Uhr |
| Terminal | ein Fenster für Textbefehle, unter KDE meist *Konsole* |
| API-Schlüssel | persönlicher Zugangscode für einen Wetterdienst, ähnlich einem Passwort |
| Wettermodell | das Rechenverfahren hinter einer Vorhersage |
| Messstation | ein Messgerät eines Wetterdienstes; misst alle 10 Minuten |
| gefühlte Temperatur | wie warm oder kalt es sich wegen Wind und Feuchtigkeit anfühlt |
| UV-Index | Mass für die Sonnenstrahlung, die Sonnenbrand verursacht |
| Luftqualitätsindex | fasst Feinstaub, Ozon, Stickstoffdioxid und Schwefeldioxid in einer Zahl zusammen |

---

## Über & Unterstützen

**Gefällt dir das Widget?**

In dieses Projekt fließt viel Zeit, Herzblut – und einiges an Kaffee. Alle Inhalte hier bleiben kostenlos. Wenn du meine Arbeit unterstützen möchtest, kannst du mir ganz unkompliziert über PayPal einen Kaffee ausgeben.

*Jeder Euro oder CHF-Franken hilft und motiviert!* ☕💛

[Einen Kaffee ausgeben (PayPal)](https://paypal.me/Mastertac2000)
""")
    return "".join(teile)


def schnellanleitung():
    return f"""# Tux-Wetter V{VERSION} (KDE-Version) – Schnellinstallation

Wetter-Widget für den KDE-Plasma-Desktop. Voraussetzung: **KDE Plasma 6**.

## 1. Installieren

1. `Veröffentlichung.zip` entpacken: Rechtsklick → **Entpacken** → **Hierher entpacken**.
2. Im Ordner **Veröffentlichung** doppelt auf `Tux-Wetter-installieren.sh` klicken → **Ausführen**.
3. Die Fragen mit **Ja** beantworten. Das Widget erscheint oben rechts auf dem Desktop.

> Bietet Dolphin nur „Öffnen“ an? Rechtsklick auf die Datei → **Eigenschaften** → **Berechtigungen** →
> **Ausführbar** anhaken.

## 2. Ort einstellen

1. Rechtsklick auf das Widget → **Tux-Wetter einrichten …**
2. Bei **Ort suchen** den Ort eingeben und **Suchen** klicken.
3. Den Treffer anklicken und mit **OK** bestätigen.

Fertig.

## 3. Vorlesen (freiwillig)

Der **Lautsprecher** oben rechts auf der Karte liest das Wetter vor. Für eine natürliche Stimme im
Ordner **Veröffentlichung** doppelt auf `Tux-Wetter-Stimme-installieren.sh` klicken → **Ausführen**
und die Frage mit **Ja** beantworten.

**Neue Version:** wieder doppelt auf `Tux-Wetter-installieren.sh` aus dem neuen Ordner klicken. Die
Einstellungen bleiben.

Alles Weitere – Installation im Terminal, Warnungen, mehrere Orte, Vorlesen, Farben, Anbieter – steht in
**Anleitung 2 – Ausführlich**.

> Tux-Wetter ist freie Software (GPL-3.0-or-later) ohne jede Gewährleistung. Die Warnungen im Widget
> ersetzen keine amtliche Unwetterwarnung.

---

## Über & Unterstützen

**Gefällt dir das Widget?**

In dieses Projekt fließt viel Zeit, Herzblut – und einiges an Kaffee. Alle Inhalte hier bleiben kostenlos. Wenn du meine Arbeit unterstützen möchtest, kannst du mir ganz unkompliziert über PayPal einen Kaffee ausgeben.

*Jeder Euro oder CHF-Franken hilft und motiviert!* ☕💛

[Einen Kaffee ausgeben (PayPal)](https://paypal.me/Mastertac2000)
"""

if __name__ == "__main__":
    for ziel in (WURZEL / "Programm", SICHERUNG):
        (ziel / "Anleitung-1-Schnellinstallation.md").write_text(schnellanleitung())
    oeffentlich = anleitung(False)
    privat = anleitung(True)
    (WURZEL / "Programm/Anleitung-2-Ausfuehrlich.md").write_text(oeffentlich)
    (SICHERUNG / "Anleitung-2-Ausfuehrlich.md").write_text(privat)
    print("geschrieben:", len(oeffentlich.splitlines()), "Zeilen (öffentlich),", len(privat.splitlines()), "Zeilen (Sicherung)")
