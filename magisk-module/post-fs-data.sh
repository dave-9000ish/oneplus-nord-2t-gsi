#!/system/bin/sh
MODDIR="${0%/*}"
if [ -f "$MODDIR/odm/lib64/anc.hal.so" ] && [ -f /odm/lib64/anc.hal.so ]; then
    chcon u:object_r:vendor_file:s0 "$MODDIR/odm/lib64/anc.hal.so" 2>/dev/null
    chmod 0644 "$MODDIR/odm/lib64/anc.hal.so"
    mount -o bind "$MODDIR/odm/lib64/anc.hal.so" /odm/lib64/anc.hal.so
fi
