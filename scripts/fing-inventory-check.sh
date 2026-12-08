#!/usr/bin/env bash
# Cross-references Fing Local API device data against the device inventory's MAC addresses
# and writes dated JSON snapshots for change tracking.
#
# Real MAC addresses never live in this public repository. They come from a "shadow file":
# a private copy of docs/device-inventory.shadow.example.md with real values, kept outside the
# repo. Fing snapshots hold every device's MAC too, so they are written outside the repo as well.
#
# Usage:
#   export FING_API_KEY=<key>   # from Fing Desktop → Settings → Local API
#   ./scripts/fing-inventory-check.sh
#
# Settings, read from the environment or from a .env file at the repo root (.env is gitignored;
# FING_ENV_FILE points somewhere else). Values may be quoted and may start with ~/ or $HOME/:
#   FING_API_KEY             required
#   DEVICE_INVENTORY_SHADOW  shadow file path; default ~/.config/battlestar-ventana/device-inventory.local.md
#   FING_SNAPSHOTS_DIR       snapshot folder; default ~/.local/state/battlestar-ventana/fing-snapshots
#   FING_BASE_URL            default http://localhost:49090/1
#
# The check refuses a shadow file or snapshot folder that git tracks, or that sits inside this
# repository without being ignored by git, so real data can't be committed by accident.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
REPO_ROOT_PHYSICAL="$(cd -P "$REPO_ROOT" && pwd -P)"
readonly REPO_ROOT REPO_ROOT_PHYSICAL

TODAY="$(date -u +%Y-%m-%d)"
readonly TODAY

# --- Validate dependencies ---
for cmd in curl jq; do
    command -v "$cmd" &>/dev/null || {
        echo "ERROR: '$cmd' is required but not installed." >&2
        exit 1
    }
done

readonly ENV_FILE="${FING_ENV_FILE:-$REPO_ROOT/.env}"

