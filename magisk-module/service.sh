#!/system/bin/sh

export PATH="/system/bin:/vendor/bin:$PATH"
TRISTATE_NODE="/proc/tristatekey/tri_state"
CHG_ENABLE_NODE="/sys/class/oplus_chg/battery/mmi_charging_enable"
BATT_CAP_NODE="/sys/class/power_supply/battery/capacity"
USB_ONLINE_NODE="/sys/class/power_supply/usb/online"
AC_ONLINE_NODE="/sys/class/power_supply/ac/online"
LOG_FILE="/data/local/tmp/alert_slider.log"
LAST_STATE=""
HBM_TICKS=0
CHG_TICKS=25

# Wait for Android boot completion and AudioService readiness
while [ "$(/system/bin/getprop sys.boot_completed)" != "1" ]; do
    sleep 2
done
while ! /system/bin/dumpsys audio 2>/dev/null | /system/bin/grep -q 'Ringer mode:'; do
    sleep 2
done

echo "$(date '+%F %T') start procfs watcher" > "$LOG_FILE"

if [ "$(/system/bin/getprop persist.sys.phh.oppo.dt2w 2>/dev/null)" = "1" ]; then
    [ -e /proc/touchpanel/double_tap_enable ] && echo 1 > /proc/touchpanel/double_tap_enable
    [ -e /proc/touchpanel/double_tap_enable_indep ] && echo 2 > /proc/touchpanel/double_tap_enable_indep
fi

# Enable 4 GB lz4 zRAM swap (stock init.mt6893.rc commented out swapon_all for OxygenOS hybridswap)
if [ -b /dev/block/zram0 ] && ! /system/bin/grep -q zram0 /proc/swaps 2>/dev/null; then
    echo 1 > /sys/block/zram0/reset 2>/dev/null
    echo lz4 > /sys/block/zram0/comp_algorithm 2>/dev/null
    echo 4294967296 > /sys/block/zram0/disksize 2>/dev/null
    if /system/bin/mkswap /dev/block/zram0 >/dev/null 2>&1 && /system/bin/swapon /dev/block/zram0 >/dev/null 2>&1; then
        echo "$(date '+%F %T') zram0 enabled (4G lz4)" >> "$LOG_FILE"
    fi
fi

# Switch UFS flash queues from legacy cfq to deadline + 128 KB read-ahead
for blk in sda sdb sdc; do
    [ -w "/sys/block/$blk/queue/scheduler" ] && echo deadline > "/sys/block/$blk/queue/scheduler" 2>/dev/null
    [ -w "/sys/block/$blk/queue/read_ahead_kb" ] && echo 128 > "/sys/block/$blk/queue/read_ahead_kb" 2>/dev/null
done

apply_state() {
    cur="$1"
    LAST_STATE="$cur"

    case "$cur" in
        1)
            /system/bin/cmd audio set-ringer-mode SILENT >/dev/null 2>&1
            ;;
        2)
            /system/bin/cmd audio set-ringer-mode VIBRATE >/dev/null 2>&1
            /system/bin/cmd vibrator_manager synced oneshot 40 >/dev/null 2>&1
            ;;
        3)
            /system/bin/cmd audio set-ringer-mode NORMAL >/dev/null 2>&1
            /system/bin/cmd vibrator_manager synced oneshot 25 >/dev/null 2>&1
            ;;
    esac
    echo "$(date '+%F %T') state=$cur" >> "$LOG_FILE"
}

# Zero-fork-when-idle builtin read loop on in-memory procfs (~0.4s latency)
while true; do
    if read -r cur < "$TRISTATE_NODE" 2>/dev/null; then
        if [ -n "$cur" ] && [ "$cur" != "$LAST_STATE" ]; then
            apply_state "$cur"
        fi
    fi

    fp_prop=$(/system/bin/getprop sys.phh.oplus.fppress 2>/dev/null)
    if [ "$fp_prop" = "1" ]; then
        HBM_TICKS=$((HBM_TICKS + 1))
        if [ "$HBM_TICKS" -ge 7 ]; then
            [ -e "/sys/kernel/oplus_display/oplus_notify_fppress" ] && echo 0 > /sys/kernel/oplus_display/oplus_notify_fppress
            [ -e "/sys/kernel/oplus_display/hbm" ] && echo 0 > /sys/kernel/oplus_display/hbm
            [ -e "/sys/kernel/oplus_display/dimlayer_bl_en" ] && echo 0 > /sys/kernel/oplus_display/dimlayer_bl_en
            /system/bin/setprop sys.phh.oplus.fppress 0
            echo "$(date '+%F %T') hbm_watchdog_reset" >> "$LOG_FILE"
            HBM_TICKS=0
        fi
    else
        HBM_TICKS=0
    fi

    CHG_TICKS=$((CHG_TICKS + 1))
    if [ "$CHG_TICKS" -ge 25 ]; then
        CHG_TICKS=0
        chg_limit=$(/system/bin/getprop persist.sys.nord2t.charge_limit 2>/dev/null)
        case "$chg_limit" in
            ''|*[!0-9]*) chg_limit=0 ;;
        esac
        if [ "$chg_limit" -ge 20 ] && [ "$chg_limit" -lt 100 ] && [ -w "$CHG_ENABLE_NODE" ] && read -r cap < "$BATT_CAP_NODE" 2>/dev/null; then
            resume_at=$((chg_limit - 5))
            read -r usb_on < "$USB_ONLINE_NODE" 2>/dev/null || usb_on=0
            read -r ac_on < "$AC_ONLINE_NODE" 2>/dev/null || ac_on=0
            if [ "$cap" -ge "$chg_limit" ]; then
                if [ "$usb_on" = "1" ] || [ "$ac_on" = "1" ]; then
                    read -r cur_en < "$CHG_ENABLE_NODE" 2>/dev/null
                    if [ "$cur_en" != "0" ]; then
                        echo 0 > "$CHG_ENABLE_NODE"
                        echo "$(date '+%F %T') chg_limit pause cap=${cap}% limit=${chg_limit}%" >> "$LOG_FILE"
                    fi
                fi
            elif [ "$cap" -le "$resume_at" ]; then
                read -r cur_en < "$CHG_ENABLE_NODE" 2>/dev/null
                if [ "$cur_en" != "1" ]; then
                    echo 1 > "$CHG_ENABLE_NODE"
                    echo "$(date '+%F %T') chg_limit resume cap=${cap}% resume=${resume_at}%" >> "$LOG_FILE"
                fi
            fi
        elif [ -w "$CHG_ENABLE_NODE" ]; then
            read -r cur_en < "$CHG_ENABLE_NODE" 2>/dev/null
            if [ "$cur_en" = "0" ]; then
                echo 1 > "$CHG_ENABLE_NODE"
                echo "$(date '+%F %T') chg_limit disabled -> resume charging" >> "$LOG_FILE"
            fi
        fi
    fi

    sleep 0.4
done
