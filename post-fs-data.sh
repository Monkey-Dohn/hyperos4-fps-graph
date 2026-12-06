#!/system/bin/sh
# HyperOS4 FPS Graph — post-fs-data
#
# 目的：记录本模块实际挂载了哪两个包，并在 AuthManager 版本已被前一个模块
# 修改过时给出提示（Magisk 的 systemless 覆盖本身是无条件生效的，
# 这里只做可观测性，不改行为）。
MODDIR=${0%/*}
LOG=/cache/oldgameturbo.log

{
  echo "=== $(date) ==="
  echo "module: $MODDIR"

  # 1) securitycenter
  SC_APK=/product/priv-app/MIUISecurityCenter/MIUISecurityCenter.apk
  if [ -f "$SC_APK" ]; then
    echo "securitycenter: $(stat -c %s "$SC_APK" 2>/dev/null) bytes at $SC_APK"
  else
    echo "securitycenter: MISSING at $SC_APK"
  fi

  # 2) AuthManager
  AM_APK=/system_ext/priv-app/AuthManager/AuthManager.apk
  if [ -f "$AM_APK" ]; then
    echo "authmanager: $(stat -c %s "$AM_APK" 2>/dev/null) bytes at $AM_APK"
  else
    echo "authmanager: MISSING at $AM_APK"
  fi

  # 3) 若另一个 authmanager 模块也在挂载，提示冲突
  for other in /data/adb/modules/authmanager_a16 /data/adb/modules/authmanager_*; do
    [ -d "$other" ] && echo "WARN: separate authmanager module present: $other (may conflict)"
  done

  echo
} >> "$LOG" 2>&1
