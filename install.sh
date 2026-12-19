#!/usr/bin/env bash
# ==============================================================================
# BlueFalcon AmneziaWG Server — Unified Installer
# Version: v1.16
# Install Path: /opt/bluefalcon/amneziawg
# Global Shortcut: bf-awg
# ==============================================================================

set -uo pipefail

readonly AWG_REPO="https://github.com/bluefalcon2270/bluefalcon-amneziawg-server.git"
readonly AWG_VERSION_URL="https://raw.githubusercontent.com/bluefalcon2270/bluefalcon-amneziawg-server/main/VERSION"
readonly INSTALL_DIR="/opt/bluefalcon/amneziawg"
readonly BIN_CMD="/usr/local/bin/bf-awg"
readonly PANEL_SERVICE="bluefalcon-panel"
readonly FALLBACK_VERSION="v1.1"

readonly GREEN='\033[0;32m'
readonly RED='\033[0;31m'
readonly YELLOW='\033[1;33m'
readonly CYAN='\033[0;36m'
readonly BOLD='\033[1m'
readonly NC='\033[0m'

has_tty() { ( exec 3<>/dev/tty ) 2>/dev/null; }
restore_tty() {
    tput cnorm 2>/dev/null || true
    { stty sane </dev/tty; } 2>/dev/null || true
}
trap restore_tty EXIT
trap 'restore_tty; echo -e "\n${YELLOW}[!] Cancelled.${NC}"; exit 130' INT TERM

read_tty() {
    local prompt="$1" __var="$2" input=""
    if has_tty; then
        read -rp "${prompt}" input </dev/tty || return 1
    else
        read -rp "${prompt}" input || return 1
    fi
    printf -v "${__var}" '%s' "${input}"
}

is_valid_ipv4() {
    local ip="$1"
    [[ "${ip}" =~ ^([0-9]{1,3}\.){3}[0-9]{1,3}$ ]] || return 1
    local IFS='.'
    local -a octs=()
    read -ra octs <<< "${ip}"
    for o in "${octs[@]}"; do (( o >= 0 && o <= 255 )) || return 1; done
    return 0
}

pick_random_free_udp_preinstall() {
    python3 - <<'PY' 2>/dev/null || echo 44321
import secrets, shutil, sqlite3, subprocess
from pathlib import Path

used = set()
for db_rel, q in (
    ("wireguard/data/wireguard.db", "SELECT port FROM settings WHERE id=1 AND is_installed=1"),
    ("openvpn/data/openvpn.db", "SELECT port FROM settings WHERE id=1 AND is_installed=1 AND lower(protocol)='udp'"),
):
    p = Path("/opt/bluefalcon") / db_rel
    if p.is_file():
        try:
            c = sqlite3.connect(str(p), timeout=1.5)
            r = c.execute(q).fetchone()
            c.close()
            if r: used.add(int(r[0]))
        except Exception:
            pass

xui = Path("/etc/x-ui/x-ui.db")
if xui.is_file():
    try:
        c = sqlite3.connect(str(xui), timeout=1.5)
        for (port,) in c.execute("SELECT port FROM inbounds WHERE enable=1").fetchall():
            used.add(int(port))
        c.close()
    except Exception:
        pass

if shutil.which("ss"):
    try:
        out = subprocess.run(["ss", "-ulnH"], capture_output=True, text=True, timeout=2, check=False).stdout or ""
        for ln in out.splitlines():
            parts = ln.split()
            if len(parts) >= 4 and ":" in parts[3]:
                ps = parts[3].rsplit(":", 1)[-1]
                if ps.isdigit():
                    used.add(int(ps))
    except Exception:
        pass

for _ in range(120):
    cand = 10000 + secrets.randbelow(50001)
    if 51820 <= cand <= 51830 or cand in used:
        continue
    print(cand)
    break
else:
    print(44321)
PY
}

