# Changelog

All notable changes to **Jeep Power Saver** are documented in this file.

## [2.2.0] - 2026-12-03
### Fixed
- Removed all `awk` dependencies across every script (`jeep-power`, `jeep_sleep.sh`, `jeep_wake.sh`, `jeep_status.sh`) so process killing and `ioreg` battery/temperature/ChargeLimiter checks work out of the box on Procursus/palera1n rootless without installing `gawk`.
- Added explicit targeting for Showcase's spawned **`CarPlay Simulator`** and **`--baa-broker`** processes plus resolved `/private/preboot/.../procursus/Applications/*.app/` paths.
- Skipped log trimming during `--dry-run` and moved temp reads to `/tmp` so running `jeep-power status` as `mobile` prints zero permission warnings.
- Updated README to reflect Procursus OpenSSH default **Port `22`**, `sudo passwd root` setup, and Shortcuts `Type → Text` + `contains` matching.

## [2.1.0] - 2026-11-30
### Added
- `jeep-power toggle`, `pause`, `resume`, and `is-paused` commands for one-tap Home Screen control when using the iPad without a charger.
- Pre-delay and post-delay pause checks in `jeep_sleep.sh` (`ABORTED_PAUSED`).
- Automatic re-arming of Car OFF Auto-Sleep in `jeep_wake.sh` when plugged back into the charger.
- Mode display (`ARMED` / `PAUSED`) in `jeep_status.sh`.
- Updated brightness guidance to `10%` for daylight readability while keeping zero power usage once locked.

## [2.0.0] - 2026-11-30
### Added
- Packaged as a rootless **Sileo `.deb`** (`com.jeep.powersaver`, `iphoneos-arm64`) with automatic Procursus dependency installation (`openssh-server`, `iokittools`, `network-cmds`).
- Unified CLI `/var/jb/usr/local/bin/jeep-power` with `sleep`, `wake`, `hotspot-off`, and `status`.
- OS-level Personal Hotspot teardown (`ap1`, `bridge100`, `bridge0`, and `com.apple.misd`).
- Expanded safe app & process cleanup covering App Store apps, stock Apple apps, rootless jailbreak apps, `Showcase`, `BTdaemon` (`BTstack`), and WebKit renderers.
- ChargeLimiter 80% pause safeguard (`ExternalConnected` check via `ioreg`) and 15-second ignition grace delay.
- Automatic OpenSSH local loopback (`127.0.0.1:2222`) configuration with `sshd -t` validation and backup rollback.
