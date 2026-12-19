# Changelog

All notable changes to **BlueFalcon AmneziaWG Server** are documented here.

## [v1.18] - 2026-12-19
### Changed
- **Unified Server Suite Compatibility:** Updated Web Panel DB lookups (`core/service.py`) and test imports to use the unified **BlueFalcon Server Suite v10.0** (`/opt/bluefalcon/suite`, with `/opt/bluefalcon/panel` fallback).

## [v1.17] - 2026-12-19
### Changed
- **Shared VPN UI Macros (`panel_plugin/templates/amneziawg.html`):** Migrated the bulk actions dropdown, user search/filter bar, 9-column table header, and bulk value prompt modal to Panel Core's shared `partials/vpn_macros.html` and semantic `.bf-btn-*` classes.

## [v1.16] - 2026-12-19
### Added
- **User Search & Quick Filters (`panel_plugin/templates/amneziawg.html`):** Added a compact search box (username or IP) and `All` / `Online` / `Paused` filter pills above the AmneziaWG users table (works on desktop and mobile cards and stays synced with live status polling).
- **Read-Only User Status Page (`panel_plugin/routes.py`, `amneziawg.html`):** Added a public read-only `/amneziawg/status/<token>` page showing remaining data, traffic bar, days left, scannable App QR, and 1-click `.conf` download (24h token TTL) with a **Status Link** copy button inside Config Manager.

## [v1.15] - 2026-12-19
### Fixed
- **Truncated `PUBKEY=` Bug Breaking Live Traffic & Status (`install.sh`, `cli.sh`, `core/db.py`, `core/service.py`, `core/expiry.py`):** Replaced `awk -F=` (which stripped the trailing `=` from 44-char base64 WireGuard/AmneziaWG public keys on bulk-installed and CLI-created users, causing `Status` to stay `Offline` and `Traffic` to stay `0 B`) with `sed -n 's/^PUBKEY=//p'`, added automatic DB self-healing for already-created peers in `init_db()`, and added regression test `test_truncated_pub_key_auto_heal_and_traffic_match`.

## [v1.14] - 2026-12-18
### Added
- **DNS Preset Dropdown (`panel_plugin/templates/amneziawg.html`):** Added the standard DNS preset selector (`Cloudflare`, `Google`, `Quad9`, `OpenDNS`, `AdGuard`, plus `Custom DNS` revealing manual Primary/Secondary inputs) to both the initial Setup form and Settings modal, matching OpenVPN and WireGuard while preserving no-restart I1-only updates.

