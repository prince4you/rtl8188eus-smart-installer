#!/usr/bin/env bash
# Realtek RTL8188EUS smart installer
# Installs from APT when available, otherwise builds the upstream source with DKMS.

set -Eeuo pipefail

DRIVER_PACKAGE="realtek-rtl8188eus-dkms"
DRIVER_MODULE="8188eu"
GIT_REPO="https://github.com/aircrack-ng/rtl8188eus.git"
BUILD_DIR=""
NM_STOPPED=false
FORCE_SOURCE=false
DRY_RUN=false
CHECK_ONLY=false

log()   { printf '[%s] [INFO]  %s\n' "$(date '+%H:%M:%S')" "$*"; }
warn()  { printf '[%s] [WARN]  %s\n' "$(date '+%H:%M:%S')" "$*" >&2; }
error() { printf '[%s] [ERROR] %s\n' "$(date '+%H:%M:%S')" "$*" >&2; }

usage() {
    cat <<'EOF'
Usage: smart-installer.sh [OPTION]

Install or refresh the RTL8188EUS Wi-Fi driver on Debian/Ubuntu.

Options:
  --check        Show system and driver status without changing anything
  --dry-run      Preflight and show the selected install method without installing
  --source       Skip APT and build from the upstream source
  -h, --help     Show this help message
EOF
}

parse_arguments() {
    while (($#)); do
        case "$1" in
            --check)
                CHECK_ONLY=true
                ;;
            --dry-run)
                DRY_RUN=true
                ;;
            --source)
                FORCE_SOURCE=true
                ;;
            -h|--help)
                usage
                exit 0
                ;;
            *)
                error "Unknown option: $1"
                usage >&2
                exit 2
                ;;
        esac
        shift
    done
}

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
    if [[ -n "$BUILD_DIR" && -d "$BUILD_DIR" && "$BUILD_DIR" == /tmp/rtl8188eus-build.* ]]; then
        rm -rf --one-file-system -- "$BUILD_DIR"
    fi
    return "$exit_code"
}
trap cleanup EXIT

require_supported_system() {
    if [[ "$EUID" -ne 0 && "$CHECK_ONLY" != true ]]; then
        if command -v pkexec >/dev/null 2>&1; then
            local script_path
            script_path="$(readlink -f -- "${BASH_SOURCE[0]}")" \
                || { error "Could not locate the installer file."; exit 1; }
            log "Please approve the administrator permission request..."
            exec pkexec /bin/bash "$script_path" "$@"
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
    apt-cache show "$DRIVER_PACKAGE" 2>/dev/null | grep -q "^Package: ${DRIVER_PACKAGE}$"
}

module_exists() {
    command -v modinfo >/dev/null 2>&1 &&
        modinfo "$DRIVER_MODULE" >/dev/null 2>&1
}
module_loaded() {
    local module="${1:-$DRIVER_MODULE}"
    command -v lsmod >/dev/null 2>&1 || return 1
    lsmod | awk -v module="$module" '$1 == module { found=1 } END { exit !found }'
}

check_adapter() {
    if command -v lsusb >/dev/null 2>&1; then
        if lsusb | grep -qiE '0bda:(8179|817?1|818b|ffef)' ; then
            log "RTL8188EUS-compatible USB device detected."
            return 0
        fi
    fi
    return 1
}

show_status() {
    echo "=============================================="
    echo "  RTL8188EUS Driver Status"
    echo "=============================================="
    log "Kernel: $(uname -r)"
    log "Architecture: $(uname -m)"

    if apt_pkg_installed; then
        log "APT package: installed"
    else
        log "APT package: not installed"
    fi
    if module_exists; then
        log "Driver module: available"
    else
        log "Driver module: unavailable"
    fi
    if module_loaded; then
        log "Driver module: loaded"
    else
        log "Driver module: not loaded"
    fi
    if check_adapter; then
        : # Detection already printed an info message.
    else
        warn "No RTL8188EUS-compatible USB device detected."
    fi
}

preflight() {
    local kernel_headers="linux-headers-$(uname -r)"

    if [[ "$CHECK_ONLY" == true ]]; then
        if ! command -v uname >/dev/null 2>&1; then
            error "Required command is missing: uname"
            return 1
        fi
        return 0
    fi

    for command_name in apt-get apt-cache dpkg modprobe depmod lsmod uname; do
        if ! command -v "$command_name" >/dev/null 2>&1; then
            error "Required command is missing: $command_name"
            return 1
        fi
    done

    if [[ "$CHECK_ONLY" != true && "$DRY_RUN" != true ]]; then
        if ! apt-cache show "$kernel_headers" >/dev/null 2>&1; then
            warn "APT package information for $kernel_headers is not cached yet."
        fi
    fi
}

install_build_dependencies() {
    log "Preparing build tools and kernel headers..."
    apt-get install -y ca-certificates dkms build-essential git "linux-headers-$(uname -r)" \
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
    git clone --depth 1 --filter=blob:none "$GIT_REPO" "$BUILD_DIR" \
        || { error "Could not download the driver source. Check your internet connection."; return 1; }

    if [[ ! -f "$BUILD_DIR/dkms-install.sh" ]]; then
        error "The downloaded source does not contain the expected dkms-install.sh script."
        return 1
    fi

    log "Building and installing the driver with DKMS..."
    ( cd "$BUILD_DIR" && bash dkms-install.sh ) \
        || { error "DKMS installation failed. Check that kernel headers match your running kernel."; return 1; }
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
    local module
    for module in rtl8xxxu r8188eu "$DRIVER_MODULE"; do
        if module_loaded "$module"; then
            log "Unloading the currently loaded $module driver..."
            if ! modprobe -r "$module"; then
                error "The $module driver is in use. Disconnect Wi-Fi and run the installer again."
                return 1
            fi
        fi
    done

    stop_network_manager
    depmod -a
    log "Loading the RTL8188EUS driver..."
    modprobe "$DRIVER_MODULE" \
        || { error "Could not load the driver. Check the kernel logs for details."; return 1; }
    module_loaded "$DRIVER_MODULE" \
        || { error "The driver did not load successfully."; return 1; }
    start_network_manager
}

install_driver() {
    parse_arguments "$@"

    echo "=============================================="
    echo "  RTL8188EUS Wi-Fi Driver Installer"
    echo "=============================================="
    require_supported_system "$@"
    preflight || exit 1

    if [[ "$CHECK_ONLY" == true ]]; then
        show_status
        return 0
    fi

    log "Checking package information..."
    if [[ "$DRY_RUN" == true ]]; then
        if [[ "$FORCE_SOURCE" == true ]]; then
            log "Dry run: source build selected (--source)."
        elif apt_pkg_available; then
            log "Dry run: APT package selected ($DRIVER_PACKAGE)."
        else
            log "Dry run: source build selected (APT package unavailable)."
        fi
        check_adapter || warn "No RTL8188EUS-compatible USB device detected."
        echo "Dry run completed; no system changes were made."
        return 0
    fi

    apt-get update -qq \
        || { error "Could not refresh APT package lists. Check your internet connection."; exit 1; }

    if [[ "$FORCE_SOURCE" != true ]] && apt_pkg_available; then
        if ! install_via_apt; then
            warn "APT installation failed; trying the source build instead."
            install_via_source || exit 1
        fi
    else
        if [[ "$FORCE_SOURCE" == true ]]; then
            log "Source build requested; skipping APT package installation."
        else
            log "Driver package not found in APT; using the source build."
        fi
        install_via_source || exit 1
    fi

    log "Checking the installed driver..."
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
