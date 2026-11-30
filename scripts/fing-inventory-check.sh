#!/usr/bin/env bash
# Cross-references Fing Local API device data against docs/device-inventory.md
# and writes dated JSON snapshots to baseline/fing-snapshots/ for change tracking.
#
# Usage:
#   export FING_API_KEY=<key>   # from Fing Desktop → Settings → Local API
#   ./scripts/fing-inventory-check.sh
#
# Or add FING_API_KEY=<key> to a .env file at the repo root (keep .env gitignored).

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
readonly REPO_ROOT
readonly INVENTORY="$REPO_ROOT/docs/device-inventory.md"
readonly SNAPSHOTS_DIR="$REPO_ROOT/baseline/fing-snapshots"
readonly FING_BASE_URL="${FING_BASE_URL:-http://localhost:49090/1}"

TODAY="$(date -u +%Y-%m-%d)"
readonly TODAY

# --- Validate dependencies ---
for cmd in curl jq; do
    command -v "$cmd" &>/dev/null || {
        echo "ERROR: '$cmd' is required but not installed." >&2
        exit 1
    }
done

# --- Resolve API key ---
FING_API_KEY="${FING_API_KEY:-}"
if [[ -z "$FING_API_KEY" && -f "$REPO_ROOT/.env" ]]; then
    FING_API_KEY="$(grep -E '^FING_API_KEY=' "$REPO_ROOT/.env" 2>/dev/null | cut -d= -f2- || true)"
fi
[[ -z "$FING_API_KEY" ]] && {
    echo "ERROR: FING_API_KEY not set. Export it or add FING_API_KEY=<key> to .env" >&2
    exit 1
}

# --- Fetch devices from Fing ---
echo "Fetching from Fing Local API..."
FING_RESPONSE="$(curl --silent --fail --max-time 10 \
    "$FING_BASE_URL/devices?auth=$FING_API_KEY")" || {
    echo "ERROR: Could not reach Fing API at $FING_BASE_URL (is Fing Desktop running?)" >&2
    exit 1
}

# Save dated snapshot for change tracking history
mkdir -p "$SNAPSHOTS_DIR"
readonly SNAPSHOT_FILE="$SNAPSHOTS_DIR/fing-$TODAY.json"
echo "$FING_RESPONSE" > "$SNAPSHOT_FILE"
echo "Snapshot: $SNAPSHOT_FILE"

