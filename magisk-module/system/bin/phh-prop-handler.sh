#!/system/bin/sh
set -o pipefail

display_usage() {
    echo -e "\nUsage:\n ./phh-prop-handler.sh [prop]\n"
}

if [ "$#" -ne 1 ]; then
    display_usage
    exit 1
fi

prop_value=$(getprop "$1")

xiaomi_toggle_dt2w_proc_node() {
    DT2W_PROC_NODES=("/proc/touchpanel/wakeup_gesture"
        "/proc/tp_wakeup_gesture"
        "/proc/tp_gesture")
    for node in "${DT2W_PROC_NODES[@]}"; do
        [ ! -f "${node}" ] && continue
        echo "Trying to set dt2w mode with /proc node: ${node}"
        echo "$1" >"${node}"
        [[ "$(cat "${node}")" -eq "$1" ]] # Check result
        return
    done
    return 1
}

xiaomi_toggle_dt2w_event_node() {
    for ev in $(
        cd /sys/class/input || return
        echo event*
    ); do
        isTouchscreen=false
        if getevent -p /dev/input/$ev |grep -e 0035 -e 0036|wc -l |grep -q 2;then
            isTouchscreen=true
        fi
        [ ! -f "/sys/class/input/${ev}/device/device/gesture_mask" ] &&
            [ ! -f "/sys/class/input/${ev}/device/wake_gesture" ] &&
            ! $isTouchscreen && continue
        echo "Trying to set dt2w mode with event node: /dev/input/${ev}"
        if [ "$1" -eq 1 ]; then
            # Enable
            sendevent /dev/input/"${ev}" 0 1 5
            return
        else
            # Disable
            sendevent /dev/input/"${ev}" 0 1 4
            return
        fi
    done
    return 1
}

xiaomi_toggle_dt2w_ioctl() {
    if [ -c "/dev/xiaomi-touch" ]; then
        echo "Trying to set dt2w mode with ioctl on /dev/xiaomi-touch"
        # 14 - Touch_Doubletap_Mode
        xiaomi-touch 14 "$1"
        return
    fi
    return 1
}

restartAudio() {
    # Restarting audioserver during boot can leave it down (init restart
    # backoff) exactly when system_server starts AudioService. In that
    # window, AudioService fails to fetch audio product strategies and
    # never initialises volume groups, resulting in NaN volume and no
    # audio until the next reboot.
    if [ "$(getprop sys.boot_completed)" != "1" ]; then
        log -t phh-prop-handler "skipped restartAudio during boot"
        return 0
    fi
    setprop ctl.restart audioserver
    audioHal="$(getprop |sed -nE 's/.*init\.svc\.(.*audio-hal[^]]*).*/\1/p')"
    setprop ctl.restart "$audioHal"
    setprop ctl.restart vendor.audio-hal-2-0
    setprop ctl.restart audio-hal-2-0
}

if [ "$1" == "persist.sys.phh.asus.dt2w" ]; then
    if [[ "$prop_value" != "0" && "$prop_value" != "1" ]]; then
        exit 1
    fi
    if [[ "$prop_value" == 1 ]];then
        setprop persist.asus.dclick 1
    else
        setprop persist.asus.dclick 0
    fi
    exit
fi

if [ "$1" == "persist.sys.phh.asus.usb.port" ]; then
        setprop persist.vendor.usb.controller.default "$prop_value"
    exit
fi

if [ "$1" == "persist.sys.phh.xiaomi.dt2w" ]; then
    if [[ "$prop_value" != "0" && "$prop_value" != "1" ]]; then
        exit 1
    fi

    xiaomi_toggle_dt2w_proc_node "$prop_value"
    # Fallback to event node method
    xiaomi_toggle_dt2w_event_node "$prop_value"
    # Fallback to ioctl method
    xiaomi_toggle_dt2w_ioctl "$prop_value"
    exit
fi

if [ "$1" == "persist.sys.phh.oppo.dt2w" ]; then
    if [[ "$prop_value" != "0" && "$prop_value" != "1" ]]; then
        exit 1
    fi

    if [ "$prop_value" = "1" ]; then
        echo 1 >/proc/touchpanel/double_tap_enable
        [ -e /proc/touchpanel/double_tap_enable_indep ] && echo 2 >/proc/touchpanel/double_tap_enable_indep
    else
        [ -e /proc/touchpanel/double_tap_enable_indep ] && echo 0 >/proc/touchpanel/double_tap_enable_indep
        echo 0 >/proc/touchpanel/double_tap_enable
    fi
    exit
