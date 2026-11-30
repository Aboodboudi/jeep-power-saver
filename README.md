# Jeep Power Saver for Jailbroken iPad 7 (Sileo Package)

Installable **Sileo `.deb` package** (`com.jeep.powersaver_2.1.0_iphoneos-arm64.deb`) for your rootless `palera1n` iPad 7 (iPadOS 18.x) with **Showcase**, **Share**, and **ChargeLimiter**.

When you turn off the car (charger disconnected), it switches off **Personal Hotspot**, stops **Showcase / BTdaemon**, kills **all background user, stock, and jailbreak apps**, and hands back to Apple Shortcuts to shut down all radios and lock the screen for ultra-low parked battery drain.

---

## What It Does Automatically

### When Car Turns OFF (Charger Disconnected)
1. Waits **15 seconds** (grace delay for brief ignition restarts / voltage dips).
2. **Aborts safely** if:
   - The car started back up during the 15 seconds, **OR**
   - **`ChargeLimiter` paused charging at 80%** while the car is still running (`ExternalConnected = Yes`) — so CarPlay never disconnects while driving!
3. **Switches off Personal Hotspot** at the OS level:
   - Brings down `ap1`, `bridge100`, and `bridge0` hotspot interfaces (without touching normal Wi-Fi `en0`).
   - Cleanly stops `com.apple.misd` (Apple Mobile Internet Sharing daemon used by Hotspot & **Share**).
4. **Kills all power-consuming processes & apps**:
   - Stops **Showcase** and **BTstack (`BTdaemon`)**.
   - Closes all App Store / sideloaded apps, rootless jailbreak apps (Sileo, Zebra, Filza, NewTerm, etc.), stock Apple apps (Safari, Maps, Music, Photos, Mail, Settings, etc.), and runaway WebKit renderers.
   - **Never touches** `ChargeLimiter`, `Shortcuts`, `sshd`, `SpringBoard`, `backboardd`, `launchd`, or `palera1n` / `ElleKit`.
5. Returns `SLEEP_OK` so Apple Shortcuts pauses media, turns **Personal Hotspot OFF**, **Airplane Mode ON**, **Wi-Fi OFF**, **Bluetooth OFF**, **Low Power Mode ON**, **Brightness 0%**, **Volume 0%**, and **Locks the Screen**.

### When Car Starts (Charger Connected)
1. Apple Shortcuts turns **Low Power Mode OFF**, **Airplane Mode OFF**, **Wi-Fi ON**, **Bluetooth ON**, and (optionally) **Personal Hotspot ON**.
2. Runs `jeep-power wake` to cancel any pending sleep, log overnight battery drain & temperature, and return automatic **Day (85%) / Night (25%)** brightness.
3. Opens **Showcase** automatically so wireless CarPlay connects hands-free.

---

## Step 1: Install the `.deb` in Sileo (Recommended)

1. Transfer **`com.jeep.powersaver_2.1.0_iphoneos-arm64.deb`** to your iPad (or download it from GitHub Releases in Safari).
2. On your iPad, open the **Files** app, find `com.jeep.powersaver_2.1.0_iphoneos-arm64.deb`, tap it → **Share** → **Open in Sileo**.
3. Tap **Get / Install** in Sileo.
   - Sileo automatically installs the required dependencies (`openssh-server`, `iokittools`, `network-cmds`).
   - The package's installer automatically configures OpenSSH local loopback (`127.0.0.1` port `2222`) for Apple Shortcuts while keeping normal port `22` working.

> **Rebuild `.deb` after edits (on Windows):** Run `.\build_sileo_deb.ps1` in PowerShell.

---

## Step 2: Create the 2 Apple Shortcuts Automations (on iPad)

Open **Shortcuts** → **Automation** tab → tap **`+`**.

