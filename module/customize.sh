#!/system/bin/sh
ui_print "- altdb: Android 11+ / ARM64 / KernelSU 3.2.5+ or APatch"
[ "$KSU" = true ] || [ "$APATCH" = true ] || abort "KernelSU or APatch is required"
[ "$(getprop ro.product.cpu.abi)" = arm64-v8a ] || abort "ARM64 is required"
[ "$(getprop ro.build.version.sdk)" -ge 30 ] || abort "Android 11+ is required"
if [ "$KSU" = true ]; then
  case "$KSU_VER_CODE" in
    ''|*[!0-9]*) abort "Cannot determine KernelSU Manager version" ;;
  esac
  [ "$KSU_VER_CODE" -ge 32525 ] || abort "Update KernelSU Manager to v3.2.5 / 32525 or later"
else
  # APatch's root domain is magisk. Unlike KernelSU, its built-in policy does not
  # let other domains use the root domain's Unix stream sockets.
  sed -i 's/^\(allow [a-z_]*\) ksu /\1 magisk /' "$MODPATH/sepolicy.rule" &&
    cat >>"$MODPATH/sepolicy.rule" <<'EOF_RULES' || abort "Cannot adapt sepolicy.rule"
allow altdb_net magisk unix_stream_socket { read write getattr getopt }
allow shell magisk unix_stream_socket { read write getattr getopt }
EOF_RULES
fi
set_perm "$MODPATH/bin/altdb" 0 0 0755
"$MODPATH/bin/altdb" doctor || abort "Kernel interface or privilege restriction check failed"
set_perm "$MODPATH/post-fs-data.sh" 0 0 0755
set_perm "$MODPATH/watchdog.sh" 0 0 0755
set_perm "$MODPATH/action.sh" 0 0 0755
set_perm "$MODPATH/emulated-soft-reboot.sh" 0 0 0755
set_perm "$MODPATH/hotinstall.sh" 0 0 0755
set_perm "$MODPATH/uninstall.sh" 0 0 0755
if [ "$KSU_HAS_HOT_INSTALL" = true ]; then
  export MODULE_HOT_INSTALL_REQUEST=true
  export MODULE_HOT_RUN_SCRIPT=hotinstall.sh
  ui_print "- Requesting hot installation; altdb will restart after installation"
fi
ui_print "- Defaults: TCP; random port; adb root disabled"
ui_print "- Open the module WebUI to pair a computer"
# The root manager assigns the WebUI directory's permissions and context.
