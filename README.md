<p align="center">
  <img src="6b79880d-2841-418c-9c7a-89643d82feff.png" alt="RTL8188EUS Smart Installer">
</p>

<h1 align="center">📡 RTL8188EUS SMART INSTALLER 📡</h1>

<p align="center">
  <b>🚀 A SMART DRIVER INSTALLER FOR REALTEK RTL8188EUS USB Wi-Fi ADAPTERS 🚀</b>
  <br>
  <strong>"DETECT. INSTALL. VERIFY. REINSTALL CLEANLY."</strong> 💡
</p>

---

## 🔥 **WHAT IS THIS PROJECT?**

**RTL8188EUS Smart Installer** is a Bash-based automation script for Debian and Ubuntu systems that installs or refreshes the Realtek RTL8188EUS Wi-Fi driver.

It is designed to remove repetitive setup work and handle the complete installation flow automatically.

### 🔹 **WHY USE THIS INSTALLER?**

✔️ **CHECKS YOUR SYSTEM** for root access, internet, dependencies, and existing drivers.
✔️ **USES APT FIRST** when the official DKMS package is available.
✔️ **BUILDS FROM SOURCE** automatically when APT is unavailable or fails.
✔️ **REFRESHES EXISTING INSTALLATIONS** with an APT reinstall or source fallback.
✔️ **VERIFIES THE INSTALLATION** by checking DKMS and loading the `8188eu` module.

---

## 🔧 **HOW TO USE?**

### ⚡ **STEP 1: CLONE THE REPOSITORY**

```bash
git clone https://github.com/prince4you/rtl8188eus-smart-installer.git
cd rtl8188eus-smart-installer
```

### ⚡ **STEP 2: RUN THE INSTALLER**

```bash
chmod +x smart-installer.sh
sudo ./smart-installer.sh
```

Or run it directly with Bash:

```bash
sudo bash smart-installer.sh
```

🎯 **THAT'S IT — THE SCRIPT HANDLES DETECTION, INSTALLATION, AND VERIFICATION!**

Useful options:

```bash
sudo ./smart-installer.sh --check
sudo ./smart-installer.sh --dry-run
sudo ./smart-installer.sh --source
./smart-installer.sh --help
```

- `--check` reports system, package, module, and USB status without making changes.
- `--dry-run` performs preflight checks and shows which installation method would be used.
- `--source` skips APT and builds the upstream GitHub source with DKMS.

---

## 🚀 **FEATURES & HIGHLIGHTS**

✅ **SMART DRIVER DETECTION** – Detects installed APT and DKMS driver versions.
✅ **APT SUPPORT** – Prefers `realtek-rtl8188eus-dkms` when available.
✅ **SOURCE-FALLBACK BUILD** – Builds from [aircrack-ng/rtl8188eus](https://github.com/aircrack-ng/rtl8188eus) using DKMS.
✅ **REFRESH REINSTALL** – Reinstalls the available APT package or rebuilds the source fallback.
✅ **MODULE VERIFICATION** – Confirms that `8188eu` is present and loaded.
✅ **BEGINNER FRIENDLY** – Clear status messages and helpful error output.

---

## 🖥️ **REQUIREMENTS**

- Debian- or Ubuntu-based Linux distribution
- `apt` / `apt-get` and `dpkg`
- Internet access
- Root privileges with `sudo`
- A supported RTL8188EUS USB Wi-Fi adapter
- Kernel headers for the currently running kernel

The script automatically installs `dkms`, `build-essential`, `git`, and `linux-headers-$(uname -r)`.

> Compatibility may vary depending on your distribution, kernel version, and USB adapter.

---

## 🔍 **VERIFY THE INSTALLATION**

Check whether the kernel module is loaded:

```bash
lsmod | grep '^8188eu'
```

Check the DKMS registration:

```bash
dkms status
```

Display wireless network interfaces:

```bash
ip -brief link
```

If the wireless interface does not appear immediately, restart your system and verify again.

---

## 🛠️ **WHAT THE SCRIPT DOES**

1. Checks root access and internet connectivity.
2. Installs build dependencies and matching kernel headers.
3. Detects an available APT package and existing driver installation.
4. Stops NetworkManager and unloads the old module when needed.
5. Reinstalls through APT or falls back to an upstream source build.
6. Registers the module with DKMS and loads it.
7. Verifies the module and reports available wireless interfaces.

---

## ⚠️ **IMPORTANT NOTE**

🚨 **THE INSTALLER CHANGES SYSTEM PACKAGES AND KERNEL MODULES!**

- It requires administrator privileges.
- It may stop or restart NetworkManager.
- It may unload an existing RTL8188EUS driver module.
- It builds and installs a kernel module with DKMS.

Save your work before running the script. Review the source if you have any doubts, and disconnect from Wi-Fi before uninstalling or reinstalling the module.

---

## 🧰 **QUICK TROUBLESHOOTING**

- **No internet:** Connect through another network method, then rerun the script.
- **Headers unavailable:** Confirm your APT repositories provide `linux-headers-$(uname -r)`.
- **Module cannot be unloaded:** Disconnect from Wi-Fi and rerun the installer.
- **No wireless interface:** Reboot, then check `lsmod`, `dkms status`, and `dmesg`.
- **Build fails:** Verify kernel compatibility and inspect the DKMS/compiler output.

---

## 💜 **OPEN SOURCE & COMMUNITY**

We believe useful tools should remain open, understandable, and accessible.

This project is maintained for learning, experimentation, testing, and Linux Wi-Fi driver support.

**KEEP EXPLORING. KEEP LEARNING. KEEP BUILDING.** 🚀

---

## 📄 **LICENSE**

See [LICENSE](LICENSE) for license information.