### Automation A: Car OFF (Hotspot Off + Kill Everything + Deep Sleep)
1. Trigger: **Charger** → **Is Disconnected** → **Run Immediately** (turn **Notify When Run** OFF) → **Next** → **New Blank Automation**.
2. Add these actions in order:
   1. **Run Script Over SSH**
      - **Host:** `127.0.0.1`
      - **Port:** `2222`
      - **User:** `root`
      - **Password:** *(your iPad root password set in palera1n/Sileo)*
      - **Script:**
        ```sh
        /var/jb/usr/local/bin/jeep-power sleep --delay 15
        ```
   2. **If** *(Shell Script Result)* **is** `SLEEP_OK`
      - **Play/Pause** → **Pause**
      - **Set Personal Hotspot** → **Off** *(add this if shown on your iPad; `jeep-power` also kills Hotspot at the OS level)*
      - **Set Airplane Mode** → **On**
      - **Set Wi-Fi** → **Off**
      - **Set Bluetooth** → **Off**
      - **Set Cellular Data** → **Off** *(Cellular iPads only)*
      - **Set Low Power Mode** → **On**
      - **Set Brightness** → **10%** *(readable in daylight if unlocked; locking the screen turns the display completely off anyway)*
      - **Set Volume** → **0%**
      - **Lock Screen**
   3. **End If**
3. Tap **Done**.

---

### Automation B: Car START (Wake + Radios On + Open Showcase)
1. Trigger: **Charger** → **Is Connected** → **Run Immediately** (turn **Notify When Run** OFF) → **Next** → **New Blank Automation**.
2. Add these actions in order:
   1. **Set Low Power Mode** → **Off**
   2. **Set Airplane Mode** → **Off**
   3. **Set Wi-Fi** → **On**
   4. **Set Bluetooth** → **On**
   5. **Set Personal Hotspot** → **On** *(optional — if shown and needed for Showcase/Share)*
   6. **Wait** → `2 seconds`
   7. **Run Script Over SSH**
      - **Host:** `127.0.0.1`
      - **Port:** `2222`
      - **User:** `root`
      - **Password:** *(your iPad root password)*
      - **Script:**
        ```sh
        /var/jb/usr/local/bin/jeep-power wake
        ```
   8. **Set Brightness** → *(set to **80%**, or use Shell Script Result / 100 for auto Day 85% / Night 25%)*
   9. **Open App** → **Showcase**
3. Tap **Done**.

---

## Step 3: Add a Home Screen Icon to Pause Car Sleep (Use iPad Without Charger)

Create a regular shortcut (in the **Shortcuts** tab, tap **`+`**), name it **`Car Sleep Toggle`**, and add:

1. **Run Script Over SSH** (`127.0.0.1`, port `2222`, user `root`, your password):
   ```sh
   /var/jb/usr/local/bin/jeep-power toggle
   ```
2. **If** *(Shell Script Result)* **is** `PAUSED`
   - **Set Low Power Mode** → **Off**
   - **Set Airplane Mode** → **Off**
   - **Set Wi-Fi** → **On**
   - **Set Bluetooth** → **On**
   - **Set Brightness** → **50%**
   - **Show Notification** → `Car Auto-Sleep PAUSED (safe to use without charger)`
3. **Otherwise**
   - **Show Notification** → `Car Auto-Sleep ARMED (will save power when unplugged)`
4. **End If**

Then tap the **Share icon** (or `v` next to the name) → **Add to Home Screen**!
- Tap the icon **before unplugging** (or **during the 15-second countdown**) to keep the iPad awake without a charger.
- Whenever you plug the iPad back into the car charger later, Car OFF Auto-Sleep **automatically re-arms itself** so you can never accidentally forget.

---

## Step 4: CLI Commands & Testing

Open **NewTerm** (or SSH into your iPad) anytime:

```sh
# View mode (ARMED/PAUSED), battery, temp, Hotspot/Showcase/BTdaemon status & logs
/var/jb/usr/local/bin/jeep-power status

# Toggle Pause/Armed mode (same as the Home Screen icon)
/var/jb/usr/local/bin/jeep-power toggle

# Preview everything that would be stopped (safe dry run)
/var/jb/usr/local/bin/jeep-power sleep --dry-run

# Switch off Personal Hotspot immediately (standalone)
/var/jb/usr/local/bin/jeep-power hotspot-off

# Force immediate full sleep cleanup (skip 15s delay & charger check)
/var/jb/usr/local/bin/jeep-power sleep --force
```

## Extra iPad Settings for Minimum Overnight Drain
- **Settings → General → Background App Refresh** → **Off**
- **Settings → Display & Brightness → Auto-Lock** → **2 Minutes**
- **Settings → Privacy & Security → Location Services → System Services** → disable **Significant Locations** & **iPhone/iPad Analytics**