# --- Extract MACs from Fing ---
# Fing Desktop API uses hwAddress; fallback fields cover other API versions. Every MAC, from
# Fing or from the inventory, is compared as uppercase colon-separated pairs (AA:BB:CC:DD:EE:FF)
# whatever separators the source used. A value that isn't 12 hex digits is reported, not dropped.
# shellcheck disable=SC2016 # jq program: $hex and $i are jq variables, not shell ones.
readonly JQ_MAC_DEFS='
    def raw_mac: (.hwAddress // .mac // .macAddress // "") | tostring;
    def norm_mac:
        (gsub("[-:.]"; "") | ascii_upcase) as $hex
        | if ($hex | test("^[0-9A-F]{12}$"))
          then [range(0; 12; 2) as $i | $hex[$i:$i + 2]] | join(":")
          else "" end;
'
FING_MACS="$(jq -r "$JQ_MAC_DEFS"'
    (.devices // .) | .[] | raw_mac | select(. != "") | norm_mac | select(. != "")
' <<< "$FING_RESPONSE" | sort -u)"

BAD_FING_MACS="$(jq -r "$JQ_MAC_DEFS"'
    (.devices // .) | .[] | raw_mac | select(. != "" and norm_mac == "")
' <<< "$FING_RESPONSE")"
if [[ -n "$BAD_FING_MACS" ]]; then
    echo "WARNING: Fing returned values that aren't MAC addresses; they are left out:" >&2
    echo "  ${BAD_FING_MACS//$'\n'/$'\n'  }" >&2
fi

# --- Extract MACs from device-inventory.md ---
# scripts/lib/inventory-macs.awk finds the "MAC Address" column by its header and prints
# "MAC<TAB>Device Name" per row with a MAC. It exits non-zero if the column is missing, a MAC
# cell isn't a MAC or a MAC is listed twice, so a table change can't silently turn every Fing
# device into [NEW].
INV_ROWS="$(awk -f "$SCRIPT_DIR/lib/inventory-macs.awk" "$INVENTORY")" || {
    echo "ERROR: could not read MAC addresses from $INVENTORY" >&2
    exit 1
}
INV_MACS="$(cut -f1 <<< "$INV_ROWS" | sort -u)"

FING_COUNT="$(grep -c . <<< "${FING_MACS:-}" || true)"
INV_COUNT="$(grep -c . <<< "${INV_MACS:-}" || true)"
echo "Fing devices with a MAC: $FING_COUNT"
echo "Inventory rows with a MAC: $INV_COUNT"
if [[ "$INV_COUNT" -eq 0 ]]; then
    echo "WARNING: no MAC addresses in $INVENTORY yet, so every Fing device will show as [NEW]." >&2
fi
if [[ "$FING_COUNT" -eq 0 ]]; then
    echo "WARNING: Fing returned no devices with a MAC address; check the Fing response in $SNAPSHOT_FILE." >&2
fi

# --- Cross-reference ---
echo ""
echo "Cross-reference: Fing devices vs. device-inventory.md"
echo "------------------------------------------------------"

NEW_MACS="$(comm -23 \
    <(echo "${FING_MACS:-}") \
    <(echo "${INV_MACS:-}") | grep -v '^$' || true)"

MISSING_MACS="$(comm -13 \
    <(echo "${FING_MACS:-}") \
    <(echo "${INV_MACS:-}") | grep -v '^$' || true)"

MATCHED_COUNT="$(comm -12 \
    <(echo "${FING_MACS:-}") \
    <(echo "${INV_MACS:-}") | grep -c . || true)"

if [[ -n "$NEW_MACS" ]]; then
    echo ""
    echo "[NEW] In Fing but not in inventory:"
    while IFS= read -r mac; do
        info="$(jq -r --arg m "$mac" "$JQ_MAC_DEFS"'
            (.devices // .) | .[] |
            select(raw_mac | norm_mac == $m) |
            "  \(.lastIpAddress // .ip // "?") | \(.name // .hostname // "unknown") | vendor:\(.vendor // "?")"
        ' <<< "$FING_RESPONSE")"
        printf "  %s%s\n" "$mac" "$info"
    done <<< "$NEW_MACS"
else
    echo ""
    echo "[NEW] None — all Fing devices are accounted for in the inventory."
fi

if [[ -n "$MISSING_MACS" ]]; then
    echo ""
    echo "[MISSING] In inventory but not seen by Fing (offline or removed?):"
    while IFS= read -r mac; do
        name="$(awk -F'\t' -v m="$mac" '$1 == m { print $2; exit }' <<< "$INV_ROWS")"
        printf "  %s  (%s)\n" "$mac" "${name:-unknown}"
    done <<< "$MISSING_MACS"
else
    echo ""
    echo "[MISSING] None — all inventory MACs currently visible in Fing."
fi

echo ""
echo "[MATCHED] ${MATCHED_COUNT} device(s) confirmed in both Fing and inventory."

# --- Change tracking: diff against most recent previous snapshot ---
PREV_SNAPSHOT=""
for snapshot in "$SNAPSHOTS_DIR"/fing-*.json; do
    [[ -f "$snapshot" && "$snapshot" != "$SNAPSHOTS_DIR/fing-$TODAY.json" ]] || continue
    PREV_SNAPSHOT="$snapshot"
done

if [[ -n "$PREV_SNAPSHOT" ]]; then
    PREV_DATE="$(basename "$PREV_SNAPSHOT" .json | sed 's/fing-//')"
    PREV_MACS="$(jq -r "$JQ_MAC_DEFS"'
        (.devices // .) | .[] | raw_mac | select(. != "") | norm_mac | select(. != "")
    ' "$PREV_SNAPSHOT" | sort -u)"

    GAINED="$(comm -23 <(echo "${FING_MACS:-}") <(echo "${PREV_MACS:-}") | grep -v '^$' || true)"
    LOST="$(comm -13   <(echo "${FING_MACS:-}") <(echo "${PREV_MACS:-}") | grep -v '^$' || true)"

    echo ""
    echo "Change tracking vs. $PREV_DATE"
    echo "------------------------------------------------------"
    if [[ -z "$GAINED" && -z "$LOST" ]]; then
        echo "No device changes since $PREV_DATE."
    else
        if [[ -n "$GAINED" ]]; then
            echo "[+] New since $PREV_DATE:"
            while IFS= read -r mac; do
                info="$(jq -r --arg m "$mac" "$JQ_MAC_DEFS"'
                    (.devices // .) | .[] |
                    select(raw_mac | norm_mac == $m) |
                    "  \(.lastIpAddress // .ip // "?") | \(.name // .hostname // "unknown") | vendor:\(.vendor // "?")"
                ' <<< "$FING_RESPONSE")"
                printf "  %s%s\n" "$mac" "$info"
            done <<< "$GAINED"
        fi
        if [[ -n "$LOST" ]]; then
            echo "[-] Gone since $PREV_DATE:"
            echo "  ${LOST//$'\n'/$'\n'  }"
        fi
    fi
fi

echo ""
echo "Done."
