# Prints "MAC<TAB>Device Name" for every row of the device inventory shadow file that has a
# MAC address. The shadow file holds the real MACs and is kept out of git; its committed template
# is docs/device-inventory.shadow.example.md.
#
# Run with: awk -f scripts/lib/inventory-macs.awk ~/.config/battlestar-ventana/device-inventory.local.md
#
# The MAC column is found by its header, "MAC Address", so columns can be added or moved
# without breaking the Fing check. MACs are printed as uppercase colon-separated pairs
# (AA:BB:CC:DD:EE:FF); dashed or dotted forms in the table are accepted and normalized.
# Rows with a blank MAC cell are skipped. Only the first table in the file is read.
#
# Exits 2, with a message on stderr, when the file has no table, the table has no
# "Device Name" or "MAC Address" column or no separator row under its header, a MAC cell
# can't be read as a MAC, or one MAC appears on two rows. Failing loudly keeps a table
# change from silently turning every Fing device into [NEW].

function trim(s) {
    gsub(/^[[:space:]]+|[[:space:]]+$/, "", s)
    return s
}

# Returns the MAC in AA:BB:CC:DD:EE:FF form, or "" if s is not a MAC written one of these ways:
# AA:BB:CC:DD:EE:FF, AA-BB-CC-DD-EE-FF, AABB.CCDD.EEFF or AABBCCDDEEFF. Mixed separators are
# rejected, since they usually mean a typo.
function normalize_mac(s,    hex, out, i, h2, h4) {
    # Patterns are spelled out instead of using {n} intervals, which some awks don't support.
    h2 = "[0-9A-Fa-f][0-9A-Fa-f]"
    h4 = h2 h2
    if (s !~ ("^" h2 ":" h2 ":" h2 ":" h2 ":" h2 ":" h2 "$") \
        && s !~ ("^" h2 "-" h2 "-" h2 "-" h2 "-" h2 "-" h2 "$") \
        && s !~ ("^" h4 "[.]" h4 "[.]" h4 "$") \
        && s !~ ("^" h4 h4 h4 "$")) return ""
    hex = s
    gsub(/[-:.]/, "", hex)
    if (length(hex) != 12) return ""
    hex = toupper(hex)
    out = substr(hex, 1, 2)
    for (i = 3; i <= 12; i += 2) out = out ":" substr(hex, i, 2)
    return out
}

function fail(msg) {
    print "ERROR: " msg > "/dev/stderr"
    failed = 1
    exit 2
}

BEGIN { FS = "|" }

done { next }

# The first non-table line after the table ends it, so a later table can't be read with
# this table's column positions.
!/^\|/ { if (seen_header) done = 1; next }

!seen_header {
    seen_header = 1
    # i <= NF reads the last header cell when the line has no trailing pipe; with one, the
    # last field is empty and matches nothing.
    for (i = 2; i <= NF; i++) {
        h = trim($i)
        if (h == "Device Name") name_col = i
        if (h == "MAC Address") mac_col = i
    }
    if (!mac_col || !name_col) fail("device inventory table has no \"Device Name\" and \"MAC Address\" columns")
    next
}

# Separator row under the header. Without one the first data row would be taken for it.
!seen_separator {
    if ($0 !~ /^\|[[:space:]:|-]+$/) fail("device inventory table has no separator row under its header")
    seen_separator = 1
    next
}

{
    # A row without a trailing pipe has one field fewer, so its MAC cell is still field mac_col.
    if (NF < mac_col) {
        print "WARNING: skipping a row with no MAC Address cell: " $0 > "/dev/stderr"
        next
    }
    name = trim($name_col)
    cell = trim($mac_col)
    if (cell == "") next
    mac = normalize_mac(cell)
    if (mac == "") fail("\"" cell "\" for " name " is not a MAC address (use AA:BB:CC:DD:EE:FF)")
    if (mac in owner) fail(mac " is listed for both " owner[mac] " and " name)
    owner[mac] = name
    print mac "\t" name
}

END {
    if (failed) exit 2
    if (!seen_header) {
        print "ERROR: no device inventory table found" > "/dev/stderr"
        exit 2
    }
    # A header with nothing under it would otherwise read as an empty inventory and turn
    # every Fing device into [NEW].
    if (!seen_separator) {
        print "ERROR: device inventory table has no separator row under its header" > "/dev/stderr"
        exit 2
    }
}
