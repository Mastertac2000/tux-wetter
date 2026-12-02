// SPDX-FileCopyrightText: 2026 R.Bruns
// SPDX-License-Identifier: GPL-3.0-or-later

pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Shapes
import QtQuick.Effects
import QtQuick.Controls as QQC2
import org.kde.plasma.plasmoid
import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PC3
import "wetter.js" as W
import "warnung.js" as Wa
import "farben.js" as Fa
import "zusatz.js" as Z
import "sicherung.js" as S
import "anbieter.js" as A
import "vorlesen.js" as V
import "sprache.js" as T

// Die Wetterkarte im Glas-Look. Alle Masse beziehen sich auf eine 700×545 grosse Vorlage
// und werden mit s skaliert; main.qml hält die Karte immer in diesem Seitenverhältnis.
Item {
    id: karte

    required property var wetter
    readonly property real s: Math.min(width / 700, height / 545)
    readonly property string sp: wetter.sprache
    // Schriftgrösse immer mindestens 1 px (sonst meldet Qt bei initialer Grösse 0 Warnungen)
    function px(n) {
        return Math.max(1, n * s)
    }
    // Schatten-Effekt für Wettersymbole auf der hellen Karte (nur erzeugt, wenn hellModus aktiv ist)
    Component {
        id: schattenEffekt
        MultiEffect { shadowEnabled: true; shadowColor: "#803A4570"; shadowBlur: 0.5; shadowVerticalOffset: 1 }
    }

    // Für Bildschirmleser (Orca): die Karte als Ganzes; die einzelnen Werte haben eigene Namen
    // (Accessible.name), die die Zeichen ausschreiben (sag: „7°“ → „7 Grad“)
    Accessible.role: Accessible.Pane
    Accessible.name: "Tux-Wetter, " + Plasmoid.configuration.locationName
    function sag(text) {
        return V.sprechbar(text, karte.sp)
    }
    // Abstand der Ortszeile vom rechten Rand: Platz für den Vorleseknopf, wenn es ihn gibt
    readonly property real rechtsFrei: vorleseKnopf.visible ? 28 * karte.s + vorleseKnopf.width + 12 * karte.s : 30 * karte.s
    // Text in der Anzeigesprache (siehe main.qml)
    function t(text) {
        return karte.wetter.t.apply(null, arguments)
    }
    // Tagesdetails: Index des angeklickten Vorschautags (-1 = die nächsten Stunden wie üblich)
    property int gewaehlterTag: -1
    readonly property var tagDetails: gewaehlterTag >= 0 && gewaehlterTag < wetter.tage.length ? wetter.tage[gewaehlterTag] : null
    readonly property bool details: Plasmoid.configuration.showDetails

    // Nach einer Minute ohne Klick wieder die nächsten Stunden zeigen (bei Tagwechsel neu starten)
    Timer {
        id: tagDetailsTimer
        interval: 60000
        onTriggered: karte.gewaehlterTag = -1
    }
    onGewaehlterTagChanged: {
        if (gewaehlterTag >= 0)
            tagDetailsTimer.restart()
        else
            tagDetailsTimer.stop()
    }
    Connections {
        target: karte.wetter
        function onTageChanged() { karte.gewaehlterTag = -1 }
    }

    // Mausrad über der Karte: zum nächsten oder vorherigen gespeicherten Ort
    WheelHandler {
        enabled: karte.wetter.mehrereOrte
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        property real summe: 0
        onWheel: event => {
            summe += event.angleDelta.y
            if (Math.abs(summe) >= 120) {
                karte.wetter.ortWechseln(summe > 0 ? -1 : 1)
                summe = 0
            }
        }
    }
    // Helle Karte (Einstellung): dunkle Schrift auf stark aufgehellten Farben des Schemas
    readonly property bool hellModus: Plasmoid.configuration.lightCard
    // Farbe von Schrift und Linien: weiss auf der dunklen, dunkelblau auf der hellen Karte
    readonly property color vorder: hellModus ? "#1B1F33" : "#FFFFFF"
    function farbe(deckkraft) {
        return Qt.alpha(vorder, deckkraft)
    }
    // Einfarbige Symbole gibt es weiss und (auf der hellen Karte) dunkel
    function symbolDatei(name) {
        return Qt.resolvedUrl("../icons/" + name + (hellModus ? "-dunkel" : "") + ".svg")
    }
    readonly property color hell: vorder
    function zahl(x) {
        if (!x || x < 0.05)
            return "0"
        const s = x < 0.95 ? x.toFixed(1) : String(Math.round(x))
        return sp === "en" ? s : s.replace(".", ",")
    }
    // Farben des gewählten Farbschemas (Einstellungen)
    readonly property var verlauf: (hellModus ? Fa.verlaufHell : Fa.verlauf)(Plasmoid.configuration.colorScheme,
                                   Plasmoid.configuration.customColorStart, Plasmoid.configuration.customColorEnd)
    readonly property color schimmer: Fa.schimmer(Plasmoid.configuration.colorScheme, Plasmoid.configuration.customColorStart)
    readonly property color gedimmt: karte.farbe(hellModus ? 0.62 : 0.55)
    readonly property string schrift: Kirigami.Theme.defaultFont.family

    // ── Glas-Effekt: das Hintergrundbild scheint verschwommen durch die Karte ──
    // Das Hintergrundbild liegt im selben Fenster wie das Widget und wird mit ShaderEffectSource
    // abgegriffen (wird auch nachgeführt, wenn das Wallpaper-Plugin asynchron nachlädt).
    // In Leisten gibt es keins; dann bleibt die normale Karte.
    property Item hintergrund: null
    readonly property bool glas: Plasmoid.configuration.glassEffect && hintergrund !== null
    // Animationen der Karte nur aktualisieren, solange sie auch sichtbar ist (spart CPU im zugeklappten Leisten-Popup)
    readonly property real animZeit: visible ? wetter.animationsZeit : 0
    // Zusätzlich erfasster Rand, damit der Weichzeichner an den Kanten nicht ausfranst
    readonly property real glasRand: 48
    property rect ausschnitt: Qt.rect(0, 0, 0, 0)

    function sichtbaresElement(element) {
        if (!element)
            return null
        if (element.sourceComponent !== undefined && element.item !== undefined)
            return sichtbaresElement(element.item)
        if (element.width > 0 && element.height > 0)
            return element
        if (!element.children)
            return null
        for (let i = 0; i < element.children.length; i++) {
            const kind = sichtbaresElement(element.children[i])
            if (kind)
                return kind
        }
        return null
    }

    function hintergrundAktualisieren() {
        if (!Plasmoid.configuration.glassEffect) {
            hintergrund = null
            return
        }
        const c = Plasmoid.containment
        const gefunden = c && c.wallpaperGraphicsObject ? sichtbaresElement(c.wallpaperGraphicsObject) : null
        if (gefunden !== hintergrund)
            hintergrund = gefunden
    }

    function lageAktualisieren() {
        if (!glas || !hintergrund)
            return
        const p = karte.mapToItem(hintergrund, 0, 0)
        if (p.x !== ausschnitt.x || p.y !== ausschnitt.y
                || width !== ausschnitt.width || height !== ausschnitt.height)
            ausschnitt = Qt.rect(p.x, p.y, width, height)
    }

    onXChanged: lageAktualisieren()
    onYChanged: lageAktualisieren()
    onWidthChanged: lageAktualisieren()
    onHeightChanged: lageAktualisieren()
    onGlasChanged: lageAktualisieren()
    Component.onCompleted: hintergrundAktualisieren()

    // Hintergrund beim Einschalten des Glas-Effekts oder spätem Wallpaper-Laden ermitteln;
    // langsamer Fallback (1 s) für Positionsänderungen des Desktop-Containers (schont CPU/Akku)
    Timer {
        interval: karte.hintergrund === null ? 500 : 1000
        repeat: true
        triggeredOnStart: true
        running: Plasmoid.configuration.glassEffect && karte.visible
        onTriggered: {
            karte.hintergrundAktualisieren()
            karte.lageAktualisieren()
        }
    }

    ShaderEffectSource {
        id: hintergrundTextur
        visible: false
        width: karte.width + 2 * karte.glasRand
        height: karte.height + 2 * karte.glasRand
        // Viertel-Auflösung: verstärkt die Unschärfe und spart Rechenleistung
        textureSize: Qt.size(Math.max(1, width / 4), Math.max(1, height / 4))
        sourceItem: karte.glas ? karte.hintergrund : null
        sourceRect: Qt.rect(karte.ausschnitt.x - karte.glasRand, karte.ausschnitt.y - karte.glasRand,
                            karte.ausschnitt.width + 2 * karte.glasRand,
                            karte.ausschnitt.height + 2 * karte.glasRand)
    }

    Item {
        id: glasMaske
        visible: false
        layer.enabled: karte.glas
        width: hintergrundTextur.width
        height: hintergrundTextur.height

        Rectangle {
            x: karte.glasRand
            y: karte.glasRand
            width: karte.width
            height: karte.height
            radius: 22 * karte.s
            antialiasing: true
        }
    }

    MultiEffect {
        x: -karte.glasRand
        y: -karte.glasRand
        width: hintergrundTextur.width
        height: hintergrundTextur.height
        visible: karte.glas
        source: hintergrundTextur
        autoPaddingEnabled: false
        blurEnabled: true
        blur: 1.0
        blurMax: 64
        saturation: 0.25
        // Abgedunkelt, damit die weisse Schrift auch über hellen Bildstellen lesbar bleibt
        brightness: -Plasmoid.configuration.glassDarken / 100
        maskEnabled: true
        maskSource: glasMaske
    }

    // Abgerundetes Rechteck als ShapePath (kompatibel ab Qt 6.0, ohne Qt-6.8-Pflicht von PathRectangle)
    component RundPfad: ShapePath {
        property real x0: 0
        property real y0: 0
        property real w: karte.width
        property real h: karte.height
        readonly property real r: Math.max(0, Math.min(22 * karte.s, w / 2, h / 2))
        startX: x0 + r
        startY: y0
        PathLine { x: x0 + w - r; y: y0 }
        PathArc { x: x0 + w; y: y0 + r; radiusX: r; radiusY: r }
        PathLine { x: x0 + w; y: y0 + h - r }
        PathArc { x: x0 + w - r; y: y0 + h; radiusX: r; radiusY: r }
        PathLine { x: x0 + r; y: y0 + h }
        PathArc { x: x0; y: y0 + h - r; radiusX: r; radiusY: r }
        PathLine { x: x0; y: y0 + r }
        PathArc { x: x0 + r; y: y0; radiusX: r; radiusY: r }
    }

    // Hintergrund: Verlauf des Farbschemas (Standard violett) mit Schimmer unten links
    Shape {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer
        opacity: (karte.glas ? Plasmoid.configuration.glassTint : Plasmoid.configuration.backgroundOpacity) / 100

        RundPfad {
            strokeColor: "transparent"
            fillGradient: LinearGradient {
                x1: 0; y1: 0
                x2: karte.width; y2: karte.height
                GradientStop { position: 0.0; color: karte.verlauf[0] }
                GradientStop { position: 0.5; color: karte.verlauf[1] }
                GradientStop { position: 1.0; color: karte.verlauf[2] }
            }
        }
        RundPfad {
            strokeColor: "transparent"
            fillGradient: RadialGradient {
                centerX: karte.width * 0.05; centerY: karte.height * 1.05
                focalX: centerX; focalY: centerY
                centerRadius: karte.width * 0.6
                GradientStop { position: 0.0; color: Qt.alpha(karte.schimmer, karte.hellModus ? 0.3 : 0.78) }
                GradientStop { position: 1.0; color: Qt.alpha(karte.schimmer, 0) }
            }
        }
        RundPfad {
            x0: 0.5; y0: 0.5
            w: Math.max(0, karte.width - 1)
            h: Math.max(0, karte.height - 1)
            fillColor: "transparent"
            strokeColor: karte.farbe(0.18)
            strokeWidth: 1
        }
    }

    // Glanz und heller Rand für den Glas-Effekt; unabhängig von der Tönung immer sichtbar
    Shape {
        anchors.fill: parent
        visible: karte.glas
        preferredRendererType: Shape.CurveRenderer

        RundPfad {
            strokeColor: "transparent"
            fillGradient: LinearGradient {
                x1: 0; y1: 0
                x2: karte.width * 0.35; y2: karte.height
                GradientStop { position: 0.0; color: Qt.rgba(1, 1, 1, 0.16) }
                GradientStop { position: 0.45; color: Qt.rgba(1, 1, 1, 0.03) }
                GradientStop { position: 1.0; color: Qt.rgba(1, 1, 1, 0) }
            }
        }
        RundPfad {
            x0: 0.6; y0: 0.6
            w: Math.max(0, karte.width - 1.2)
            h: Math.max(0, karte.height - 1.2)
            fillColor: "transparent"
            strokeWidth: 1.2
            strokeColor: karte.farbe(0.38)
        }
    }

    Text {
        visible: !karte.wetter.geladen
        anchors.centerIn: parent
        width: parent.width - 60 * karte.s
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.Wrap
        // Fehlermeldungen enthalten Text des Anbieters: nie als HTML deuten
        textFormat: Text.PlainText
        text: karte.wetter.fehler || karte.t("Lade Wetterdaten …")
        color: karte.gedimmt
        font.family: karte.schrift
        font.pixelSize: karte.px(20)
    }

    Item {
        anchors.fill: parent
        visible: karte.wetter.geladen

        // ── Kopfbereich links: Symbol, Ort, Temperatur ──
        WetterSymbol {
            // Auf der hellen Karte ein leichter Schatten, damit weisse Wolken sichtbar bleiben
            layer.enabled: karte.hellModus
            layer.effect: karte.hellModus ? schattenEffekt : null
            x: 26 * karte.s; y: 30 * karte.s
            width: 104 * karte.s; height: width
            Accessible.role: Accessible.Graphic
            Accessible.name: W.beschreibung(karte.wetter.code, karte.wetter.tag, karte.sp)
            code: karte.wetter.code
            tag: karte.wetter.tag
            zeit: karte.animZeit
        }

        Text {
            id: ort
            x: 146 * karte.s; y: 24 * karte.s
            // Volle Breite bis zum rechten Rand (bzw. zum Ortsumschalter); sehr lange Namen werden erst
            // kleiner, dann gekürzt
            width: Math.max(0, (ortWahl.visible ? ortWahl.x - 10 * karte.s : parent.width - karte.rechtsFrei - 4 * karte.s) - x)
            height: 34 * karte.s
            verticalAlignment: Text.AlignVCenter
            fontSizeMode: Text.HorizontalFit
            minimumPixelSize: Math.max(1, Math.round(18 * karte.s))
            elide: Text.ElideRight
            // Der Name kann von der Ortung (GeoJS) stammen: nie als HTML deuten
            textFormat: Text.PlainText
            text: Plasmoid.configuration.locationName
            color: karte.hell
            font.family: karte.schrift
            font.pixelSize: karte.px(25)
            font.weight: Font.Medium

            Accessible.description: karte.t("Jetzt aktualisieren")
            Accessible.onPressAction: karte.wetter.aktualisieren()

            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: karte.wetter.aktualisieren()
            }
        }

        // Umschalter für mehrere Orte: ‹ 2/3 ›
        Row {
            id: ortWahl
            visible: karte.wetter.mehrereOrte
            anchors.right: parent.right
            anchors.rightMargin: karte.rechtsFrei
            anchors.verticalCenter: ort.verticalCenter
            spacing: 2 * karte.s

            // Warnung an einem anderen Ort der Ortsliste: Dreieck in der Farbe der stärksten; Klick zeigt den Ort
            Canvas {
                id: andereWarnung
                readonly property var a: karte.wetter.andereWarnungen
                readonly property int stufe: a.length ? a[0].liste[0].stufe : 0
                visible: stufe > 0
                anchors.verticalCenter: parent.verticalCenter
                width: 20 * karte.s; height: width
                onStufeChanged: requestPaint()
                onWidthChanged: requestPaint()
                onPaint: {
                    const c = getContext("2d"), b = width
                    c.reset()
                    if (!stufe)
                        return
                    c.lineJoin = "round"
                    c.lineWidth = Math.max(1, b * 0.07)
                    c.strokeStyle = "#1A1A1A"
                    c.fillStyle = Wa.FARBEN[stufe]
                    c.beginPath(); c.moveTo(b / 2, b * 0.08); c.lineTo(b * 0.95, b * 0.9); c.lineTo(b * 0.05, b * 0.9); c.closePath()
                    c.fill(); c.stroke()
                    c.fillStyle = Wa.SCHRIFT[stufe]
                    c.fillRect(b * 0.45, b * 0.36, b * 0.1, b * 0.3)
                    c.fillRect(b * 0.45, b * 0.72, b * 0.1, b * 0.1)
                }
                HoverHandler {
                    id: andereMaus
                    cursorShape: Qt.PointingHandCursor
                }
                TapHandler { onTapped: if (andereWarnung.a.length) karte.wetter.ortZeigen(andereWarnung.a[0].ort) }
                Accessible.role: Accessible.Button
                Accessible.name: andereWarnung.a.length
                    ? karte.sag(andereWarnung.a.map(x => karte.t("Für %1", x.ort.name) + ": " + V.warnText(x.liste[0], karte.wetter.jetzt, karte.sp)).join(". "))
                    : ""
                Accessible.description: karte.t("Klicken zeigt %1", andereWarnung.a.length ? andereWarnung.a[0].ort.name : "")
                Accessible.onPressAction: if (andereWarnung.a.length) karte.wetter.ortZeigen(andereWarnung.a[0].ort)
                QQC2.ToolTip.visible: andereMaus.hovered
                QQC2.ToolTip.text: andereWarnung.a.map(x => T.ohneHtml(x.ort.name) + ": " + Wa.kurztext(x.liste[0], karte.wetter.jetzt, x.liste.length - 1, karte.sp)).join("\n")
                                   + "\n" + karte.t("Klicken zeigt %1", andereWarnung.a.length ? T.ohneHtml(andereWarnung.a[0].ort.name) : "")
            }
            Item { width: 4 * karte.s; height: 1; visible: andereWarnung.visible }

            Repeater {
                model: [-1, 0, 1]
                Text {
                    id: wahl
                    required property int modelData
                    anchors.verticalCenter: parent.verticalCenter
                    text: modelData < 0 ? "‹" : modelData > 0 ? "›"
                          : (karte.wetter.ortsIndex >= 0 ? (karte.wetter.ortsIndex + 1) + "/" + karte.wetter.ortsListe.length : "–")
                    color: modelData === 0 ? karte.gedimmt : (wahlMaus.containsMouse ? karte.hell : karte.farbe(0.75))
                    font.family: karte.schrift
                    font.pixelSize: karte.px(modelData === 0 ? 15 : 26)
                    leftPadding: modelData === 0 ? 0 : 4 * karte.s
                    rightPadding: leftPadding
                    Accessible.role: modelData === 0 ? Accessible.StaticText : Accessible.Button
                    Accessible.name: modelData < 0 ? karte.t("Vorheriger Ort") : modelData > 0 ? karte.t("Nächster Ort")
                                     : (karte.wetter.ortsIndex >= 0 ? karte.t("Ort %1 von %2", karte.wetter.ortsIndex + 1, karte.wetter.ortsListe.length) : "")
                    Accessible.onPressAction: if (modelData !== 0) karte.wetter.ortWechseln(modelData)
                    MouseArea {
                        id: wahlMaus
                        anchors.fill: parent
                        anchors.margins: -3 * karte.s
                        enabled: wahl.modelData !== 0
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: karte.wetter.ortWechseln(wahl.modelData)
                    }
                }
            }
        }

        Text {
            id: grossTemp
            x: 140 * karte.s; y: 44 * karte.s
            text: karte.wetter.grad(karte.wetter.anzeigeTemp)
            Accessible.name: karte.t(karte.wetter.fahrenheit ? "%1 Grad Fahrenheit" : "%1 Grad", text)
                             + (karte.wetter.gemessen ? " (" + karte.t("gemessen") + ")" : "")
            color: karte.hell
            // Woher die Temperatur stammt: Messstation oder Vorhersagemodell
            HoverHandler { id: tempMaus }
            QQC2.ToolTip.visible: tempMaus.hovered
            QQC2.ToolTip.text: karte.wetter.gemessen
                ? karte.t("Gemessen um %1 an der Station %2 (%3), %4 km entfernt", Qt.formatTime(new Date(karte.wetter.messung.zeit), "HH:mm"),
                          karte.wetter.messung.station, karte.wetter.messung.quelle, karte.wetter.messung.km.toFixed(0))
                  + "\n" + karte.t("Vorhersagemodell: %1°", karte.wetter.grad(karte.wetter.temperatur))
                : karte.t("Wert des Vorhersagemodells")
            font.family: karte.schrift
            // Dreistellige Werte (z.B. -12 oder 104 °F) etwas kleiner, damit °C/°F nicht an die
            // Werte rechts stösst; die Grundlinie bleibt dabei gleich
            font.pixelSize: Math.max(1, 86 * karte.s * Math.min(1, Math.max(0, kopfWerte.x - 20 * karte.s - einheit.width - 8 * karte.s - x)
                                                                / Math.max(1, grossMass.advanceWidth)))
            font.weight: Font.Normal
            topPadding: karte.s > 0 ? grossSchrift.ascent * (1 - font.pixelSize / (86 * karte.s)) : 0
        }

        // Masse der Temperatur in voller Grösse: Breite des Textes und Oberlänge der Schrift
        TextMetrics {
            id: grossMass
            font: grossSchrift.font
            text: grossTemp.text
        }
        FontMetrics {
            id: grossSchrift
            font.family: karte.schrift
            font.pixelSize: karte.px(86)
            font.weight: Font.Normal
        }

        Column {
            id: einheit
            anchors.left: grossTemp.right
            anchors.leftMargin: 8 * karte.s
            y: grossTemp.y + 18 * karte.s
            spacing: 14 * karte.s

            Repeater {
                model: [false, true]
                Text {
                    required property bool modelData
                    text: modelData ? "°F" : "°C"
                    Accessible.role: Accessible.RadioButton
                    Accessible.name: modelData ? karte.t("Grad Fahrenheit") : karte.t("Grad Celsius")
                    Accessible.checkable: true
                    Accessible.checked: karte.wetter.fahrenheit === modelData
                    Accessible.onPressAction: Plasmoid.configuration.useFahrenheit = modelData
                    color: karte.wetter.fahrenheit === modelData ? karte.hell : karte.farbe(0.4)
                    font.family: karte.schrift
                    font.pixelSize: karte.px(23)

                    MouseArea {
                        anchors.fill: parent
                        anchors.margins: -4 * karte.s
                        cursorShape: Qt.PointingHandCursor
                        onClicked: Plasmoid.configuration.useFahrenheit = parent.modelData
                    }
                }
            }
        }

        // ── Kopfbereich rechts unter dem Ortsnamen: Wind, Regenwahrscheinlichkeit heute,
        //    Luftfeuchtigkeit, Beschreibung, Höchst/Tiefst ──
        Row {
            id: kopfWerte
            anchors.right: parent.right
            anchors.rightMargin: 34 * karte.s
            y: 72 * karte.s
            spacing: 8 * karte.s

            Image {
                anchors.verticalCenter: parent.verticalCenter
                width: 24 * karte.s; height: width
                source: karte.symbolDatei("wind")
                sourceSize: Qt.size(width * 2, height * 2)
                opacity: 0.85
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: Math.round(karte.wetter.wind) + "<font size=\"1\" color=\"" + (karte.hellModus ? "#B31B1F33" : "#B3FFFFFF") + "\"> km/h</font>"
                textFormat: Text.StyledText
                Accessible.name: karte.sag(karte.t("Wind %1 km/h", Math.round(karte.wetter.wind))
                                           + (karte.wetter.windRichtung !== null
                                              ? " " + karte.t("aus %1", W.himmelsrichtung(karte.wetter.windRichtung, karte.sp, true)) : ""))
                // Bei einer Windwarnung in der Warnfarbe
                color: karte.wetter.windWarnung ? (karte.hellModus ? Wa.AUF_HELL : Wa.AUF_KARTE)[karte.wetter.windWarnung.stufe] : karte.hell
                font.family: karte.schrift
                font.pixelSize: karte.px(23)
                font.weight: Font.Medium
            }
            // Windrichtung: Pfeil zeigt, wohin der Wind weht; Tooltip nennt, woher er kommt
            Canvas {
                id: windPfeil
                visible: karte.wetter.windRichtung !== null
                anchors.verticalCenter: parent.verticalCenter
                width: 18 * karte.s; height: width
                rotation: (karte.wetter.windRichtung || 0) + 180
                readonly property color f: karte.vorder
                onFChanged: requestPaint()
                onWidthChanged: requestPaint()
                onPaint: {
                    const c = getContext("2d"), b = width
                    c.reset()
                    c.fillStyle = f
                    c.beginPath(); c.moveTo(b / 2, b * 0.05); c.lineTo(b * 0.85, b * 0.92); c.lineTo(b / 2, b * 0.7); c.lineTo(b * 0.15, b * 0.92)
                    c.closePath(); c.fill()
                }
                HoverHandler { id: pfeilMaus }
                QQC2.ToolTip.visible: pfeilMaus.hovered
                QQC2.ToolTip.text: karte.wetter.windRichtung === null ? ""
                                   : karte.t("Wind aus %1 (%2°)", W.himmelsrichtung(karte.wetter.windRichtung, karte.sp, true),
                                             Math.round(karte.wetter.windRichtung))
            }
            Item { width: 14 * karte.s; height: 1 }
            Image {
                anchors.verticalCenter: parent.verticalCenter
                width: 27 * karte.s; height: width
                source: Qt.resolvedUrl("../icons/umbrella.svg")
                sourceSize: Qt.size(width * 2, height * 2)
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: (karte.wetter.niederschlag < 0 ? "–" : karte.wetter.niederschlag) + "%"
                Accessible.name: karte.wetter.niederschlag < 0 ? karte.t("Regenwahrscheinlichkeit heute unbekannt")
                                 : karte.sag(karte.t("Regenwahrscheinlichkeit heute %1 %", karte.wetter.niederschlag))
                color: karte.hell
                font.family: karte.schrift
                font.pixelSize: karte.px(23)
                font.weight: Font.Medium
            }
            Item { width: 14 * karte.s; height: 1 }
            Image {
                anchors.verticalCenter: parent.verticalCenter
                width: 20 * karte.s; height: width
                source: Qt.resolvedUrl("../icons/drop.svg")
                sourceSize: Qt.size(width * 2, height * 2)
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: karte.wetter.feuchte + "%"
                Accessible.name: karte.sag(karte.t("Luftfeuchtigkeit %1 %", karte.wetter.feuchte))
                color: karte.hell
                font.family: karte.schrift
                font.pixelSize: karte.px(23)
                font.weight: Font.Medium
            }
        }

        Text {
            anchors.right: parent.right
            anchors.rightMargin: 34 * karte.s
            y: 112 * karte.s
            width: 300 * karte.s
            horizontalAlignment: Text.AlignRight
            elide: Text.ElideRight
            text: W.beschreibung(karte.wetter.code, karte.wetter.tag, karte.sp)
            color: karte.hell
            font.family: karte.schrift
            font.pixelSize: karte.px(20)
        }

        Text {
            id: hochTief
            anchors.right: parent.right
            anchors.rightMargin: 34 * karte.s
            y: 148 * karte.s
            text: karte.wetter.grad(karte.wetter.heuteMax) + "° / " + karte.wetter.grad(karte.wetter.heuteMin) + "°"
            Accessible.name: karte.t("Heute höchstens %1, tiefstens %2 Grad", karte.wetter.grad(karte.wetter.heuteMax), karte.wetter.grad(karte.wetter.heuteMin))
            color: karte.hell
            font.family: karte.schrift
            font.pixelSize: karte.px(23)

            // Ab wann die Spanne gilt (OpenWeatherMap ohne Werte vom Morgen), zeigt ein Tooltip beim
            // Überfahren. Der Plasma-Tooltip aus main.qml erscheint nur in der Leiste, nicht auf dem
            // Desktop; darum haben auch Warnband und „Stand …“ eigene Tooltips.
            HoverHandler {
                id: hochTiefMaus
                enabled: karte.wetter.heuteAb >= 9
            }
            QQC2.ToolTip.visible: hochTiefMaus.hovered
            QQC2.ToolTip.text: karte.t("Höchst/Tiefst heute erst ab %1 Uhr bekannt", karte.wetter.heuteAb)
        }

        // Gefühlte Temperatur links von Höchst/Tiefst
        Text {
            id: gefuehltText
            visible: Plasmoid.configuration.feelsLike && karte.wetter.gefuehlt !== null
            anchors.right: hochTief.left
            anchors.rightMargin: 16 * karte.s
            anchors.baseline: hochTief.baseline
            text: karte.t("gefühlt %1°", karte.wetter.grad(karte.wetter.gefuehlt || 0))
            Accessible.name: karte.sag(text)
            color: karte.gedimmt
            font.family: karte.schrift
            font.pixelSize: karte.px(19)
        }

        // ── Stundenwerte (in den Tagesdetails stattdessen die Temperaturkurve, siehe unten) ──
        Row {
            visible: karte.tagDetails === null
            x: 34 * karte.s
            // Gleicher Abstand unter „Höchst / Tiefst“ wie zwischen den Zeilen rechts oben
            y: 198 * karte.s
            width: parent.width - 68 * karte.s

            Repeater {
                model: karte.wetter.stunden
                Item {
                    id: stunde
                    required property var modelData
                    width: parent.width / 6
                    height: 120 * karte.s
                    // Für Bildschirmleser eine Zeile je Stunde: „14 Uhr: Bedeckt, 7 Grad“
                    Accessible.role: Accessible.StaticText
                    Accessible.name: karte.sag(stunde.modelData.zeit + ": " + W.beschreibung(stunde.modelData.code, stunde.modelData.tag, karte.sp)
                                               + ", " + karte.wetter.grad(stunde.modelData.temp) + "°")

                    Text {
                        Accessible.ignored: true
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: stunde.modelData.zeit
                        color: karte.gedimmt
                        font.family: karte.schrift
                        font.pixelSize: karte.px(20)
                    }
                    WetterSymbol {
                        // Auf der hellen Karte ein leichter Schatten, damit weisse Wolken sichtbar bleiben
                        layer.enabled: karte.hellModus && karte.tagDetails === null
                        layer.effect: layer.enabled ? schattenEffekt : null
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: 30 * karte.s
                        width: 54 * karte.s; height: width
                        code: stunde.modelData.code
                        tag: stunde.modelData.tag
                        zeit: karte.animZeit
                    }
                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: 84 * karte.s
                        Accessible.ignored: true
                        text: karte.wetter.grad(stunde.modelData.temp) + "°"
                        color: karte.hell
                        font.family: karte.schrift
                        font.pixelSize: karte.px(25)
                        font.weight: Font.Medium
                    }
                }
            }
        }

        // ── Tagesdetails: Temperaturkurve über den Tag, darüber Uhrzeit und Symbol alle 3 Stunden ──
        Item {
            id: tagKurve
            visible: karte.tagDetails !== null
            x: 34 * karte.s
            y: 198 * karte.s
            width: parent.width - 68 * karte.s
            height: 120 * karte.s
            readonly property var punkte: karte.tagDetails && karte.tagDetails.verlauf && karte.tagDetails.verlauf.length
                                          ? karte.tagDetails.verlauf.slice().sort((a, b) => a.h - b.h)
                                          : (karte.tagDetails ? karte.tagDetails.stunden.map(x => ({ h: +x.zeit.substring(0, 2), temp: x.temp })) : [])
            readonly property real tiefst: punkte.length ? Math.min(...punkte.map(p => p.temp)) : 0
            readonly property real hoechst: punkte.length ? Math.max(...punkte.map(p => p.temp)) : 1
            // Kurvenbereich unten; die Beschriftungen stehen über den Punkten (genug Abstand zum Symbol darüber)
            readonly property real oben: 86 * karte.s
            readonly property real unten: 115 * karte.s
            function xBei(h) { return (h + 0.5) / 24 * width }
            function yBei(temp) {
                return unten - (temp - tiefst) / Math.max(1, hoechst - tiefst) * (unten - oben)
            }
            // Temperatur zu einer Stunde, aus den Punkten der Kurve (für die Beschriftungen)
            function tempBei(h) {
                const p = punkte.find(x => x.h === h)
                return p ? p.temp : null
            }

            Canvas {
                id: kurvenBild
                anchors.fill: parent
                readonly property var p: tagKurve.punkte
                readonly property color f: karte.vorder
                onPChanged: requestPaint()
                onFChanged: requestPaint()
                onWidthChanged: requestPaint()
                onHeightChanged: requestPaint()
                onPaint: {
                    const c = getContext("2d")
                    c.reset()
                    if (p.length < 2)
                        return
                    // Fläche unter der Kurve, dann die Linie
                    c.beginPath()
                    c.moveTo(tagKurve.xBei(p[0].h), tagKurve.unten + 4 * karte.s)
                    for (const q of p) c.lineTo(tagKurve.xBei(q.h), tagKurve.yBei(q.temp))
                    c.lineTo(tagKurve.xBei(p[p.length - 1].h), tagKurve.unten + 4 * karte.s)
                    c.closePath()
                    c.fillStyle = Qt.alpha(f, 0.10)
                    c.fill()
                    c.beginPath()
                    p.forEach((q, i) => (i ? c.lineTo : c.moveTo).call(c, tagKurve.xBei(q.h), tagKurve.yBei(q.temp)))
                    c.lineWidth = Math.max(1.5, 2.2 * karte.s)
                    c.lineJoin = "round"
                    c.strokeStyle = Qt.alpha(f, 0.85)
                    c.stroke()
                }
            }

            Repeater {
                model: karte.tagDetails ? karte.tagDetails.stunden : []
                Item {
                    id: kurvenStunde
                    required property var modelData
                    readonly property int h: +modelData.zeit.substring(0, 2)
                    readonly property var temp: tagKurve.tempBei(h) !== null ? tagKurve.tempBei(h) : modelData.temp
                    x: tagKurve.xBei(h) - width / 2
                    width: 60 * karte.s
                    height: tagKurve.height
                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: kurvenStunde.modelData.zeit
                        color: karte.gedimmt
                        font.family: karte.schrift
                        font.pixelSize: karte.px(17)
                    }
                    WetterSymbol {
                        // Auf der hellen Karte ein leichter Schatten, damit weisse Wolken sichtbar bleiben
                        layer.enabled: karte.hellModus && karte.tagDetails !== null
                        layer.effect: layer.enabled ? schattenEffekt : null
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: 22 * karte.s
                        width: 34 * karte.s; height: width
                        code: kurvenStunde.modelData.code
                        tag: kurvenStunde.modelData.tag
                        zeit: karte.animZeit
                    }
                    Rectangle {
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: tagKurve.yBei(kurvenStunde.temp) - height / 2
                        width: 7 * karte.s; height: width; radius: width / 2
                        color: karte.vorder
                    }
                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: tagKurve.yBei(kurvenStunde.temp) - height - 3 * karte.s
                        text: karte.wetter.grad(kurvenStunde.temp) + "°"
                        color: karte.hell
                        font.family: karte.schrift
                        font.pixelSize: karte.px(16)
                        font.weight: Font.Medium
                    }
                }
            }
        }

        Rectangle {
            id: trenner
            x: 36 * karte.s
            y: tagListe.y - 12 * karte.s - height
            width: parent.width - 72 * karte.s
            height: Math.max(1, karte.s)
            color: karte.farbe(0.16)
        }

        // ── Wetterwarnung als farbiges Band unter der grossen Temperatur (die stärkste; weitere im Tooltip) ──
        // Senkrecht mittig zwischen der Grundlinie der Temperatur und den Stundenwerten. Es beginnt unter
        // der Temperatur; ein langer Text rückt nach links, damit er nicht an „Höchst / Tiefst“ stösst.
        Rectangle {
            id: warnband
            readonly property var w: karte.wetter.warnung
            readonly property real rechtsFrei: (gefuehltText.visible ? gefuehltText.x : hochTief.x) - 16 * karte.s
            visible: w !== null
            x: Math.max(34 * karte.s, Math.min(grossTemp.x + 4 * karte.s, rechtsFrei - width))
            y: (grossTemp.y + grossTemp.baselineOffset + 198 * karte.s) / 2 - height / 2 + 2 * karte.s
            // Breite aus der natürlichen Textbreite (nicht aus der Zeile, sonst entsteht eine Bindungsschleife).
            // Aufgerundet mit 1 px Luft: fehlt dem Text auch nur ein Bruchteil eines Pixels, kürzt Qt ihn mit „…“
            // „· +2“ (weitere Warnungen) steht in einem eigenen Text, der nie gekürzt wird
            readonly property real mehrBreite: warnMehr.visible ? warnMehr.implicitWidth + 4 * karte.s : 0
            width: Math.max(0, Math.min(dreieck.width + 6 * karte.s + Math.ceil(warnText.implicitWidth) + 1 + mehrBreite + 22 * karte.s, rechtsFrei - 34 * karte.s))
            height: 22 * karte.s
            radius: height / 2
            color: w ? Wa.FARBEN[w.stufe] : "transparent"

            // Alle Warnungen ausführlich (Böen nach Höhenlage, stärkere Böen laut Vorhersage) beim Überfahren
            readonly property string seite: Wa.warnSeite(w, karte.sp)
            HoverHandler {
                id: warnMaus
                cursorShape: warnband.seite ? Qt.PointingHandCursor : Qt.ArrowCursor
            }
            // Klick öffnet die amtliche Warnseite des Wetterdienstes im Browser
            TapHandler {
                enabled: warnband.seite !== ""
                onTapped: Qt.openUrlExternally(warnband.seite)
            }
            Accessible.role: seite ? Accessible.Button : Accessible.StaticText
            Accessible.name: karte.sag(karte.wetter.warnungen.map(x => V.warnText(x, karte.wetter.jetzt, karte.sp)).join(". "))
            Accessible.description: seite ? karte.t("Klicken öffnet die Warnseite von %1", w.quelle) : ""
            Accessible.onPressAction: if (seite) Qt.openUrlExternally(seite)
            QQC2.ToolTip.visible: warnMaus.hovered && w !== null
            QQC2.ToolTip.text: karte.wetter.warnungen.map(x => Wa.langtext(x, karte.wetter.jetzt, karte.sp)).join("\n\n")
                               + (seite ? "\n\n" + karte.t("Klicken öffnet die Warnseite von %1", w.quelle) : "")

            Row {
                id: warnInhalt
                anchors.centerIn: parent
                spacing: 6 * karte.s
                // Warndreieck in der Schriftfarbe des Bands
                Canvas {
                    id: dreieck
                    anchors.verticalCenter: parent.verticalCenter
                    width: 13 * karte.s; height: width
                    readonly property color farbe: warnband.w ? Wa.SCHRIFT[warnband.w.stufe] : "white"
                    readonly property color bandFarbe: warnband.color
                    onFarbeChanged: requestPaint()
                    onBandFarbeChanged: requestPaint()
                    onWidthChanged: requestPaint()
                    onPaint: {
                        const c = getContext("2d"), b = width
                        c.reset()
                        c.fillStyle = farbe
                        c.beginPath(); c.moveTo(b / 2, b * 0.06); c.lineTo(b * 0.98, b * 0.92); c.lineTo(b * 0.02, b * 0.92); c.closePath(); c.fill()
                        c.fillStyle = warnband.color
                        c.fillRect(b * 0.44, b * 0.34, b * 0.12, b * 0.32)
                        c.fillRect(b * 0.44, b * 0.72, b * 0.12, b * 0.11)
                    }
                }
                Text {
                    id: warnText
                    Accessible.ignored: true
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.max(0, Math.min(Math.ceil(implicitWidth) + 1, warnband.width - 22 * karte.s - dreieck.width - 6 * karte.s - warnband.mehrBreite))
                    elide: Text.ElideRight
                    // Titel im Wortlaut des Wetterdienstes: nie als HTML deuten
                    textFormat: Text.PlainText
                    text: warnband.w ? Wa.kurztext(warnband.w, karte.wetter.jetzt, 0, karte.sp) : ""
                    color: warnband.w ? Wa.SCHRIFT[warnband.w.stufe] : "white"
                    font.family: karte.schrift
                    font.pixelSize: karte.px(13.5)
                    font.weight: Font.Medium
                }
                Text {
                    id: warnMehr
                    Accessible.ignored: true
                    visible: karte.wetter.warnungen.length > 1
                    anchors.verticalCenter: parent.verticalCenter
                    leftPadding: -2 * karte.s
                    textFormat: Text.PlainText
                    text: "· +" + (karte.wetter.warnungen.length - 1)
                    color: warnText.color
                    font: warnText.font
                }
            }
        }

        // ── Infozeile zwischen Stundenwerten und Vorschau: Sonne, UV, Luft, Pollen, Regen der nächsten
        //    2 Stunden. Sind Tagesdetails offen, steht hier stattdessen, welcher Tag gezeigt wird. ──
        Item {
            id: infoZeile
            x: 36 * karte.s
            y: 326 * karte.s
            width: parent.width - 72 * karte.s
            height: 26 * karte.s
            visible: karte.details || karte.tagDetails !== null
            // Ist die Zeile breiter als die Karte (lange Texte, Englisch), wird sie etwas kleiner gezeichnet
            readonly property real faktor: Math.min(1, width / Math.max(1, infoLinks.implicitWidth
                                                                     + (regenInfo.visible ? regenInfo.implicitWidth + 18 * karte.s : 0)))

            // Tagesdetails: „Montag, 27.10. · Stundenwerte“ und Schliessen
            Row {
                visible: karte.tagDetails !== null
                anchors.verticalCenter: parent.verticalCenter
                spacing: 10 * karte.s
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: karte.tagDetails ? W.langerTag(karte.tagDetails.datum, karte.sp) : ""
                    color: karte.hell
                    font.family: karte.schrift
                    font.pixelSize: karte.px(16)
                    font.weight: Font.Medium
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: karte.t("Stundenwerte · zurück mit Klick auf den Tag")
                    color: karte.gedimmt
                    font.family: karte.schrift
                    font.pixelSize: karte.px(15)
                }
            }

            Row {
                id: infoLinks
                visible: karte.tagDetails === null
                anchors.verticalCenter: parent.verticalCenter
                scale: infoZeile.faktor
                transformOrigin: Item.Left
                spacing: 16 * karte.s

                // Sonnenaufgang und -untergang
                Row {
                    visible: karte.wetter.sonneAuf !== "" && karte.wetter.sonneUnter !== ""
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 4 * karte.s
                    Image {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 20 * karte.s; height: width
                        source: karte.symbolDatei("sunrise")
                        sourceSize: Qt.size(width * 2, height * 2)
                        opacity: 0.85
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: karte.wetter.sonneAuf
                        Accessible.ignored: true
                        color: karte.hell
                        font.family: karte.schrift
                        font.pixelSize: karte.px(16)
                    }
                    Item { width: 6 * karte.s; height: 1 }
                    Image {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 20 * karte.s; height: width
                        source: karte.symbolDatei("sunset")
                        sourceSize: Qt.size(width * 2, height * 2)
                        opacity: 0.85
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: karte.wetter.sonneUnter
                        Accessible.ignored: true
                        color: karte.hell
                        font.family: karte.schrift
                        font.pixelSize: karte.px(16)
                    }
                    Accessible.role: Accessible.StaticText
                    Accessible.name: karte.sag(karte.t("Sonnenaufgang %1 · Sonnenuntergang %2", karte.wetter.sonneAuf, karte.wetter.sonneUnter))
                    HoverHandler { id: sonneMaus }
                    QQC2.ToolTip.visible: sonneMaus.hovered
                    QQC2.ToolTip.text: karte.t("Sonnenaufgang %1 · Sonnenuntergang %2", karte.wetter.sonneAuf, karte.wetter.sonneUnter)
                }

                // Mondphase als kleine Scheibe; Auf- und Untergang im Tooltip
                Canvas {
                    id: mondBild
                    readonly property var m: karte.wetter.mond
                    visible: m !== null && m.phase !== null
                    anchors.verticalCenter: parent.verticalCenter
                    width: 18 * karte.s; height: width
                    readonly property real phase: m && m.phase !== null ? m.phase : 0
                    readonly property color f: karte.vorder
                    onPhaseChanged: requestPaint()
                    onFChanged: requestPaint()
                    onWidthChanged: requestPaint()
                    onPaint: {
                        const c = getContext("2d"), r = width / 2 - 1, mx = width / 2, my = height / 2
                        c.reset()
                        // dunkle Scheibe mit Rand
                        c.fillStyle = Qt.alpha(f, 0.18); c.strokeStyle = Qt.alpha(f, 0.55); c.lineWidth = 1
                        c.beginPath(); c.arc(mx, my, r, 0, 2 * Math.PI); c.fill(); c.stroke()
                        // beleuchteter Teil: Halbkreis plus Ellipse (zunehmend rechts, abnehmend links)
                        const p = ((phase % 360) + 360) % 360, zunehmend = p < 180
                        const k = Math.cos(p * Math.PI / 180)   // 1 = neu, -1 = voll
                        c.fillStyle = "#F4E7B0"
                        c.beginPath()
                        c.arc(mx, my, r, -Math.PI / 2, Math.PI / 2, !zunehmend)
                        c.save(); c.translate(mx, my); c.scale(Math.max(0.001, Math.abs(k)), 1)
                        c.arc(0, 0, r, Math.PI / 2, -Math.PI / 2, (k > 0) === zunehmend)
                        c.restore()
                        c.closePath(); c.fill()
                    }
                    Accessible.role: Accessible.Graphic
                    Accessible.name: m ? Z.mondName(phase, karte.sp) + ", " + karte.sag(karte.t("%1 % beleuchtet", Z.mondLicht(phase))) : ""
                    HoverHandler { id: mondMaus }
                    QQC2.ToolTip.visible: mondMaus.hovered
                    QQC2.ToolTip.text: m ? Z.mondName(phase, karte.sp) + ", " + karte.t("%1 % beleuchtet", Z.mondLicht(phase))
                                           + (m.auf ? "\n" + karte.t("Mondaufgang %1", m.auf) : "")
                                           + (m.unter ? "\n" + karte.t("Monduntergang %1", m.unter) : "") : ""
                }

                // Beschriftung gedimmt, Wert hell, z. B. „UV 3“, „Luft gut“, „Pollen keine“
                Repeater {
                    model: [
                        { an: karte.wetter.uv !== null, name: "UV", wert: karte.wetter.uv !== null ? String(Math.round(karte.wetter.uv)) : "",
                          tipp: karte.wetter.uv !== null ? karte.t("UV-Index heute höchstens %1 (%2)", Math.round(karte.wetter.uv), Z.uvText(karte.wetter.uv, karte.sp)) : "" },
                        { an: Plasmoid.configuration.airQuality && karte.wetter.luft !== null && karte.wetter.luft.eaqi !== null, name: karte.t("Luft"),
                          wert: karte.wetter.luft && karte.wetter.luft.eaqi !== null ? Z.luftText(karte.wetter.luft.eaqi, karte.sp) : "",
                          tipp: karte.wetter.luft && karte.wetter.luft.eaqi !== null
                                ? karte.t("Europäischer Luftqualitätsindex %1 (%2)", Math.round(karte.wetter.luft.eaqi), Z.luftText(karte.wetter.luft.eaqi, karte.sp)) : "" },
                        { an: Plasmoid.configuration.airQuality && karte.wetter.luft !== null && karte.wetter.luft.pollen !== null, name: karte.t("Pollen"),
                          wert: karte.wetter.luft && karte.wetter.luft.pollen ? Z.pollenKurz(karte.wetter.luft.pollen, karte.sp) : "",
                          tipp: karte.wetter.luft && karte.wetter.luft.pollen ? Z.pollenLang(karte.wetter.luft.pollen, karte.sp) : "" }
                    ]
                    Row {
                        id: info
                        required property var modelData
                        visible: modelData.an
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 5 * karte.s
                        Text {
                            text: info.modelData.name + ":"
                            color: karte.gedimmt
                            font.family: karte.schrift
                            font.pixelSize: karte.px(16)
                        }
                        Text {
                            text: info.modelData.wert
                            color: karte.hell
                            font.family: karte.schrift
                            font.pixelSize: karte.px(16)
                        }
                        HoverHandler { id: infoMaus }
                        QQC2.ToolTip.visible: infoMaus.hovered
                        QQC2.ToolTip.text: info.modelData.tipp
                    }
                }
            }

            // Regen der nächsten 2 Stunden wie die anderen Werte: „Regen:“ gedimmt, der Wert hell;
            // die Mengen je Viertelstunde stehen im Tooltip
            Row {
                id: regenInfo
                readonly property var viertel: Z.naechsteZwei(karte.wetter.regen, karte.wetter.jetzt)
                visible: karte.tagDetails === null && karte.details && Plasmoid.configuration.rainNowcast && viertel.length > 0
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                scale: infoZeile.faktor
                transformOrigin: Item.Right
                spacing: 5 * karte.s

                Text {
                    Accessible.ignored: true
                    text: karte.t("Regen") + ":"
                    color: karte.gedimmt
                    font.family: karte.schrift
                    font.pixelSize: karte.px(16)
                }
                Text {
                    Accessible.ignored: true
                    text: Z.regenKurz(karte.wetter.regen, karte.wetter.jetzt, karte.sp)
                    color: karte.hell
                    font.family: karte.schrift
                    font.pixelSize: karte.px(16)
                }
                Accessible.role: Accessible.StaticText
                Accessible.name: karte.sag(Z.regenText(karte.wetter.regen, karte.wetter.jetzt, karte.sp))
                HoverHandler { id: regenMaus }
                QQC2.ToolTip.visible: regenMaus.hovered
                QQC2.ToolTip.text: Z.regenLang(karte.wetter.regen, karte.wetter.jetzt, karte.sp)
            }
        }

        // ── 5-Tage-Vorschau ──
        // Feste Lage für fünf Zeilen; liefert ein Anbieter weniger Tage, bleibt unten Platz frei
        Column {
            id: tagListe
            x: 36 * karte.s
            y: parent.height - 30 * karte.s - 5 * 27 * karte.s
            width: parent.width - 72 * karte.s

            Repeater {
                model: karte.wetter.tage
                Item {
                    id: tagZeile
                    required property var modelData
                    required property int index
                    // Tagesdetails gibt es, wenn der Anbieter Stundenwerte für diesen Tag liefert
                    readonly property bool mitDetails: !!(modelData.stunden && modelData.stunden.length)
                    readonly property real spanne: Math.max(1e-6, karte.wetter.bereichMax - karte.wetter.bereichMin)
                    readonly property real von: (modelData.min - karte.wetter.bereichMin) / spanne
                    readonly property real bis: (modelData.max - karte.wetter.bereichMin) / spanne
                    width: parent.width
                    height: 27 * karte.s

                    // Für Bildschirmleser eine Zeile je Tag: „Montag: Regen, 4 bis 8 Grad, …“; mit Stundenwerten
                    // ein Knopf, der die Tagesdetails öffnet bzw. schliesst
                    Accessible.role: mitDetails ? Accessible.Button : Accessible.StaticText
                    Accessible.name: karte.sag(V.tagText(modelData, karte.wetter.fahrenheit, karte.sp))
                    Accessible.description: mitDetails ? karte.t("Stundenwerte") : ""
                    Accessible.onPressAction: if (mitDetails) karte.gewaehlterTag = karte.gewaehlterTag === index ? -1 : index

                    // Hervorhebung: gewählter Tag bzw. Maus darüber
                    Rectangle {
                        x: -8 * karte.s
                        width: parent.width + 16 * karte.s
                        height: parent.height
                        radius: 6 * karte.s
                        color: karte.farbe(karte.gewaehlterTag === tagZeile.index ? 0.14 : tagMaus.containsMouse ? 0.07 : 0)
                    }
                    MouseArea {
                        id: tagMaus
                        anchors.fill: parent
                        enabled: tagZeile.mitDetails
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: karte.gewaehlterTag = karte.gewaehlterTag === tagZeile.index ? -1 : tagZeile.index
                    }

                    Text {
                        Accessible.ignored: true
                        anchors.verticalCenter: parent.verticalCenter
                        text: tagZeile.modelData.datum ? W.kurzerTag(tagZeile.modelData.datum, karte.sp) : tagZeile.modelData.name
                        color: karte.farbe(0.82)
                        font.family: karte.schrift
                        font.pixelSize: karte.px(18)
                    }
                    WetterSymbol {
                        // Auf der hellen Karte ein leichter Schatten, damit weisse Wolken sichtbar bleiben
                        layer.enabled: karte.hellModus
                        layer.effect: karte.hellModus ? schattenEffekt : null
                        anchors.verticalCenter: parent.verticalCenter
                        x: 88 * karte.s
                        width: 26 * karte.s; height: width
                        code: tagZeile.modelData.code
                        zeit: karte.animZeit
                    }
                    // Regen des Tages: Wahrscheinlichkeit und Menge, bei Neuschnee in cm mit Flocke
                    Row {
                        id: tagRegen
                        readonly property var d: tagZeile.modelData
                        readonly property bool schnee: d.schnee !== null && d.schnee !== undefined && d.schnee >= 0.5
                        anchors.verticalCenter: parent.verticalCenter
                        x: 126 * karte.s
                        spacing: 3 * karte.s
                        Text {
                            Accessible.ignored: true
                            anchors.verticalCenter: parent.verticalCenter
                            text: [tagRegen.d.regen !== null && tagRegen.d.regen !== undefined ? tagRegen.d.regen + "%" : "",
                                   tagRegen.schnee ? karte.zahl(tagRegen.d.schnee) + " cm"
                                   : tagRegen.d.menge >= 0.1 ? karte.zahl(tagRegen.d.menge) + " mm" : ""].filter(x => x).join(" · ")
                            color: karte.hellModus ? "#1F6FB2" : "#8FD3FF"
                            font.family: karte.schrift
                            font.pixelSize: karte.px(15)
                        }
                        Image {
                            visible: tagRegen.schnee
                            anchors.verticalCenter: parent.verticalCenter
                            width: 14 * karte.s; height: width
                            source: karte.symbolDatei("flocke")
                            sourceSize: Qt.size(width * 2, height * 2)
                        }
                        readonly property string tipp: [tagRegen.d.regen !== null && tagRegen.d.regen !== undefined ? karte.t("Regenwahrscheinlichkeit %1 %", tagRegen.d.regen) : "",
                                                        tagRegen.d.menge !== null && tagRegen.d.menge !== undefined ? karte.t("Niederschlag %1 mm", karte.zahl(tagRegen.d.menge)) : "",
                                                        tagRegen.schnee ? karte.t("Neuschnee %1 cm", karte.zahl(tagRegen.d.schnee)) : ""].filter(x => x).join("\n")
                        HoverHandler { id: tagRegenMaus }
                        QQC2.ToolTip.visible: tagRegenMaus.hovered && tipp !== ""
                        QQC2.ToolTip.text: tipp
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.right: spur.left
                        anchors.rightMargin: 12 * karte.s
                        Accessible.ignored: true
                        text: karte.wetter.grad(tagZeile.modelData.min) + "°"
                        color: karte.gedimmt
                        font.family: karte.schrift
                        font.pixelSize: karte.px(17)
                    }
                    Rectangle {
                        id: spur
                        anchors.verticalCenter: parent.verticalCenter
                        x: 262 * karte.s
                        width: parent.width - 262 * karte.s - 58 * karte.s
                        height: 4 * karte.s
                        radius: height / 2
                        color: karte.farbe(0.14)
                        clip: true

                        Rectangle {
                            readonly property real b: Math.max(spur.height, Math.max(0, tagZeile.bis - tagZeile.von) * spur.width)
                            x: Math.max(0, Math.min(spur.width - b, tagZeile.von * spur.width))
                            width: Math.min(spur.width, b)
                            height: spur.height
                            radius: height / 2
                            gradient: Gradient {
                                orientation: Gradient.Horizontal
                                GradientStop { position: 0.0; color: W.farbeBei(tagZeile.von) }
                                GradientStop { position: 0.5; color: W.farbeBei((tagZeile.von + tagZeile.bis) / 2) }
                                GradientStop { position: 1.0; color: W.farbeBei(tagZeile.bis) }
                            }
                        }
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.right: parent.right
                        Accessible.ignored: true
                        text: karte.wetter.grad(tagZeile.modelData.max) + "°"
                        color: karte.hell
                        font.family: karte.schrift
                        font.pixelSize: karte.px(18)
                    }
                }
            }
        }

        // ── Unten links: Hinweis, wenn die Daten nicht mehr aktuell sind ──
        Item {
            visible: karte.wetter.veraltet
            anchors.left: parent.left
            anchors.leftMargin: 36 * karte.s
            anchors.right: quellen.left
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 5 * karte.s
            height: veraltetHinweis.implicitHeight

            Row {
                id: veraltetHinweis
                visible: karte.wetter.veraltet
                anchors.verticalCenter: parent.verticalCenter
                anchors.left: parent.left
                spacing: 5 * karte.s

                // Warum die Daten nicht aktuell sind, beim Überfahren
                HoverHandler { id: standMaus }
                QQC2.ToolTip.visible: standMaus.hovered
                QQC2.ToolTip.text: T.ohneHtml(karte.wetter.fehler) || karte.t("Keine neuen Daten seit mehr als zwei Aktualisierungen")

                Kirigami.Icon {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 15 * karte.s; height: width
                    source: "dialog-warning"
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: karte.t("Stand %1", karte.wetter.standText()) + (karte.wetter.fehler ? " · " + karte.t("keine aktuellen Daten") : "")
                    color: karte.gedimmt
                    font.family: karte.schrift
                    font.pixelSize: karte.px(14)
                }
            }
        }

        // ── Unten rechts: Quellenangabe, von den Anbietern verlangt (siehe anbieter.js QUELLEN) ──
        // Ein Klick auf einen Namen öffnet die Seite des Dienstes; beim Überfahren alle Quellen mit Lizenz
        Text {
            id: quellen
            anchors.right: parent.right
            anchors.rightMargin: 36 * karte.s
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 8 * karte.s
            textFormat: Text.StyledText
            text: A.quellenZeile(karte.wetter.anbieter, karte.sp, karte.wetter.gemessen ? karte.wetter.messung.quelle : "")
            color: karte.farbe(karte.hellModus ? 0.55 : 0.45)
            linkColor: color
            font.family: karte.schrift
            font.pixelSize: karte.px(12)
            onLinkActivated: link => Qt.openUrlExternally(link)

            HoverHandler {
                id: quellenMaus
                cursorShape: quellen.hoveredLink ? Qt.PointingHandCursor : Qt.ArrowCursor
            }
            QQC2.ToolTip.visible: quellenMaus.hovered
            QQC2.ToolTip.text: A.quellenListe(karte.wetter.anbieter, karte.sp, false)
        }
    }

    // ── Angebot, die Einstellungen eines früheren Widgets zu übernehmen (main.qml angebot) ──
    // ── Vorleseknopf oben rechts: Lautsprecher, während des Vorlesens ein Stopp-Zeichen ──
    // Für sehbehinderte Nutzer gross und kontrastreich; auch ohne Wetterdaten da (liest dann die
    // Meldung vor). Nur sichtbar, wenn die Sprachausgabe installiert ist (siehe main.qml).
    Rectangle {
        id: vorleseKnopf
        visible: karte.wetter.kannVorlesen
        x: parent.width - 28 * karte.s - width
        // Mittig auf der Höhe des Ortsnamens (y 24, Höhe 34)
        y: 41 * karte.s - height / 2
        width: 44 * karte.s; height: width
        radius: width / 2
        color: karte.farbe(karte.wetter.liestVor ? 0.30 : vorleseMaus.hovered ? 0.22 : 0.12)
        border.width: Math.max(1, 1.5 * karte.s)
        border.color: karte.farbe(karte.wetter.liestVor ? 0.9 : 0.45)

        Canvas {
            id: vorleseBild
            anchors.centerIn: parent
            width: parent.width * 0.62; height: width
            readonly property color f: karte.vorder
            readonly property bool stopp: karte.wetter.liestVor
            onFChanged: requestPaint()
            onStoppChanged: requestPaint()
            onWidthChanged: requestPaint()
            onPaint: {
                const c = getContext("2d"), b = width
                c.reset()
                c.fillStyle = f
                c.strokeStyle = f
                if (stopp) {
                    // Stopp: abgerundetes Quadrat
                    const a = b * 0.22, e = b * 0.56, r = b * 0.08
                    c.beginPath()
                    c.moveTo(a + r, a); c.lineTo(a + e - r, a); c.arcTo(a + e, a, a + e, a + r, r)
                    c.lineTo(a + e, a + e - r); c.arcTo(a + e, a + e, a + e - r, a + e, r)
                    c.lineTo(a + r, a + e); c.arcTo(a, a + e, a, a + e - r, r)
                    c.lineTo(a, a + r); c.arcTo(a, a, a + r, a, r)
                    c.closePath(); c.fill()
                    return
                }
                // Lautsprecher: Kasten und Trichter
                c.beginPath()
                c.moveTo(b * 0.06, b * 0.36); c.lineTo(b * 0.26, b * 0.36); c.lineTo(b * 0.50, b * 0.14)
                c.lineTo(b * 0.50, b * 0.86); c.lineTo(b * 0.26, b * 0.64); c.lineTo(b * 0.06, b * 0.64)
                c.closePath(); c.fill()
                // Schallwellen
                c.lineWidth = Math.max(1.2, b * 0.08)
                c.lineCap = "round"
                c.beginPath(); c.arc(b * 0.52, b * 0.5, b * 0.18, -Math.PI / 4, Math.PI / 4); c.stroke()
                c.beginPath(); c.arc(b * 0.52, b * 0.5, b * 0.34, -Math.PI / 3.6, Math.PI / 3.6); c.stroke()
            }
        }

        HoverHandler {
            id: vorleseMaus
            cursorShape: Qt.PointingHandCursor
        }
        TapHandler { onTapped: karte.wetter.vorlesen() }
        QQC2.ToolTip.visible: vorleseMaus.hovered
        QQC2.ToolTip.text: karte.wetter.liestVor ? karte.t("Vorlesen beenden") : karte.t("Wetter vorlesen")

        Accessible.role: Accessible.Button
        Accessible.name: karte.wetter.liestVor ? karte.t("Vorlesen beenden") : karte.t("Wetter vorlesen")
        Accessible.onPressAction: karte.wetter.vorlesen()
    }

    Rectangle {
        id: angebotFlaeche
        readonly property var a: karte.wetter.angebot
        visible: a !== null
        anchors.fill: parent
        radius: 22 * karte.s
        color: karte.hellModus ? "#B3FFFFFF" : "#A6000000"

        // Klicks nicht an die Karte darunter weitergeben
        MouseArea { anchors.fill: parent; hoverEnabled: true; onWheel: wheel => wheel.accepted = true }

        Rectangle {
            anchors.centerIn: parent
            width: parent.width - 70 * karte.s
            height: angebotInhalt.implicitHeight + 44 * karte.s
            radius: 16 * karte.s
            color: karte.hellModus ? "#F2FFFFFF" : "#F21B1F33"
            border.color: karte.farbe(0.25)
            border.width: 1

            Column {
                id: angebotInhalt
                anchors.centerIn: parent
                width: parent.width - 48 * karte.s
                spacing: 12 * karte.s

                Text {
                    width: parent.width
                    wrapMode: Text.Wrap
                    text: karte.t("Frühere Einstellungen gefunden")
                    color: karte.vorder
                    font.family: karte.schrift
                    font.pixelSize: karte.px(24)
                    font.weight: Font.DemiBold
                }
                Text {
                    width: parent.width
                    wrapMode: Text.Wrap
                    readonly property var e: angebotFlaeche.a ? angebotFlaeche.a.einstellungen : ({})
                    readonly property int orte: angebotFlaeche.a ? S.anzahlOrte(e) : 0
                    textFormat: Text.PlainText
                    text: angebotFlaeche.a
                          ? karte.t("Ein Tux-Wetter hat am %1 seine Einstellungen gesichert: %2.",
                                    Qt.formatDateTime(new Date(angebotFlaeche.a.stand), karte.sp === "en" ? "yyyy-MM-dd HH:mm" : "dd.MM.yyyy HH:mm"),
                                    (e.locationName || "–") + (orte > 0 ? ", " + karte.t(orte === 1 ? "1 Ort in der Ortsliste" : "%1 Orte in der Ortsliste", orte) : ""))
                            + " " + karte.t("Diese Einstellungen übernehmen?")
                          : ""
                    color: karte.farbe(0.85)
                    font.family: karte.schrift
                    font.pixelSize: karte.px(17)
                }
                Flow {
                    width: parent.width
                    spacing: 10 * karte.s
                    PC3.Button {
                        icon.name: "dialog-ok-apply"
                        text: karte.t("Übernehmen")
                        onClicked: karte.wetter.angebotAnnehmen()
                    }
                    PC3.Button {
                        icon.name: "dialog-cancel"
                        text: karte.t("Nein, neu einrichten")
                        onClicked: karte.wetter.angebotAblehnen()
                    }
                }
            }
        }
    }

    // ── Eingeblendetes kleines Update-Fenster direkt in der Wetterkarte (Start-Abfrage & Ergebnis) ──
    Rectangle {
        id: updateFlaeche
        readonly property string zustand: karte.wetter.updateDialogZustand
        readonly property var v: karte.wetter.updateDialogVersion || karte.wetter.neueVersion
        readonly property bool sollSichtbar: karte.wetter.updateDialogOffen && karte.wetter.angebot === null
        visible: opacity > 0.01
        opacity: sollSichtbar ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
        anchors.fill: parent
        radius: 22 * karte.s
        color: karte.hellModus ? "#B3FFFFFF" : "#A6000000"

        // Klicks nicht an die Karte darunter weitergeben
        MouseArea { anchors.fill: parent; hoverEnabled: true; onWheel: wheel => wheel.accepted = true }

        Rectangle {
            anchors.centerIn: parent
            width: parent.width - 70 * karte.s
            height: Math.min(parent.height - 40 * karte.s, updateInhalt.implicitHeight + 44 * karte.s)
            radius: 16 * karte.s
            color: karte.hellModus ? "#F2FFFFFF" : "#F21B1F33"
            border.color: karte.farbe(0.25)
            border.width: 1
            clip: true

            Column {
                id: updateInhalt
                anchors.centerIn: parent
                width: parent.width - 48 * karte.s
                spacing: 12 * karte.s

                Row {
                    width: parent.width
                    spacing: 12 * karte.s

                    Item {
                        width: 28 * karte.s
                        height: 28 * karte.s
                        anchors.verticalCenter: parent.verticalCenter

                        Kirigami.Icon {
                            anchors.fill: parent
                            visible: updateFlaeche.zustand !== "suche"
                            source: updateFlaeche.zustand === "aktuell" ? "dialog-ok-apply"
                                  : updateFlaeche.zustand === "fehler" ? "dialog-warning"
                                  : "system-software-update"
                        }
                        PC3.BusyIndicator {
                            anchors.fill: parent
                            running: updateFlaeche.zustand === "suche" && updateFlaeche.sollSichtbar
                            visible: running
                        }
                    }

                    Text {
                        width: parent.width - 40 * karte.s
                        anchors.verticalCenter: parent.verticalCenter
                        wrapMode: Text.Wrap
                        // Versionsnummer von GitHub: nie als HTML deuten
                        textFormat: Text.PlainText
                        text: updateFlaeche.zustand === "fragen" ? karte.t("Nach Updates suchen?")
                            : updateFlaeche.zustand === "suche" ? karte.t("Suche auf GitHub nach Updates …")
                            : updateFlaeche.zustand === "aktuell" ? karte.t("Tux-Wetter ist aktuell.")
                            : updateFlaeche.zustand === "neu" && updateFlaeche.v
                              ? karte.t("Tux-Wetter %1 ist erschienen", updateFlaeche.v.version)
                            : karte.t("Nach Updates suchen?")
                        color: karte.vorder
                        font.family: karte.schrift
                        font.pixelSize: karte.px(22)
                        font.weight: Font.DemiBold
                    }
                }

                Text {
                    width: parent.width
                    wrapMode: Text.Wrap
                    textFormat: Text.PlainText
                    visible: text !== ""
                    text: updateFlaeche.zustand === "fragen"
                          ? karte.t("Soll Tux-Wetter jetzt auf GitHub nach einer neueren Version suchen?")
                        : updateFlaeche.zustand === "neu"
                          ? karte.t("Installiert ist %1. Die neue Version gibt es auf GitHub; das Widget lädt sie nicht selbst herunter.",
                                    karte.wetter.eigeneVersion)
                        : updateFlaeche.zustand === "fehler" ? karte.wetter.updateDialogFehler
                        : ""
                    color: karte.farbe(0.85)
                    font.family: karte.schrift
                    font.pixelSize: karte.px(16)
                }

                Text {
                    width: parent.width
                    wrapMode: Text.Wrap
                    textFormat: Text.PlainText
                    visible: updateFlaeche.zustand === "fragen" || updateFlaeche.zustand === "aktuell"
                    text: karte.t("Installierte Version: %1", karte.wetter.eigeneVersion)
                    color: karte.farbe(0.62)
                    font.family: karte.schrift
                    font.pixelSize: karte.px(14)
                }

                // Nebeneinander; nur wenn das Widget sehr schmal ist, rutscht der zweite Knopf darunter
                Flow {
                    width: parent.width
                    spacing: 10 * karte.s

                    PC3.Button {
                        visible: updateFlaeche.zustand === "fragen"
                        icon.name: "system-software-update"
                        text: karte.t("Ja, suchen")
                        highlighted: true
                        onClicked: karte.wetter.updateManuellPruefen()
                    }
                    PC3.Button {
                        visible: updateFlaeche.zustand === "fragen"
                        icon.name: "dialog-cancel"
                        text: karte.t("Nein")
                        onClicked: karte.wetter.updateDialogSchliessen()
                    }
                    PC3.Button {
                        visible: updateFlaeche.zustand === "suche"
                        icon.name: "dialog-cancel"
                        text: karte.t("Abbrechen")
                        onClicked: karte.wetter.updateDialogSchliessen()
                    }
                    PC3.Button {
                        visible: updateFlaeche.zustand === "neu"
                        icon.name: "internet-services"
                        text: karte.t("Download-Seite öffnen")
                        highlighted: true
                        onClicked: karte.wetter.updateSeiteOeffnen()
                    }
                    PC3.Button {
                        visible: updateFlaeche.zustand === "fehler"
                        icon.name: "view-refresh"
                        text: karte.t("Erneut versuchen")
                        onClicked: karte.wetter.updateManuellPruefen()
                    }
                    PC3.Button {
                        visible: updateFlaeche.zustand === "aktuell" || updateFlaeche.zustand === "neu" || updateFlaeche.zustand === "fehler"
                        icon.name: "dialog-close"
                        text: karte.t("Schließen")
                        onClicked: karte.wetter.updateDialogSchliessen()
                    }
                }
            }
        }
    }
}
