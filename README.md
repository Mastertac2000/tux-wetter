# Tux-Wetter V1.9 (KDE-Version)

Wetter im Glas-Look für KDE Plasma 6: aktuelle Lage, Stundenwerte, 5-Tage-Vorschau, Wetterwarnungen und Sprachausgabe – auf Deutsch oder Englisch.

**Datenanbieter:** Open-Meteo, MET Norway, Deutscher Wetterdienst, OpenWeatherMap oder WeatherAPI.com

## Programmvorschau

![Programmvorschau](Programm/Tux-Wetter_v1.8_Screenshot.png)

## Funktionen

**Anzeige** – alles auf einer Karte
- Aktuelles Wetter mit großem Symbol, Temperatur und Wetterlage in Worten; dazu Tageshoch/-tief, Regenwahrscheinlichkeit, Luftfeuchtigkeit und Wind
- Die nächsten 6 Stunden und 5-Tage-Vorschau mit Temperaturbalken (cyan = kühl bis orange = warm)
- Eigene Tag- und Nacht-Symbole; °C/°F per Klick auf der Karte

**Animierte Symbole** (auf Wunsch abschaltbar)
- Sich drehende Sonnenstrahlen, leuchtender Mond mit funkelnden Sternen in klaren Nächten
- Sanft treibende Wolken; Regen, Schauer und Schnee fallen aus der Wolke, Blitze zucken bei Gewitter

**Wetterwarnungen**
- Warnungen in vier Stufen nach Vorbild des DWD: Wind, Gewitter, Starkregen, Schnee, Glätte/Frost, Hitze
- Amtliche Warnungen von DWD, MeteoSchweiz und GeoSphere Austria plus Windböen weltweit
- Farbiges Warnband, ausführliche Tooltips, Desktop-Benachrichtigungen und Klick-Link zur amtlichen Warnseite; Warndreieck zeigt auch Warnungen an anderen Orten der Liste

**Infozeile** (jeder Wert mit Tooltip)
- Sonnenauf- und -untergang, UV-Index, Luftqualität nach Europäischem Index, Pollen (Europa)
- Regen der nächsten 2 Stunden, gemessene Temperatur der nächsten Wetterstation, gefühlte Temperatur, Mondphase
- Regenmenge und Neuschnee pro Tag; Klick auf einen Tag zeigt seine Temperaturkurve über 24 Stunden

**Wetteranbieter** – freie Wahl der Quelle
- Ohne Konto: Open-Meteo (voreingestellt, sechs Modelle u. a. ICON, ECMWF IFS, GFS), MET Norway (yr.no), DWD (MOSMIX)
- Mit kostenlosem Schlüssel: OpenWeatherMap, WeatherAPI.com
- Weltweite Ortssuche (findet auch „Zuerich“, Postleitzahlen, „Luzern (CH)“), Ortsliste mit mehreren Orten im selben Widget, Standort automatisch per IP

**Aussehen**
- Glas-Look mit verschwommen durchscheinendem Hintergrund, auch als deckende oder helle Karte
- Acht Farbvarianten plus eigene Farben mit Vorschau
- Kleine Anzeige in der Leiste mit Symbol und Temperatur – ein Klick öffnet die ganze Karte

**Vorlesen & Barrierefreiheit**
- Wetter vorlesen per Lautsprecher-Knopf auf der Karte, Rechtsklick-Menü oder Tastenkürzel; auf Wunsch auch die nächsten drei Tage und neue Wetterwarnungen – oder komplett abschaltbar (blendet auch das Lautsprecher-Symbol aus)
- Frei wählbare Stimme, Tempo und Lautstärke; natürliche offline laufende Piper-Stimmen (*Thorsten* & *Kerstin* für Deutsch, *Cori* & *Joe* für Englisch) lassen sich direkt in den Widget-Einstellungen unter *Vorlesen → Natürliche Stimmen* per Klick installieren und entfernen (alternativ auch über `Tux-Wetter-Stimme-installieren.sh`)
- Beschreibungen für Bildschirmleser (z. B. Orca) für Karte, Leiste, Warnungen, Tage und Ortswechsel

**Zuverlässig im Hintergrund & intensiv geprüft (V1.9)**
- **Sehr gründliche Programmprüfung & intensives Bugfixing:** Vollständige Tiefenprüfung aller QML-, JavaScript- und Shell-Module auf Randfälle, Timing-Probleme und Langzeitstabilität – abgesichert durch einen eigenen automatisierten Testparcours
- Sofort Werte nach dem Anmelden (aus dem Zwischenspeicher), automatisches Nachladen nach Suspend/Resume, gebündelte Warnabfragen (MeteoAlarm) und begrenzte Wiederholungsversuche ohne Request-Stürme
- Gehärtete Sicherungen: automatische SQLite-Sicherungen ohne Klartext-API-Schlüssel, atomarer Datei-Export über `sichern.py` (`0600`) ohne Geheimnisse in Prozess-Argumenten sowie Schutz vor überlaufenden `speech-dispatcher`-Logs
- Deutsch oder Englisch (automatisch nach Systemsprache oder fest); manuelle Update-Suche über ein beim Start in der Wetterkarte eingeblendetes Fenster oder in den Einstellungen (keine automatische Hintergrund-Suche)

