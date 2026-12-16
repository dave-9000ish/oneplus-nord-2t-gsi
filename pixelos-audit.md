# PixelOS 17 GSI Audit — OnePlus Nord 2T (`CPH2399EEA` / `OP557AL1`)

- **OS:** Android 17 (`SDK 37`), PixelOS GSI (`CP2A.260605.016`)
- **Security Patch:** OS `2026-11-01` | Vendor `2026-10-01` (`CPH2399_14.0.0.3102` aligned) | Google Play System Update `2026-05-01`
- **Kernel:** `4.19.191+` (`aarch64`), VNDK `31`, EXT4 raw system image

---

## 1. Phh Treble Settings (`me.phh.treble.app`)

### Oppo features
- **Enable DT2W:** `true` (ON)
- **Enable game mode:** `false`
- **Enable USB OTG:** `false`
- **Enable DC Diming:** `false`

### Doze features
- **Enable Handwave gesture:** `false`
- **Enable out-of-pocket gesture:** `false`

### Misc features (notable toggles & current state)
- **Universal legacy-kernel BPF fallback:** `true` *(ON — keeps Wi-Fi/internet working on kernel 4.19)*
- **Use System Wide BT HAL:** `true`
- **Patch SMSC:** `true`
- **Enable Securize:** `true`
- **Expose Aux cameras:** `false` *(currently only `1x` main + front camera are exposed)*
- **Force display 5G network:** `false`
- **Dynamic FPS / Force FPS:** `false`
- **Mediatek GED KPI support:** `false`
- **Rotation perf hint instead of touch (MediaTek):** `false`
- **Activity animation performance override:** `false`
- **Treat virtual sensors as real:** `false`
- **Disable FUSE storage layer / Force software codecs / Force Enable Camera2API HAL3:** `false`
- Also present: Display/status-bar padding, rounded corners, Render Engine/UI/Blur, Scroll Boost, Force alternative backlight scale, Bluetooth workarounds, Allow binder thread on incoming calls, Automatically restart RIL, Debug Sensors.

### IMS features
- **Create IMS APN**, **Install IMS APK for MediaTek R+ vendor**
- **Use the AOSP IMS stack / Request IMS network / Force the presence of 4G Calling setting:** `false`

### Customization features & Audio effects
- **Customization:** System UI Tuner, Pointer type, Accent color, Icon shape, Icon pack, Font family.
- **Audio effects:** `oppo_audiox_sw_effects` (OFF), AOSP Dynamics Processing / Loudness Enhancer / Downmix / Visualizer, NXP Reverb / Volume / Equalizer / Virtualizer / Dynamic Bass Boost (all OFF).

---

## 2. Android & PixelOS Settings Highlights

- **Display:** `90 Hz (Adaptive)`, `LiveDisplay`, `Colours: Boosted`, `Adaptive brightness`, `Tap to sleep`, `Wake on plug`, `Full screen apps` (notch override).
- **Sound:** Standard Pixel volume sliders, `Live Caption`, `Now Playing`, vibration/system sounds.
- **Security & Privacy:** Identity Check, Private space, Device unlock (PIN/Pattern/Password; **optical in-display fingerprint fixed via Magisk module**).

---

## 3. Hardware & Subsystem Diagnostics

