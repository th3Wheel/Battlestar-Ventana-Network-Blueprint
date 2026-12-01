# Device Inventory

> **⚠️ PROTOTYPE / EXAMPLE DATA** — The entries below are illustrative placeholders only. IP addresses use `10.0.x.x` ranges for demonstration purposes, which do **not** reflect the repository's actual network scheme (`10.76.X.0/24`). Replace all values with real deployment data before using this table operationally.

Canonical physical hypervisor assignments are maintained in `docs/physical-hosts.md` and `ansible/inventory/hosts.yml`.

A comprehensive inventory of network hardware and devices deployed in the Battlestar Ventana network.
The supported inventory schema uses seven columns: `Device Name`, `Type`, `Location`, `Current IP address`, `MAC Address`, `Asset ID`, and `Notes`.

| Device Name     | Type         | Location           | Current IP address | MAC Address       | Asset ID  | Notes                        |
|-----------------|--------------|--------------------|--------------------|-------------------|-----------|------------------------------|
| Core-Switch-01  | Core Switch  | Data Center Rack 1 | 10.0.0.1           | 00:11:22:33:44:01 | CSW123456 | Redundant power, 48 ports    |
| Edge-Router-01  | Router       | MDF                | 10.0.1.1           | 00:11:22:33:44:02 | ER987654  | ISP uplink, BGP enabled      |
| Access-Point-01 | WiFi AP      | Floor 2, Room 201  | 10.0.2.10          | 00:11:22:33:44:03 | AP112233  | 802.11ax, ceiling mounted    |
| Firewall-01     | Firewall     | Data Center Rack 2 | 10.0.0.254         | 00:11:22:33:44:04 | FW445566  | HA pair, VPN termination     |
| Server-01       | Application  | Data Center Rack 3 | 10.0.3.5           | 00:11:22:33:44:05 | SV778899  | Ubuntu 22.04, DHCP/static IP |
| NAS-01          | Storage      | Data Center Rack 4 | 10.0.4.20          | 00:11:22:33:44:06 | NAS556677 | RAID 10, 20TB usable         |
| VoIP-Gateway-01 | VoIP Gateway | MDF                | 10.0.5.15          | 00:11:22:33:44:07 | VG334455  | SIP trunk, PoE powered       |
| Printer-01      | Printer      | Floor 1, Room 101  | 10.0.6.30          | 00:11:22:33:44:08 | PR998877  | Color, networked             |

> **NOTE:** Update this table as devices are added, removed, or relocated. Include additional columns as needed for asset tags, warranty status, or assigned users.
