#!/usr/bin/env bash
# ==============================================================================
# BlueFalcon AmneziaWG Server — Unified Uninstaller
# Version: v1.14
# Removes AmneziaWG (awg0), /opt/bluefalcon/amneziawg & bf-awg without touching
# WireGuard (wg0), WARP (wgcf), OpenVPN, Xray, or any other BlueFalcon tool.
# ==============================================================================

set -uo pipefail

readonly INSTALL_DIR="/opt/bluefalcon/amneziawg"
readonly BIN_CMD="/usr/local/bin/bf-awg"
readonly PANEL_SERVICE="bluefalcon-panel"

readonly GREEN='\033[0;32m'
readonly RED='\033[0;31m'
readonly CYAN='\033[0;36m'
readonly NC='\033[0m'

AWG_VERSION="v1.1"
[[ -f "${INSTALL_DIR}/VERSION" ]] && AWG_VERSION="$(tr -d '[:space:]' < "${INSTALL_DIR}/VERSION")"

if [[ "${EUID}" -ne 0 ]]; then
    echo -e "${RED}[✖] Please run as root (sudo -i).${NC}"
    exit 1
fi

echo ""
echo "=================================================="
echo "     🦅 BlueFalcon AmneziaWG Server (${AWG_VERSION})"
echo "=================================================="
echo ""

if [[ -x "${INSTALL_DIR}/core/peer_ops.sh" ]]; then
    bash "${INSTALL_DIR}/core/peer_ops.sh" purge_engine || true
else
    systemctl disable --now bluefalcon-amneziawg >/dev/null 2>&1 || true
    rm -f /etc/systemd/system/bluefalcon-amneziawg.service
    systemctl daemon-reload >/dev/null 2>&1 || true
    ip link delete awg0 >/dev/null 2>&1 || true
    rm -f /etc/amnezia/amneziawg/awg0.conf /etc/sysctl.d/99-amneziawg.conf
fi

rm -f "${BIN_CMD}"
rm -rf "${INSTALL_DIR}"

if [[ "${BF_FROM_PANEL:-0}" != "1" ]] && command -v systemctl >/dev/null 2>&1 && systemctl is-active --quiet "${PANEL_SERVICE}"; then
    echo -e "${CYAN}[*]${NC} Reloading BlueFalcon Web Panel to unmount AmneziaWG tab..."
    systemctl restart "${PANEL_SERVICE}" || true
fi

echo -e "${GREEN}[✔] BlueFalcon AmneziaWG Server uninstalled cleanly.${NC}"