| Subsystem | Status | Details |
|---|---|---|
| **Wi-Fi** | Working | **Wi-Fi 6 (`11ax`)**, 5 GHz (`5240 MHz`), `960 Mbps` link speed (max `1200 Mbps`), RSSI `-45 dBm` |
| **Bluetooth** | Working | `ON`, 0 crashes, A2DP + BLE ready (verified with Pixel Buds) |
| **NFC** | Working | `mState=on`, `mEnableHostRouting=true`, `oplusnfc_aidl_hal_service` + `nqnfc_1_2_hal_service` running |
| **GNSS / GPS** | Working | `gps`, `network`, and `fused` location providers active |
| **Sensors** | Working | All **27** hardware sensors running (`bmi2xy` accel/gyro, `mmc5603` mag, `tcs3701` prox/light, `OIS`, `rear_als`, `sx933x` SAR) |
| **Audio & Vibrator** | Working | 48 kHz / 32-bit PCM speaker output; `AudioVibratorInfo` (150 Hz resonant frequency, qFactor 11) |
| **Alert Slider** | **Fixed (Magisk)** | `service.sh` polls `/proc/tristatekey/tri_state` every `0.4s` and switches Silent / Vibrate / Normal with haptic feedback |
| **Camera** | **Working (1× + 0.5× UW + Front)** | **6** camera devices detected; Aperture live viewfinders verified for `1×` Main, `0.5×` Ultrawide (Camera 2), and Front with `persist.sys.phh.include_all_cameras=true` + `com.nord2t.aperture.overlay` hiding 2MP mono Camera 3 |
| **In-Display Fingerprint** | **Fixed (Magisk)** | `anc.hal.so` `WaitHbmReady` shim + `[540, 2130, 115]` framework overlay + `#ffffffff` SystemUI white light + Settings footer overlay + `service.sh` HBM watchdog |
| **Cellular / SIM** | Working (LTE + 5G NSA ready) | Physical SIM slot 1 loaded cleanly on baseband `MOLY.NR15.R3.TC16.PR6.SP.V8.P72`; CS + PS `IN_SERVICE` (LTE Band 1 20 MHz, `isNrAvailable=true`, `isEnDcAvailable=true`, `ccmni0..18` present) |
| **IMS / VoLTE** | **Bound (`com.mediatek.ims`)** | `vendor.mediatek.hardware.mtkradioex@3.0::IMtkRadioEx/imsSlot1` present; `com.mediatek.ims/.MtkDynamicImsService` binds cleanly (`MMTEL` / `EMERGENCY_MMTEL`, `state=READY`, 0 crashes after `sepolicy.rule` fix) with `persist.sys.phh.ims.mtk=true` + `me.phh.treble.overlay.mtkims_telephony` enabled (live VoLTE registration pending local non-roaming SIM) |
| **Adaptive Brightness** | **Fixed (Overlay)** | `config_displayLightSensorType=android.sensor.wise_light` binds `DisplayPowerController` to `tcs3701 LIGHT` (`type=65627`), live lux verified |
| **Video Codecs & DT2W** | **Fixed (Magisk)** | Hardware `c2.mtk.av1/avc/hevc.decoder` active; DT2W fixed via `touchpanel.kl` (`key 62 WAKEUP`) + `double_tap_enable=1` + `double_tap_enable_indep=2` (`FTS_REG_GESTURE_CONFIG1=0x50` on suspend) when `persist.sys.phh.oppo.dt2w=1` |
| **Battery Charge Limit** | **Supported (Magisk)** | `service.sh` enforces `persist.sys.nord2t.charge_limit` (e.g. `80%`, `5%` hysteresis, gated on `usb/online` or `ac/online`) via `/sys/class/oplus_chg/battery/mmi_charging_enable` (`MP2650` NVDC bypass: `0 mA` battery current while `usb/online=1`) |
| **UI / SurfaceFlinger** | **Tuned (Phh Settings)** | `skiaglthreaded` + `skiavk` (`ro.hwui.use_vulkan=1`) + `background_blur=disabled` + `scroll_boost=true` (`ro.surface_flinger.uclamp.min=135`); SystemUI shade jank dropped from `21.76%` (`p90=48ms`) to `1.54%`–`2.37%` (`1 ms` p50 GPU) |
| **Memory & Storage I/O** | **Tuned (Magisk)** | `service.sh` initializes `4 GB` `lz4` zRAM (`4095 MB` swap) and switches UFS `sda`/`sdb`/`sdc` queues from `cfq` to `deadline` (`128 KB` read-ahead) |
| **Widevine DRM** | Not queried via `media.drm` | `media.drm` service not registered under that name (`drm.drmManager` present) |
| **Crashes** | Clean after disabling Private Compute | Only `com.google.android.as.oss` crashed (expected on non-Pixel vendor; resolved by disabling it) |
