#!/usr/bin/env bash

ID="$1"
if [ -z "$ID" ]; then
    exit 0
fi

# Remove from cliphist
cliphist list | awk -v id="$ID" '$1 == id' | cliphist delete

# Remove cached thumbnail if it exists
rm -f "/tmp/quickshell_cliphist/${ID}.png"

# Remove timestamp entry
TS_FILE="$HOME/.cache/cliphist/timestamps.tsv"
if [ -f "$TS_FILE" ]; then
    awk -v id="$ID" -F'\t' '$1 != id' "$TS_FILE" > "${TS_FILE}.tmp" && mv "${TS_FILE}.tmp" "$TS_FILE"
fi
