# 方案 B：修复 securitycenter 12.3.5 的 networkSecurityConfig 崩溃

> **目标**：让 HyperOS 4 / Android 17 上的旧版 Game Turbo 面板（securitycenter 12.3.5）
> 稳定运行，不再出现 `Failed to parse XML configuration from ...` 崩溃。
>
> **本文只给方案与验证方法，不含执行步骤。执行方需自行承担风险。**
>
> 前置阅读：`OM-SETTINGS-TRACE.md`（病因取证）、`CLEAN-TEST-PROTOCOL.md`（清脏流程）

---

## 1. 问题定义

### 1.1 崩溃现象

```
FATAL EXCEPTION: main
Process: com.miui.securitycenter.remote
java.lang.RuntimeException: Unable to instantiate application com.miui.securitycenter.Application
  at android.app.LoadedApk.makeApplicationInner(LoadedApk.java:1764)
Caused by: java.lang.RuntimeException: Failed to parse XML configuration from m_settings_privacy
  at android.security.net.config.XmlConfigSource.ensureInitialized(XmlConfigSource.java:117)
  at android.security.net.config.ManifestConfigSource.getPerDomainConfigs(ManifestConfigSource.java:65)
```

**表现**：`com.miui.securitycenter.remote` 进程循环崩溃（每次约 1 秒重启一次），
连带导致设置页面异常、系统行为不稳定。

### 1.2 根因

**manifest 与资源表不同源。**

`android:networkSecurityConfig` 是一个资源 ID，系统按 manifest 里写的 ID
去资源表里取 XML，再按 `network-security-config` schema 解析。

两个版本的映射关系：

| 资源 ID | 12.3.5（A15） | 13.6.5（A17） |
|---|---|---|
| `0x7f150045` | `xml/network_security_config` → `res/8GD.xml`（合法 NSWC） | `xml/m_settings_privacy` → `res/i17.xml`（PreferenceScreen） |
| **`0x7f15004a`** | **`xml/om_settings` → `res/_R2.xml`（PreferenceScreen）** | **`xml/network_security_config` → `res/8GD.xml`（合法 NSWC）** |
| manifest 的 NSWC 属性 | `@0x7f150045` | `@0x7f15004a` |

**崩溃时**：系统拿到的是 `0x7f15004a`（13.6.5 的 manifest），
但资源表是 12.3.5 的（该 ID = `om_settings`，根标签 `<PreferenceScreen>`）
→ schema 不匹配 → 抛 `XmlPullParserException` → `Application` 构造失败。

> 注：报错信息里出现 `m_settings_privacy` 是因为 `XmlConfigSource` 在
> 解析失败时打印的是 manifest 里属性名的**本地化描述**，实际解析的是 `om_settings` 的内容。

### 1.3 为什么"清缓存"只能暂时缓解

`package_cache` 只是 PMS 的**解析结果缓存**，清掉后 PMS 会重新解析。
但只要挂载的 APK 与 PMS 记录的其他元数据（如 `/data/system/packages.xml`
里的 `resourcePath`）不同步，就会再次出现错位。

**这是一个会复发的间歇性故障**，不是"一次清干净就好"。

---

## 2. 方案设计

### 2.1 核心思路

**让 `0x7f15004a` 在 12.3.5 的资源表里也指向一个合法的 network-security-config。**

这样无论是哪份 manifest 生效，解析都能成功：

| 场景 | 系统读到的 NSWC ID | 12.3.5 资源表里该 ID 指向 | 结果 |
|---|---|---|---|
| 用 13.6.5 manifest | `0x7f15004a` | **改成合法 NSWC（本方案）** | ✅ |
| 用 12.3.5 manifest | `0x7f150045` | `network_security_config`（本来合法） | ✅ |

### 2.2 具体改动

**只改一个文件**：

```
12.3.5 APK 内  res/xml/om_settings.xml
  ↓
内容从 <PreferenceScreen>...</PreferenceScreen>
改成 <network-security-config>...</network-security-config>
```

内容直接复用同 APK 里的 `res/xml/network_security_config.xml`（合法且自洽）：

