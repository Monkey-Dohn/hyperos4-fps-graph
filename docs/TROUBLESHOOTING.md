# 故障自查手册

> 按**症状**查。每条给：**怎么确认** → **怎么办**。
> 所有命令都假定 `adb` 可用（`C:\platform-tools\adb.exe`），设备已 root。
> 涉及系统改动前先读 [`WORKFLOW.md`](WORKFLOW.md)。

---

## 快速体检（30 秒）

不确定问题在哪，先跑这段：

```bash
# 1) 模块还在吗、什么版本
adb shell su -c 'ls /data/adb/modules/oldgameturbo/; grep ^version= /data/adb/modules/oldgameturbo/module.prop'
# 期望: module.prop post-fs-data.sh service.sh system  且 version=v2.3

# 2) 版本切过去了吗
adb shell dumpsys package com.miui.securitycenter | grep -m1 versionName   # 12.3.5-260211.0.1
adb shell dumpsys package com.lbe.security.miui | grep -m1 versionName     # 1.9.2

# 3) 两挂载点 mtime（2037 = 正常）
adb shell su -c 'stat -c "%Y %n" /product/priv-app/MIUISecurityCenter/MIUISecurityCenter.apk /system_ext/priv-app/AuthManager/AuthManager.apk'

# 4) 开机自检日志最后一块
adb shell su -c 'tail -12 /cache/oldgameturbo.log'
# 期望: RESULT: all checks passed，且无 WARN

# 5) 崩溃
adb shell 'logcat -d -b crash | grep -cE "Process: com.miui.securitycenter|Process: com.lbe"'
# 期望: 0
```

**五项都正常** → 问题不在这四个包上，往下按症状查。
**任一项异常** → 直接跳到对应症状。

---

## 症状 1：面板变回新版圆环 UI（曲线消失）

### 原因 A：应用商店静默更新覆盖了挂载（最常见）

**确认**：

```bash
adb shell pm path com.miui.securitycenter
adb shell pm path com.lbe.security.miui
```

出现 `/data/app/` 就是中招（`/product` 和 `/system_ext` 才是正常）。

**处置**：按 README「1. 清脏」，然后重启。

```bash
adb shell su -c 'pm uninstall-system-updates com.miui.securitycenter'
adb shell su -c 'pm uninstall-system-updates com.lbe.security.miui'
adb shell su -c 'rm -rf /data/system/package_cache/*'
adb reboot
```

**长期预防**：关闭 GetApps 对这两个包的自动更新。

---

### 原因 B：OTA 覆盖了 `/product`

**确认**：

```bash
adb shell dumpsys package com.miui.securitycenter | grep -m1 versionName
```

**不是** `12.3.5-260211.0.1` → OTA 重写了分区。

**处置**：OTA 会破坏 systemless 挂载的源。重新装一次模块：

```bash
adb push OldGameTurbo-v2.3.zip /sdcard/
adb shell su -c 'magisk --install-module /sdcard/OldGameTurbo-v2.3.zip'
adb reboot
```

---

### 原因 C：模块被禁用了

**确认**：

```bash
adb shell su -c 'ls /data/adb/modules/oldgameturbo/disable 2>/dev/null && echo DISABLED || echo ACTIVE'
```

**处置**：`adb shell su -c 'rm -f /data/adb/modules/oldgameturbo/disable'` + 重启。

---

## 症状 2：滑不出侧边栏 / 面板呼不出

### 原因 A：游戏没在数据库里登记（**装完模块最容易踩的坑**）

**确认**：进游戏登录界面，横屏，从**右边缘顶部**向内滑
（2400×1080 下把手在 `frame=[2386,0][2400,308]`，手势 `input swipe 2393 154 1600 154 300`）。

仍呼不出 → 检查 DB 里有没有这个游戏的登记行：

```bash
adb shell su -c 'ls -l /data/data/com.miui.securitycenter/databases/gamebooster.db'
```

