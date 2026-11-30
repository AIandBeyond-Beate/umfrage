# Live-Umfrage-Tool

Umfragen per QR-Code in Online-Meetings. Teilnehmende scannen mit dem Handy, stimmen ab, das Ergebnis erscheint live auf deiner Folie. Im AI-&-Beyond-Design.

Deine Adressen:

- 👉 Zentrale (Lesezeichen): https://aiandbeyond-beate.github.io/umfrage/zentrale.html
- 👉 Handy-Seite für Teilnehmende: https://aiandbeyond-beate.github.io/umfrage/

## Was drin ist

- 👉 `zentrale.html`: deine Zentrale. Fragenreihen und Umfragen anlegen, Live-Ansicht öffnen, Einbett-Code holen, schließen, zurücksetzen, löschen.
- 👉 `live.html`: die Präsentationsansicht mit Frage, QR-Code, Code zum Abtippen und Live-Ergebnis.
- 👉 `index.html`: die Handy-Seite. Wer die Adresse ohne Code öffnet, kann den Code eintippen.
- 👉 `einstellungen.js`: deine 2 Supabase-Werte. Im öffentlichen Repository `umfrage` bereits eingetragen.
- 👉 `supabase-einrichten.sql`: das Datenbank-Skript für Supabase.
- 👉 `lib/`: Schrift Raleway, QR-Code-Generator, Logo. Alles lokal, keine Google-Server.

Fragetypen:

- ✅ Einfachauswahl (2 bis 12 Antworten)
- ✅ Mehrfachauswahl (2 bis 12 Antworten)
- ✅ Skala 1-10 mit Durchschnitt und Verteilung
- ✅ Wortwolke (bis 3 Begriffe pro Person, je 30 Zeichen)

---

## Fragenreihe oder einzelne Umfrage?

- ✅ **Fragenreihe:** mehrere Fragen, **ein** QR-Code. Deine Teilnehmenden scannen einmal am Anfang. Du schaltest weiter, die Handys springen in ca. 3 Sekunden automatisch zur nächsten Frage. Für Workshops und Vorträge mit mehreren Fragen.
- ✅ **Einzelne Umfrage:** eine Frage mit eigenem QR-Code. Für die schnelle Frage zwischendurch.

## Fragenreihe anlegen

1. Zentrale öffnen.
2. Bei **„Neue Fragenreihe“** einen Titel eintragen, zum Beispiel `Workshop Mutig mit KI, 03.12.`, und **„Reihe anlegen“** klicken.
3. Darunter bei **„Neue Frage“** ist die Reihe schon ausgewählt. Frage, Typ und Antworten eintragen, **„Frage anlegen“**.
4. Für jede weitere Frage Schritt 3 wiederholen. Bis zu 30 Fragen pro Reihe.
5. Reihenfolge ändern: in der Liste mit ▲ und ▼.

## Im Meeting

1. Bei der Reihe auf **„Live zeigen“** klicken und das Fenster im Meeting teilen.
2. Deine Teilnehmenden scannen den QR-Code oder tippen Adresse und Code ein.

Tasten auf der Live-Seite:

- `Pfeil rechts` oder `N`: nächste Frage (nur bei Fragenreihen)
- `Pfeil links` oder `P`: vorige Frage (nur bei Fragenreihen)
- `Leertaste` oder `E`: Ergebnis zeigen / verbergen (erst abstimmen lassen, dann auflösen)
- `S`: Abstimmung schließen / wieder öffnen. Beim Schließen hebt sich der Gewinner hervor.
- `R`: Antworten der aktuellen Frage auf 0 setzen
- `Q`: QR-Code groß / klein
- `F`: Vollbild

Wenn du die Maus bewegst, erscheinen dieselben Funktionen als Knöpfe unten rechts.

In der Zentrale kannst du mit **„Jetzt zeigen“** auch direkt zu einer bestimmten Frage springen.

Bei Wortwolken: Begriff auf der Live-Seite anklicken → ausblenden. Grobe Schimpfwörter filtert das Tool automatisch.

Zusätze für die Adresse der Live-Seite:

- `&verdeckt=1`: Ergebnis startet verborgen
- `&start=qr`: Seite startet mit großem QR-Code
- `&qr=0`: ohne QR-Spalte, Ergebnis über volle Breite

## In deine HTML-Folien einbetten

**Fragenreihe, Fragen über mehrere Folien verteilt:**

1. In der Zentrale bei der Reihe auf **„Einbett-Code“** klicken.
2. Bei „Welche Frage zeigt diese Folie?“ die Frage auswählen.
3. **„Code kopieren“** und in den `<section>`-Block dieser Folie einfügen.
4. Für die nächste Folie mit Frage: Frage wechseln, kopieren, einfügen.