check_udp_port_conflict_preinstall() {
    local port="$1"
    python3 - "${port}" <<'PY'
import shutil, sqlite3, subprocess, sys
from pathlib import Path

port = int(sys.argv[1])
wg = Path("/opt/bluefalcon/wireguard/data/wireguard.db")
if wg.is_file():
    try:
        c = sqlite3.connect(str(wg), timeout=1.5)
        r = c.execute("SELECT port, is_installed FROM settings WHERE id=1").fetchone()
        c.close()
        if r and int(r[1]) == 1 and int(r[0]) == port:
            print(f"Port {port}/udp is already in use by BlueFalcon WireGuard Server.")
            sys.exit(1)
    except Exception:
        pass

ovpn = Path("/opt/bluefalcon/openvpn/data/openvpn.db")
if ovpn.is_file():
    try:
        c = sqlite3.connect(str(ovpn), timeout=1.5)
        r = c.execute("SELECT protocol, port, is_installed FROM settings WHERE id=1").fetchone()
        c.close()
        if r and int(r[2]) == 1 and str(r[0]).lower() == "udp" and int(r[1]) == port:
            print(f"Port {port}/udp is already in use by BlueFalcon OpenVPN Server.")
            sys.exit(1)
    except Exception:
        pass

xui = Path("/etc/x-ui/x-ui.db")
if xui.is_file():
    try:
        c = sqlite3.connect(str(xui), timeout=1.5)
        r = c.execute("SELECT remark FROM inbounds WHERE enable=1 AND port=?", (port,)).fetchone()
        c.close()
        if r:
            print(f"Port {port}/udp is already in use by 3X-UI inbound '{r[0]}'.")
            sys.exit(1)
    except Exception:
        pass

if shutil.which("ss"):
    try:
        out = subprocess.run(["ss", "-ulnH"], capture_output=True, text=True, timeout=2, check=False).stdout or ""
        for ln in out.splitlines():
            parts = ln.split()
            if len(parts) >= 4 and parts[3].endswith(f":{port}"):
                print(f"Port {port}/udp is already in use by another running service.")
                sys.exit(1)
    except Exception:
        pass
PY
}

fetch_latest_version() {
    local v=""
    if command -v curl >/dev/null 2>&1; then
        v="$(curl -fsSL --max-time 4 "${AWG_VERSION_URL}?t=$(date +%s)" 2>/dev/null | tr -d '[:space:]' || true)"
    fi
    [[ "${v}" =~ ^v[0-9]+\.[0-9]+ ]] && echo "${v}" || echo "${FALLBACK_VERSION}"
}

version_gt() {
    local a="${1#v}" b="${2#v}"
    [[ "${a}" == "${b}" ]] && return 1
    [[ "$(printf '%s\n%s\n' "${a}" "${b}" | sort -V | tail -n1)" == "${a}" ]]
}

check_root() {
    if [[ "${EUID}" -ne 0 ]]; then
        echo -e "${RED}[✖] Please run as root (sudo -i).${NC}"
        exit 1
    fi
}

check_os() {
    if [[ ! -f /etc/os-release ]]; then
        echo -e "${RED}[✖] Cannot detect OS.${NC}"
        exit 1
    fi
    # shellcheck source=/dev/null
    source /etc/os-release
    if [[ "${ID:-}" != "ubuntu" && "${ID:-}" != "debian" ]]; then
        echo -e "${RED}[✖] Unsupported OS: ${PRETTY_NAME:-unknown}. Supports Ubuntu & Debian.${NC}"
        exit 1
    fi
    echo -e "${GREEN}[✔]${NC} ${PRETTY_NAME}"
}

