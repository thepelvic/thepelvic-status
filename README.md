# Statusprüfung thepelvic.de

Dieses Repository prüft alle fünf Minuten von außen, ob www.thepelvic.de erreichbar ist. THE PELVIC ist eine Marke der levon media GmbH.

## Was geprüft wird

Jeder Lauf ruft drei Seiten ab:

1. die Startseite,
2. die Statusadresse `/status`. Sie fragt die Datenbank und nennt eine Terminwahl, die gerade buchbar ist,
3. diese Terminwahl. Ihre Antwortzeit wird gemessen. Gibt es keinen buchbaren Standort, wird die Übersicht der Standorte gemessen.

Antwortet eine Seite nicht mit Status 200 oder braucht die Terminwahl länger als 3 Sekunden, folgt nach 60 Sekunden ein zweiter Versuch. Erst wenn auch er scheitert, gilt das als Störung.

## Wo die Ergebnisse stehen

- `messung/JJJJ-MM.csv`: eine Zeile je Lauf mit Zeit (UTC), Ergebnis (`ok`, `ausfall`, `langsam`), Statuscodes und Antwortzeiten in Millisekunden. Bei der Terminwahl steht nur, ob die Seite eines Standorts (`standort`) oder die Übersicht (`uebersicht`) gemessen wurde.
- Die Erreichbarkeit je Monat und Jahr steht in der Zusammenfassung jedes Laufs unter "Actions". Lokal: `bash auswerten.sh`.

## Störung

Eine Störung wird als Issue mit dem Etikett `stoerung` gemeldet. Solange es offen ist, kommt keine zweite Meldung, außer die Störung ändert sich, etwa von langsam zu Ausfall. Ist eine Prüfung wieder in Ordnung, schließt sich das Issue von selbst. Wer das Repository beobachtet ("Watch", alle Aktivitäten), bekommt beide Nachrichten per E-Mail.

Eine Probe ohne Störung: unter "Actions" den Lauf "Statusprüfung" von Hand starten und "probe" ankreuzen.

## Grenzen

- GitHub startet geplante Läufe nicht pünktlich und lässt bei hoher Last welche aus. Eine Lücke in der Messung ist kein Ausfall.
- Gemessen wird von einem Rechner von GitHub aus, meist in den USA. Die Zeiten enthalten den Weg dorthin.
- Geprüft wird `www.thepelvic.de`, nicht die Weiterleitung von `thepelvic.de` dorthin.
- Fällt GitHub aus, prüft niemand.
- Wackelt die Seite, entsteht je Störung ein eigenes Issue.
- Seit die Statusadresse einmal geantwortet hat, zählt ihr Fehlen als Ausfall. Wird sie absichtlich abgeschaltet (Schalter `statuspruefung`), die Datei `messung/statusadresse-gesehen` löschen.
- Hier stehen keine Daten von Kundinnen und keine Namen von Apotheken. Abgerufen werden nur öffentliche Seiten.

## Pflege

Die Dateien kommen aus dem Repository der Website, Ordner `deploy/statuspruefung`. Dort wird geändert und getestet (`tests/e2e/statuspruefung.spec.ts`), dann hierher kopiert.
