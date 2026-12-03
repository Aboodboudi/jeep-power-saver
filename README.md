<div align="center">

# Jeep Power Saver

**Automated Personal Hotspot killer, CarPlay/process cleaner, and ultra-low-power standby manager for car-mounted jailbroken iPads.**

[![Release](https://img.shields.io/github/v/release/Aboodboudi/jeep-power-saver?style=flat-square&color=blue)](https://github.com/Aboodboudi/jeep-power-saver/releases/latest)
[![Platform](https://img.shields.io/badge/iPadOS-15%E2%80%9318%2B%20Rootless-black?style=flat-square&logo=apple)](#requirements)
[![Package](https://img.shields.io/badge/Sileo-.deb%20iphoneos--arm64-2ea44f?style=flat-square)](#step-1-install-via-sileo)
[![License](https://img.shields.io/badge/License-Personal%20Use%20Only-orange?style=flat-square)](LICENSE)

[Download Latest `.deb` (v2.2.0)](https://github.com/Aboodboudi/jeep-power-saver/releases/latest) · [Installation](#step-1-install-via-sileo) · [Shortcuts Setup](#step-2-set-up-apple-shortcuts) · [Home Screen Toggle](#step-3-add-a-home-screen-pause-icon) · [CLI Reference](#cli-reference)

</div>

---

## Overview

If you use a jailbroken iPad mounted in your car (for example, as a wireless CarPlay head unit with **Showcase**, **Share**, and **ChargeLimiter**), leaving Personal Hotspot, `BTdaemon`, and background apps running after turning off the ignition can drain your battery overnight.

**Jeep Power Saver** installs cleanly as a rootless **Sileo `.deb` package** and integrates directly with **Apple Shortcuts** to cut standby drain to near-zero when the charger disconnects—while protecting your drive from accidental shutdowns.

---

## Key Features

| Feature | Details |
| :--- | :--- |
| **Personal Hotspot Teardown** | Cleanly stops `com.apple.misd` and brings down `ap1`, `bridge100`, and `bridge0` interfaces without affecting normal Wi-Fi (`en0`) or breaking Hotspot for your next drive. |
| **Safe Full App & Process Cleaner** | Gracefully stops (`SIGTERM`, then `SIGKILL`) **Showcase**, **`CarPlay Simulator`** (`--baa-broker` & 60fps stream), **BTstack (`BTdaemon`)**, App Store apps, stock Apple apps, rootless jailbreak apps, and runaway WebKit renderers—while strictly protecting `ChargeLimiter`, `Shortcuts`, `sshd`, `SpringBoard`, `backboardd`, `launchd`, and `palera1n`/`ElleKit`. |
| **ChargeLimiter 80% Safeguard** | Reads `AppleSmartBattery` via `ioreg`: if `ChargeLimiter` pauses charging at 80% while external power is still connected (`ExternalConnected = Yes`), sleep is automatically aborted so CarPlay never disconnects mid-drive. |
| **15-Second Ignition Grace Delay** | Ignores brief voltage dips or quick engine restarts before shutting anything down. |
| **One-Tap Home Screen Pause Mode** | Built-in `jeep-power toggle` command lets you pause Car OFF Auto-Sleep whenever you want to use the iPad off the charger, and automatically re-arms when plugged back in. |
| **Day / Night Brightness & Drain Logs** | Logs parked duration, overnight battery drain percentage, and battery temperature, and returns automatic Day (`85%`) / Night (`25%`) brightness on wake. |

---

## How It Works

```mermaid
flowchart TD
    A["Car Turns OFF (Charger Disconnected)"] --> B["Apple Shortcut runs: jeep-power sleep --delay 15"]
    B --> C{"Paused by user?"}
    C -- Yes --> Z1["Return ABORTED_PAUSED (Do Nothing)"]
    C -- No --> D["Wait 15s Grace Period"]
    D --> E{"Car restarted OR ChargeLimiter paused at 80%?"}
    E -- Yes --> Z2["Return ABORTED_* (Keep CarPlay Running)"]
    E -- No --> F["Stop Personal Hotspot (ap1 / bridge100 / misd)"]
    F --> G["Stop Showcase, BTdaemon & All User/Stock Apps"]
    G --> H["Return SLEEP_OK"]
    H --> I["Shortcuts: Pause Media, Hotspot OFF, Airplane ON, Wi-Fi/BT OFF, Low Power ON, 10% Brightness, Lock Screen"]
```

---

## Requirements

- Jailbroken iPad running a **rootless** jailbreak (**palera1n** / **Dopamine**, `iphoneos-arm64`, iPadOS 15–18+)
- **Sileo** package manager
- Dependencies *(installed automatically by Sileo with the `.deb`)*:
  - `openssh-server` (for local `127.0.0.1:2222` SSH execution from Apple Shortcuts, even in Airplane Mode)
  - `iokittools` (for `ioreg` battery hardware & temperature checks)
  - `network-cmds` (for `ifconfig` hotspot interface teardown)

---

## Step 1: Install via Sileo

1. On your iPad, open **Safari** and download the latest `.deb` from the **[Releases page](https://github.com/Aboodboudi/jeep-power-saver/releases/latest)**:
   - Direct link: [`com.jeep.powersaver_2.2.0_iphoneos-arm64.deb`](https://github.com/Aboodboudi/jeep-power-saver/releases/download/v2.2.0/com.jeep.powersaver_2.2.0_iphoneos-arm64.deb)
2. Open the downloaded file in **Files** → tap **Share** → **Open in Sileo** → tap **Get / Install**.
   - Sileo automatically installs `openssh-server`, `iokittools`, and `network-cmds`.
3. *(First-time palera1n SSH setup)* Open **NewTerm** on your iPad and set your `root` password so Shortcuts can connect over local SSH:
   ```sh
   export PATH="/var/jb/usr/local/bin:/var/jb/usr/sbin:/var/jb/usr/bin:/var/jb/bin:$PATH"
   sudo passwd root
   ```

---

## Step 2: Set Up Apple Shortcuts

Open **Shortcuts** → **Automation** tab → tap **`+`**.

### Automation A: Car OFF (Charger Disconnected)
1. Trigger: **Charger** → **Is Disconnected** → **Run Immediately** *(turn **Notify When Run** OFF)* → **Next** → **New Blank Automation**.
2. Add these actions in order:
   1. **Run Script Over SSH**
      - **Host:** `127.0.0.1` | **Port:** `22` | **User:** `root` *(type it so it turns bright white)* | **Password:** *(your `root` password)* | **Input:** *(leave empty)*
      - **Script:**
        ```sh
        /var/jb/usr/local/bin/jeep-power sleep --delay 15
        ```
   2. **If** *(tap `Shell Script Result` → **Type** → **Text**)* **contains** `SLEEP_OK`
      - **Play/Pause** → **Pause**
      - **Set Personal Hotspot** → **Off** *(if available on your iPad; `jeep-power` also stops Hotspot at the OS level)*
      - **Set Airplane Mode** → **On**
      - **Set Wi-Fi** → **Off**
      - **Set Bluetooth** → **Off**
      - **Set Cellular Data** → **Off** *(Cellular iPads only)*
      - **Set Low Power Mode** → **On**
      - **Set Brightness** → **10%** *(readable in daylight if unlocked; locking turns the backlight completely off)*
      - **Set Volume** → **0%**
      - **Go to Home Screen** *(optional, cleanly clears foreground app)*
      - **Lock Screen**
   3. **End If**
3. Tap **Done**.

### Automation B: Car START (Charger Connected)
1. Trigger: **Charger** → **Is Connected** → **Run Immediately** *(turn **Notify When Run** OFF)* → **Next** → **New Blank Automation**.
2. Add these actions in order:
   1. **Set Low Power Mode** → **Off**
   2. **Set Airplane Mode** → **Off**
   3. **Set Wi-Fi** → **On**
   4. **Set Bluetooth** → **On**
   5. **Set Personal Hotspot** → **On** *(optional, if needed for Showcase/Share)*
   6. **Wait** → `2 seconds`
   7. **Run Script Over SSH**
      - **Host:** `127.0.0.1` | **Port:** `22` | **User:** `root` | **Password:** *(your `root` password)*
      - **Script:**
        ```sh
        /var/jb/usr/local/bin/jeep-power wake
        ```
   8. **Set Brightness** → `80%` *(or use Shell Script Result / 100 for automatic 85% Day / 25% Night)*
   9. **Open App** → **Showcase**
3. Tap **Done**.

---

## Step 3: Add a Home Screen Pause Icon

Want to use your iPad without a charger? Create a 1-tap toggle icon on your Home Screen:

1. In **Shortcuts** → **Shortcuts** tab → tap **`+`** → name it **`Car Sleep Toggle`**.
2. Add **Run Script Over SSH** (`127.0.0.1`, port `22`, user `root`, your `root` password):
   ```sh
   /var/jb/usr/local/bin/jeep-power toggle
   ```
3. Add **If** *(tap `Shell Script Result` → **Type** → **Text**)* **contains** `PAUSED`:
   - **Set Low Power Mode** → **Off**
   - **Set Airplane Mode** → **Off**
   - **Set Wi-Fi** → **On**
   - **Set Bluetooth** → **On**
   - **Set Brightness** → **50%**
   - **Show Notification** → `Car Auto-Sleep PAUSED (safe to use without charger)`
4. **Otherwise**:
   - **Show Notification** → `Car Auto-Sleep ARMED (will save power when unplugged)`
5. **End If** → tap **Share** → **Add to Home Screen**.

> Tapping **Car Sleep Toggle** works before unplugging, during the 15-second countdown, or after sleep. Whenever you plug the iPad back into your car charger later, `jeep-power wake` automatically re-arms Car OFF protection.

---

## CLI Reference

Run any command via **NewTerm** or SSH:

```sh
# Check mode (ARMED/PAUSED), battery, temp, Hotspot/Showcase/BTdaemon & logs
/var/jb/usr/local/bin/jeep-power status

# Toggle Pause / Armed mode
/var/jb/usr/local/bin/jeep-power toggle

# Safe dry-run preview (shows what would be stopped without killing anything)
/var/jb/usr/local/bin/jeep-power sleep --dry-run

# Immediately turn off Personal Hotspot only
/var/jb/usr/local/bin/jeep-power hotspot-off

# Force immediate sleep cleanup (skips delay & charger check)
/var/jb/usr/local/bin/jeep-power sleep --force
```

---

## Extra iPad Settings for Minimum Overnight Drain

- **Settings → General → Background App Refresh** → **Off**
- **Settings → Display & Brightness → Auto-Lock** → **2 Minutes**
- **Settings → Privacy & Security → Location Services → System Services** → disable **Significant Locations** & **iPad Analytics**

---

## Building the `.deb` (Maintainer Only)

On Windows PowerShell (zero external dependencies required):

```powershell
.\build_sileo_deb.ps1
```

---

## License & Ownership

Copyright © 2026 **Aboodboudi**. All rights reserved.

This project is publicly available for **free personal use**. You may download and install it on your own device, however **modifying, altering, or redistributing modified versions of the source code is not permitted without explicit permission from the author**. See [`LICENSE`](LICENSE) for full terms.