```xml
<?xml version="1.0" encoding="utf-8"?>
<network-security-config>
    <base-config cleartextTrafficPermitted="true" />
    <domain-config>
        <domain includeSubdomains="true">miwifi.com</domain>
        <domain includeSubdomains="true">www.miwifi.com</domain>
        <domain includeSubdomains="true">router.miwifi.com</domain>
        <trust-anchors>
            <certificates src="@raw/wlan_speed" />
            <certificates src="@raw/wlan_speed_new" />
        </trust-anchors>
    </domain-config>
</network-security-config>
```

**不改任何 dex，不改 manifest，不改其他资源。**

### 2.3 代价

| 影响 | 说明 |
|---|---|
| **"优化设置"页面** | securitycenter 里读 `om_settings` 的那个设置页会解析失败 → 页面空白或崩溃 |
| 其他功能 | 不受影响（只有这一处引用了 `om_settings`） |

**这个页面是低频功能**（Game Turbo 相关的锁屏清理、通知管理等），
相对"整个安全中心 `.remote` 进程崩溃"，这个代价可以接受。

---

## 3. 实施步骤

### 3.1 环境要求

| 项 | 要求 |
|---|---|
| 工具 | `apktool.jar`（2.11.x）、`apksigner`、`aapt2` |
| Java | Java 8（32 位，堆上限约 1000 MB） |
| 输入 | 12.3.5 原始 APK（57,906,706 B，md5 `3472a0433f2f859ce92cf93d6ade4aad`） |
| 签名 | **需要能绕过签名校验**（见 §4） |

### 3.2 修改 APK

```bash
# 1) 反编译（含资源）
java -Xmx1000m -jar apktool.jar d -f -o dec MIUISecurityCenter.apk

# 2) 备份并替换
cp dec/res/xml/om_settings.xml dec/res/xml/om_settings.xml.orig
# 用 §2.2 的 XML 内容覆盖 dec/res/xml/om_settings.xml

# 3) 处理两个已知的编译障碍：
rm -rf dec/res/values-ug-rCN        # XML 非良构（line 6978）

# dec/res/values/dimens.xml 里：
#   <item type="dimen" name="android_navigation_bar_size">@android:dimen/...</item>
# 改成：
#   <dimen name="android_navigation_bar_size">48.0dip</dimen>
# （或任何固定值；需替换所有 @android:dimen/ 私有引用）

# 4) 移走 smali，只重编资源（避免 smali 换行符导致的解析失败）
mkdir smali_bak
mv dec/smali dec/smali_classes2 dec/smali_classes3 dec/smali_classes4 smali_bak/

# 5) 重打包
java -Xmx1000m -jar apktool.jar b dec -o patched.apk
```

> **重要**：apktool 只重编资源时会**丢失所有 dex**。
> 必须从原始 APK 里补回 4 个 dex：
> ```
> classes.dex      8,118,620 B
> classes2.dex     8,025,404 B
> classes3.dex     8,739,760 B
> classes4.dex     3,087,052 B
> ```
> 用 zipfile 把它们追加进 `patched.apk`，最终约 56.8 MB。

### 3.3 签名

```bash
apksigner sign --ks debug.keystore \
  --ks-pass pass:android --key-pass pass:android \
  --ks-key-alias androiddebugkey \
  --out final-signed.apk final.apk
```

**注意**：原始 APK 是 MIUI 平台签名（`c9009d01…`）。
改资源后必须**重签为 debug 签名**，这会破坏原签名。
见 §4 的签名绕过要求。

---

## 4. 签名问题（本方案的最大门槛）

| 方案 | 可行性 | 说明 |
|---|---|---|
| 保留原 MIUI 签名 | ❌ | 改资源必破坏签名，且无私钥 |
| **CorePatch 禁用签名校验** | ⚠️ **待验证** | 设备上 `org.lsposed.corepatch` 状态为 `enabled`，但**未验证是否真的生效** |
| 其他签名绕过手段 | ⚠️ 未探索 | 如改 system_server 的 PackageParser 校验逻辑 |

### 4.1 必须做的前置验证（在动 securitycenter 之前）

**用一个无害的系统应用测试 CorePatch 是否真的在工作**：

```bash
# 1) 取一个系统 APK（如 AuthManager），改一个无关紧要的文件（如 assets 里加个空文件）
# 2) 用 debug key 签名
# 3) 通过 Magisk 模块挂载
# 4) 重启后看：logcat 是否报签名校验失败
```