fi

if [ "$1" == "sys.phh.oplus.fppress" ]; then
    prop_value=$(getprop sys.phh.oplus.fppress)

    if [ "$prop_value" == "1" ]; then
        [ -e "/sys/kernel/oplus_display/dimlayer_bl_en" ] && echo 1 > /sys/kernel/oplus_display/dimlayer_bl_en
        [ -e "/sys/kernel/oplus_display/hbm" ] && echo 1 > /sys/kernel/oplus_display/hbm
        [ -e "/sys/kernel/oplus_display/oplus_notify_fppress" ] && echo 1 > /sys/kernel/oplus_display/oplus_notify_fppress
        [ -e "/sys/kernel/oppo_display/oppo_notify_fppress" ] && echo 1 > /sys/kernel/oppo_display/oppo_notify_fppress
    else
        [ -e "/sys/kernel/oplus_display/oplus_notify_fppress" ] && echo "$prop_value" > /sys/kernel/oplus_display/oplus_notify_fppress
        [ -e "/sys/kernel/oppo_display/oppo_notify_fppress" ] && echo "$prop_value" > /sys/kernel/oppo_display/oppo_notify_fppress
        [ -e "/sys/kernel/oplus_display/hbm" ] && echo 0 > /sys/kernel/oplus_display/hbm
        [ -e "/sys/kernel/oplus_display/dimlayer_bl_en" ] && echo 0 > /sys/kernel/oplus_display/dimlayer_bl_en
    fi
    exit
fi

if [ "$1" == "persist.sys.phh.oppo.gaming_mode" ]; then
    if [[ "$prop_value" != "0" && "$prop_value" != "1" ]]; then
        exit 1
    fi

    echo "$prop_value" >/proc/touchpanel/game_switch_enable
    exit
fi

if [ "$1" == "persist.sys.phh.securize" ]; then
    if [[ "$prop_value" != "0" && "$prop_value" != "1" ]]; then
        exit 1
    fi
    if [[ "$prop_value" == 1 ]]; then
        rm -f /metadata/securize_disable
    else
        touch /metadata/securize_disable
    fi
fi

if [ "$1" == "persist.sys.phh.oppo.usbotg" ]; then
    if [[ "$prop_value" != "0" && "$prop_value" != "1" ]]; then
        exit 1
    fi
    if [ -e /sys/class/power_supply/usb/otg_switch ]; then
        echo "$prop_value" >/sys/class/power_supply/usb/otg_switch
    else
        echo "$prop_value" >/sys/class/oplus_chg/usb/otg_switch
    fi
    exit
fi

if [ "$1" == "persist.sys.phh.transsion.usbotg" ]; then
    if [[ "$prop_value" != "0" && "$prop_value" != "1" ]]; then
        exit 1
    fi
    OTG_PATH=$(find /sys/ -path *tran_battery/OTG_CTL)
    if [ -n "$OTG_PATH" ]; then
        echo "$prop_value" >$OTG_PATH
    fi
    exit
fi

if [ "$1" == "persist.sys.phh.transsion.dt2w" ]; then
    if [[ "$prop_value" != "1" && "$prop_value" != "2" ]]; then
        exit 1
    fi
    echo cc${prop_value} > /proc/gesture_function
    exit
fi

if [ "$1" == "persist.sys.phh.allow_binder_thread_on_incoming_calls" ]; then
    if [[ "$prop_value" != "0" && "$prop_value" != "1" ]]; then
        exit 1
    fi

    if [[ "$prop_value" == 1 ]];then
        resetprop_phh ro.telephony.block_binder_thread_on_incoming_calls false
    else
        resetprop_phh --delete ro.telephony.block_binder_thread_on_incoming_calls
    fi
    exit
fi

if [ "$1" == "persist.sys.phh.disable_audio_effects" ];then
    if [[ "$prop_value" != "0" && "$prop_value" != "1" ]]; then
        exit 1
    fi

    if [[ "$prop_value" == 1 ]];then
        resetprop_phh ro.audio.ignore_effects true
    else
        resetprop_phh --delete ro.audio.ignore_effects
    fi
    restartAudio
    exit
fi

