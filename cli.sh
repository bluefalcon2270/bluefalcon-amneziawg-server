#!/usr/bin/env bash
# ==============================================================================
# BlueFalcon AmneziaWG Server — Standalone CLI (bf-awg)
# Version: v1.17
# Install Path: /opt/bluefalcon/amneziawg
# Global Shortcut: bf-awg
# ==============================================================================

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "$(readlink -f "$0")")" && pwd)"
readonly SCRIPT_DIR
readonly INSTALL_DIR="/opt/bluefalcon/amneziawg"
readonly AWG_VERSION_URL="https://raw.githubusercontent.com/bluefalcon2270/bluefalcon-amneziawg-server/main/VERSION"
readonly SERVICE_NAME="bluefalcon-amneziawg"

if [[ -f "${SCRIPT_DIR}/VERSION" ]]; then
    AWG_VERSION="$(tr -d '[:space:]' < "${SCRIPT_DIR}/VERSION")"
else
    AWG_VERSION="v1.1"
fi
readonly AWG_VERSION

readonly GREEN='\033[0;32m'
readonly RED='\033[0;31m'
readonly YELLOW='\033[1;33m'
readonly BOLD_BLUE='\033[1;34m'
readonly CYAN='\033[0;36m'
readonly DIM='\033[2m'
readonly BOLD='\033[1m'
readonly NC='\033[0m'

# --- TTY Safety & Context-Aware Ctrl+C Handling (Rule 11) ---
IN_ACTION=0
ACTION_CANCELLED=0

has_tty() { ( exec 3<>/dev/tty ) 2>/dev/null; }
restore_tty() {
    tput cnorm 2>/dev/null || true
    { stty sane </dev/tty; } 2>/dev/null || true
}
handle_sigint() {
    restore_tty
    if [[ "${IN_ACTION}" -eq 1 ]]; then
        ACTION_CANCELLED=1
        echo ""
    else
        echo -e "\n${YELLOW}[!] Cancelled.${NC}\n"
        exit 130
    fi
}
trap restore_tty EXIT
trap handle_sigint INT
trap 'restore_tty; exit 143' TERM

require_root() {
    if [[ "${EUID}" -ne 0 ]]; then
        echo -e "${RED}[✖] Error: bf-awg requires root privileges. Run with sudo or as root.${NC}"
        exit 1
    fi
}

read_tty() {
    local prompt="$1" __var="$2" input="" rc=0
    ACTION_CANCELLED=0
    if has_tty; then
        read -rp "${prompt}" input </dev/tty || rc=$?
    else
        read -rp "${prompt}" input || rc=$?
    fi
    if [[ "${ACTION_CANCELLED}" -eq 1 || "${rc}" -ge 128 ]]; then
        ACTION_CANCELLED=1
        return 130
    fi
    printf -v "${__var}" '%s' "${input}"
    return 0
}

pause_prompt() {
    restore_tty
    echo ""
    if has_tty; then
        read -n 1 -s -r -p "Press any key to continue..." </dev/tty || true
    else
        read -n 1 -s -r -p "Press any key to continue..." || true
    fi
    echo ""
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

db_get() {
    (cd "${SCRIPT_DIR}" && python3 -m core.db get "$1" 2>/dev/null) || echo ""
}

is_engine_installed() {
    [[ "$(db_get is_installed)" == "1" ]] && [[ -f /etc/amnezia/amneziawg/awg0.conf ]]
}

is_awg_up() {
    systemctl is-active --quiet "${SERVICE_NAME}" 2>/dev/null && ip link show awg0 >/dev/null 2>&1
}

format_mode_label() {
    case "${1:-awg31}" in
        awg31) echo "AWG 3.1 (Max Stealth)" ;;
        awg20) echo "AWG 2.0 (Strong Stealth)" ;;
        awg15) echo "AWG 1.5 (Universal)" ;;
        *)     echo "AWG 3.1 (Max Stealth)" ;;
    esac
}

