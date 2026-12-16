# OnePlus Nord 2T (`CPH2399`) — PixelOS 17 GSI Hardware Fixes

Magisk module, RRO overlays, and reproducible binary patcher to fix the **optical in-display fingerprint sensor (FOD / UDFPS)** and **physical Alert Slider** on the **OnePlus Nord 2T (`CPH2399EEA` / `OP557AL1`)** running an AOSP/PixelOS Android 17 GSI.

## Tested Environment
- **Device:** OnePlus Nord 2T (`CPH2399EEA`, `OP557AL1`, MediaTek Dimensity 1300 / `MT6893`, kernel `4.19.191+`)
- **Vendor / ODM base:** `CPH2399_14.0.0.3102(EX01)` (`2026-10-01` vendor patch)
- **GSI:** `PixelOS-17.0-GSI_treble_arm64-ab-GAPPS-20261207.img` (Android 17, `2026-11-01` OS patch)
- **Root:** Magisk v31.1

---

## What This Fixes

### 1. Optical In-Display Fingerprint (`JIIOV JV0301` / `anc.hal.so`)
Stock `anc.hal.so` blocks waiting for an Oplus SurfaceFlinger HBM layer event that does not exist on AOSP GSIs (`wait hbm event is time out`), and AOSP's default sensor position/color do not match the Nord 2T hardware. This repo resolves all four pieces:

1. **`WaitHbmReady` binary shim (`scripts/patch_anc_hal.py`):**
   - Patches `WaitHbmReady` in `/odm/lib64/anc.hal.so` at offset `0x1652C` (12 bytes) to call `usleep(131072)` and return `0`, bind-mounted at boot via `magisk-module/post-fs-data.sh`.
   - Allows `ANC_HAL` to proceed once kernel HBM + SystemUI illumination are active.
2. **Kernel HBM & dimlayer trigger (`magisk-module/system/bin/phh-prop-handler.sh` + `service.sh`):**
   - Drives `/sys/kernel/oplus_display/dimlayer_bl_en`, `/sys/kernel/oplus_display/hbm`, and `/sys/kernel/oplus_display/oplus_notify_fppress` on `sys.phh.oplus.fppress`.
   - Runs a `~2.8s` HBM safety-reset watchdog inside `magisk-module/service.sh` (avoiding background subshells in `phh-prop-handler.sh`, which Android `init` `SIGKILL`s when `exec` exits).
3. **Hardware coordinates & white optical illumination (`udfps-overlay/` + `udfps-systemui-overlay/`):**
   - Sets `config_udfps_sensor_props` to `[540, 2130, 115]` (`1080x2400` panel).
   - Sets `config_udfpsColor` and `udfps_icon_pressed.png` to opaque pure white (`#ffffffff`) — required by `JV0301` calibration and anti-spoofing/liveness (`algo_status`).
4. **Settings Enrollment UI (`settings-overlay/`):**
   - Shifts and shrinks the Glif Expressive footer bar ("Do it later" button) to the right of the sensor (`suc_footer_bar_button_align_end=true`, `padding_start=220dp`, `min_height=28dp`) so it no longer covers the fingerprint icon during enrollment.

### 2. Physical Alert Slider (`magisk-module/service.sh`)
- Polls `/proc/tristatekey/tri_state` every `0.4s` using shell builtins and switches ringer mode (`1` -> Silent, `2` -> Vibrate + haptic, `3` -> Normal + haptic) via `/system/bin/cmd`.

### 3. Battery Charge Limit / Bypass Mode (`magisk-module/service.sh`)
- Controlled via `persist.sys.nord2t.charge_limit` (e.g. `80` pauses charging at `80%` and resumes at `75%` with `5%` hysteresis; `0` or unset disables the limit).
- Drives `/sys/class/oplus_chg/battery/mmi_charging_enable` (`0` = pause battery charging via `MP2650` NVDC power-path bypass while keeping USB power/ADB active; `1` = resume charging).
- Toggle or disable anytime:
  ```bash
  adb shell "su -c 'setprop persist.sys.nord2t.charge_limit 80'"  # enable 80% limit
  adb shell "su -c 'setprop persist.sys.nord2t.charge_limit 0'"   # disable limit
  ```