- 若**成功加载** → CorePatch 生效，可以用 debug 签名的 securitycenter
- 若**报 `INSTALL_FAILED_...` 或 `Signature mismatch`** → CorePatch 无效，本方案需要另找出路

**这一步不做，直接挂 securitycenter，会导致安全中心彻底消失（见 §6 回滚）。**

---

## 5. 验证清单（必须全部通过才算成功）

### 5.1 静态验证（上机前）

```bash
# 1) om_settings 已改
aapt2 dump xmltree final.apk --file res/xml/om_settings.xml | head -3
# 期望: E: network-security-config (line=2)

# 2) 4 个 dex 都在
unzip -l final.apk | grep '\.dex'
# 期望: classes.dex / classes2.dex / classes3.dex / classes4.dex

# 3) manifest 未被改动
aapt2 dump xmltree final.apk --file AndroidManifest.xml | grep networkSecurityConfig
# 期望: =@0x7f150045（与原始 12.3.5 一致）

# 4) 版本号未变
aapt2 dump badging final.apk | head -1
# 期望: versionCode='40001235' versionName='12.3.5-260211.0.1'
```

### 5.2 上机验证（关键，不能只测一页）

**每次重启后必测这 6 项**：

| # | 检查 | 命令 / 操作 | 期望 |
|---|---|---|---|
| 1 | 版本切换 | `dumpsys package com.miui.securitycenter \| grep -m1 versionName` | `12.3.5-260211.0.1` |
| 2 | **`.remote` 进程稳定** | `ps -A \| grep securitycenter.remote`，连续观察 5 分钟 | 进程 PID **不变**，不重启 |
| 3 | **零崩溃** | `logcat -d -b crash \| grep -c 'Process: com.miui.securitycenter'` | `0` |
| 4 | 设置→安全 | `am start -a android.settings.SECURITY_SETTINGS` | 正常打开 |
| 5 | 应用管理 | 设置→应用→任意应用→权限管理 | 正常打开 |
| 6 | 其他权限 | 上一步→其他权限 | 正常打开（v1.2 修的那页） |

**第 2 项是决定性的**——v1.2 就是栽在这里：当时只看了"进程存在"，没观察它是否在循环重启。

### 5.3 连续重启测试

**至少重启 3 次**，每次重复 §5.2 的 6 项。
间歇性故障只有多次重启才能暴露。

---

## 6. 回滚

### 6.1 常规回滚

```bash
# Termux / adb
su -c "touch /data/adb/modules/oldgameturbo/disable"
su -c "rm -rf /data/system/package_cache/*"
reboot
```

重启后：
- securitycenter 回 13.6.5
- AuthManager 回 4.0.0（如果也挂了 v1.2 里的 AuthManager）
- 设置恢复正常

### 6.2 崩到无法操作时

1. 长按电源强制关机
2. **音量下 + 电源** 进 Magisk 安全模式（禁用所有模块）
3. 或 **音量上 + 电源** 进 TWRP：
   ```
   Mount → Data
   Advanced → File Manager → /data/adb/modules/
   → 在 oldgameturbo/ 里新建空文件 disable
   ```
4. 重启

### 6.3 必须保留的备份

| 文件 | 位置 | 用途 |
|---|---|---|
| `MIUISecurityCenter.apk`（13.6.5 原版） | `_backup_stock/` | 恢复系统 |
| `AuthManager.apk`（4.0.0 原版） | `/sdcard/AuthManager-A17-4.0.0-backup.apk` | 恢复权限系统 |
| 12.3.5 原始 APK | `oldgameturbo/system/...` | 重新制作模块 |

---

## 7. 成功率评估

| 环节 | 风险 | 说明 |
|---|---|---|
| 改 XML + 重打包 | **低** | 操作已验证可行（§3.2 的坑都已列出） |
| **签名绕过（CorePatch）** | **高（未知）** | 未验证；失败则整个方案不成立 |
| 崩溃修复效果 | **中** | 理论上成立，但需实测 `.remote` 是否真的稳定 |
| "优化设置"页副作用 | 已知 | 该页会坏，可接受 |

**最大不确定性是签名**。建议先做 §4.1 的验证。

---

## 8. 与已有方案的关系