## Installation

1. die `Veröffentlichung.zip` vom [neuesten Release](../../releases/latest) entpacken
2. `Tux-Wetter-installieren.sh` ausführen – oder die `.plasmoid`-Datei über *Einstellungen → Arbeitsfläche & Bildschirme → Miniprogramme beziehen → Von Datei installieren* einsetzen
3. In den Miniprogramm-Einstellungen Ort und Wetterdienst eintragen; für OpenWeatherMap/WeatherAPI den persönlichen Schlüssel dort ins Feld schreiben (nie in den Code)
4. Optional für eine natürliche Vorlese-Stimme: `Tux-Wetter-Stimme-installieren.sh` ausführen

Ausführliche Anleitung: [Anleitung-2-Ausfuehrlich.md](Programm/Anleitung-2-Ausfuehrlich.md)

## Ähnliche Projekte & Forks

- [TuX-Wetter für Cinnamon](https://github.com/19nkn80/Tux-Wetter-Cinnamon) – Fork von [19nkn80](https://github.com/19nkn80): eigenständiges Wetter-Desklet für Cinnamon 6.6 und neuer (z. B. Linux Mint), ohne KDE-Abhängigkeiten und ohne API-Schlüssel nutzbar

## Datenquellen, Datenschutz & Hinweise

- **Datenlizenzen & Grafiken:** Wetter-, Mess-, Mond- und Warndaten von Open-Meteo (nicht-kommerzielle API, CC BY 4.0), GeoNames (CC BY 4.0), MET Norway (CC BY 4.0), MeteoSchweiz (CC BY 4.0, Warnungen über EUMETNET – MeteoAlarm), GeoSphere Austria (CC BY 4.0), Deutscher Wetterdienst (CC BY 4.0, über Bright Sky), OpenWeather (CC BY-SA 4.0), WeatherAPI.com, © swisstopo und GeoJS. Luft- und Pollendaten enthalten veränderte Informationen des *Copernicus Atmosphere Monitoring Service* (weder die Europäische Kommission noch das ECMWF sind für deren Verwendung verantwortlich). Sämtliche Wettersymbole und SVG-Grafiken im Widget sind eigene Werke unter **GPL-3.0-or-later**. Optionale Sprachausgabe (erst auf Klick nachgeladen): Piper (MIT, enthält espeak-ng GPL-3.0-or-later und ONNX Runtime MIT) sowie gemeinfreie Stimmen (*Thorsten*, *Kerstin*, *Joe*: CC0; *Cori*: Public Domain / LibriVox).
- **Datenschutz & Update-Hinweis:** Hinaus gehen nur Ortskoordinaten an die jeweils gewählten Wetter- und Warndienste (automatische IP-Ortung über GeoJS ist standardmäßig aus). Bei OpenWeatherMap und WeatherAPI.com wird der eigene API-Schlüssel vorgabegemäß als URL-Parameter über HTTPS übertragen. Die automatische Update-Suche ist abgeschaltet: beim Start blendet die Wetterkarte ein kleines Fenster ein und fragt, ob auf GitHub nach einer neueren Version gesucht werden soll (ohne Ortsdaten, erst nach Klick auf *Ja, suchen*; in den Einstellungen unter *Neue Versionen* abschaltbar und jederzeit manuell startbar). Nur wenn du in den Einstellungen unter *Vorlesen → Natürliche Stimmen* auf *Installieren* klickst (oder `Tux-Wetter-Stimme-installieren.sh` startest), werden Piper von GitHub und das gewählte Sprachmodell von Hugging Face (mit SHA-256-Prüfung) heruntergeladen; das Vorlesen selbst erfolgt vollständig offline. Einzelheiten stehen in [Anleitung-2-Ausfuehrlich.md](Programm/Anleitung-2-Ausfuehrlich.md#k14).
- **Warnungen:** Angezeigte Wetterwarnungen ersetzen keine offizielle Unwetterwarnung.

## Über & Unterstützen

**Gefällt dir das Widget?**

In dieses Projekt fließt viel Zeit, Herzblut – und einiges an Kaffee. Alle Inhalte hier bleiben kostenlos. Wenn du meine Arbeit unterstützen möchtest, kannst du mir ganz unkompliziert über PayPal einen Kaffee ausgeben.

*Jeder Euro oder CHF-Franken hilft und motiviert!* ☕💛

[![Einen Kaffee ausgeben (PayPal)](assets/kaffee-button.svg)](https://paypal.me/Mastertac2000)

## Lizenz

Freie Software unter der **GPL-3.0-or-later** – siehe [LICENSE](LICENSE). Ohne jede Gewährleistung (*provided without any warranty*, siehe GPL-3.0 §§ 15–16).