### 4. Adaptive Brightness, Aux Cameras, DT2W, UI Smoothness & SELinux Fixes
- **Adaptive Brightness (`udfps-overlay/`):** Maps `config_displayLightSensorType` to `android.sensor.wise_light` so `DisplayPowerController` binds to the Nord 2T's `tcs3701 LIGHT` sensor (`type=65627`) instead of returning `mLightSensor=null`.
- **Ultrawide Camera (`aperture-overlay/`):** Pairs with `persist.sys.phh.include_all_cameras=true` (*Expose Aux cameras* in Phh Treble Settings) to expose the `0.6x` / `.5x` Ultrawide (`Camera 2`), `1x` Main, and Front cameras in Aperture while hiding the 2MP mono/depth sensor (`config_ignoredAuxCameraIds = ["3"]`).
- **Double-Tap to Wake (`magisk-module/system/usr/keylayout/touchpanel.kl` + `phh-prop-handler.sh` + `service.sh`):**
  - Adds `touchpanel.kl` (`key 62 WAKEUP`, `key 116 POWER`) because Phh's `rw-system.sh` does not match Nord 2T's `/odm/etc/21881/flags.prop`, leaving `touchpanel` on `Generic.kl` (`key 62 F4`).
  - Writes `/proc/touchpanel/double_tap_enable_indep` (`2`, bit `1` for FocalTech Double-Tap -> `FTS_REG_GESTURE_CONFIG1` `0x50`) alongside `/proc/touchpanel/double_tap_enable` (`1`) in `phh-prop-handler.sh` and re-applies both at boot in `service.sh` when `persist.sys.phh.oppo.dt2w=1`.
- **UI / Notification Shade Smoothness (Phh Treble Settings):**
  - Set **RenderEngine backend** to `skiaglthreaded` (`persist.sys.phh.sf.renderengine.backend=skiaglthreaded`), **HWUI backend** to `skiavk` (`ro.hwui.use_vulkan=1`), **Background blur** to `disabled` (`persist.sys.phh.sf.background_blur=disabled`), and **Scroll boost** ON (`persist.sys.phh.scroll_boost=true`) to eliminate notification-shade jank during video playback (`21.76%` -> `1.54%`–`2.37%` janky frames, `1 ms` p50 GPU).