format_i1_label() {
    local mode="${1:-off}" sni="${2:-www.microsoft.com}"
    case "${mode}" in
        quic) echo "QUIC + SNI (${sni})" ;;
        stun) echo "STUN / WebRTC" ;;
        *)    echo "Off (Pure Noise)" ;;
    esac
}

action_toggle_service() {
    clear
    echo "=================================================="
    echo "              Start / Stop AmneziaWG"
    echo "=================================================="
    echo ""
    if ! is_engine_installed; then
        echo -e "  ${YELLOW}[!] AmneziaWG server is not configured yet. Open Settings (Option 4) first.${NC}"
        pause_prompt
        return
    fi
    if is_awg_up; then
        echo -e "  ${CYAN}[*] Stopping AmneziaWG (awg0)...${NC}"
        systemctl stop "${SERVICE_NAME}" 2>/dev/null || true
        echo -e "  ${YELLOW}[✔] AmneziaWG stopped.${NC}"
    else
        echo -e "  ${CYAN}[*] Starting AmneziaWG (awg0)...${NC}"
        systemctl start "${SERVICE_NAME}" 2>/dev/null || true
        sleep 1
        if is_awg_up; then
            echo -e "  ${GREEN}[✔] AmneziaWG is now running.${NC}"
        else
            echo -e "  ${RED}[✖] Failed to start AmneziaWG. Check: journalctl -u ${SERVICE_NAME} -n 20${NC}"
        fi
    fi
    pause_prompt
}

action_add_user() {
    if ! is_engine_installed; then
        echo -e "\n  ${YELLOW}[!] AmneziaWG is not configured yet.${NC}"
        pause_prompt
        return
    fi
    IN_ACTION=1
    clear
    echo "=================================================="
    echo "               Add AmneziaWG User"
    echo "=================================================="
    echo ""
    echo -e "  ${DIM}(Press Ctrl+C anytime to cancel and return)${NC}"
    echo ""

    local def_user name=""
    def_user="$(cd "${SCRIPT_DIR}" && python3 -m core.db next-user 2>/dev/null || echo User1)"

    while true; do
        if ! read_tty "Enter Username [default: ${def_user}]: " name; then
            IN_ACTION=0
            return
        fi
        name="${name:-${def_user}}"
        if [[ "${name}" =~ ^[A-Za-z0-9][A-Za-z0-9_-]{0,31}$ ]]; then
            local exists
            exists="$(cd "${SCRIPT_DIR}" && python3 -c "from core.db import get_peer; print('1' if get_peer('${name}') else '0')" 2>/dev/null || echo 0)"
            if [[ "${exists}" == "1" ]]; then
                echo -e "${RED}[✖] User '${name}' already exists. Choose another username.${NC}"
                continue
            fi
            break
        fi
        echo -e "${RED}[✖] Invalid username. Use only letters, numbers, '-' or '_' (no spaces).${NC}"
    done

    local days_in="" exp_days=0
    while true; do
        if ! read_tty "Enter Expiry Days [default: 0 (Unlimited)]: " days_in; then
            IN_ACTION=0
            return
        fi
        days_in="${days_in:-0}"
        if [[ "${days_in}" =~ ^[0-9]+$ ]] && (( days_in <= 3650 )); then
            exp_days="${days_in}"
            break
        fi
        echo -e "${RED}[✖] Invalid expiry days. Enter a number from 0 to 3650.${NC}"
    done
    IN_ACTION=0

    echo ""
    echo -e "  ${CYAN}[*] Creating AmneziaWG user '${name}'...${NC}"
    local peer_out u_v4 u_v6 pubkey
    peer_out="$(cd "${SCRIPT_DIR}" && python3 - "${name}" "${exp_days}" <<'PY'
import sys
from core.db import add_peer
p = add_peer(sys.argv[1], exp_days=int(sys.argv[2]))
print(f"{p['system_name']}|{p['ip_v4']}|{p['ip_v6']}")
PY
)" || { echo -e "  ${RED}[✖] Failed to add user to database.${NC}"; pause_prompt; return; }

    IFS='|' read -r name u_v4 u_v6 <<< "${peer_out}"
    pubkey="$(bash "${SCRIPT_DIR}/core/peer_ops.sh" add_peer "${name}" "${u_v4}" "${u_v6}" 2>/dev/null | sed -n 's/^PUBKEY=//p' | head -n1)"
    if [[ -n "${pubkey}" ]]; then
        (cd "${SCRIPT_DIR}" && python3 -c "import sys; from core.db import set_peer_pub_key; set_peer_pub_key(sys.argv[1], sys.argv[2])" "${name}" "${pubkey}")
        echo -e "  ${GREEN}[✔] User '${name}' created (${u_v4}).${NC}"
        echo -e "  Config saved to: ${SCRIPT_DIR}/configs/${name}.conf"
    else
        (cd "${SCRIPT_DIR}" && python3 -c "from core.db import delete_peer; delete_peer('${name}')") >/dev/null 2>&1 || true
        echo -e "  ${RED}[✖] Failed to generate AmneziaWG peer keys.${NC}"
    fi
    pause_prompt
}