## [v1.13] - 2026-12-17
### Changed
- **Local Workspace Layout:** Updated `.agents/AGENTS.md` and `tests/test_amneziawg_plugin.py` sibling `Panel` path to match `d:\Dev\Github\BlueFalcon\10- Server Suite\`.

## [v1.12] - 2026-12-17
### Added
- **Editable Stealth Parameters (`core/stealth.py`, `panel_plugin/routes.py`, `amneziawg.html`):** Added `validate_stealth_params` / `randomize_stealth_field`, `POST /amneziawg/api/stealth/random`, and `POST /amneziawg/api/stealth`, plus a dedicated **Stealth Parameters** card inside the Settings modal with editable inputs (`Jc`, `Jmin`, `Jmax`, `S1–S4`, `H1–H4`, `HeaderProtectionKey`, `RandomTrailers`, `DisableCookies`), per-field info tips, inside-box randomize buttons, `Regen All Stealth`, and its own `Save & Apply`.
- **Multi-Select & Bulk Actions:** Added row checkboxes, select-all toggle, `Actions` glass dropdown menu, and `POST /amneziawg/api/peers/batch` supporting Enable, Disable, Add Traffic (+GB), Set Traffic Limit, Set Expiry (Days), Reset Traffic, and Delete Selected.
- **Unified Config Manager & Edit User Modals:** Added App QR / Download QR tabs (via temporary `/api/qr-dl-info` + `/qr-dl/<token>`), Copy Link, and Download `.conf` in one Config Manager modal, plus limits/reset/delete in one Edit User modal.
- **Total/Remaining Duration (`core/db.py`):** Added `total_days` column and automatic migration so the `Time` column displays `remaining/total` (e.g. `29/30d`).
### Changed
- **Unified Settings Form:** Merged **Client-Side I1 Decoy** into the main Settings form with a single `Save & Apply` button (still calls `/api/i1` with no server restart when only I1 changed).
- **9-Column Users Table & Right-Aligned Info Icon:** Adopted balanced 9-column layout (`Check`, `Config`, `Edit`, `User`, `Enabled`, `Status`, `Traffic`, `Time`, `Speed`) with zero clipping and moved the desktop hero info icon to the right of metadata chips.
- **Ecosystem Rename:** Renamed repository, folder, and display name to **BlueFalcon AmneziaWG Server** (`bluefalcon-amneziawg-server`).
### Fixed
- **Zero-Padding Preservation (`core/stealth.py`):** Fixed `render_interface_stealth_lines` so explicit `0` values for `S3`/`S4` in AWG 2.0 or `Jc` are not replaced with defaults.
## [v1.11] - 2026-12-17
### Changed
- **Zero-Shift Fixed Users Table & Sanaei-Style Traffic Capsule (`panel_plugin/templates/amneziawg.html`):** Switched the Users table to `.bf-users-table` (`table-layout: fixed` with locked `<colgroup>` widths), uniform-width `.bf-online-pill` and `.bf-speed-pill` badges (eliminating column jitter during live 3s polling), and the sleek single-row `.bf-traffic-pill` (`used` | smooth 8 px green/amber/red progress bar | `limit`).

## [v1.10] - 2026-12-17
### Added
- **Per-User Data Limits & 1-Minute Enforcer (`core/db.py`, `core/expiry.py`, `core/service.py`, `core/setup_server.sh`, `install.sh`, `panel_plugin/routes.py`):** Added `data_limit_bytes`, live byte checkpoints (`live_rx`/`live_tx`), and `pause_reason` columns with automatic SQLite migration, `BF_BULK_DATA_GB` initial bulk support, `POST /amneziawg/api/peers/<name>/limits` & `/reset-traffic` endpoints, and a 1-minute cron enforcer that pauses users on expiry or quota exhaustion (3X-UI style) with `Quota Reached` / `Expired` badges.

### Changed
- **Single-Line `Users` Header, `Bulk Create` Toggle & Consistent Terminology (`panel_plugin/templates/amneziawg.html`):** Fixed mobile header wrapping via `.bf-card-row-head` (`Users (N)` + `+ Add User` always on one line), replaced the 2-tab Single/Bulk switch with a clean **Bulk Create** toggle inside the Add User popup (plus `Data Limit (GB)` field), added traffic quota progress bars + **Edit Limits** / **Reset Traffic** row actions, and standardized `Client` / `peer` labels to `User` / `Users`.

## [v1.9] - 2026-12-17
### Added
- **Bulk User Creation API (`panel_plugin/routes.py`):** Added `POST /amneziawg/api/peers/bulk` to batch-create 1–100 AmneziaWG users anytime after installation.

### Changed
- **Unified Top Hero Card, Stealth Details Popover, Settings Modal & `+ Add Users` Popup (`panel_plugin/templates/amneziawg.html`):** Moved secondary stealth readouts (`Junk Packets`, `Padding S1–S4`, `Anti-AI Shield`, `Interface`) into a hover/tap `ⓘ` Details popover, combined service status and Start/Stop into one pulsing pill beside a `⚙` Settings popup (config + I1 Decoy + Danger Zone `Remove AmneziaWG`), and replaced the permanent inline Add User box with a `+ Add Users` popup supporting Single and Bulk creation.

## [v1.8] - 2026-12-17
### Fixed
- **WARP Coexistence (`core/setup_server.sh`, `install.sh`):** Added `FwMark = 51820` to `/etc/amnezia/amneziawg/awg0.conf` (and auto-patched existing installs + live `awg0` sockets on update) so AmneziaWG handshakes reply cleanly via native `eth0` while client internet traffic routes through Cloudflare WARP.
- **Strict Client-Safe `.conf` Filenames (`core/service.py`, `panel_plugin/routes.py`, `core/share_server.py`):** Added `build_safe_conf_filename()` generating strictly lowercase `[a-z0-9_-]` filenames with stems `<= 15` characters (e.g., `riga2-awg-user1.conf`, zero spaces or parentheses) so official AmneziaWG & AmneziaVPN clients import downloads immediately without renaming.

## [v1.7] - 2026-12-17
### Changed
- **Mobile-Polished Top Card & Action Buttons (`panel_plugin/templates/amneziawg.html`):** Anchored `ⓘ` cleanly in the mobile card header above the 2-column `.bf-meta-strip` stat grid, wired `Stop`/`Start`, `AmneziaWG Settings`, and `Remove AmneziaWG` into the global `.bf-action-bar` previewer, and made `+ Create User` and `Apply I1` full-width centered on mobile.

## [v1.6] - 2026-12-17
### Changed
- **Short Header Title (`panel_plugin/templates/amneziawg.html`):** Shortened panel header title from `AmneziaWG Stealth VPN` to `AmneziaWG` for consistency across the suite.

## [v1.5] - 2026-12-17
### Changed
- **Unified Top Summary Chips & Full-Width Layout (`panel_plugin/templates/amneziawg.html`):** Switched top status/mode/port/I1 readouts to unified `.bf-meta-chip` pills inside a full-width glass header card with an `ⓘ` info popover and matching `Stop`/`Start`, `AmneziaWG Settings`, and `Remove AmneziaWG` buttons.

## [v1.4] - 2026-12-17
### Changed
- **Integrated Inside-Box Port Randomizer (`panel_plugin/templates/amneziawg.html`):** Moved the random-port refresh SVG icon inside the right edge of both deploy and settings UDP port inputs (`.bf-port-wrap` / `.bf-port-roll`) with smooth spin feedback.

## [v1.3] - 2026-12-17
### Changed
- **3X-UI–Style Client Management Table (`panel_plugin/templates/amneziawg.html`):** Upgraded the Users table to match 3X-UI (`Actions` aligned icon buttons on left fixing the `.conf` misalignment, instant `Enabled` toggle, `Online` pill, `Client` + Tunnel IP, `Traffic`, live `Speed` pill, and `Duration` badge `∞`/`30d`), added `ⓘ` info popover, and routed alerts through global floating toasts.

## [v1.2] - 2026-12-16
### Changed
- **Mobile-Responsive Users Table & Card Header (`panel_plugin/templates/amneziawg.html`):** Stacked the `AmneziaWG Users (N)` heading and `Scan QR in AmneziaVPN / AmneziaWG app or download .conf` helper cleanly on mobile screens, kept online dots aligned inline with usernames (`inline-flex items-center gap-2`), and prevented awkward multi-line wrapping on headers, tunnel IPs, and traffic counters.

## [v1.1] - 2026-12-16
### Fixed
- **Fixed `amneziawg-tools` (`awg`) Build Target & Service Startup (`core/setup_server.sh`, `install.sh`):** Corrected `make` target from `awg` to `wg` (matching `amneziawg-tools/src/Makefile`, installed as `/usr/local/bin/awg`), generated `version.go` before building `amneziawg-go`, added strict build error checks, and switched key existence check to non-empty (`-s`) so any partial `v1.0` install auto-repairs cleanly and creates initial bulk users properly.

### Added
- Added a `↻` random UDP port re-roll button next to the pre-filled random port input in the AmneziaWG Web Panel tab (`panel_plugin/templates/amneziawg.html`).

## [v1.0] - 2026-12-16
### Added
- Initial standalone release of **BlueFalcon AmneziaWG Server** (`/opt/bluefalcon/amneziawg`, global CLI `bf-awg`, systemd service `bluefalcon-amneziawg`, isolated interface `awg0`, dual-stack subnet `10.99.0.0/24` + `fd99:bf:99::/64`).
- Automated userspace `amneziawg-go v3.1` + `amneziawg-tools` (`awg`) installer with isolated Go 1.25 build toolchain (zero DKMS/kernel-header failures on Debian 12/13 & Ubuntu 22.04/24.04).
- All 3 official stealth modes selectable in CLI & Web Panel: **`AWG 3.1 (Max Stealth)`** (default), **`AWG 2.0 (Strong Stealth)`**, and **`AWG 1.5 (Universal)`**, with automatic collision-free parameter generation and 1-click regeneration.
- Optional client-side **`I1` CPS Decoy** (`Off` default, genuine RFC 9001 **QUIC Initial + Custom SNI** generator, and **STUN / WebRTC**) updatable without restarting the server.
- Random free UDP port picker (`10000–60000`) with cross-tool UDP conflict checks against WireGuard, OpenVPN, 3X-UI, and live sockets.
- Full User Manager, Pause/Resume, hourly expiry cron, CLI one-time HTTP download link + terminal QR codes, and drop-in **BlueFalcon Web Panel** plugin (`/amneziawg`) with live traffic stats and large scannable QR modal.
