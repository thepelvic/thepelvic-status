#!/usr/bin/env bash
# Erreichbarkeit je Monat und je Jahr aus messung/JJJJ-MM.csv, als Tabelle.
# Erreichbar heißt: kein Ausfall. Eine langsame Terminwahl zählt als erreichbar und steht in ihrer eigenen Spalte.
set -u
export LC_ALL=C
ABLAGE="${STATUS_ABLAGE:-messung}"

zeile() { # Name, Dateien
    local name=$1
    shift
    awk -F, -v name="$name" '
        FNR > 1 { n++; if ($2 == "ok") ok++; else if ($2 == "langsam") langsam++; else aus++
                  if ($7 == 200) { m++; summe += $8; if ($8 > max) max = $8 } }
        END { if (n) printf "| %s | %d | %d | %d | %d | %.2f %% | %d ms | %d ms |\n", name, n, ok, aus, langsam, (n - aus) * 100 / n, (m ? summe / m : 0), max }
    ' "$@"
}

echo '| Zeitraum | Messungen | in Ordnung | Ausfall | langsam | erreichbar | Terminwahl im Mittel | höchstens |'
echo '|---|---|---|---|---|---|---|---|'
for datei in "$ABLAGE"/[0-9][0-9][0-9][0-9]-[0-9][0-9].csv; do
    [ -e "$datei" ] || continue
    zeile "$(basename "$datei" .csv)" "$datei"
done
for jahr in $(ls "$ABLAGE" 2>/dev/null | grep -o '^[0-9]\{4\}' | sort -u); do
    zeile "Jahr $jahr" "$ABLAGE/$jahr"-[0-9][0-9].csv
done
