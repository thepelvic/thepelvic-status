#!/usr/bin/env bash
# Statusprüfung von außen für thepelvic.de. Läuft alle fünf Minuten in GitHub Actions.
# Ruft Startseite, Statusadresse und Terminwahl ab, schreibt je Lauf eine Zeile nach messung/JJJJ-MM.csv
# und meldet eine Störung als Issue. Braucht curl und jq, für die Meldung gh.
set -u
export LC_ALL=C

ADRESSE="${STATUS_ADRESSE:-https://www.thepelvic.de}"
GRENZE_MS="${STATUS_GRENZE_MS:-3000}"   # Ab hier gilt die Terminwahl von außen als langsam.
ZEITLIMIT="${STATUS_ZEITLIMIT:-20}"     # Sekunden je Abruf.
WARTEN="${STATUS_WARTEN:-60}"           # Sekunden bis zum zweiten Versuch. Eine einzelne Störung im Netz ist keine Meldung.
ABLAGE="${STATUS_ABLAGE:-messung}"
TROCKEN="${STATUS_TROCKEN:-}"           # Nicht leer: nichts melden, nur ausgeben.
GESEHEN="$ABLAGE/statusadresse-gesehen"
INHALT="$(mktemp)"
trap 'rm -f "$INHALT"' EXIT

jetzt() { date -u +%FT%TZ; }

# Die Probe zeigt, ob eine Meldung im Postfach ankommt. Sie misst nichts.
if [ -n "${STATUS_PROBE:-}" ]; then
    gh label create probe --color 5319E7 --description 'Probemeldung, keine Störung' >/dev/null 2>&1 || true
    nummer=$(gh issue create --label probe --title 'Probe: So meldet die Statusprüfung eine Störung' \
        --body 'Das ist eine Probe. Die Website ist nicht gestört. Kommt diese Nachricht per E-Mail an, kommt auch eine echte Meldung an.' | grep -o '[0-9]*$') || exit 1
    gh issue close "$nummer" --comment 'Probe beendet.' >/dev/null || exit 1
    echo "Probemeldung angelegt und geschlossen: Issue $nummer."
    exit 0
fi

# Ruft eine Seite ab. Setzt CODE und MS, der Inhalt liegt in $INHALT.
rufe() {
    local aus ende=0
    : > "$INHALT"
    aus=$(curl -s -o "$INHALT" -w '%{http_code} %{time_total}' --max-time "$ZEITLIMIT" -A 'thepelvic-statuspruefung' "$ADRESSE$1") || ende=$?
    CODE=${aus%% *}
    # Bricht die Antwort mittendrin ab oder läuft die Zeit ab, zählt auch ein Status 200 nicht.
    if [ "$ende" != 0 ] || ! [[ "$CODE" =~ ^[0-9]{3}$ ]]; then
        CODE=000
    fi
    MS=$(awk -v s="${aus##* }" 'BEGIN { printf "%d", s * 1000 }')
}

# Art, Titel der Meldung und Grund. Ein Ausfall geht einer langsamen Seite vor, sonst bleibt der erste Grund.
stoerung() {
    if [ "$ERGEBNIS" = ok ] || { [ "$ERGEBNIS" = langsam ] && [ "$1" = ausfall ]; }; then
        ERGEBNIS=$1
        TITEL="Störung: $2"
        GRUND=$3
    fi
}

pruefe() {
    local pfad
    ERGEBNIS=ok
    TITEL=''
    GRUND=''

    rufe /
    START_CODE=$CODE
    START_MS=$MS
    if [ "$CODE" != 200 ] || ! grep -q 'THE PELVIC' "$INHALT"; then
        stoerung ausfall 'Die Startseite antwortet nicht' "Die Startseite antwortet nicht wie erwartet (Status $CODE)."
    fi

    # Die Statusadresse fragt die Datenbank und nennt eine Terminwahl, die gerade buchbar ist.
    rufe /status
    STATUS_CODE=$CODE
    SEITE=/training-buchen
    # In Messung und Meldung steht nur die Art der Seite, nicht der Name einer Apotheke.
    ART=uebersicht
    if [ "$CODE" = 200 ] && [ "$(jq -r '.stand // empty' "$INHALT" 2>/dev/null)" = ok ]; then
        STATUS_DA=1
        pfad=$(jq -r '.terminwahl // empty' "$INHALT" 2>/dev/null)
        # Nur ein Pfad der Terminwahl wird abgerufen, nichts anderes.
        if [[ "$pfad" =~ ^/training-buchen/[a-z0-9-]+$ ]]; then
            SEITE=$pfad
            ART=standort
        fi
    elif [ "$CODE" = 404 ] && [ ! -e "$GESEHEN" ]; then
        echo 'Hinweis: Die Statusadresse ist noch nicht ausgeliefert. Gemessen wird die Übersicht der Standorte.'
    else
        stoerung ausfall 'Die Statusadresse antwortet nicht' "Die Statusadresse antwortet nicht wie erwartet (Status $CODE)."
    fi

    rufe "$SEITE"
    SEITE_CODE=$CODE
    SEITE_MS=$MS
    if [ "$CODE" != 200 ] || ! grep -q 'THE PELVIC' "$INHALT"; then
        stoerung ausfall 'Die Terminwahl antwortet nicht' "Die Terminwahl antwortet nicht wie erwartet (Status $CODE)."
    elif [ "$MS" -gt "$GRENZE_MS" ]; then
        stoerung langsam 'Die Terminwahl ist langsam' "Die Terminwahl braucht $MS ms. Die Grenze liegt bei $GRENZE_MS ms."
    fi
}

