# 🦅 BlueFalcon AmneziaWG Server

![Version](https://img.shields.io/badge/Version-v1.18-007AFF?style=flat-square)
![Platform](https://img.shields.io/badge/Platform-Ubuntu%20%7C%20Debian-orange?style=flat-square)
![Engine](https://img.shields.io/badge/Engine-AmneziaWG%20v3.1-34A853?style=flat-square)
[![Part of BlueFalcon Server Suite](https://img.shields.io/badge/Part%20of-BlueFalcon%20Server%20Suite-1A2B4C?style=flat-square)](https://github.com/bluefalcon2270/bluefalcon-server-suite)
![License](https://img.shields.io/badge/License-MIT-green?style=flat-square)

Standalone dual-stack **AmneziaWG** anti-DPI stealth VPN server, CLI manager (`bf-awg`), and drop-in Web Panel plugin for **BlueFalcon Server Suite** — powered by official userspace `amneziawg-go v3.1` + `amneziawg-tools` (`awg`), working on 100% of Ubuntu/Debian VPS kernels with zero DKMS breakage.

---

## ⚡ Quick Install

```bash
bash <(curl -fsSL https://raw.githubusercontent.com/bluefalcon2270/bluefalcon-amneziawg-server/main/install.sh)
```

After installation, open the interactive CLI anytime with:

```bash
bf-awg
```

Or install directly from **BlueFalcon Web Panel** (`+ Add Module` → **AmneziaWG Server**) or **BlueFalcon Server Suite Hub** (`bf`).

---

## ✨ Features

- **All 3 Official Stealth Modes Selectable:**
  - **`AWG 3.1 (Max Stealth)`** *(default)* — `HeaderProtectionKey` (ChaCha20 encrypted headers), `RandomTrailers`, `DisableCookies`, `S1–S4`, ranged `H1–H4`, and randomized keepalive (`22-30s`).
  - **`AWG 2.0 (Strong Stealth)`** — full-packet `S1–S4` padding + ranged `H1–H4`.
  - **`AWG 1.5 (Universal)`** — `Jc/Jmin/Jmax`, `S1–S2`, fixed `H1–H4` for universal compatibility with older apps, Hiddify, Shadowrocket, and routers.
- **Optional Client-Side `I1` Decoy Packet (`Off` default):** Switchable anytime without restarting the server between **Off (Pure Random Noise)**, **QUIC Initial + Custom SNI** (genuine RFC 9001 QUIC v1 Initial generator), and **STUN / WebRTC**.
- **Random Free UDP Port (`10000–60000`):** Automatically avoids WireGuard (`51820–51830`), OpenVPN, 3X-UI, and live UDP sockets (custom ports supported anytime).
- **Zero Conflict with WireGuard & WARP:** Isolated interface (`awg0`), isolated dual-stack subnet (`10.99.0.0/24` + `fd99:bf:99::/64`), WARP-safe NAT, and isolated SQLite DB (`/opt/bluefalcon/amneziawg/data/amneziawg.db`).
- **Full User Lifecycle:** Auto-named `User1..UserN`, bulk initial users, live RX/TX traffic & handshake status, Pause/Resume, automatic hourly expiry cron, large scannable QR codes, `.conf` download, and CLI one-time HTTP share links + terminal QR codes.