| 版本 | 方案 | 状态 |
|---|---|---|
| v1.0 / v1.1 | 整包挂载 12.3.5 | ❌ **有缺陷**（`.remote` 崩溃，已确认） |
| v1.2 | 整包 + AuthManager 1.9.2 | ❌ **有缺陷**（同上，且引入新问题） |
| **方案 B** | 改 `om_settings.xml` 为合法 NSWC | ❌ **失败**（sharedUserId 签名门槛，见 §10） |
| **方案 C** | 原签名整包 + 开机自动清 `package_cache` | ⏳ 建议方向，见 §10.4 |

**v1.1 和 v1.2 应在 GitHub 上标注"严重缺陷，勿用"。**

---

## 9. 一句话总结

**把 12.3.5 APK 里 `om_settings.xml` 的内容换成合法的 network-security-config，
让 `0x7f15004a` 这个 ID 在两种 manifest 下都能解析成功。**

改动只有一个文件，但需要解决签名问题。**先验证 CorePatch，再动 securitycenter。**

---

## 10. 执行结果（2026-12-07 20:40，实测）

**结论：方案 B 失败，卡在签名门槛。已回滚，设备恢复原版 13.6.5。**

| 环节 | 结果 |
|---|---|
| §4.1 CorePatch 验证（AuthManager 4.0.0 加 assets 探针 + debug 签名挂载） | ✅ **通过**：PMS 正常接受，`pkgFlags=[SYSTEM]`，进程在跑，签名哈希与平台签名不同，无签名报错 |
| §3.2 改 APK（apktool 2.11.1 `-s` 反编译，dex 原样保留，无需手动补回） | ✅ 成功 |
| §5.1 静态验证 | ✅ 四项全过：`om_settings` 根标签 `network-security-config`；4 dex 齐全；manifest NSWC=`@0x7f150045`；`versionCode=40001235`；`0x7f15004a` 仍映射 `xml/om_settings`（ID 未漂移） |
| 上机挂载（单包模块 `oldgameturbo_planb`，清 package_cache 后重启） | ❌ **包被 PMS 整个拒扫**，securitycenter 从系统消失 |

### 10.1 决定性证据（开机 logcat）

```
W/PackageManager: Failed to scan /product/priv-app/MIUISecurityCenter:
  Reconcile failed: Signature mismatch for shared user:
  SharedUserSetting{7aa0f48 android.uid.system/1000}
```

### 10.2 根因：计划漏掉了 sharedUserId 约束

12.3.5 的 manifest 声明 `android:sharedUserId="android.uid.system"`。
共享 UID 的成员必须与共享组（平台签名的 framework 本身）签名一致。
**CorePatch 绕过了安装流的签名检查，但没有绕过 A17 开机扫描的
reconcile 共享用户签名检查**——AuthManager 没有 sharedUserId 所以探针通过，
securitycenter 有所以必死。这不是 CorePatch 配置问题，是它的能力边界。

旁证：对补丁包执行 `pm install -r`，签名阶段被 CorePatch 放行后撞上第二道墙：
`INSTALL_FAILED_DUPLICATE_PERMISSION: hyperos.permission.READ_AIACTION
already owned by com.xiaomi.aicr`（开机扫描时此项仅为 warning，不致命）。

### 10.3 回滚验证（已通过）

`touch disable` + 清 `package_cache` + 重启后：
securitycenter `13.6.5-261003.0.1`（/product，66,997,874 B 原版）、
AuthManager `4.0.0`（/system_ext，9,407,906 B 原版）、crash buffer 中
securitycenter 0 条。设备上残留两个已禁用模块：`oldgameturbo_planb`、
`corepatch_probe`（待确认后删除）。

### 10.4 对后续方向的启示

- **改 APK + debug 签名这条路对 securitycenter 彻底死**（除非拿到平台私钥，
  或写出能 hook 开机 reconcile 路径的模块——工作量远超收益）。
- 12-01 判别实验已证明：**原版平台签名的 12.3.5 单包挂载本身可用**，
  崩溃只发生在 PMS 元数据未刷新时。复发问题的正解不是改 APK，而是
  **让模块在每次开机时（post-fs-data 阶段、PMS 扫描前）自动清
  `/data/system/package_cache`**，保证元数据永远与挂载的 APK 同源。
  此方向无需动签名，建议作为方案 C 验证。