STATUS_DA=''
pruefe
if [ "$ERGEBNIS" != ok ]; then
    echo "Erster Versuch: $GRUND Zweiter Versuch in $WARTEN Sekunden."
    sleep "$WARTEN"
    pruefe
fi

mkdir -p "$ABLAGE"
# Seit die Statusadresse einmal geantwortet hat, ist ihr Fehlen eine Störung.
if [ -n "$STATUS_DA" ] && [ ! -e "$GESEHEN" ]; then
    jetzt > "$GESEHEN"
fi
datei="$ABLAGE/$(date -u +%Y-%m).csv"
[ -e "$datei" ] || echo 'zeit_utc,ergebnis,start_status,start_ms,statusadresse_status,terminwahl_seite,terminwahl_status,terminwahl_ms' > "$datei"
echo "$(jetzt),$ERGEBNIS,$START_CODE,$START_MS,$STATUS_CODE,$ART,$SEITE_CODE,$SEITE_MS" >> "$datei"

if [ "$ERGEBNIS" = ok ]; then
    echo "In Ordnung: Startseite $START_MS ms, Terminwahl ($ART) $SEITE_MS ms."
else
    echo "Störung ($ERGEBNIS): $GRUND"
fi
[ -z "$TROCKEN" ] || exit 0

# Eine Störung ist ein offenes Issue. Solange es offen ist, kommt keine zweite Meldung, außer die Störung ändert sich.
# Läuft alles wieder, wird es geschlossen. Scheitert die Meldung selbst, endet der Lauf rot. Die Messung ist dann schon geschrieben.
offen=$(gh issue list --state open --label stoerung --json number,title --jq '.[0] // empty | "\(.number) \(.title)"') || exit 1
nummer=${offen%% *}
alt=${offen#* }
berlin=$(TZ=Europe/Berlin date '+%d.%m.%Y, %H:%M Uhr')
lauf="${GITHUB_SERVER_URL:-https://github.com}/${GITHUB_REPOSITORY:-}/actions/runs/${GITHUB_RUN_ID:-}"
stand="- Startseite: Status $START_CODE, $START_MS ms
- Statusadresse: Status $STATUS_CODE
- Terminwahl ($ART): Status $SEITE_CODE, $SEITE_MS ms

Lauf: $lauf"
if [ "$ERGEBNIS" != ok ] && [ -z "$offen" ]; then
    gh label create stoerung --color B60205 --description 'Die Website ist nicht erreichbar oder zu langsam' >/dev/null 2>&1 || true
    gh issue create --label stoerung --title "$TITEL" --body "$GRUND

Festgestellt am $berlin, in zwei Versuchen hintereinander.

$stand

Dieses Issue schließt sich von selbst, sobald eine Prüfung wieder in Ordnung ist." >/dev/null || exit 1
    echo 'Störung gemeldet.'
elif [ "$ERGEBNIS" != ok ] && [ "$alt" != "$TITEL" ]; then
    # Aus langsam wird Ausfall oder umgekehrt: Das ist eine eigene Nachricht wert.
    gh issue edit "$nummer" --title "$TITEL" >/dev/null || exit 1
    gh issue comment "$nummer" --body "Die Störung hat sich geändert, Stand $berlin: $GRUND

$stand" >/dev/null || exit 1
    echo "Störung geändert: Issue $nummer."
elif [ "$ERGEBNIS" != ok ]; then
    echo "Die Störung ist schon gemeldet: Issue $nummer."
elif [ -n "$offen" ]; then
    gh issue close "$nummer" --comment "Wieder in Ordnung seit $berlin. Startseite $START_MS ms, Terminwahl $SEITE_MS ms." >/dev/null || exit 1
    echo "Störung beendet: Issue $nummer geschlossen."
fi