action_download_configs() {
    clear
    echo "=================================================="
    echo "           Download AmneziaWG Configs"
    echo "=================================================="
    echo ""
    local -a users=()
    while IFS= read -r u; do
        [[ -n "${u}" ]] && users+=("${u}")
    done < <(cd "${SCRIPT_DIR}" && python3 -c "from core.db import list_peers; [print(p['system_name']) for p in list_peers()]" 2>/dev/null || true)

    if [[ ${#users[@]} -eq 0 ]]; then
        echo -e "  ${YELLOW}No users created yet. Add a user first in User Manager.${NC}"
        pause_prompt
        return
    fi

    local i
    for (( i = 0; i < ${#users[@]}; i++ )); do
        printf "  %d. %s\n" "$((i + 1))" "${users[$i]}"
    done
    echo ""
    echo "  a. All Users"
    echo "  0. Back"
    echo ""

    IN_ACTION=1
    local pick=""
    if ! read_tty "Select user(s) (e.g. 1, 1,2, or a for all) [0 to back]: " pick; then
        IN_ACTION=0
        return
    fi
    IN_ACTION=0

    [[ -z "${pick}" || "${pick}" == "0" ]] && return
    if [[ "${pick,,}" == "a" || "${pick,,}" == "all" ]]; then
        (cd "${SCRIPT_DIR}" && python3 -m core.share_server "${SCRIPT_DIR}/configs" all)
        return
    fi

    local -a chosen=()
    local IFS=',' tok idx
    read -ra toks <<< "${pick}"
    for tok in "${toks[@]}"; do
        tok="$(printf '%s' "${tok}" | tr -d '[:space:]')"
        if [[ "${tok}" =~ ^[0-9]+$ ]] && (( tok >= 1 && tok <= ${#users[@]} )); then
            chosen+=("${users[$((tok - 1))]}")
        fi
    done

    if [[ ${#chosen[@]} -eq 0 ]]; then
        echo -e "\n  ${RED}[✖] Invalid selection.${NC}"
        pause_prompt
        return
    fi
    (cd "${SCRIPT_DIR}" && python3 -m core.share_server "${SCRIPT_DIR}/configs" "${chosen[@]}")
}

menu_user_manager() {
    while true; do
        clear
        echo "=================================================="
        echo "             AmneziaWG User Manager"
        echo "=================================================="
        echo ""

        local table
        table="$(cd "${SCRIPT_DIR}" && python3 - <<'PY'
import time
from core.db import list_peers
peers = list_peers()
now = int(time.time())
if not peers:
    print("  (No users yet)")
else:
    print(f"  {'#':<3} {'Username':<18} {'IPv4':<14} {'Status':<10} {'Expires'}")
    for i, p in enumerate(peers, 1):
        st = "[Active]" if p["status"] == "active" else "[Paused]"
        exp = int(p.get("exp_ts") or 0)
        if exp <= 0:
            exp_s = "Unlimited"
        elif exp <= now:
            exp_s = "Expired"
        else:
            exp_s = f"{max(1, (exp - now) // 86400)}d"
        print(f"  {str(i) + '.':<3} {p['system_name']:<18} {p['ip_v4']:<14} {st:<10} {exp_s}")
PY
)"
        echo "${table}"
        echo ""
        echo "--------------------------------------------------"
        echo ""
        echo "  1. Add User"
        echo "  2. Enable / Disable User"
        echo "  3. Delete User"
        echo "  0. Back"
        echo ""

        local choice=""
        if ! read_tty "Select option [0-3]: " choice; then
            return
        fi

        case "${choice}" in
            1) action_add_user ;;
            2)
                IN_ACTION=1
                local num=""
                if read_tty "Enter user # to Enable / Disable (Ctrl+C to cancel): " num && [[ "${num}" =~ ^[0-9]+$ ]]; then
                    local info
                    info="$(cd "${SCRIPT_DIR}" && python3 - "${num}" <<'PY'
import sys
from core.db import list_peers, toggle_peer_status
peers = list_peers()
idx = int(sys.argv[1]) - 1
if 0 <= idx < len(peers):
    p = peers[idx]
    st = toggle_peer_status(p["system_name"])
    print(f"{p['system_name']}|{p['pub_key']}|{p['ip_v4']}|{p['ip_v6']}|{st}")
PY
)"
                    if [[ -n "${info}" ]]; then
                        local u pub v4 v6 st
                        IFS='|' read -r u pub v4 v6 st <<< "${info}"
                        if [[ "${st}" == "paused" ]]; then
                            bash "${SCRIPT_DIR}/core/peer_ops.sh" pause_peer "${pub}" >/dev/null 2>&1 || true
                            echo -e "  ${YELLOW}[✔] User '${u}' disabled (paused).${NC}"
                        else
                            bash "${SCRIPT_DIR}/core/peer_ops.sh" resume_peer "${u}" "${pub}" "${v4}" "${v6}" >/dev/null 2>&1 || true
                            echo -e "  ${GREEN}[✔] User '${u}' enabled.${NC}"
                        fi
                        pause_prompt
                    fi
                fi
                IN_ACTION=0
                ;;
            3)
                IN_ACTION=1
                local num=""
                if read_tty "Enter user # to Delete (Ctrl+C to cancel): " num && [[ "${num}" =~ ^[0-9]+$ ]]; then
                    local info
                    info="$(cd "${SCRIPT_DIR}" && python3 - "${num}" <<'PY'
import sys
from core.db import list_peers
peers = list_peers()
idx = int(sys.argv[1]) - 1
if 0 <= idx < len(peers):
    p = peers[idx]
    print(f"{p['system_name']}|{p['pub_key']}")
PY
)"
                    if [[ -n "${info}" ]]; then
                        local u pub conf=""
                        IFS='|' read -r u pub <<< "${info}"
                        if read_tty "Delete user '${u}' permanently? [y/N]: " conf && [[ "${conf,,}" == "y" || "${conf,,}" == "yes" ]]; then
                            bash "${SCRIPT_DIR}/core/peer_ops.sh" delete_peer "${u}" "${pub}"
                            (cd "${SCRIPT_DIR}" && python3 -c "from core.db import delete_peer; delete_peer('${u}')")
                            pause_prompt
                        fi
                    fi
                fi
                IN_ACTION=0
                ;;
            0) return ;;
            *) ;;
        esac
    done
}

menu_settings() {
    while true; do
        clear
        local cur_port cur_dns1 cur_dns2 cur_mode cur_i1 cur_sni
        cur_port="$(db_get port)"; cur_port="${cur_port:-44321}"
        cur_dns1="$(db_get dns)"; cur_dns1="${cur_dns1:-1.1.1.1}"
        cur_dns2="$(db_get dns2)"; cur_dns2="${cur_dns2:-1.0.0.1}"
        cur_mode="$(db_get stealth_mode)"; cur_mode="${cur_mode:-awg31}"
        cur_i1="$(db_get i1_mode)"; cur_i1="${cur_i1:-off}"
        cur_sni="$(db_get i1_sni)"; cur_sni="${cur_sni:-www.microsoft.com}"

        echo "=================================================="
        echo "               AmneziaWG Settings"
        echo "=================================================="
        echo ""
        echo "  Port    : ${cur_port} (UDP)"
        echo "  Stealth : $(format_mode_label "${cur_mode}")"
        echo "  I1      : $(format_i1_label "${cur_i1}" "${cur_sni}")"
        echo "  DNS     : ${cur_dns1}$([[ -n "${cur_dns2}" && "${cur_dns2}" != "None" ]] && echo ", ${cur_dns2}")"
        echo ""
        echo "--------------------------------------------------"
        echo ""
        echo "  1. Change UDP Port"
        echo "  2. Change DNS"
        echo "  3. Change Stealth Mode (AWG 3.1 / 2.0 / 1.5)"
        echo "  4. Change Optional I1 Decoy (Off / QUIC+SNI / STUN)"
        echo "  5. Regenerate Stealth Parameters (New Random Jc/S/H/Key)"
        echo "  0. Back"
        echo ""

        local choice=""
        if ! read_tty "Select option [0-5]: " choice; then
            return
        fi

        case "${choice}" in
            1)
                IN_ACTION=1
                echo ""
                local new_p="" conflict=""
                if read_tty "Enter New UDP Port (Current: ${cur_port}, 'random' for random, Ctrl+C to cancel): " new_p; then
                    if [[ "${new_p,,}" == "random" ]]; then
                        new_p="$(cd "${SCRIPT_DIR}" && python3 -m core.ports random)"
                    fi
                    if [[ "${new_p}" =~ ^[0-9]+$ ]] && (( new_p >= 1 && new_p <= 65535 )); then
                        if conflict="$(cd "${SCRIPT_DIR}" && python3 -m core.ports "${new_p}" "${cur_port}" 2>&1)"; then
                            IN_ACTION=0
                            bash "${SCRIPT_DIR}/core/setup_server.sh" "${new_p}" "${cur_dns1}" "${cur_dns2}" "${cur_mode}" "${cur_i1}" "${cur_sni}" 0
                            pause_prompt
                        else
                            echo -e "${RED}[✖] ${conflict}${NC}"
                            pause_prompt
                        fi
                    elif [[ -n "${new_p}" ]]; then
                        echo -e "${RED}[✖] Invalid port (1-65535).${NC}"
                        pause_prompt
                    fi
                fi
                IN_ACTION=0
                ;;
            2)
                IN_ACTION=1
                echo ""
                echo "  1. Cloudflare (1.1.1.1 / 1.0.0.1)"
                echo "  2. Google     (8.8.8.8 / 8.8.4.4)"
                echo "  3. Quad9      (9.9.9.9 / 149.112.112.112)"
                echo "  4. AdGuard    (94.140.14.14 / 94.140.15.15)"
                echo "  5. OpenDNS    (208.67.222.222 / 208.67.220.220)"
                echo "  6. Custom DNS"
                echo ""
                local dsel="" nd1="" nd2=""
                if read_tty "Select DNS [1-6]: " dsel; then
                    case "${dsel}" in
                        1) nd1="1.1.1.1"; nd2="1.0.0.1" ;;
                        2) nd1="8.8.8.8"; nd2="8.8.4.4" ;;
                        3) nd1="9.9.9.9"; nd2="149.112.112.112" ;;
                        4) nd1="94.140.14.14"; nd2="94.140.15.15" ;;
                        5) nd1="208.67.222.222"; nd2="208.67.220.220" ;;
                        6)
                            read_tty "Enter Primary DNS: " nd1 || true
                            read_tty "Enter Secondary DNS [optional]: " nd2 || true
                            [[ -z "${nd2}" ]] && nd2="None"
                            ;;
                    esac
                    if is_valid_ipv4 "${nd1}" && [[ "${nd2}" == "None" || $(is_valid_ipv4 "${nd2}" && echo ok) == "ok" ]]; then
                        IN_ACTION=0
                        bash "${SCRIPT_DIR}/core/setup_server.sh" "${cur_port}" "${nd1}" "${nd2}" "${cur_mode}" "${cur_i1}" "${cur_sni}" 0
                        pause_prompt
                    fi
                fi
                IN_ACTION=0
                ;;
            3)
                IN_ACTION=1
                echo ""
                echo "  1. AWG 3.1 (Max Stealth — HeaderProtection + RandomTrailers)"
                echo "  2. AWG 2.0 (Strong Stealth — S1-S4 + Ranged H1-H4)"
                echo "  3. AWG 1.5 (Universal — S1-S2 + Fixed H1-H4)"
                echo ""
                local msel="" nmode=""
                if read_tty "Select Stealth Mode [1-3]: " msel; then
                    case "${msel}" in
                        1) nmode="awg31" ;;
                        2) nmode="awg20" ;;
                        3) nmode="awg15" ;;
                    esac
                    if [[ -n "${nmode}" ]]; then
                        IN_ACTION=0
                        bash "${SCRIPT_DIR}/core/setup_server.sh" "${cur_port}" "${cur_dns1}" "${cur_dns2}" "${nmode}" "${cur_i1}" "${cur_sni}" 1
                        pause_prompt
                    fi
                fi
                IN_ACTION=0
                ;;
            4)
                IN_ACTION=1
                echo ""
                echo "  1. Off (Pure Random Noise)"
                echo "  2. QUIC Initial + SNI"
                echo "  3. STUN / WebRTC"
                echo ""
                local isel="" ni1="" nsni="${cur_sni}"
                if read_tty "Select I1 Decoy Mode [1-3]: " isel; then
                    case "${isel}" in
                        1) ni1="off" ;;
                        2)
                            ni1="quic"
                            local sin=""
                            read_tty "Enter QUIC Decoy SNI [default: ${cur_sni}]: " sin || true
                            nsni="${sin:-${cur_sni}}"
                            ;;
                        3) ni1="stun" ;;
                    esac
                    if [[ -n "${ni1}" ]]; then
                        IN_ACTION=0
                        (cd "${SCRIPT_DIR}" && python3 -m core.db set-i1 "${ni1}" "${nsni}")
                        bash "${SCRIPT_DIR}/core/peer_ops.sh" rebuild_all_clients
                        echo -e "${GREEN}[✔] Updated I1 decoy to $(format_i1_label "${ni1}" "${nsni}") (server restart not required).${NC}"
                        echo -e "    Re-download or re-scan user QR codes to apply the new I1 packet."
                        pause_prompt
                    fi
                fi
                IN_ACTION=0
                ;;
            5)
                IN_ACTION=1
                local conf=""
                echo ""
                echo -e "  ${YELLOW}[!] Regenerating stealth parameters changes S1-S4/H1-H4/Key — all users must re-scan QR / re-import .conf.${NC}"
                if read_tty "Regenerate stealth parameters now? [y/N]: " conf && [[ "${conf,,}" == "y" || "${conf,,}" == "yes" ]]; then
                    IN_ACTION=0
                    bash "${SCRIPT_DIR}/core/setup_server.sh" "${cur_port}" "${cur_dns1}" "${cur_dns2}" "${cur_mode}" "${cur_i1}" "${cur_sni}" 1
                    pause_prompt
                fi
                IN_ACTION=0
                ;;
            0) return ;;
        esac
    done
}