ensure_dependencies() {
    local missing=()
    for cmd in git curl python3; do
        command -v "${cmd}" >/dev/null 2>&1 || missing+=("${cmd}")
    done
    if [[ ${#missing[@]} -gt 0 ]]; then
        echo -e "${CYAN}[*]${NC} Installing prerequisites: ${missing[*]}..."
        export DEBIAN_FRONTEND=noninteractive
        apt-get update -y -qq
        apt-get install -y -qq "${missing[@]}"
    else
        echo -e "${GREEN}[✔]${NC} Core dependencies ready (git, curl, python3)."
    fi
}

prompt_awg_settings_upfront() {
    local def_port
    def_port="$(pick_random_free_udp_preinstall)"

    echo ""
    echo "=================================================="
    echo "          AmneziaWG Server Configuration"
    echo "=================================================="
    echo ""
    while true; do
        local p_in="" conflict=""
        read_tty "Enter AmneziaWG UDP Port [default: ${def_port} (random)]: " p_in || exit 130
        local cand="${p_in:-${def_port}}"
        if [[ "${cand}" =~ ^[0-9]+$ ]] && (( cand >= 1 && cand <= 65535 )); then
            if ! conflict="$(check_udp_port_conflict_preinstall "${cand}")"; then
                echo -e "${RED}[✖] ${conflict} Choose another port.${NC}"
                continue
            fi
            CHOSEN_PORT="${cand}"
            break
        fi
        echo -e "${RED}[✖] Invalid port. Must be between 1 and 65535.${NC}"
    done

    echo ""
    echo "  1. AWG 3.1 (Max Stealth — HeaderProtection + RandomTrailers, AmneziaVPN 5+ / AWG 3.x)"
    echo "  2. AWG 2.0 (Strong Stealth — S1-S4 + Ranged H1-H4, AmneziaWG 2.0+ / AmneziaVPN 5+)"
    echo "  3. AWG 1.5 (Universal — S1-S2 + Fixed H1-H4, all apps, Hiddify & routers)"
    echo ""
    while true; do
        local st_in=""
        read_tty "Select Stealth Mode [default: 1]: " st_in || exit 130
        case "${st_in:-1}" in
            1) CHOSEN_STEALTH="awg31"; break ;;
            2) CHOSEN_STEALTH="awg20"; break ;;
            3) CHOSEN_STEALTH="awg15"; break ;;
            *) echo -e "${RED}[✖] Invalid option. Choose 1, 2, or 3.${NC}" ;;
        esac
    done

    echo ""
    echo "  1. Off (Pure Random Noise — Recommended default)"
    echo "  2. QUIC Initial + SNI (Mimics HTTP/3 website traffic)"
    echo "  3. STUN / WebRTC (Mimics voice/video call)"
    echo ""
    while true; do
        local i1_in=""
        read_tty "Select Optional I1 Decoy Packet [default: 1]: " i1_in || exit 130
        case "${i1_in:-1}" in
            1) CHOSEN_I1_MODE="off"; CHOSEN_I1_SNI="www.microsoft.com"; break ;;
            2)
                CHOSEN_I1_MODE="quic"
                local sni_in=""
                read_tty "Enter QUIC Decoy SNI [default: www.microsoft.com]: " sni_in || exit 130
                CHOSEN_I1_SNI="${sni_in:-www.microsoft.com}"
                break
                ;;
            3) CHOSEN_I1_MODE="stun"; CHOSEN_I1_SNI="www.microsoft.com"; break ;;
            *) echo -e "${RED}[✖] Invalid option. Choose 1, 2, or 3.${NC}" ;;
        esac
    done

    echo ""
    echo "  1. Cloudflare (1.1.1.1 / 1.0.0.1)"
    echo "  2. Google     (8.8.8.8 / 8.8.4.4)"
    echo "  3. Quad9      (9.9.9.9 / 149.112.112.112)"
    echo "  4. AdGuard    (94.140.14.14 / 94.140.15.15)"
    echo "  5. OpenDNS    (208.67.222.222 / 208.67.220.220)"
    echo "  6. Custom DNS"
    echo ""
    while true; do
        local dns_in=""
        read_tty "Select DNS [default: 1]: " dns_in || exit 130
        case "${dns_in:-1}" in
            1) CHOSEN_DNS1="1.1.1.1"; CHOSEN_DNS2="1.0.0.1"; break ;;
            2) CHOSEN_DNS1="8.8.8.8"; CHOSEN_DNS2="8.8.4.4"; break ;;
            3) CHOSEN_DNS1="9.9.9.9"; CHOSEN_DNS2="149.112.112.112"; break ;;
            4) CHOSEN_DNS1="94.140.14.14"; CHOSEN_DNS2="94.140.15.15"; break ;;
            5) CHOSEN_DNS1="208.67.222.222"; CHOSEN_DNS2="208.67.220.220"; break ;;
            6)
                local c1="" c2=""
                while true; do
                    read_tty "Enter Primary DNS (required): " c1 || exit 130
                    if is_valid_ipv4 "${c1}"; then break; fi
                    echo -e "${RED}[✖] Invalid IPv4 address.${NC}"
                done
                while true; do
                    read_tty "Enter Secondary DNS [optional, Enter to skip]: " c2 || exit 130
                    if [[ -z "${c2}" ]]; then c2="None"; break; fi
                    if is_valid_ipv4 "${c2}"; then break; fi
                    echo -e "${RED}[✖] Invalid IPv4 address.${NC}"
                done
                CHOSEN_DNS1="${c1}"; CHOSEN_DNS2="${c2}"; break ;;
            *) echo -e "${RED}[✖] Invalid option. Choose 1-6.${NC}" ;;
        esac
    done
}

