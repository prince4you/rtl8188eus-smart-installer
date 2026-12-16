#!/usr/bin/env bash
#
# Realtek RTL8188EUS — Smart Install / Update / Reinstall
# ------------------------------------------------------
# - Driver chhaina?          → download & install
# - Driver chha?              → clean remove + fresh install
# - APT ma package chha?      → APT use garne
# - APT ma chhaina?           → GitHub source bata build
# - APT fail bhaye?           → source build ma fallback
#

set -euo pipefail

# ---------------- Config ----------------
DRIVER_PACKAGE="realtek-rtl8188eus-dkms"
DRIVER_MODULE="8188eu"
GIT_REPO="https://github.com/aircrack-ng/rtl8188eus.git"
BUILD_DIR="/tmp/rtl8188eus-build"

# ---------------- Logging ---------------
log()   { printf '[%s] [INFO]  %s\n' "$(date '+%H:%M:%S')" "$*"; }
warn()  { printf '[%s] [WARN]  %s\n' "$(date '+%H:%M:%S')" "$*" >&2; }
error() { printf '[%s] [ERROR] %s\n' "$(date '+%H:%M:%S')" "$*" >&2; }

# ---------------- Safety ----------------
require_root() {
    [[ "${EUID}" -eq 0 ]] || { error "Run as root (use sudo)"; exit 1; }
}

have_network() {
    log "Checking internet connectivity..."
    ping -c1 -W3 1.1.1.1 >/dev/null 2>&1 \
        || ping -c1 -W3 github.com >/dev/null 2>&1 \
        || { error "No internet — cannot download driver"; exit 1; }
    log "Internet OK ✓"
}

install_deps() {
    log "Installing build dependencies..."
    apt-get update -qq || { error "apt-get update failed"; exit 1; }
    apt-get install -y -qq \
        dkms build-essential git "linux-headers-$(uname -r)" \
        || { error "Failed to install dependencies"; exit 1; }
    log "Dependencies ready ✓"
}

# ---------------- State detection ----------------
apt_pkg_installed() {
    dpkg-query -W -f='${Status}' "$DRIVER_PACKAGE" 2>/dev/null \
        | grep -q "install ok installed"
}

apt_pkg_available() {
    apt-cache show "$DRIVER_PACKAGE" >/dev/null 2>&1
}

module_exists() { modinfo "$DRIVER_MODULE" >/dev/null 2>&1; }
module_loaded() { lsmod | grep -q "^${DRIVER_MODULE}\b"; }

# ---------------- Module helpers ----------------
NM_STOPPED=false

stop_nm() {
    if systemctl is-active --quiet NetworkManager 2>/dev/null; then
        log "Stopping NetworkManager..."
        systemctl stop NetworkManager && NM_STOPPED=true \
            || warn "Could not stop NM"
    fi
}

start_nm() {
    if [[ "$NM_STOPPED" == true ]]; then
        log "Restarting NetworkManager..."
        systemctl start NetworkManager && NM_STOPPED=false \
            || warn "Could not restart NM"
    fi
}

unload_module() {
    if module_loaded; then
        log "Unloading $DRIVER_MODULE..."
        if ! modprobe -r "$DRIVER_MODULE"; then
            error "Cannot unload $DRIVER_MODULE — disconnect WiFi first"
            start_nm
            exit 1
        fi
        log "Unloaded ✓"
    fi
}

# ---------------- Installers ----------------
install_via_apt() {
    log "Installing via APT: $DRIVER_PACKAGE"
    apt-get install -y "$DRIVER_PACKAGE"
}

install_via_source() {
    log "Building from source: $GIT_REPO"

    # Clone or update
    if [[ -d "$BUILD_DIR/.git" ]]; then
        log "Existing source — updating with git pull..."
        ( cd "$BUILD_DIR" && git pull --ff-only ) \
            || warn "git pull failed, using existing source"
    else
        log "Cloning repo..."
        rm -rf "$BUILD_DIR"
        git clone --depth 1 "$GIT_REPO" "$BUILD_DIR" \
            || { error "git clone failed"; return 1; }
    fi

    log "Building + DKMS install..."
    ( cd "$BUILD_DIR" && make dkms_install ) \
        || { error "make dkms_install failed"; return 1; }
}

# ---------------- Main ----------------
install_driver() {
    echo "=============================================="
    echo "  REALTEK RTL8188EUS — SMART INSTALL"
    echo "=============================================="

    require_root
    have_network
    install_deps

    # Decide source
    local use_source=false
    if apt_pkg_available; then
        log "APT package available: $DRIVER_PACKAGE ✓"
    else
        log "APT package NOT in repos → source build"
        use_source=true
    fi

    # Detect existing install
    local was_installed=false
    if apt_pkg_installed || module_exists; then
        was_installed=true
        log "Existing driver detected → clean & reinstall"
    else
        log "No driver → fresh install"
    fi

    # Cleanup if existed
    if $was_installed; then
        stop_nm
        unload_module

        if apt_pkg_installed; then
            log "Purging old APT package..."
            apt-get purge -y "$DRIVER_PACKAGE" || warn "purge failed"
        fi

        if dkms status 2>/dev/null | grep -qi "8188"; then
            log "Removing old DKMS entry..."
            dkms remove -m rtl8188eus --all 2>/dev/null \
                || warn "dkms remove skipped"
        fi

        start_nm
    fi

    # Install (APT first, fallback to source)
    if ! $use_source; then
        if ! install_via_apt; then
            warn "APT install failed — falling back to source"
            use_source=true
        fi
    fi
    $use_source && install_via_source

    # Verify
    log "Verifying module..."
    module_exists || { error "Module not found after install"; exit 1; }
    log "Module present ✓"

    dkms status 2>/dev/null | grep -qi "8188" \
        && log "DKMS registered ✓" \
        || warn "No DKMS entry — kernel upgrades may break it"

    # Load
    log "Loading module..."
    modprobe "$DRIVER_MODULE" || { error "modprobe failed"; exit 1; }

    if module_loaded; then
        log "Driver loaded ✓"
    else
        error "Driver did not load"
        exit 1
    fi

    # Show WiFi interfaces
    if command -v ip >/dev/null 2>&1; then
        log "Wireless interfaces:"
        ip -brief link show 2>/dev/null | grep -E 'wlan|wlp|wlx' \
            || warn "No wireless interface found"
    fi

    echo "=============================================="
    echo "  ✓ READY  (reboot if WiFi doesn't appear)"
    echo "=============================================="
}

# Allow sourcing for testing
if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
    install_driver "$@"
fi