- 产物：`sc-planb-signed.apk`（57,665,550 B，静态全过但上机必死，仅存档）、
  开机证据日志 `boot3.log`（见会话工作目录 planb-work）。

---

## 11. 方案 C：原签名整包 + 开机自动清 package_cache（建议方向）

> 方案 B 失败后，§10.4 指出的正解方向。**本文只给设计，不含执行。**

### 11.1 为什么这条路可行

**12-01 判别实验已证明**：用**原始平台签名的 12.3.5** 单包挂载，
系统能正常启动、无崩溃（当时测得 0 crash）。

问题只在于：**PMS 的 `package_cache` 有时会残留 13.6.5 的解析结果**，
导致 manifest 与资源表错位 → `om_settings` 崩溃。

**关键区别**：

| | 方案 B | 方案 C |
|---|---|---|
| APK 签名 | debug（改动资源后重签） | **原始 MIUI 平台签名** |
| sharedUserId 检查 | ❌ 被 reconcile 拒绝 | ✅ 天然通过 |
| 崩溃原因 | 签名不匹配 | 缓存未刷新 |
| 修复手段 | 改资源（无效） | **每次开机清缓存** |

### 11.2 设计

在模块的 `post-fs-data.sh` 里，**PMS 扫描前**清掉解析缓存：

```sh
#!/system/bin/sh
# post-fs-data.sh — 在 PMS 扫描前清掉解析缓存，保证元数据与挂载的 APK 同源
MODDIR=${0%/*}
LOG=/cache/oldgameturbo.log

{
  echo "=== $(date) ==="
  if [ -d /data/system/package_cache ]; then
    rm -rf /data/system/package_cache/*
    echo "cleared package_cache entries: $(ls /data/system/package_cache | wc -l)"
  fi
} >> "$LOG" 2>&1
```

**时机很关键**：`post-fs-data` 阶段 `/data` 已挂载但 PMS 尚未开始扫描，
此时清空缓存能让 PMS 在新一轮扫描时重新解析，读到挂载的 12.3.5。

### 11.3 模块内容

```
oldgameturbo/
├── module.prop
├── post-fs-data.sh                      ← 新增：清 package_cache
└── system/product/priv-app/MIUISecurityCenter/MIUISecurityCenter.apk
                                          ← 原始 12.3.5，签名未改动
```

**不包含 AuthManager**（方案 B 的教训：AuthManager 降级会引入新问题）。

### 11.4 验证清单

必须比方案 B 更严格——**方案 B 就是验证不足才漏掉了 sharedUserId**：

| # | 检查 | 判据 |
|---|---|---|
| 1 | 签名未变 | `apksigner verify` 输出 `c9009d01…` |
| 2 | 版本切换 | `versionName=12.3.5-260211.0.1` |
| 3 | **`.remote` 进程稳定 5 分钟** | PID 不变（用 `ps -A -o PID,ETIME,NAME` 观察） |
| 4 | **连续 3 次重启后仍稳定** | 每次重启后重复 #2 #3 #5 |
| 5 | 零崩溃 | `logcat -d -b crash \| grep -c 'com.miui.securitycenter'` = 0 |
| 6 | 设置→安全 | 能打开 |
| 7 | 权限管理 / 其他权限 | 能打开 |
| 8 | 游戏面板 | 滑出侧边栏，曲线显示 |

### 11.5 风险

| 风险 | 说明 |
|---|---|
| 清缓存的开销 | 每次开机 PMS 要重新解析所有包，开机慢几秒 |
| 副作用 | `package_cache` 是纯缓存，清空不影响功能；但极端情况下可能导致首次开机权限初始化延迟 |
| 仍可能复发 | 如果 PMS 在开机后**又**重建了旧缓存（例如系统服务触发了重扫），问题会回来 |

**第 3 条是最大不确定性**——需要在多次重启 + 长时间使用后观察。

### 11.6 与方案 B 的关系

方案 B 证明了 **12.3.5 的 `om_settings` 与 13.6.5 的 manifest 必然冲突**。
方案 C 不修这个冲突，而是**保证系统始终用 12.3.5 自己的 manifest**（原签名 = 原 APK）。