action_update() {
    clear
    local latest_ver=""
    latest_ver="$(curl -fsSL --max-time 4 "${AWG_VERSION_URL}?t=$(date +%s)" 2>/dev/null | tr -d '[:space:]' || echo "${AWG_VERSION}")"
    echo "=================================================="
    echo "     🦅 BlueFalcon AmneziaWG Server (${AWG_VERSION})"
    echo "=================================================="
    echo ""
    echo "  Status          : Already installed"
    echo "  Current Version : ${AWG_VERSION}"
    echo "  Latest Version  : ${latest_ver}"
    echo ""
    IN_ACTION=1
    local ans=""
    if ! read_tty "Update BlueFalcon AmneziaWG Server to ${latest_ver}? [Y/n]: " ans; then
        IN_ACTION=0
        return
    fi
    IN_ACTION=0
    if [[ "${ans,,}" == "n" || "${ans,,}" == "no" ]]; then
        return
    fi
    BF_NONINTERACTIVE=1 BF_SKIP_ENGINE_SETUP=1 bash "${SCRIPT_DIR}/install.sh"
    echo -e "${GREEN}[✔] Updated cleanly. Reloading menu...${NC}"
    sleep 1
    exec "${SCRIPT_DIR}/cli.sh"
}

action_uninstall() {
    clear
    echo "=================================================="
    echo "          Uninstall AmneziaWG Module"
    echo "=================================================="
    echo ""
    IN_ACTION=1
    local ans=""
    if ! read_tty "Remove AmneziaWG server (awg0), configs, and bf-awg? [y/N]: " ans; then
        IN_ACTION=0
        return
    fi
    IN_ACTION=0
    if [[ "${ans,,}" == "y" || "${ans,,}" == "yes" ]]; then
        bash "${SCRIPT_DIR}/uninstall.sh"
        exit 0
    fi
}

