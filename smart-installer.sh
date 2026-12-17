#!/usr/bin/env bash
# Realtek RTL8188EUS smart installer
# Installs from APT when available, otherwise builds the upstream source with DKMS.

set -Eeuo pipefail

DRIVER_PACKAGE="realtek-rtl8188eus-dkms"
DRIVER_MODULE="8188eu"
DKMS_MODULE="rtl8188eus"
GIT_REPO="https://github.com/aircrack-ng/rtl8188eus.git"
BUILD_DIR=""
NM_STOPPED=false

log()   { printf '[%s] [INFO]  %s\n' "$(date '+%H:%M:%S')" "$*"; }
warn()  { printf '[%s] [WARN]  %s\n' "$(date '+%H:%M:%S')" "$*" >&2; }
error() { printf '[%s] [ERROR] %s\n' "$(date '+%H:%M:%S')" "$*" >&2; }

start_network_manager() {
    if [[ "$NM_STOPPED" == true ]]; then
        log "Restarting NetworkManager..."
        if systemctl start NetworkManager; then
            NM_STOPPED=false
        else
            warn "Could not restart NetworkManager; please start it manually."
        fi
    fi
}

cleanup() {
    local exit_code=$?
    start_network_manager
    if [[ -n "$BUILD_DIR" && -d "$BUILD_DIR" ]]; then
        rm -rf -- "$BUILD_DIR"
    fi
    return "$exit_code"
}
trap cleanup EXIT

require_supported_system() {
    if [[ "$EUID" -ne 0 ]]; then
        if command -v pkexec >/dev/null 2>&1; then
            local script_path
            script_path="$(readlink -f -- "${BASH_SOURCE[0]}")" \
                || { error "Could not locate the installer file."; exit 1; }
            log "Please approve the administrator permission request..."
            exec pkexec /bin/bash "$script_path"
        fi
        error "Administrator permission is required to install a Wi-Fi driver."
        error "On systems without a graphical permission prompt, run: sudo bash smart-installer.sh"
        exit 1
    fi

    if [[ ! -r /etc/os-release ]]; then
        error "Cannot identify this Linux system."
        exit 1
    fi
    # shellcheck source=/dev/null
    source /etc/os-release
    if [[ "${ID_LIKE:-} ${ID:-}" != *debian* && "${ID_LIKE:-} ${ID:-}" != *ubuntu* ]]; then
        error "This installer supports Debian/Ubuntu-based Linux only."
        exit 1
    fi
    if ! command -v apt-get >/dev/null 2>&1; then
        error "APT is not available on this system."
        exit 1
    fi
}

apt_pkg_installed() {
    dpkg-query -W -f='${db:Status-Status}' "$DRIVER_PACKAGE" 2>/dev/null \
        | grep -qx 'installed'
}

apt_pkg_available() {
    apt-cache show "$DRIVER_PACKAGE" 2>/dev/null \
        | grep -q "^Package: ${DRIVER_PACKAGE}$"
}

module_exists() { modinfo "$DRIVER_MODULE" >/dev/null 2>&1; }
module_loaded() {
    lsmod | awk -v module="$DRIVER_MODULE" '$1 == module { found=1 } END { exit !found }'
}

install_build_dependencies() {
    log "Preparing build tools and kernel headers..."
    apt-get install -y dkms build-essential git "linux-headers-$(uname -r)" \
        || { error "Could not install build tools/kernel headers. Check your internet connection and kernel headers."; return 1; }
}

install_via_apt() {
    log "Installing the driver from APT..."
    if apt_pkg_installed; then
        apt-get install --reinstall -y "$DRIVER_PACKAGE"
    else
        apt-get install -y "$DRIVER_PACKAGE"
    fi
}

install_via_source() {
    log "APT package unavailable or failed; building the driver from source..."
    install_build_dependencies || return 1

    BUILD_DIR="$(mktemp -d /tmp/rtl8188eus-build.XXXXXX)" \
        || { error "Could not create a temporary build folder."; return 1; }
    git clone --depth 1 "$GIT_REPO" "$BUILD_DIR" \
        || { error "Could not download the driver source. Check your internet connection."; return 1; }

    if dkms status 2>/dev/null | grep -qi "$DKMS_MODULE"; then
        log "Removing the previous $DKMS_MODULE DKMS entry..."
        dkms remove -m "$DKMS_MODULE" --all \
            || { error "Could not remove the previous DKMS entry."; return 1; }
    fi

    log "Building and installing the driver..."
    ( cd "$BUILD_DIR" && make dkms_install ) \
        || { error "Driver build failed. Check that kernel headers match your running kernel."; return 1; }
}

stop_network_manager() {
    if command -v systemctl >/dev/null 2>&1 \
        && systemctl is-active --quiet NetworkManager 2>/dev/null; then
        log "Temporarily stopping NetworkManager to reload the driver..."
        if systemctl stop NetworkManager; then
            NM_STOPPED=true
        else
            warn "Could not stop NetworkManager; continuing with driver reload."
        fi
    fi
}

reload_driver() {
    if module_loaded; then
        stop_network_manager
        log "Unloading the currently loaded driver..."
        if ! modprobe -r "$DRIVER_MODULE"; then
            error "The driver is in use. Disconnect Wi-Fi and run the installer again."
            return 1
        fi
    fi

    start_network_manager
    log "Loading the driver..."
    modprobe "$DRIVER_MODULE" \
        || { error "Could not load the driver. Check the kernel logs for details."; return 1; }
    module_loaded \
        || { error "The driver did not load successfully."; return 1; }
}

install_driver() {
    echo "=============================================="
    echo "  RTL8188EUS Wi-Fi Driver Installer"
    echo "=============================================="
    require_supported_system

    log "Checking package information..."
    apt-get update -qq || { error "Could not refresh APT package lists. Check your internet connection."; exit 1; }

    if apt_pkg_available; then
        if ! install_via_apt; then
            warn "APT installation failed; trying the source build instead."
            install_via_source || exit 1
        fi
    else
        log "Driver package not found in APT; using the source build."
        install_via_source || exit 1
    fi

    log "Checking the installed driver..."
    module_exists || { error "Driver module $DRIVER_MODULE was not found after installation."; exit 1; }
    reload_driver || exit 1

    if dkms status 2>/dev/null | grep -qiE '8188|rtl8188eus'; then
        log "DKMS registration found."
    else
        warn "No matching DKMS entry found; a future kernel update may require reinstalling the driver."
    fi

    if command -v ip >/dev/null 2>&1; then
        log "Wireless interfaces:"
        ip -brief link show 2>/dev/null | grep -E 'wlan|wlp|wlx' \
            || warn "No wireless interface detected. Unplug/replug the adapter or reboot."
    fi

    echo "=============================================="
    echo "  Installation finished. If Wi-Fi is not visible, reboot."
    echo "=============================================="
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    install_driver "$@"
fi
