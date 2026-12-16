#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
MOD_DIR="$ROOT_DIR/magisk-module"
OUT_ZIP="${1:-$ROOT_DIR/nord2t-hardware-fix.zip}"

find_build_tools() {
    if [[ -n "${BUILD_TOOLS:-}" && -x "$BUILD_TOOLS/aapt2" ]]; then
        echo "$BUILD_TOOLS"
        return 0
    fi
    local sdk="${ANDROID_SDK_ROOT:-${ANDROID_HOME:-$HOME/Android/Sdk}}"
    if [[ -d "$sdk/build-tools" ]]; then
        local latest
        latest="$(ls -1d "$sdk/build-tools"/* 2>/dev/null | sort -V | tail -n 1 || true)"
        if [[ -n "$latest" && -x "$latest/aapt2" ]]; then
            echo "$latest"
            return 0
        fi
    fi
    echo "Error: Android SDK build-tools not found. Set BUILD_TOOLS or ANDROID_SDK_ROOT." >&2
    return 1
}

BT="$(find_build_tools)"
TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT

FRAMEWORK_APK="${FRAMEWORK_APK:-$TMP_DIR/framework-res.apk}"
SYSTEMUI_APK="${SYSTEMUI_APK:-$TMP_DIR/SystemUI.apk}"
SETTINGS_APK="${SETTINGS_APK:-$TMP_DIR/Settings.apk}"
APERTURE_APK="${APERTURE_APK:-$TMP_DIR/Aperture.apk}"

if [[ ! -f "$FRAMEWORK_APK" ]]; then
    adb pull /system/framework/framework-res.apk "$FRAMEWORK_APK" >/dev/null
fi
if [[ ! -f "$SYSTEMUI_APK" ]]; then
    SYSUI_PATH="$(adb shell pm path com.android.systemui | head -n1 | sed 's/^package://;s/\r$//')"
    adb pull "$SYSUI_PATH" "$SYSTEMUI_APK" >/dev/null
fi
if [[ ! -f "$SETTINGS_APK" ]]; then
    SETTINGS_PATH="$(adb shell pm path com.android.settings | head -n1 | sed 's/^package://;s/\r$//')"
    adb pull "$SETTINGS_PATH" "$SETTINGS_APK" >/dev/null
fi
if [[ ! -f "$APERTURE_APK" ]]; then
    APERTURE_PATH="$(adb shell pm path org.lineageos.aperture | head -n1 | sed 's/^package://;s/\r$//')"
    adb pull "$APERTURE_PATH" "$APERTURE_APK" >/dev/null
fi

KEYSTORE="${KEYSTORE:-$HOME/.android/debug.keystore}"
if [[ ! -f "$KEYSTORE" ]]; then
    mkdir -p "$(dirname "$KEYSTORE")"
    keytool -genkey -v -keystore "$KEYSTORE" -storepass android \
        -alias androiddebugkey -keypass android -keyalg RSA -keysize 2048 \
        -validity 10000 -dname "CN=Android Debug,O=Android,C=US" >/dev/null 2>&1
fi

build_overlay() {
    local dir="$1"
    local apk_name="$2"
    shift 2
    local includes=("$@")

    pushd "$dir" >/dev/null
    rm -f compiled.zip unsigned.apk aligned.apk "$apk_name" "$apk_name.idsig"
    "$BT/aapt2" compile --dir res -o compiled.zip
    "$BT/aapt2" link -o unsigned.apk "${includes[@]}" --manifest AndroidManifest.xml compiled.zip
    "$BT/zipalign" -f -p 4 unsigned.apk aligned.apk
    "$BT/apksigner" sign --ks "$KEYSTORE" --ks-pass pass:android --key-pass pass:android \
        --out "$apk_name" aligned.apk
    rm -f compiled.zip unsigned.apk aligned.apk "$apk_name.idsig"
    mkdir -p "$MOD_DIR/system/product/overlay"
    cp "$apk_name" "$MOD_DIR/system/product/overlay/$apk_name"
    popd >/dev/null
}

build_overlay "$ROOT_DIR/udfps-overlay" "nord2t-udfps-overlay.apk" \
    -I "$FRAMEWORK_APK"
build_overlay "$ROOT_DIR/udfps-systemui-overlay" "nord2t-udfps-systemui-overlay.apk" \
    -I "$FRAMEWORK_APK" -I "$SYSTEMUI_APK"
build_overlay "$ROOT_DIR/settings-overlay" "nord2t-settings-overlay.apk" \
    -I "$FRAMEWORK_APK" -I "$SETTINGS_APK"
build_overlay "$ROOT_DIR/aperture-overlay" "nord2t-aperture-overlay.apk" \
    -I "$FRAMEWORK_APK" -I "$APERTURE_APK"

if [[ ! -f "$MOD_DIR/odm/lib64/anc.hal.so" ]]; then
    echo "Warning: $MOD_DIR/odm/lib64/anc.hal.so is missing." >&2
    echo "Run: python3 scripts/patch_anc_hal.py --pull" >&2
fi

rm -f "$OUT_ZIP"
(cd "$MOD_DIR" && zip -r "$OUT_ZIP" .) >/dev/null
echo "Built Magisk module archive: $OUT_ZIP"
