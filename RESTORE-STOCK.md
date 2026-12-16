# Reverting OnePlus Nord 2T (`CPH2399EEA` / `OP557AL1`) Back to Stock OxygenOS

The extracted stock partition images in `stock/extracted/` come from the official Full OTA package:
- **Version:** `CPH2399_14.0.0.3102(EX01)` (`CPH2399_11.F.54_2540_202610281146`, Android 14, `2026-10-01` security patch)
- **Archive:** `stock/CPH2399_14.0.0.3001_full_ota.zip`

## 1. Boot into Bootloader (`fastboot`)
From Android (with USB debugging enabled) or powered off (hold **Volume Down + Power**):

```bash
FASTBOOT="${FASTBOOT:-fastboot}"
adb reboot bootloader
$FASTBOOT devices
```

## 2. Restore Stock `vbmeta*` Partitions (With Verification Enabled)
Do **not** pass `--disable-verity` or `--disable-verification` when restoring stock:

```bash
$FASTBOOT flash vbmeta_a stock/extracted/vbmeta.img
$FASTBOOT flash vbmeta_system_a stock/extracted/vbmeta_system.img
$FASTBOOT flash vbmeta_vendor_a stock/extracted/vbmeta_vendor.img
```

## 3. Enter `fastbootd` and Restore Logical Partitions in `super`
```bash
$FASTBOOT reboot fastboot
$FASTBOOT getvar is-userspace   # Must say: yes
```

Recreate `product_a` and `system_ext_a` (which were deleted for the GSI), then flash the stock images:

```bash
$FASTBOOT create-logical-partition product_a 0
$FASTBOOT create-logical-partition system_ext_a 0

$FASTBOOT flash system_a stock/extracted/system.img
$FASTBOOT flash system_ext_a stock/extracted/system_ext.img
$FASTBOOT flash product_a stock/extracted/product.img
```

*(If you also modified `boot_a`, `vendor_boot_a`, `vendor_a`, or `odm_a`, flash those from `stock/extracted/` as well.)*

## 4. Wipe Userdata and Reboot
```bash
$FASTBOOT -w
$FASTBOOT reboot
```

> [!CAUTION]
> **Do NOT re-lock the bootloader (`fastboot flashing lock`) until stock OxygenOS has booted cleanly and you have verified that every modified partition (`vbmeta*`, `system`, `system_ext`, `product`, `boot`) is 100% stock.** Re-locking on a mismatched partition on MediaTek OnePlus devices can cause a hard brick.