main_menu() {
    require_root
    while true; do
        clear
        local st_label port mode i1_mode i1_sni dns1 dns2 users_info
        if is_awg_up; then
            st_label="${GREEN}[Running]${NC}"
        else
            st_label="${RED}[Stopped]${NC}"
        fi
        port="$(db_get port)"; port="${port:-Not configured}"
        mode="$(db_get stealth_mode)"; mode="${mode:-awg31}"
        i1_mode="$(db_get i1_mode)"; i1_mode="${i1_mode:-off}"
        i1_sni="$(db_get i1_sni)"; i1_sni="${i1_sni:-www.microsoft.com}"
        dns1="$(db_get dns)"; dns1="${dns1:-1.1.1.1}"
        dns2="$(db_get dns2)"
        users_info="$(cd "${SCRIPT_DIR}" && python3 -c "from core.db import list_peers; ps=list_peers(); act=sum(1 for p in ps if p['status']=='active'); print(f'{len(ps)} ({act} active)')" 2>/dev/null || echo '0 (0 active)')"

        echo "=================================================="
        echo "     🦅 BlueFalcon AmneziaWG Server (${AWG_VERSION})"
        echo "=================================================="
        echo ""
        echo -e "  Status  : ${st_label}"
        echo "  Port    : ${port} (UDP)"
        echo "  Stealth : $(format_mode_label "${mode}")"
        echo "  I1      : $(format_i1_label "${i1_mode}" "${i1_sni}")"
        echo "  DNS     : ${dns1}$([[ -n "${dns2}" && "${dns2}" != "None" ]] && echo ", ${dns2}")"
        echo "  Users   : ${users_info}"
        echo ""
        echo "--------------------------------------------------"
        echo ""
        echo "  1. User Manager"
        echo "  2. Download Configs (Link + QR)"
        echo "  3. Start / Stop AmneziaWG"
        echo "  4. AmneziaWG Settings"
        echo "  5. Update AmneziaWG"
        echo "  6. Uninstall AmneziaWG"
        echo "  0. Exit"
        echo ""

        local choice=""
        if ! read_tty "Select option [0-6]: " choice; then
            exit 130
        fi

        case "${choice}" in
            1) menu_user_manager ;;
            2) action_download_configs ;;
            3) action_toggle_service ;;
            4) menu_settings ;;
            5) action_update ;;
            6) action_uninstall ;;
            0) echo ""; exit 0 ;;
            *) ;;
        esac
    done
}

main_menu "$@"
