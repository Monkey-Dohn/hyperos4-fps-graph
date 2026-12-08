#!/system/bin/sh
# HyperOS4 FPS Graph — post-fs-data
#
# 两个作用（对两个包对称保护，见 docs/IMPACT-v2.0-REVIEW.md R1/P1）：
#   1) 【核心】把挂载目标 APK（securitycenter + AuthManager）的 mtime 推到未来，
#      让 PMS 的包解析缓存失效。
#      AOSP PackageCacher.isCacheUpToDate() 的判据是：
#          return pkg.st_mtime < cache.st_mtime;
#      erofs 镜像里所有文件 mtime 都是 2009-01-01（固定值），
#      永远小于 /data/system/package_cache 里缓存的生成时间，
#      于是 PMS 会一直复用旧解析结果（新 manifest）+ 挂载的资源表（旧资源），
#      导致 networkSecurityConfig 的 ID 指向错误 XML，Application 构造时崩溃。
#      把 mtime 设为 2037 后：2037 < 2026 = false → 缓存失效 → 重新解析 → 自洽。
#      AuthManager 必须同样覆盖：重装 zip 后它的 mtime 会回落到打包时间，
#      若缓存恰好是 4.0.0 的解析结果（禁用期间开机 / OTA / 未清脏装机），
#      就会复发 manifest-资源错位（与 v1.x 的 SC 崩溃同构）。
#
#   2) 清掉 package_cache 里两个包的解析缓存条目，作为双重保险
#      （防止 mtime 在某些 Magisk 版本下不透传）。
#
# 本脚本在 post-fs-data 阶段执行，此时 /data 已挂载、PMS 尚未开始扫描。

MODDIR=${0%/*}
LOG=/cache/oldgameturbo.log

# ---- 可配置：未来的时间戳（秒）。2037-01-01 00:00:00 +0800 ----
# 必须小于 2^31-1（2147483647），避免 32 位 time_t 溢出。
FUTURE_TS=2114352000

{
  echo "=== $(date) ==="
  echo "module: $MODDIR"

  # ---------- 1) 把模块内两个 APK 的 mtime 都设为未来，并断言结果 ----------
  # 注意：改的是模块目录里的源文件，Magisk bind mount 会透传这个 mtime。
  # 即使 touch 失败，第 2 步清缓存仍保证本次开机重新解析；ERROR 行用于报警。
  for MY_APK in \
    "$MODDIR/system/product/priv-app/MIUISecurityCenter/MIUISecurityCenter.apk" \
    "$MODDIR/system/system_ext/priv-app/AuthManager/AuthManager.apk"
  do
    if [ -f "$MY_APK" ]; then
      touch -d "@$FUTURE_TS" "$MY_APK" 2>/dev/null \
        || busybox touch -d "@$FUTURE_TS" "$MY_APK" 2>/dev/null
      GOT=$(stat -c %Y "$MY_APK" 2>/dev/null)
      if [ "$GOT" = "$FUTURE_TS" ]; then
        echo "mtime OK ($FUTURE_TS): $MY_APK"
      else
        echo "ERROR: mtime set failed: $MY_APK (got '$GOT', want $FUTURE_TS)"
      fi
    else
      echo "WARN: module apk missing at $MY_APK"
    fi
  done

  # ---------- 2) 清理 PMS 对两个包的解析缓存 ----------
  # 只删这两个包的条目，不动其他包的缓存（减少开机开销）。
  CACHE_DIR=/data/system/package_cache
  if [ -d "$CACHE_DIR" ]; then
    n=0
    for f in "$CACHE_DIR"/*/MIUISecurityCenter* "$CACHE_DIR"/*/AuthManager*; do
      [ -e "$f" ] || continue
      rm -f "$f" && n=$((n + 1))
    done
    echo "removed package_cache entries: $n"
  fi

  # ---------- 3) 可观测性：确认挂载目标 ----------
  SC_APK=/product/priv-app/MIUISecurityCenter/MIUISecurityCenter.apk
  if [ -f "$SC_APK" ]; then
    echo "mounted securitycenter: $(stat -c %s "$SC_APK" 2>/dev/null) bytes, mtime=$(stat -c %y "$SC_APK" 2>/dev/null)"
  else
    echo "securitycenter: MISSING at $SC_APK"
  fi

  AM_APK=/system_ext/priv-app/AuthManager/AuthManager.apk
  if [ -f "$AM_APK" ]; then
    echo "authmanager: $(stat -c %s "$AM_APK" 2>/dev/null) bytes"
  else
    echo "authmanager: MISSING at $AM_APK"
  fi

  # 若另一个 authmanager 模块也在挂载，提示冲突
  for other in /data/adb/modules/authmanager_a16 /data/adb/modules/authmanager_*; do
    [ -d "$other" ] && echo "WARN: separate authmanager module present: $other (may conflict)"
  done

  echo
} >> "$LOG" 2>&1
