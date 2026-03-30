# Setting Up a 10GbE Direct Link Between Two Machines

A point-to-point Ethernet cable between two machines gives you a dedicated, low-latency network for inference traffic — no switch, no contention, sub-millisecond RTT.

## Hardware

You need:
- **10GbE NIC** on each machine (or built-in, like DGX Spark's Realtek 10GbE)
- **DAC cable** (Direct Attach Copper) or **10GbE SFP+ transceivers + fiber** — DAC is cheaper (~$30) for runs under 5 meters
- Both machines should also have **separate network interfaces** for internet/LAN (WiFi or another Ethernet port)

## Configuration

Assign static IPs on a private subnet that doesn't conflict with your LAN.

### Machine A (macOS — Apple Silicon)

1. System Settings → Network → select the 10GbE interface (usually `en0` if it's the only Ethernet port)
2. Configure IPv4: **Manual**
   - IP: `192.168.100.1`
   - Subnet: `255.255.255.0`
   - Router: leave blank
   - DNS: leave blank
3. Apply

### Machine B (Linux — NVIDIA DGX / Ubuntu)

Using NetworkManager:
```bash
# Find the 10GbE interface name
ip link show  # look for the 10G NIC (e.g., enP7s7)

# Create a static connection
sudo nmcli connection add \
  con-name "direct-link" \
  ifname <interface_name> \
  type ethernet \
  ip4 192.168.100.2/24

sudo nmcli connection up direct-link
```

Or manually (temporary):
```bash
sudo ip addr add 192.168.100.2/24 dev <interface_name>
sudo ip link set <interface_name> up
```

### Verify

```bash
# From Machine A
ping 192.168.100.2

# Measure throughput
# Machine B: iperf3 -s
# Machine A: iperf3 -c 192.168.100.2
# Expected: ~9.4 Gbps
```

## Why Direct Link Instead of Through a Switch

| | Direct link | Through switch |
|---|---|---|
| Latency | ~0.1ms | ~0.3-0.5ms |
| Throughput | Full wire speed | Shared with other traffic |
| Cost | $30 (one cable) | $200+ (10GbE switch) |
| Complexity | Two static IPs | DHCP/VLAN config |

For two-machine inference, a direct link is simpler and faster.

## Keeping Internet Access

Both machines keep their WiFi (or second Ethernet) for LAN/internet. The direct link is a **separate, private network** used only for inference traffic.

macOS and Linux will route `192.168.100.x` traffic through the direct link and everything else through the default gateway (WiFi/LAN).
