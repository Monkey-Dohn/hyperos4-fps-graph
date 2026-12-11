#!/system/bin/sh
# HyperOS4 FPS Graph — service.sh (late_start)
#
# 【可选增强 P2】开机后自检，覆盖两处"静默失效"风险：
#   R3  /data/app 更新层覆盖：GetApps 或系统推送可能把 securitycenter /
#       AuthManager 装到 /data/app，优先级高于 /product、/system_ext 的挂载，
#       面板会悄悄变回新版圆环 UI，或新旧组件混用崩溃。
#   R9  mtime 透传失效：若某版 Magisk 改变挂载实现（例如换 overlayfs），
#       post-fs-data.sh 里的 touch 可能不再透传到挂载点，缓存又会开始判"有效"。
#       此时需要清掉缓存条目，让下次开机重新解析，避免复发 manifest-资源错位。
#
# 时序：本脚本在 late_start 阶段执行，此时 bind mount 已生效
#       （与 post-fs-data.sh 不同，那里挂载尚未发生）。
#
# 本脚本只做只读检查 + 清目标缓存，不改 APK、不改模块结构。
# 即使全部异常也不会导致 boot loop —— Magisk 跳过失败的 service 脚本。

MODDIR=${0%/*}

# ---- 与 post-fs-data.sh 保持一致的常量 ----
FUTURE_TS=2114352000

# ---- 期望版本（v2.3：OTA / 更新层覆盖检测，仅日志 WARN）----
EXPECT_SC="versionName=12.3.5-260211.0.1"
EXPECT_AM="versionName=1.9.2"

# ---- 日志路径：/cache 可能不存在（其他机型），回退到模块目录 ----
if [ -d /cache ] && [ -w /cache ]; then
    LOG=/cache/oldgameturbo.log
else
    LOG="$MODDIR/boot-check.log"
fi

SC_MNT=/product/priv-app/MIUISecurityCenter/MIUISecurityCenter.apk
AM_MNT=/system_ext/priv-app/AuthManager/AuthManager.apk
CACHE_DIR=/data/system/package_cache

# 等开机完成（最多等 180 秒，避免无限挂起）
i=0
while [ "$(getprop sys.boot_completed)" != "1" ]; do
    i=$((i + 1))
    [ "$i" -gt 90 ] && break          # 90 * 2s = 180s
    sleep 2
done

{
    echo "=== post-boot check $(date) ==="

    bad=0

    # ---------- 1) mtime 是否透传到挂载点（R9）----------
    for pair in "securitycenter:$SC_MNT" "authmanager:$AM_MNT"; do
        name=${pair%%:*}
        path=${pair#*:}
        if [ ! -f "$path" ]; then
            echo "FAIL[$name] missing at $path"
            bad=1
            continue
        fi
        got=$(stat -c %Y "$path" 2>/dev/null)
        if [ "$got" = "$FUTURE_TS" ]; then
            echo "OK[$name] mtime=$got"
        else
            echo "FAIL[$name] mtime=$got expect=$FUTURE_TS (mount not propagating)"
            bad=1
        fi
    done

    # ---------- 2) codePath 是否被 /data/app 更新层覆盖（R3）----------
    sc_path=$(pm path com.miui.securitycenter 2>/dev/null | head -1)
    am_path=$(pm path com.lbe.security.miui 2>/dev/null | head -1)
    case "$sc_path" in
        *"/data/app/"*) echo "FAIL[securitycenter] codePath=$sc_path (update layer present)"; bad=1 ;;
        *"/product/"*)  echo "OK[securitycenter] codePath=/product" ;;
        *)              echo "WARN[securitycenter] codePath=$sc_path" ;;
    esac
    case "$am_path" in
        *"/data/app/"*)   echo "FAIL[authmanager] codePath=$am_path (update layer present)"; bad=1 ;;
        *"/system_ext/"*) echo "OK[authmanager] codePath=/system_ext" ;;
        *)                echo "WARN[authmanager] codePath=$am_path" ;;
    esac

    # ---------- 3) 版本号 ----------
    sc_ver=$(dumpsys package com.miui.securitycenter 2>/dev/null | grep -m1 versionName)
    am_ver=$(dumpsys package com.lbe.security.miui 2>/dev/null | grep -m1 versionName)
    echo "version[securitycenter]:$sc_ver"
    echo "version[authmanager]:$am_ver"

    # ---------- 3b) 版本是否符合期望（v2.3，OTA / 更新层检测）----------
    # 只写 WARN，不置 bad：版本不对意味着挂载没生效（OTA 重写 /product、
    # /system_ext，或 /data/app 更新层），清缓存救不了，需人工按 README 清单处理。
    case "$sc_ver" in
        *"$EXPECT_SC"*) : ;;
        *) echo "WARN[securitycenter] version mismatch: got [$sc_ver] expect [$EXPECT_SC] (OTA overwrote or update layer?)" ;;
    esac
    case "$am_ver" in
        *"$EXPECT_AM"*) : ;;
        *) echo "WARN[authmanager] version mismatch: got [$am_ver] expect [$EXPECT_AM] (OTA overwrote or update layer?)" ;;
    esac

    # ---------- 4) 异常处置：清目标缓存，供下次开机自愈 ----------
    if [ "$bad" = "1" ] && [ -d "$CACHE_DIR" ]; then
        n=0
        for f in "$CACHE_DIR"/*/MIUISecurityCenter* "$CACHE_DIR"/*/AuthManager*; do
            [ -e "$f" ] || continue
            rm -f "$f" && n=$((n + 1))
        done
        echo "ACTION: cleared $n cache entries for next-boot self-heal"
    else
        echo "RESULT: all checks passed"
    fi

    echo
} >> "$LOG" 2>&1
