#!/usr/bin/env bash

ID="$1"
if [ -z "$ID" ]; then
    exit 0
fi

# Limit preview output to 20,000 characters to keep QML TextArea snappy
MAX_BYTES=20000

# Read up to MAX_BYTES + 1
DATA=$(cliphist decode "$ID" 2>/dev/null | head -c $((MAX_BYTES + 1)))
BYTE_COUNT=${#DATA}

if [ "$BYTE_COUNT" -gt "$MAX_BYTES" ]; then
    printf "%s\n\n[... Truncated for preview. Press Enter to copy full content ...]" "${DATA:0:$MAX_BYTES}"
else
    printf "%s" "$DATA"
fi
