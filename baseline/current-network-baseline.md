# 🏠 Home Network Documentation

## 1. Overview

- **Purpose**: Segmented for auditability, isolation, and operational clarity
- **Core Devices**: Router, switches, APs, NAS, sensor dashboard
- **Conventions**: Canonical SSID/VLAN naming, MAC mapping, SVG visuals

---

## 2. VLAN & Subnet Table

| VLAN Name     | VLAN ID | Subnet         | Purpose                     | SSID        | Notes                        |
|---------------|---------|----------------|-----------------------------|-------------|------------------------------|
| Core-Infra    | 10      | 10.10.10.0/24  | Infra services, controllers | Hidden      | Management only              |
| Work-Devices  | 20      | 10.10.20.0/24  | Compliance workstations     | WorkNet     | Strict firewall rules        |
| IoT           | 30      | 10.10.30.0/24  | Smart plugs, sensors        | IoTNet      | Internet-only, no LAN access |
| Guest         | 40      | 10.10.40.0/24  | Visitors                    | GuestNet    | Rate-limited, isolated       |
| Media         | 50      | 10.10.50.0/24  | TVs, consoles, streamers    | MediaNet    | LAN access to NAS only       |

---

## 3. Firewall Matrix

| Source → Destination | Action | Notes                          |
|----------------------|--------|--------------------------------|
| IoT → Core-Infra     | Deny   | Prevent lateral movement       |
| IoT → Internet       | Allow  | Required for cloud services    |
| Work → Internet      | Allow  | Full access                    |
| Work → IoT           | Deny   | Compliance isolation           |
| Media → NAS          | Allow  | Plex/streaming access          |
| Guest → LAN          | Deny   | Guests isolated                |

---

## 4. SSID Mapping

- `WorkNet` → VLAN 20  
- `IoTNet` → VLAN 30  
- `GuestNet` → VLAN 40  
- `MediaNet` → VLAN 50  

---

## 5. Operational Notes

- VLANs color-coded in dashboards for instant auditability  
- Bandwidth anomaly detection per VLAN  
- WPA2/3 key rotation documented  
- Reserved VLANs: 60–70 for future expansion  

---

## 6. Dashboard Integration

- Status panels: device count, bandwidth, alerts  
- Color feedback: Green = compliant, Yellow = warning, Red = violation  
- Quick actions: toggle SSID, quarantine device, rotate keys  

---

## 7. MAC Address Mapping

> MAC addresses and USB NIC names in this section are placeholders from the RFC 7042
> documentation range. Real values are kept outside the repo.

### Amber Nomad

- `enp0s31f6` → `00:00:5E:00:53:11` (vmbr0 / 10.10.5.5)  
- `enx00005e005312` → `00:00:5E:00:53:12` (vmbr1 / 10.10.10.5)  
- `wlp2s0` → `00:00:5E:00:53:13` (Wi-Fi, down)  

### Azure Defiant

- `enp2s0` → `00:00:5E:00:53:14` (vmbr1 / VLAN 10)  
- `enp0s31f6` → `00:00:5E:00:53:15` (vmbr0 / VLAN 5)  
- `wlp3s0` → `00:00:5E:00:53:16` (Wi-Fi, unused)  
- `enx00005e005317` → `00:00:5E:00:53:17` (USB NIC, down)  

---

## 8. Diagram Reference

See `network-topology.svg` for true-scale layout of VLANs, firewall zones, and device placement.