install_or_update_repo() {
    mkdir -p /opt/bluefalcon
    if [[ -d "${INSTALL_DIR}/.git" ]]; then
        echo -e "${CYAN}[*]${NC} Updating ${INSTALL_DIR}..."
        git -C "${INSTALL_DIR}" remote set-url origin "${AWG_REPO}" 2>/dev/null || true
        git -C "${INSTALL_DIR}" fetch --quiet origin main
        git -C "${INSTALL_DIR}" reset --hard --quiet origin/main
    else
        echo -e "${CYAN}[*]${NC} Installing to ${INSTALL_DIR}..."
        rm -rf "${INSTALL_DIR}"
        git clone --depth 1 "${AWG_REPO}" "${INSTALL_DIR}"
    fi

    chmod +x "${INSTALL_DIR}/install.sh" "${INSTALL_DIR}/cli.sh" "${INSTALL_DIR}/uninstall.sh" \
        "${INSTALL_DIR}/core/setup_server.sh" "${INSTALL_DIR}/core/peer_ops.sh" "${INSTALL_DIR}/core/awg_up.sh" 2>/dev/null || true
    ln -sf "${INSTALL_DIR}/cli.sh" "${BIN_CMD}"
    (cd "${INSTALL_DIR}" && python3 -c "from core.db import init_db; init_db()" >/dev/null 2>&1) || true

    # Upgrade existing awg0.conf in-place with FwMark = 51820 for WARP coexistence
    if [[ -f /etc/amnezia/amneziawg/awg0.conf ]] && ! grep -qiE '^\s*FwMark\s*=' /etc/amnezia/amneziawg/awg0.conf; then
        sed -i '/^\[Interface\]/a FwMark = 51820' /etc/amnezia/amneziawg/awg0.conf 2>/dev/null || true
        (awg set awg0 fwmark 51820 2>/dev/null || /usr/local/bin/awg set awg0 fwmark 51820 2>/dev/null || true)
    fi
}

create_bulk_initial_users() {
    local prefix="${BF_BULK_PREFIX:-User}"
    local days="${BF_BULK_DAYS:-30}"
    local count="${BF_BULK_COUNT:-5}"
    local gb="${BF_BULK_DATA_GB:-0}"

    echo -e "${CYAN}[*]${NC} Creating ${count} initial AmneziaWG user(s) (${prefix}1..${prefix}${count}, ${days}d, ${gb} GB)..."
    local i uname u_v4 u_v6 peer_out pubkey created=0
    for (( i = 1; i <= count; i++ )); do
        uname="${prefix}${i}"
        peer_out="$(cd "${INSTALL_DIR}" && python3 - "${uname}" "${days}" "${gb}" <<'PY'
import sys
from core.db import add_peer
try:
    p = add_peer(sys.argv[1], exp_days=int(sys.argv[2]), data_limit_gb=float(sys.argv[3]))
    print(f"{p['system_name']}|{p['ip_v4']}|{p['ip_v6']}")
except Exception:
    sys.exit(1)
PY
)" || { echo -e "  ${YELLOW}[!]${NC} Skipped '${uname}' (already exists or invalid)."; continue; }
        IFS='|' read -r uname u_v4 u_v6 <<< "${peer_out}"
        pubkey="$(bash "${INSTALL_DIR}/core/peer_ops.sh" add_peer "${uname}" "${u_v4}" "${u_v6}" 2>/dev/null | sed -n 's/^PUBKEY=//p' | head -n1)"
        if [[ -n "${pubkey}" ]]; then
            (cd "${INSTALL_DIR}" && python3 -c "import sys; from core.db import set_peer_pub_key; set_peer_pub_key(sys.argv[1], sys.argv[2])" "${uname}" "${pubkey}")
            echo -e "  ${GREEN}[✔]${NC} Created user ${uname} (${u_v4})"
            ((created++))
        else
            (cd "${INSTALL_DIR}" && python3 -c "from core.db import delete_peer; delete_peer('${uname}')") >/dev/null 2>&1 || true
            echo -e "  ${RED}[✖]${NC} Failed to create user '${uname}'."
        fi
    done
    echo -e "${GREEN}[✔]${NC} Bulk setup complete: ${created}/${count} user(s) created."
}

reload_panel_if_active() {
    [[ "${BF_FROM_PANEL:-0}" == "1" ]] && return 0
    if command -v systemctl >/dev/null 2>&1 && systemctl is-active --quiet "${PANEL_SERVICE}"; then
        echo -e "${CYAN}[*]${NC} Reloading BlueFalcon Web Panel to mount AmneziaWG tab..."
        systemctl restart "${PANEL_SERVICE}" || true
    fi
}

