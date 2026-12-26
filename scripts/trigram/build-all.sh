#!/bin/bash
# Builds the trigram models of languages.tsv: downloads each frequency list into
# corpora/ (gitignored), then gen.py -> Resources/trigram/<code>.txt for the rows
# marked to ship. A language whose list cannot be downloaded is skipped with a warning.
# gen.py's summary line per language shows its most frequent words: read them, a list
# can be in the wrong language (FrequencyWords "ka" is Bulgarian in a broken encoding).
#
# Usage: build-all.sh [--holdout]
#   --holdout  build models/<code>.txt and the test words holdout/<code>_test.txt for
#              calibrate.py instead (all rows; Resources untouched)
set -euo pipefail
cd "$(dirname "$0")"
holdout=${1:-}
mkdir -p corpora models holdout
failed=()

fetch() {   # <source> -> path of the downloaded list on stdout
    local kind=${1%%:*} rest=${1#*:} out url
    if [ "$kind" = fw ]; then
        out=corpora/$rest.fw.txt
        [ -s "$out" ] && { echo "$out"; return; }
        for size in 50k full; do
            url=https://raw.githubusercontent.com/hermitdave/FrequencyWords/master/content/2018/$rest/${rest}_$size.txt
            curl -fsSL --max-time 300 -o "$out" "$url" && { echo "$out"; return; }
        done
    else
        local corpus=${rest%%:*} code=${rest#*:}
        out=corpora/$code.${corpus%%/*}.freq
        [ -s "$out" ] && { echo "$out"; return; }
        url=https://object.pouta.csc.fi/OPUS-$corpus/freq/$code.freq.gz
        curl -fsSL --max-time 300 "$url" | gzip -dc > "$out" && { echo "$out"; return; }
    fi
    rm -f "$out"
    return 1
}

while IFS=$'\t' read -r code source script layout map ship; do
    case $code in ''|\#*) continue ;; esac
    if ! list=$(fetch "$source"); then
        echo "warning: $code: no list at $source, skipped" >&2
        failed+=("$code")
        continue
    fi
    printf '%s: ' "$code" >&2
    [ "$map" = - ] && map=
    if [ "$holdout" = --holdout ]; then
        python3 gen.py "$list" --script "$script" --map "$map" --holdout "holdout/${code}_test.txt" > "models/$code.txt"
    elif [ "$ship" = yes ]; then
        python3 gen.py "$list" --script "$script" --map "$map" > "models/$code.new" && mv "models/$code.new" "../../Resources/trigram/$code.txt"
    else
        echo "not shipped" >&2
    fi
done < <(cat languages.tsv; echo)

[ ${#failed[@]} -eq 0 ] || { echo "skipped: ${failed[*]}" >&2; exit 1; }