Sobald eine Folie erscheint, wird ihre Frage automatisch aktiv, und die Handys springen mit. Du musst also nichts extra weiterschalten. Pfeiltasten blättern wie gewohnt deine Folien um.

**Einzelne Umfrage:** genauso, nur ohne Fragen-Auswahl.

Gut zu wissen:

- 👉 Die Umfrage füllt die ganze Folie (1920 × 1080). Der Hintergrund bleibt durchsichtig, dein Folien-Design scheint durch. Kleiner geht über `left`, `top`, `width`, `height` im Code.
- 👉 Die `<script>`-Zeile am Ende des Codes darf mehrfach im Deck stehen, sie läuft trotzdem nur einmal.
- 👉 Die Folie muss online sein oder über einen lokalen Server laufen.
- 👉 Das automatische Umschalten und alle Steuer-Tasten funktionieren nur in dem Browser, in dem dein Moderations-Schlüssel liegt.

## Zweites Gerät: Moderations-Schlüssel

Der Schlüssel liegt in deinem Browser und in deinem Passwort-Manager. Wer ihn hat, kann deine Umfragen steuern und löschen.

Auf einem neuen Gerät oder nach dem Löschen des Browser-Verlaufs:

1. Zentrale öffnen → ganz unten **„Moderations-Schlüssel“** aufklappen.
2. Schlüssel aus dem Passwort-Manager einfügen → **„Übernehmen“**.

---

## Checkliste vor jedem Meeting

- ✅ Supabase-Dashboard öffnen. Gratis-Projekte pausieren nach 7 Tagen ohne Nutzung. Steht dort „Paused“: „Restore project“ klicken, 1-2 Minuten warten.
- ✅ Live-Seite öffnen, mit dem eigenen Handy den QR-Code scannen, Test-Stimme abgeben.
- ✅ Zähler springt auf 1? Dann `R` drücken (Antworten auf 0), fertig.
- ✅ Bei Fragenreihen: zur ersten Frage zurückspringen (`Pfeil links` oder in der Zentrale „Jetzt zeigen“ bei Frage 1).
- ✅ Im Meeting-Tool Bildschirm teilen und prüfen, ob der QR-Code groß genug ist. Sonst `Q`.

## Änderungen am Tool einspielen

Wenn Claude das Tool erweitert, bekommst du die neuen Dateien aus dem privaten Repository `Claude` (Ordner `umfrage-tool`).

1. Datenbank: Raw-Link von `supabase-einrichten.sql` öffnen, Strg+A, Strg+C. In Supabase: SQL Editor → altes Skript löschen → einfügen → „Run“. Deine vorhandenen Umfragen bleiben erhalten.
2. Dateien: Im Repository `umfrage` auf „Add file“ → „Upload files“, die geänderten Dateien hineinziehen, „Commit changes“. Gleichnamige Dateien werden überschrieben.
3. ⚠️ `einstellungen.js` **nicht** überschreiben, dort stehen deine Werte.
4. Dateien für den Ordner `lib` lädst du im Ordner `lib` hoch: erst den Ordner anklicken, dann „Add file“ → „Upload files“. Ein neuer Ordner entsteht über „Add file“ → „Create new file“ mit dem Namen `lib/info.txt`.
5. Nach 1-2 Minuten die Zentrale mit Strg+F5 neu laden.

## Datenschutz

- ✅ Gespeichert wird nur: Umfrage-Code, gewählte Antwort, eine zufällige Geräte-Nummer gegen Doppelabstimmung. Kein Name, keine E-Mail.
- ✅ Die Datenbank speichert keine IP-Adressen. Supabase selbst führt technische Server-Protokolle (Hinweis gehört in deine Datenschutzerklärung).
- ✅ Server in Frankfurt (EU). Den Auftragsverarbeitungsvertrag (DPA) von Supabase findest du im Dashboard bei den rechtlichen Dokumenten deiner Organisation. Abschließen, bevor du das Tool mit Kunden nutzt.
- ✅ Keine Google Fonts, keine externen Skripte. Alles liegt im Ordner `lib`.
- ✅ Teilnehmende sehen auf der Handy-Seite: „Anonym. Es werden keine persönlichen Daten gespeichert, nur deine Antwort.“
- ✅ Beim Zurücksetzen und Löschen werden die Antworten endgültig gelöscht.

## Grenzen

- 👉 Kostenloser Supabase-Plan: 500 MB Datenbank, reicht für Zehntausende Antworten.
- 👉 Live-Ansicht aktualisiert alle 2 Sekunden, Handys bei Fragenreihen alle 3 Sekunden.
- 👉 „Eine Stimme pro Gerät“ hängt am Browser. Wer den Browser-Speicher löscht oder ein privates Fenster nutzt, kann nochmal abstimmen. Für Meetings reicht das, für Wahlen nicht.