main() {
    check_root
    local latest_ver
    latest_ver="$(fetch_latest_version)"

    local already_installed=0 current_ver=""
    if [[ -d "${INSTALL_DIR}/.git" && -x "${BIN_CMD}" ]]; then
        already_installed=1
        current_ver="$(tr -d '[:space:]' < "${INSTALL_DIR}/VERSION" 2>/dev/null || echo "${FALLBACK_VERSION}")"
    fi

    local CHOSEN_PORT="" CHOSEN_DNS1="" CHOSEN_DNS2="" CHOSEN_STEALTH="awg31" CHOSEN_I1_MODE="off" CHOSEN_I1_SNI="www.microsoft.com"

    if [[ "${BF_NONINTERACTIVE:-0}" != "1" ]]; then
        if [[ "${already_installed}" -eq 1 ]]; then
            if version_gt "${latest_ver}" "${current_ver}"; then
                echo ""
                echo "=================================================="
                echo "     🦅 BlueFalcon AmneziaWG Server (${current_ver})"
                echo "=================================================="
                echo ""
                echo "  Status          : Already installed"
                echo "  Current Version : ${current_ver}"
                echo "  Latest Version  : ${latest_ver}"
                echo ""
                local ans=""
                read_tty "Update BlueFalcon AmneziaWG Server to ${latest_ver}? [Y/n]: " ans || exit 130
                if [[ "${ans,,}" == "n" || "${ans,,}" == "no" ]]; then
                    exec "${BIN_CMD}"
                fi
            else
                exec "${BIN_CMD}"
            fi
        else
            echo ""
            echo "=================================================="
            echo "     🦅 BlueFalcon AmneziaWG Server (${latest_ver})"
            echo "=================================================="
            echo ""
            echo "  Stealth AmneziaWG VPN (AWG 3.1/2.0/1.5) + QR"
            echo "  Command : bf-awg"
            echo "  Path    : /opt/bluefalcon/amneziawg"
            echo ""
            local ans=""
            read_tty "Install BlueFalcon AmneziaWG Server (${latest_ver})? [Y/n]: " ans || exit 130
            if [[ "${ans,,}" == "n" || "${ans,,}" == "no" ]]; then
                echo -e "${YELLOW}[!] Cancelled.${NC}"
                exit 0
            fi
            prompt_awg_settings_upfront
        fi
    fi

    echo ""
    check_os
    ensure_dependencies
    install_or_update_repo
    if [[ "${already_installed}" -eq 1 ]] && command -v crontab >/dev/null 2>&1; then
        (crontab -l 2>/dev/null | grep -v "bluefalcon/amneziawg" || true; \
         echo "* * * * * cd ${INSTALL_DIR} && python3 -m core.expiry >/dev/null 2>&1") | crontab - || true
    fi

    if [[ "${BF_NONINTERACTIVE:-0}" == "1" ]]; then
        if [[ "${BF_SKIP_ENGINE_SETUP:-0}" != "1" ]]; then
            local p="${BF_AWG_PORT:-random}"
            local d1="${BF_AWG_DNS:-1.1.1.1}"
            local d2="${BF_AWG_DNS2:-1.0.0.1}"
            local sm="${BF_AWG_STEALTH:-awg31}"
            local i1m="${BF_AWG_I1_MODE:-off}"
            local i1s="${BF_AWG_I1_SNI:-www.microsoft.com}"
            bash "${INSTALL_DIR}/core/setup_server.sh" "${p}" "${d1}" "${d2}" "${sm}" "${i1m}" "${i1s}" 0 || exit 1
            if [[ "${BF_BULK_USERS:-0}" == "1" ]]; then
                create_bulk_initial_users
            fi
        fi
    elif [[ "${already_installed}" -eq 0 ]]; then
        bash "${INSTALL_DIR}/core/setup_server.sh" "${CHOSEN_PORT}" "${CHOSEN_DNS1}" "${CHOSEN_DNS2}" "${CHOSEN_STEALTH}" "${CHOSEN_I1_MODE}" "${CHOSEN_I1_SNI}" 0 || exit 1
    fi

    reload_panel_if_active

    local installed_ver
    installed_ver="$(tr -d '[:space:]' < "${INSTALL_DIR}/VERSION" 2>/dev/null || echo "${latest_ver}")"
    echo -e "${GREEN}[✔] BlueFalcon AmneziaWG Server (${installed_ver}) ready. Command: bf-awg${NC}"

    if [[ "${BF_NONINTERACTIVE:-0}" != "1" ]]; then
        exec "${BIN_CMD}"
    fi
}

main "$@"
