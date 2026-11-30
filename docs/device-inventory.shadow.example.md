# Device Inventory MAC Addresses (shadow file template)

> **Template only.** The device names are placeholders and every MAC below is from the documentation range `00:00:5E:00:53:00`–`00:00:5E:00:53:FF` (RFC 7042), so none belongs to a real device. Never put real MAC addresses or real device names in this file or anywhere else in this public repository.

The public [device inventory](device-inventory.md) has no MAC column. `task fing:inventory-check` reads MACs from a private copy of this file instead:

1. Copy this file to `~/.config/battlestar-ventana/device-inventory.local.md`, or to any path you set in `DEVICE_INVENTORY_SHADOW` (in your shell or in the gitignored `.env`).
2. Replace the rows with your real device names and MACs. Keep the `Device Name` and `MAC Address` headers; other columns are allowed and ignored.
3. Run `task fing:inventory-check`.

The check refuses a shadow file that git tracks, and refuses one inside this repository unless git ignores it, so real MACs can't be committed by accident. The `.local.` name is also ignored by `.gitignore` and blocked by the "Forbid local files" pull request check.

| Device Name     | MAC Address       |
| --------------- | ----------------- |
| Core-Switch-01  | 00:00:5E:00:53:01 |
| Edge-Router-01  | 00:00:5E:00:53:02 |
| Access-Point-01 | 00:00:5E:00:53:03 |
| Firewall-01     | 00:00:5E:00:53:04 |
| Server-01       | 00:00:5E:00:53:05 |
| NAS-01          | 00:00:5E:00:53:06 |
| VoIP-Gateway-01 |                   |
| Printer-01      |                   |