if [ "$1" == "persist.sys.phh.caf.audio_policy" ];then
    if [[ "$prop_value" != "0" && "$prop_value" != "1" ]]; then
        exit 1
    fi

    sku="$(getprop ro.boot.product.vendor.sku)"
    if [[ "$prop_value" == 1 ]];then
        umount /vendor/etc/audio
        umount /vendor/etc/audio

        if [ -f /vendor/etc/audio_policy_configuration_sec.xml ];then
            mount /vendor/etc/audio_policy_configuration_sec.xml /vendor/etc/audio_policy_configuration.xml
        elif [ -f /vendor/etc/audio/sku_${sku}_qssi/audio_policy_configuration.xml ] && [ -f /vendor/etc/audio/sku_$sku/audio_policy_configuration.xml ];then
            umount /vendor/etc/audio
            mount /vendor/etc/audio/sku_${sku}_qssi/audio_policy_configuration.xml /vendor/etc/audio/sku_$sku/audio_policy_configuration.xml
        elif [ -f /vendor/etc/audio/audio_policy_configuration.xml ];then
            mount /vendor/etc/audio/audio_policy_configuration.xml /vendor/etc/audio_policy_configuration.xml
        elif [ -f /vendor/etc/audio_policy_configuration_base.xml ];then
            mount /vendor/etc/audio_policy_configuration_base.xml /vendor/etc/audio_policy_configuration.xml
        fi
    else
        umount /vendor/etc/audio_policy_configuration.xml
        umount /vendor/etc/audio/sku_$sku/audio_policy_configuration.xml
        if [ $(find /vendor/etc/audio -type f |wc -l) -le 3 ];then
            mount /mnt/phh/empty_dir /vendor/etc/audio
        fi
    fi
    restartAudio
    exit
fi

if [ "$1" == "persist.sys.phh.vsmart.dt2w" ];then
    if [[ "$prop_value" != "0" && "$prop_value" != "1" ]]; then
        exit 1
    fi

    if [[ "$prop_value" == 1 ]];then
        echo 0 > /sys/class/vsm/tp/gesture_control
    else
        echo > /sys/class/vsm/tp/gesture_control
    fi
    exit
fi

if [ "$1" == "persist.sys.phh.backlight.scale" ];then
    if [[ "$prop_value" != "0" && "$prop_value" != "1" ]]; then
        exit 1
    fi

    if [[ "$prop_value" == 1 ]];then
        if [ -f /sys/class/leds/lcd-backlight/max_brightness ];then
            setprop persist.sys.qcom-brightness "$(cat /sys/class/leds/lcd-backlight/max_brightness)"
        elif [ -f /sys/class/backlight/panel0-backlight/max_brightness ];then
            setprop persist.sys.qcom-brightness "$(cat /sys/class/backlight/panel0-backlight/max_brightness)"
        elif [ -f /sys/class/backlight/sprd_backlight/max_brightness ];then
            setprop persist.sys.qcom-brightness "$(cat /sys/class/backlight/sprd_backlight/max_brightness)"
        fi
    else
        setprop persist.sys.qcom-brightness -1
    fi
    exit
fi

if [ "$1" == "persist.sys.phh.disable_soundvolume_effect" ];then
    if [[ "$prop_value" != "0" && "$prop_value" != "1" ]]; then
        exit 1
    fi

    if [[ "$prop_value" == 1 ]];then
        mount /mnt/phh/empty /vendor/lib/soundfx/libvolumelistener.so
        mount /mnt/phh/empty /vendor/lib64/soundfx/libvolumelistener.so
    else
        umount /vendor/lib/soundfx/libvolumelistener.so
        umount /vendor/lib64/soundfx/libvolumelistener.so
    fi
    restartAudio
    exit
fi

if [ "$1" == "persist.bluetooth.system_audio_hal.enabled" ]; then
    # Migrate from 0/1 to false/true first
    if [[ "$prop_value" == "0" ]]; then
        setprop persist.bluetooth.system_audio_hal.enabled false
        exit 1
    elif [[ "$prop_value" == "1" ]]; then
        setprop persist.bluetooth.system_audio_hal.enabled true
        exit 1
    fi

    if [[ "$prop_value" != "false" && "$prop_value" != "true" ]]; then
        exit 1
    fi

    if [[ "$prop_value" == "true" ]]; then
        setprop persist.bluetooth.bluetooth_audio_hal.disabled false
        setprop persist.bluetooth.a2dp_offload.disabled true
        resetprop_phh ro.bluetooth.a2dp_offload.supported false
    else
        resetprop_phh --delete persist.bluetooth.bluetooth_audio_hal.disabled
        resetprop_phh --delete persist.bluetooth.a2dp_offload.disabled
        resetprop_phh --delete ro.bluetooth.a2dp_offload.supported
    fi
    restartAudio
    exit
