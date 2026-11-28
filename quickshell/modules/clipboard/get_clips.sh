#!/usr/bin/env bash

mkdir -p /tmp/quickshell_cliphist
mkdir -p "$HOME/.cache/cliphist"
TS_FILE="$HOME/.cache/cliphist/timestamps.tsv"
touch "$TS_FILE"

NOW=$(date +%s)

# Read timestamps into an associative array for instant lookup
declare -A TS_MAP
while IFS=$'\t' read -r tid tval; do
    [ -n "$tid" ] && TS_MAP["$tid"]="$tval"
done < "$TS_FILE"

cliphist -preview-width 300 list | head -n 500 | while IFS=$'\t' read -r id text; do
    if [ -n "$id" ]; then
        ts="${TS_MAP[$id]}"
        if [ -z "$ts" ]; then
            ts="$NOW"
            echo -e "${id}\t${ts}" >> "$TS_FILE"
        fi

        if [[ "$text" == "[[ binary data"* ]]; then
            img_path="/tmp/quickshell_cliphist/${id}.png"
            if [ ! -f "$img_path" ]; then
                cliphist decode "$id" > "$img_path" 2>/dev/null
            fi
            printf "%s\tIMAGE\t%s\t%s\t%s\n" "$id" "$img_path" "$ts" "$text"
        else
            printf "%s\tTEXT\tNONE\t%s\t%s\n" "$id" "$ts" "$text"
        fi
    fi
done