> **`P1-DB-RESULT.md` 的结论**：侧边栏只对 `gamebooster_table` 里有**游戏登记行**
> 的游戏出现。删掉行 + 重启 → 呼不出；恢复 → 立刻恢复。**SC 不会自动补行**，
> 启动游戏或重启都不会补。

**处置**（最简单，零风险，已实测）：

```
手机管家 → 游戏加速 → 添加游戏 → 把目标游戏的开关打开一次
```

一次开关 ON 就会写入登记行（实测：对未登记游戏操作后 DB 101→102 行）。

---

### 原因 B：手势位置不对

**确认**：把手**只在右边缘顶部**，且**横屏**才有。左边缘滑动无效。

**处置**：改用 `input swipe 2393 154 1600 154 300`（横屏 2400×1080）。

---

### 原因 C：侧边栏服务没起

**确认**：

```bash
adb shell dumpsys window | grep -i FloatAssistantView
# 期望: 有窗口记录
```

**处置**：`adb shell am force-stop com.miui.securitycenter` 后重新进游戏。

---

## 症状 3：设置 / 安全中心崩溃

### 原因 A：`.remote` 进程循环重启（v1.x 的经典故障）

**确认**：

```bash
# 隔 60 秒看两次，PID 变了就是循环重启
adb shell 'ps -A -o PID,ETIME,NAME | grep securitycenter.remote'
adb shell 'logcat -d -b crash | grep -A5 "com.miui.securitycenter.remote" | head -20'
```

看到 `Failed to parse XML configuration from ...` → 是缓存不同源。

**处置**：确认模块版本 ≥ v2.1（有对称 mtime 保护），然后：

```bash
adb shell su -c 'rm -rf /data/system/package_cache/*'
adb reboot
```

若重启后仍崩 → 检查 mtime：

```bash
adb shell su -c 'stat -c %Y /product/priv-app/MIUISecurityCenter/MIUISecurityCenter.apk'
# 不是 2114352000 → post-fs-data.sh 没生效，检查模块是否被禁用
```

---

### 原因 B：`BadParcelableException: 0x4F4B4F01`

**确认**：`logcat -d -b crash | grep 0x4F4B4F01`

这表示 `PermissionInfo` 字段数错位（securitycenter 读 6 个，AuthManager 写了 8 个）。

**处置**：AuthManager 没有降到 1.9.2。确认：

```bash
adb shell dumpsys package com.lbe.security.miui | grep -m1 versionName
# 必须是 1.9.2，不是 4.0.0
adb shell pm path com.lbe.security.miui
# 必须是 /system_ext，不是 /data/app
```

**处置**：清脏（症状 1 原因 A）或重装模块。

---

### 原因 C：`Reconcile failed: Signature mismatch`

**确认**：开机 logcat 里 `Failed to scan ... Signature mismatch for shared user`。

**这意味着挂载的 APK 签名不是平台签名**——你不该遇到，除非自己改过 APK。

**处置**：确认模块里的 APK 没被替换过：

```bash
adb shell su -c 'md5sum /data/adb/modules/oldgameturbo/system/product/priv-app/MIUISecurityCenter/MIUISecurityCenter.apk'
# 期望: 3472a0433f2f859ce92cf93d6ade4aad
```

不一致 → 重新下载 release zip 重装。

---

## 症状 4：开机自检日志出现 WARN

### `WARN[securitycenter] version mismatch`

**含义**：版本不是期望值——OTA 覆盖或更新层干扰。**不影响当前运行，但需要处理。**

**处置**：按症状 1 原因 A/B 处理。

---

### `FAIL[...] mtime not propagating`

**含义**：Magisk 没把 mtime 透传到挂载点。可能是 Magisk 版本改变了挂载实现。

**脚本会自动清缓存**（下次开机重新解析），但根因需要看：

```bash
adb shell su -c 'stat -c %Y /data/adb/modules/oldgameturbo/system/product/priv-app/MIUISecurityCenter/MIUISecurityCenter.apk'
# 若不是 2114352000 → post-fs-data.sh 的 touch 失败了
```

---

### `FAIL[...] update layer present`