# Prints the value of setting $1 from the environment, else from $ENV_FILE, else "".
# In the file, an "export " prefix, a CRLF line ending, one pair of matching surrounding quotes
# and a trailing " # comment" are removed.
setting() {
    local name="$1" value=""
    local double_quoted='^"([^"]*)"[[:space:]]*(#.*)?$' single_quoted="^'([^']*)'[[:space:]]*(#.*)?$"
    if [[ -n "${!name:-}" ]]; then
        value="${!name}"
    elif [[ -f "$ENV_FILE" ]]; then
        value="$(tr -d '\r' < "$ENV_FILE" \
            | grep -E "^[[:space:]]*(export[[:space:]]+)?${name}=" 2>/dev/null \
            | tail -n 1 | cut -d= -f2- || true)"
        if [[ "$value" =~ $double_quoted || "$value" =~ $single_quoted ]]; then
            value="${BASH_REMATCH[1]}"
        else
            value="${value%%[[:space:]]#*}"
            value="${value%"${value##*[![:space:]]}"}"
        fi
    fi
    printf '%s\n' "$value"
}

# Expands a leading "~/" or "$HOME/" and makes the path absolute, without requiring it to exist.
# A relative path is read against $2 (default: the current folder). "." and ".." parts are removed
# by hand, so the git checks below see where the path really points.
abs_path() {
    local path="$1" base="${2:-$PWD}"
    # shellcheck disable=SC2088,SC2016 # a literal "~/" or "$HOME/" from .env is expanded by hand.
    case "$path" in
        "~/"*) path="$HOME/${path#"~/"}" ;;
        '$HOME/'*) path="$HOME/${path#'$HOME/'}" ;;
    esac
    [[ "$path" == /* ]] || path="$base/$path"
    normalize_path "$path"
}

# Removes empty, "." and ".." parts from the absolute path $1 (works on bash 3.2 as well).
normalize_path() {
    local part parts=() kept=()
    IFS=/ read -r -a parts <<< "$1"
    for part in ${parts[@]+"${parts[@]}"}; do
        case "$part" in
            '' | .) ;;
            ..) [[ ${#kept[@]} -gt 0 ]] && kept=("${kept[@]:0:${#kept[@]}-1}") ;;
            *) kept+=("$part") ;;
        esac
    done
    local IFS=/
    printf '/%s\n' "${kept[*]-}"
}

# Prints the physical path of the absolute path $1: every symlink on the way, the last part
# included, is followed with plain readlink (no GNU -f, so it works on macOS too). Parts that
# don't exist yet are kept as written. Fails when a link can't be read, or after 40 links (a loop).
# $2 counts the links followed so far.
resolve_path() {
    local path links="${2:-0}" parent base target
    path="$(normalize_path "$1")"
    [[ "$path" == / ]] && { echo /; return 0; }
    parent="$(resolve_path "$(dirname "$path")" "$links")" || return 1
    base="$(basename "$path")"
    path="${parent%/}/$base"
    if [[ -L "$path" ]]; then
        ((links < 40)) || return 1
        # No "--": BSD readlink may not take it, and $path always starts with "/".
        target="$(readlink "$path")" || return 1
        [[ "$target" == /* ]] || target="${parent%/}/$target"
        resolve_path "$target" "$((links + 1))"
        return
    fi
    echo "$path"
}

# Exits with an error when $1 (an absolute file or folder path) is tracked by git, or sits
# inside this repository and is not ignored by git. $2 names it in the message. The path is
# checked as written first, then with every symlink followed, so a link in either direction
# (into the repository, or out of it from a folder inside it) can't get past the check. If the
# symlinks can't be followed, the check fails rather than letting the path through.
refuse_if_committable() {
    local path="$1" what="$2" resolved
    check_committable "$path" "$path" "$what"
    resolved="$(resolve_path "$path")" || {
        echo "ERROR: could not follow the symlinks in the $what path ($path)." >&2
        exit 1
    }
    if [[ "$resolved" != "$path" ]]; then
        check_committable "$resolved" "$path" "$what"
    fi
}

# Runs the git checks for refuse_if_committable on one path ($1), naming $2 in messages. Whether
# $1 is inside the repository is decided from the path text alone, without following symlinks.
check_committable() {
    local path="$1" shown="$2" what="$3" root rel=""
    case "$path/" in
        "$REPO_ROOT/"*) root="$REPO_ROOT" ;;
        "$REPO_ROOT_PHYSICAL/"*) root="$REPO_ROOT_PHYSICAL" ;;
        *) return 0 ;; # outside this repository
    esac
    # Relative to the repository root, so git sees the path as written ("." for the root).
    rel="${path#"$root"}"
    rel="${rel#/}"
    rel="${rel:-.}"
    # A path that runs through a symlinked folder makes git fail, which counts as not ignored.
    if [[ -n "$(git -C "$REPO_ROOT" --literal-pathspecs ls-files -- "$rel" 2>/dev/null)" ]]; then
        echo "ERROR: the $what ($shown) is tracked by git. Real data must not be committed;" >&2
        echo "       move it outside the repository and set the path in your environment." >&2
        exit 1
    fi
    if ! git -C "$REPO_ROOT" check-ignore -q -- "$rel" 2>/dev/null; then
        echo "ERROR: the $what ($shown) is inside the repository and not ignored by git," >&2
        echo "       so it could be committed. Move it outside the repository." >&2
        exit 1
    fi
}

# --- Resolve settings ---
FING_API_KEY="$(setting FING_API_KEY)"
[[ -z "$FING_API_KEY" ]] && {
    echo "ERROR: FING_API_KEY not set. Export it or add FING_API_KEY=<key> to .env" >&2
    exit 1
}
FING_BASE_URL="$(setting FING_BASE_URL)"
readonly FING_BASE_URL="${FING_BASE_URL:-http://localhost:49090/1}"

# Prints the absolute path held by setting $1, or $2 when it is unset. A relative path from the
# env file is read against the env file's folder; one from the environment, against $PWD.
path_setting() {
    local value base="$PWD"
    value="$(setting "$1")"
    if [[ -z "${!1:-}" && -n "$value" ]]; then base="$(cd "$(dirname "$ENV_FILE")" && pwd)"; fi
    abs_path "${value:-$2}" "$base"
}

SHADOW="$(path_setting DEVICE_INVENTORY_SHADOW "$HOME/.config/battlestar-ventana/device-inventory.local.md")"
readonly SHADOW
SNAPSHOTS_DIR="$(path_setting FING_SNAPSHOTS_DIR "$HOME/.local/state/battlestar-ventana/fing-snapshots")"
readonly SNAPSHOTS_DIR

refuse_if_committable "$SHADOW" "device inventory shadow file"
refuse_if_committable "$SNAPSHOTS_DIR" "Fing snapshot folder"
[[ -f "$SHADOW" ]] || {
    echo "ERROR: no device inventory shadow file at $SHADOW." >&2
    echo "       Copy docs/device-inventory.shadow.example.md there and fill in your real MACs," >&2
    echo "       or set DEVICE_INVENTORY_SHADOW to where yours is." >&2
    exit 1
}

# --- Read MACs from the shadow file ---
# scripts/lib/inventory-macs.awk finds the "MAC Address" column by its header and prints
# "MAC<TAB>Device Name" per row with a MAC. It exits non-zero if the column is missing, a MAC
# cell isn't a MAC or a MAC is listed twice, so a table change can't silently turn every Fing
# device into [NEW]. This runs before Fing is called, so a bad shadow file fails fast.
INV_ROWS="$(awk -f "$SCRIPT_DIR/lib/inventory-macs.awk" "$SHADOW")" || {
    echo "ERROR: could not read MAC addresses from $SHADOW" >&2
    exit 1
}
INV_MACS="$(cut -f1 <<< "$INV_ROWS" | sort -u)"

# --- Fetch devices from Fing ---
echo "Fetching from Fing Local API..."
FING_RESPONSE="$(curl --silent --fail --max-time 10 \
    "$FING_BASE_URL/devices?auth=$FING_API_KEY")" || {
    echo "ERROR: Could not reach Fing API at $FING_BASE_URL (is Fing Desktop running?)" >&2
    exit 1
}

# Save dated snapshot for change tracking history (outside the repo: it holds real MACs)
# Only a folder this script creates is made private; an existing folder keeps its permissions.
if [[ ! -d "$SNAPSHOTS_DIR" ]]; then
    mkdir -p "$SNAPSHOTS_DIR"
    chmod 700 "$SNAPSHOTS_DIR"
fi
# Check again now that the folder exists, and check today's file, so neither can be a symlink
# into the repository or a tracked file.
refuse_if_committable "$SNAPSHOTS_DIR" "Fing snapshot folder"
readonly SNAPSHOT_FILE="$SNAPSHOTS_DIR/fing-$TODAY.json"
refuse_if_committable "$SNAPSHOT_FILE" "Fing snapshot file"
# Write without following symlinks, so a link swapped in after the checks can't redirect the
# data: work from inside the folder (later changes to its path can't move us), check where that
# really is, write a new private file with mktemp, then rename it over today's file. The rename
# replaces a symlink at that name instead of writing through it; -T (GNU) or -h (BSD/macOS)
# stops mv from moving the file into a folder that such a symlink points to.
(
    cd -P -- "$SNAPSHOTS_DIR"
    refuse_if_committable "$(pwd -P)" "Fing snapshot folder"
    tmp="$(mktemp "./.fing-$TODAY.XXXXXX")"
    trap 'rm -f -- "$tmp"' EXIT
    printf '%s\n' "$FING_RESPONSE" > "$tmp"
    if mv --version >/dev/null 2>&1; then
        mv -fT -- "$tmp" "./fing-$TODAY.json"
    else
        mv -fh -- "$tmp" "./fing-$TODAY.json"
    fi
    trap - EXIT
)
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
# A device with no MAC at all can't be matched either, so it is named rather than dropped.
NO_MAC_DEVICES="$(jq -r "$JQ_MAC_DEFS"'
    (.devices // .) | .[] | select(raw_mac == "")
    | [(.name // .hostname // "unnamed device"), ((.ip // []) | if type == "array" then join(", ") else tostring end)]
    | map(tostring | select(. != "")) | join(" ")
' <<< "$FING_RESPONSE")"
if [[ -n "$NO_MAC_DEVICES" ]]; then
    echo "WARNING: Fing returned devices with no MAC address; they can't be checked:" >&2
    echo "  ${NO_MAC_DEVICES//$'\n'/$'\n'  }" >&2
fi

FING_COUNT="$(grep -c . <<< "${FING_MACS:-}" || true)"
INV_COUNT="$(grep -c . <<< "${INV_MACS:-}" || true)"
echo "Fing devices with a MAC: $FING_COUNT"
echo "Inventory rows with a MAC: $INV_COUNT"
if [[ "$INV_COUNT" -eq 0 ]]; then
    echo "WARNING: no MAC addresses in $SHADOW yet, so every Fing device will show as [NEW]." >&2
fi
if [[ "$FING_COUNT" -eq 0 ]]; then
    echo "WARNING: Fing returned no devices with a MAC address; check the Fing response in $SNAPSHOT_FILE." >&2
fi

# --- Cross-reference ---
echo ""
echo "Cross-reference: Fing devices vs. the device inventory shadow file"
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