fi

if [ "$1" == "persist.sys.reset_push" ]; then
    [ "$prop_value" == 1 ] || exit

    # firebase keeps the push token of the gms that issued it, drop it so the
    # app registers again with the current one
    for token_file in /data/user/*/*/shared_prefs/com.google.android.gms.appid.xml; do
        [ -f "$token_file" ] || continue

        app_dir="$(dirname "$(dirname "$token_file")")"
        package="$(basename "$app_dir")"
        user_id="$(basename "$(dirname "$app_dir")")"

        case "$package" in
            com.google.android.gms|com.android.vending) continue ;;
        esac

        rm -f "$token_file"
        am force-stop --user "$user_id" "$package"
    done

    setprop persist.sys.reset_push 2
    exit
fi

if [ "$1" == "persist.sys.phh.lmk_tweaks" ]; then
    if [[ "$prop_value" != "false" && "$prop_value" != "true" ]]; then
        exit 1
    fi
    if [[ "$prop_value" == "true" ]]; then
        # aggressive lmkd + background-app limits: free foreground headroom on
        # low-RAM devices (e.g. kernel-4.9 GSIs where isolated renderers get
        # OOM-reaped, #92). overrides the GSI's system.prop lmkd defaults.
        resetprop_phh ro.lmk.use_minfree_levels true
        resetprop_phh ro.lmk.kill_timeout_ms 100
        resetprop_phh ro.lmk.low 1001
        resetprop_phh ro.lmk.medium 800
        resetprop_phh ro.lmk.critical 0
        resetprop_phh ro.lmk.kill_heaviest_task true
        resetprop_phh ro.lmk.critical_upgrade false
        resetprop_phh ro.lmk.upgrade_pressure 100
        resetprop_phh ro.lmk.downgrade_pressure 250
        resetprop_phh ro.lmk.psi_partial_stall_ms 200
        resetprop_phh ro.lmk.psi_complete_stall_ms 700
        resetprop_phh ro.sys.fw.bg_apps_limit 16
        resetprop_phh ro.config.max_starting_bg 8
    else
        # off: remove the overrides so the GSI's system.prop lmkd defaults
        # apply again.
        resetprop_phh --delete ro.lmk.use_minfree_levels
        resetprop_phh --delete ro.lmk.kill_timeout_ms
        resetprop_phh --delete ro.lmk.low
        resetprop_phh --delete ro.lmk.medium
        resetprop_phh --delete ro.lmk.critical
        resetprop_phh --delete ro.lmk.kill_heaviest_task
        resetprop_phh --delete ro.lmk.critical_upgrade
        resetprop_phh --delete ro.lmk.upgrade_pressure
        resetprop_phh --delete ro.lmk.downgrade_pressure
        resetprop_phh --delete ro.lmk.psi_partial_stall_ms
        resetprop_phh --delete ro.lmk.psi_complete_stall_ms
        resetprop_phh --delete ro.sys.fw.bg_apps_limit
        resetprop_phh --delete ro.config.max_starting_bg
    fi
    setprop ctl.restart lmkd
    exit
fi

if [ "$1" == "persist.sys.phh.scroll_boost" ]; then
    if [[ "$prop_value" != "false" && "$prop_value" != "true" ]]; then
        exit 1
    fi
    if [[ "$prop_value" == "true" ]]; then
        resetprop_phh persist.sys.perf.scroll_opt true
        resetprop_phh persist.sys.perf.scroll_opt.heavy_app 2
        resetprop_phh ro.surface_flinger.uclamp.min 135
    else
        resetprop_phh --delete persist.sys.perf.scroll_opt
        resetprop_phh --delete persist.sys.perf.scroll_opt.heavy_app
        resetprop_phh --delete ro.surface_flinger.uclamp.min
    fi
    exit
fi