**含义**：`/data/app` 有更新层覆盖挂载。

**处置**：症状 1 原因 A。

---

## 症状 5：Camera / 其他系统应用消失

**确认**：

```bash
for p in com.android.camera com.android.settings com.miui.home com.android.phone \
         com.miui.securitycenter com.miui.gallery com.lbe.security.miui; do
  printf "%-30s " "$p"; pm path "$p" >/dev/null 2>&1 && echo OK || echo MISSING
done
adb shell pm list packages -d | grep -i <包名片段>
```

**若在禁用列表**：

```bash
adb shell su -c 'pm enable <包名>'
```

**若 MISSING**（被卸载）：

```bash
adb shell su -c 'pm install-existing <包名>'
```

> **本模块不会禁用或卸载任何系统应用**——它只做 bind mount。
> 若发现应用消失，先查是不是别的模块（`system_app_nuker`、`google_switch` 等）干的。

---

## 症状 6：想彻底删除模块

```bash
# 1) 禁用 + 重启（回到官方 13.6.5 / 4.0.0）
adb shell su -c 'touch /data/adb/modules/oldgameturbo/disable'
adb reboot

# 2) 确认已回原版
adb shell dumpsys package com.miui.securitycenter | grep -m1 versionName   # 13.6.5-261003.0.1
adb shell dumpsys package com.lbe.security.miui  | grep -m1 versionName   # 4.0.0

# 3) 彻底移除
adb shell su -c 'rm -rf /data/adb/modules/oldgameturbo'
adb shell su -c 'rm -rf /data/system/package_cache/*'
adb reboot
```

**boot loop 时**（adb 连不上）：TWRP → Mount Data → File Manager →
`/data/adb/modules/oldgameturbo/` 建 `disable` → 重启。

---

## 症状 7：adb 连不上

**USB**：

1. 设置 → 开发者选项 → **USB 调试** 打开
2. 插线后下拉通知栏，选 **「传输文件（MTP）」**，不能是「仅充电」
3. 弹「允许 USB 调试吗？」→ **允许**

**无线**：

```bash
# 手机: 开发者选项 → 无线调试 → 使用配对码配对
adb pair <IP:端口> <配对码>
adb connect <IP:端口>
```

**频繁掉线**（本机已知现象）：

```bash
adb kill-server; adb start-server   # 通常是 daemon 状态坏了
```

> 有记录：王者荣耀启动瞬间会重置 USB（游戏模式等），改用无线更稳。

---

## 症状 8：安全扫描 / 优化 跳应用商店「暂未收录该应用」

### 原因

12.3.5 打开「安全扫描」时会拼一个 Intent：

```
mimarket://details?id=com.miui.securitymanager
```

**`com.miui.securitymanager` 是独立的安全扫描应用**，它没装 → 应用商店也搜不到（下架）
→ 显示「应用商店暂未收录该应用」。（13.6.5 里也有同样的引用，这是 MIUI 遗留的旧链接。）

### 处置：装系统的那个 APK

系统里**已经有**这个 APK，只是没被包管理器注册（`pm list packages` 看不到它）：

```bash
adb shell su -c 'pm install /product/data-app/MIUISecurityManager/MIUISecurityManager.apk'
```

**装完立即生效**，不用重启。安全扫描 / 优化 会直接打开界面。

### 确认

```bash
adb shell pm path com.miui.securitymanager
# 期望: package:/data/app/.../com.miui.securitymanager.../base.apk
adb shell dumpsys package com.miui.securitymanager | grep -m1 versionName
# 本机实测 21.0
```

### 注意

- 这是 `/data/app` 的普通安装，**不依赖模块**；重置数据或刷机后需重新执行一次。
- 它不是必须的——不装只影响「安全扫描 / 优化」两个入口，其他 10 个页面正常。

---

## 一句话

**90% 的问题落在三件事上：版本没切（OTA/更新层）、DB 没登记行（滑不出）、缓存不同源（崩溃）。**
**三个都有明确判据和处置，不用猜。**
