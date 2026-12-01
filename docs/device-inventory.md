# Device Inventory

> **⚠️ PROTOTYPE / EXAMPLE DATA** — The entries below are illustrative placeholders only. IP addresses use `10.0.x.x` ranges for demonstration purposes, which do **not** reflect the repository's actual network scheme (`10.76.X.0/24`). Replace all values with real deployment data before using this table operationally.

Canonical physical hypervisor assignments are maintained in `docs/physical-hosts.md` and `ansible/inventory/hosts.yml`.

A comprehensive inventory of network hardware and devices deployed in the Battlestar Ventana network.
This public table uses six columns: `Device Name`, `Type`, `Location`, `Current IP address`, `Asset ID`, and `Notes`. MAC addresses live only in the private shadow file described below, keyed by `Device Name`.

| Device Name     | Type         | Location           | Current IP address | Asset ID  | Notes                        |
| --------------- | ------------ | ------------------ | ------------------ | --------- | ---------------------------- |
| Core-Switch-01  | Core Switch  | Data Center Rack 1 | 10.0.0.1           | CSW123456 | Redundant power, 48 ports    |
| Edge-Router-01  | Router       | MDF                | 10.0.1.1           | ER987654  | ISP uplink, BGP enabled      |
| Access-Point-01 | Wi-Fi AP     | Floor 2, Room 201  | 10.0.2.10          | AP112233  | 802.11ax, ceiling mounted    |
| Firewall-01     | Firewall     | Data Center Rack 2 | 10.0.0.254         | FW445566  | HA pair, VPN termination     |
| Server-01       | Application  | Data Center Rack 3 | 10.0.3.5           | SV778899  | Ubuntu 22.04, DHCP/static IP |
| NAS-01          | Storage      | Data Center Rack 4 | 10.0.4.20          | NAS556677 | RAID 10, 20TB usable         |
| VoIP-Gateway-01 | VoIP Gateway | MDF                | 10.0.5.15          | VG334455  | SIP trunk, PoE powered       |
| Printer-01      | Printer      | Floor 1, Room 101  | 10.0.6.30          | PR998877  | Color, networked             |

> **NOTE:** Update this table as devices are added, removed, or relocated. Include additional columns as needed for asset tags, warranty status, or assigned users.
>
> MAC addresses and real device names are deliberately **not** kept in this public repository.
>
> `task fing:inventory-check` reads them from a shadow file that stays off GitHub: a copy of [`device-inventory.shadow.example.md`](device-inventory.shadow.example.md) with real values.
> Keep it outside the repository at `~/.config/battlestar-ventana/device-inventory.local.md`, or wherever `DEVICE_INVENTORY_SHADOW` points.
>
> The check reads these settings from your environment or from `.env` at the repository root (`FING_ENV_FILE` points to another file):
>
> - `FING_API_KEY`: required, from Fing Desktop's Local API settings.
> - `DEVICE_INVENTORY_SHADOW`: the shadow file. Default `~/.config/battlestar-ventana/device-inventory.local.md`.
> - `FING_SNAPSHOTS_DIR`: where dated Fing snapshots go. Default `~/.local/state/battlestar-ventana/fing-snapshots`.
>
> Snapshots hold every device's MAC, so they no longer go in `baseline/fing-snapshots/`. If you ran the check before, move any old `baseline/fing-snapshots/*.json` files to the new folder to keep the change history, or delete them. Git now ignores that old folder.
