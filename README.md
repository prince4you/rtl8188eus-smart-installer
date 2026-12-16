# RTL8188EUS Smart Installer

A Bash script that installs or refreshes the Realtek RTL8188EUS Wi-Fi driver on Debian/Ubuntu-based Linux systems. It checks for an APT package first, falls back to building the upstream driver with DKMS when needed, and verifies that the `8188eu` kernel module loads.

> **Caution:** The installer needs root privileges. It installs packages, may stop NetworkManager, unloads or purges an existing driver, and builds kernel modules. Review the script before running it, and save your work before installing.

## Requirements

- Debian- or Ubuntu-based Linux with `apt`/`apt-get` and `dpkg`
- Root access (`sudo`)
- Internet access
- A supported RTL8188EUS USB Wi-Fi adapter
- Headers for the currently running kernel available through APT

The script installs `dkms`, `build-essential`, `git`, and the running kernel's headers. Availability and compatibility of the driver can vary by distribution, kernel version, and adapter.

## Install

Clone this repository and run the installer:

```bash
git clone https://github.com/prince4you/rtl8188eus-smart-installer.git
cd rtl8188eus-smart-installer
chmod +x smart-installer.sh
sudo ./smart-installer.sh
```

Alternatively, run it without setting the executable bit:

```bash
sudo bash smart-installer.sh
```

The script will exit if it is not run as root or cannot reach the internet. It prefers the `realtek-rtl8188eus-dkms` APT package when available; if that package is unavailable or its installation fails, it builds the driver from [aircrack-ng/rtl8188eus](https://github.com/aircrack-ng/rtl8188eus) and installs it through DKMS. If it detects an existing installation, it attempts a clean reinstall.

## Verify

After installation, check that the module is loaded and DKMS has registered it:

```bash
lsmod | grep '^8188eu'
dkms status
```

To inspect wireless interfaces:

```bash
ip -brief link
```

A reboot may be needed if the Wi-Fi interface does not appear immediately.

## Troubleshooting

- **No internet:** Connect using another network method, then rerun the installer.
- **Kernel headers unavailable:** Ensure APT has repositories configured for your running kernel and that `linux-headers-$(uname -r)` is available.
- **Module cannot be unloaded:** Disconnect from Wi-Fi and rerun the installer.
- **Module build or load fails:** Check the output for DKMS/compiler errors and confirm that your kernel and adapter are supported by the upstream driver.

## What the script does

1. Checks root access and network connectivity.
2. Installs build prerequisites and kernel headers.
3. Detects an available APT driver package and any existing driver installation.
4. Removes an existing APT/DKMS installation when applicable.
5. Installs through APT or falls back to an upstream source build with DKMS.
6. Verifies and loads the `8188eu` module.

## License

See [LICENSE](LICENSE).