if [ "$1" == "persist.sys.phh.sf.background_blur" ]; then
    if [[ "$prop_value" != "disabled" && "$prop_value" != "gaussian" && "$prop_value" != "kawase" && "$prop_value" != "kawase2" && "$prop_value" != "kawase2_fix_aliasing" ]]; then
        exit 1
    fi

    if [[ "$prop_value" == disabled ]]; then
        resetprop_phh ro.surface_flinger.supports_background_blur 0
        settings put global disable_window_blurs 1
        resetprop_phh --delete debug.renderengine.blur_algorithm
    fi

    if [[ "$prop_value" == gaussian ]]; then
        resetprop_phh ro.surface_flinger.supports_background_blur 1
        settings put global disable_window_blurs 0
        resetprop_phh ro.sf.blurs_are_expensive=0
        resetprop_phh ro.launcher.blur.appLaunch=1
        resetprop_phh debug.renderengine.blur_algorithm gaussian
    fi

    if [[ "$prop_value" == kawase ]]; then
        resetprop_phh ro.surface_flinger.supports_background_blur 1
        settings put global disable_window_blurs 0
        resetprop_phh ro.sf.blurs_are_expensive=0
        resetprop_phh ro.launcher.blur.appLaunch=0
        resetprop_phh debug.renderengine.blur_algorithm kawase
        aflags disable com.android.graphics.surfaceflinger.flags.window_blur_kawase2
        aflags disable com.android.graphics.surfaceflinger.flags.window_blur_kawase2_fix_aliasing
    fi

    if [[ "$prop_value" == kawase2 ]]; then
        resetprop_phh ro.surface_flinger.supports_background_blur 1
        settings put global disable_window_blurs 0
        resetprop_phh ro.sf.blurs_are_expensive=0
        resetprop_phh ro.launcher.blur.appLaunch=0
        resetprop_phh debug.renderengine.blur_algorithm kawase2
        aflags enable com.android.graphics.surfaceflinger.flags.window_blur_kawase2
        aflags disable com.android.graphics.surfaceflinger.flags.window_blur_kawase2_fix_aliasing
    fi

    if [[ "$prop_value" == kawase2_fix_aliasing ]]; then
        resetprop_phh ro.surface_flinger.supports_background_blur 1
        settings put global disable_window_blurs 0
        resetprop_phh ro.sf.blurs_are_expensive=0
        resetprop_phh ro.launcher.blur.appLaunch=0
        resetprop_phh debug.renderengine.blur_algorithm kawase2_fix_aliasing
        aflags enable com.android.graphics.surfaceflinger.flags.window_blur_kawase2
        aflags enable com.android.graphics.surfaceflinger.flags.window_blur_kawase2_fix_aliasing
    fi

    exit
fi


if [ "$1" == "persist.sys.phh.sf.renderengine.backend" ]; then
    if [[ "$prop_value" != "" && "$prop_value" != "skiagl" && "$prop_value" != "skiaglthreaded" && "$prop_value" != "skiavk" && "$prop_value" != "skiavkthreaded" ]]; then
        exit 1
    fi

    if [[ "$prop_value" == "" ]]; then
        resetprop_phh --delete debug.renderengine.backend
    fi

    if [[ "$prop_value" == skiagl ]]; then
        resetprop_phh debug.renderengine.backend skiagl
    fi

    if [[ "$prop_value" == skiaglthreaded ]]; then
        resetprop_phh debug.renderengine.backend skiaglthreaded
    fi

    if [[ "$prop_value" == skiavk ]]; then
        resetprop_phh debug.renderengine.backend skiavk
    fi

    if [[ "$prop_value" == skiavkthreaded ]]; then
        resetprop_phh debug.renderengine.backend skiavkthreaded
    fi

    exit
fi

if [ "$1" == "persist.sys.phh.sf.debug.renderengine.backend" ]; then
    if [[ "$prop_value" != "" && "$prop_value" != "skiagl" && "$prop_value" != "skiavk" ]]; then
        exit 1
    fi

    if [[ "$prop_value" == "" ]]; then
        resetprop_phh --delete ro.hwui.use_vulkan
    fi

    if [[ "$prop_value" == skiagl ]]; then
        resetprop_phh ro.hwui.use_vulkan 0
    fi

    if [[ "$prop_value" == skiavk ]]; then
        resetprop_phh ro.hwui.use_vulkan 1
    fi

    exit
fi