- **zRAM & UFS I/O Tuning (`magisk-module/service.sh`):**
  - Enables a **4 GB `lz4` zRAM** swap device at boot (restoring swap disabled when OxygenOS's proprietary `hybridswap` daemon is absent on GSIs).
  - Switches UFS flash queues (`sda`/`sdb`/`sdc`) from `cfq` to **`deadline`** with `128 KB` read-ahead.
- **MediaTek IMS SELinux Fix (`magisk-module/sepolicy.rule`):** Grants `allow radio vendor_mtk_radio_prop property_service set` so `com.mediatek.ims` does not crash on boot when setting `vendor.ril.imsconfig.force.notify`.

---

## Building & Installing

> **Note:** Proprietary vendor binaries (`anc.hal.so`) and compiled APKs are excluded from git. You generate them locally from your device or stock OTA.

### 1. Generate the Patched `anc.hal.so`
With your rooted Nord 2T connected over `adb` (or from an extracted stock `odm.img`):
```bash
python3 scripts/patch_anc_hal.py --pull
# or: python3 scripts/patch_anc_hal.py --input /path/to/stock/anc.hal.so
```
This verifies the stock SHA-256 (`a439a7f39fb0ed06fdd6c4300acb4e586de9e6e375034afebf01da66df3cff57`), applies the 12-byte patch, and writes `magisk-module/odm/lib64/anc.hal.so`.

### 2. Build the Overlays & Package the Magisk Module
Requires Android SDK `build-tools` (`aapt2`, `zipalign`, `apksigner`) and `adb` connected to the target GSI (to pull `framework-res.apk`, `SystemUI.apk`, and `Settings.apk` for resource linking):
```bash
./scripts/build-module.sh
```
This produces `nord2t-hardware-fix.zip`.

### 3. Flash in Magisk & Verify
1. Install `nord2t-hardware-fix.zip` in the Magisk app and reboot.
2. Verify after reboot:
   ```bash
   adb shell "su -c 'sha256sum /odm/lib64/anc.hal.so'"
   # Expected: 8b9685e54fde171a3218d2cf41734508824e20acd14da6daa175ca1dd6419c34
   adb shell cmd overlay lookup android android:array/config_udfps_sensor_props
   # Expected: 540 / 2130 / 115
   adb shell cmd overlay lookup com.android.systemui com.android.systemui:color/config_udfpsColor
   # Expected: #ffffffff
   ```
3. Enroll your fingerprint (enrolling the same thumb twice at slightly different angles improves first-try lockscreen match rate).

---

## Enabling MediaTek R+ IMS / VoLTE
- **Why not FlossIMS?** Upstream FlossIMS supports VoWiFi on MediaTek, but does **not** support cellular VoLTE on non-Samsung MediaTek devices because the modem exposes MediaTek's proprietary `vendor.mediatek.hardware.mtkradioex@3.0::IMtkRadioEx/imsSlot1` HAL.
- **Setup (`com.mediatek.ims`):**
  1. In **Phh Treble Settings > IMS features**, tap **Install IMS APK for MediaTek R+ vendor > MediaTek R+ vendor** (if Google Play Protect shows *"Unsafe app blocked"*, tap **More details > Install anyway**).
  2. Tap **Create IMS APN**, then toggle **Request IMS network** and **Force the presence of 4G Calling setting** ON (leave **Use the AOSP IMS stack** OFF).
  3. Activate both MediaTek IMS overlays via root shell and reboot:
     ```bash
     adb shell "su -c 'setprop persist.sys.phh.ims.mtk true && cmd overlay enable me.phh.treble.overlay.mtkims_telephony'"
     adb reboot
     ```
  4. Verify after reboot:
     ```bash
     adb shell "cmd overlay list | grep mtkims"
     # Expected: [x] me.phh.treble.overlay.mtkims and [x] me.phh.treble.overlay.mtkims_telephony
     adb shell "su -c 'logcat -b radio -d | grep MtkDynamicImsService'"
     # Expected: ImsServiceController bound MMTEL / EMERGENCY_MMTEL
     ```
  *(Note: actual VoLTE registration requires a carrier/SIM with VoLTE provisioned; international roaming SIMs often return `CODE_REGISTRATION_ERROR`.)*

---

## Known GSI Gotchas
- **SIM / VoLTE:** Mobile data, CS voice, and 5G NSA signaling work out of the box; see [Enabling MediaTek R+ IMS / VoLTE](#enabling-mediatek-r-ims--volte) above for VoLTE setup.
- **Play Integrity & Widevine:** Unlocked bootloader + Magisk breaks Device/Strong Play Integrity (Google Wallet/banking apps) and typically drops Widevine DRM to L3.
- **Aux Cameras:** Fixed via `aperture-overlay` + `persist.sys.phh.include_all_cameras=true` (`0.6x` Ultrawide, `1x` Main, and Front all work in Aperture; 2MP mono sensor hidden).
- **Double-Tap to Wake (DT2W):** Enable **Oppo features > Enable DT2W** (`persist.sys.phh.oppo.dt2w=1`) in Phh Treble Settings.
- **Screen-off FOD & DC Dimming:** Keep **DC Dimming** OFF in Phh Treble Settings so it does not interfere with optical HBM. Screen-on lockscreen unlock is reliable; screen-off/AOD unlock is not supported without Oplus SurfaceFlinger hooks.
- **Private Compute Services:** Disable `com.google.android.as.oss` if it crashes on non-Pixel vendor blobs.

---

## Additional Documentation
- [pixelos-audit.md](pixelos-audit.md) — Hardware & subsystem audit on PixelOS 17 GSI
- [RESTORE-STOCK.md](RESTORE-STOCK.md) — Instructions to revert back to stock OxygenOS 14
