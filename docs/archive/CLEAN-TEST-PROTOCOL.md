# 判别实验手册：干净整包替换到底会不会崩

> 目的：**判定** `oldgameturbo` 整包替换这条路是否可行。
> 不是修复、不是移植，只做一次受控实验，拿到 yes/no。
>
> 前置依据：[`OM-SETTINGS-TRACE.md`](OM-SETTINGS-TRACE.md) 已证明
> **两个完整 APK 各自都自洽**，之前那次崩溃是「新 manifest + 旧资源表」混装造成。
> 所以「旧版单独挂载会不会崩」这个问题**至今没有干净地测过**。
>
> 本文含执行步骤。执行方按顺序做，每步有判据，**不要跳步、不要批量**。

---

## 0. 现成方案调研结论（M1 要求）

| 项目 | 目标 | 判定 |
|---|---|---|
| [reiryuki/Miui-Security-Center-Magisk-Module](https://github.com/reiryuki/Miui-Security-Center-Magisk-Module) | 让小米应用在**非 MIUI ROM** 上运行 | ❌ 方向相反 |
| [Mods-Center](https://github.com/Mods-Center) HyperOS Security Center | 基于**现役版本**魔改（去广告/解锁功能） | ❌ 不解决跨版本差异；自身有 [issue #6](https://github.com/Mods-Center/HyperOS-Security-Center/issues/6) malformed XML 崩溃 |
| [HyperOS Modded Security App V2](https://4pda.to/forum/index.php?showtopic=915158&st=1800#2) | 同上，适配到 Android 13 | ❌ 版本不匹配 |

**结论**：无现成方案可复用，必须自测。

---

## 1. 当前基线（2026-12-01 19:20 实测）

```
设备:       M2007J17C / gauguinpro / HyperOS 4.0.5.0 / Android 17 / SDK 37
Build:      CP2A.260605.016
uptime:     ~2950 s（刚跑起来，状态干净）

com.miui.securitycenter  13.6.5-261003.0.1   pm path = /product/priv-app/MIUISecurityCenter/MIUISecurityCenter.apk
com.miui.securityadd     9.12.12-260901.0.1
com.miui.securitycore    4.4.4.4-4-260914

/data/adb/modules/oldgameturbo   不存在（桌面那份是唯一副本）
/data/system/package_cache       1 个条目
```

**待装目标**（`<LOCAL_PATH>\Desktop\oldgameturbo\`）：

```
system/product/priv-app/MIUISecurityCenter/MIUISecurityCenter.apk   57,906,706 B  12.3.5-260211.0.1
system/product/app/MIUISecurityAdd/MIUISecurityAdd.apk              31,755,917 B  9.12.03-250829.0.1
system/product/app/SecurityCoreAdd/SecurityCoreAdd.apk              37,461,027 B  3.2.7-3-260203
```

三者签名均为 MIUI 平台签名 `c9009d01…`（与设备一致）。

**原版备份**：`oldgameturbo\_backup_stock\` 已有三个原版 APK（13.6.5 / 9.12.12 / 4.4.4.4）。

---

## 2. 阶段 0：清脏（必做，不可省）

脏状态是上次失败的源头。**只挂一个包**的前提是环境绝对干净。

### 2.1 清理 PMS 侧

```bash
ADB="C:/platform-tools/adb.exe"
D=<设备序列号>

# 1) 卸掉任何 /data/app 更新层（关键！上次崩溃的元数据漂移就来自这里）
$ADB -s $D shell "su -c 'pm uninstall-system-updates com.miui.securitycenter'"

# 2) 确认已回 /product
$ADB -s $D shell "pm path com.miui.securitycenter"
# 必须输出: package:/product/priv-app/MIUISecurityCenter/MIUISecurityCenter.apk
```

### 2.2 清解析缓存（需 TWRP 或 root）

```bash
# root 可用时
$ADB -s $D shell "su -c 'rm -rf /data/system/package_cache/*'"

# root 不可用 / 想更彻底时进 TWRP：
#   adb reboot recovery
#   Mount → 勾选 Data
#   Advanced → File Manager → /data/system/ → 删除 package_cache 整个目录
#   Reboot → System
```

### 2.3 确认设备上没有残留模块

```bash
$ADB -s $D shell "su -c 'ls /data/adb/modules/ | grep -i oldgame'"
# 必须为空
```

### 2.4 重启并验证基线

```bash
$ADB -s $D reboot
# 等 boot_completed
$ADB -s $D shell "wm dismiss-keyguard"

# 三条验证
$ADB -s $D shell "dumpsys package com.miui.securitycenter | grep -m1 versionName"
# 期望: versionName=13.6.5-261003.0.1

$ADB -s $D shell "pm path com.miui.securitycenter"
# 期望: /product/priv-app/...

$ADB -s $D shell "logcat -d -b crash | grep -c 'Process: com.miui.securitycenter'"
# 期望: 0（或只有很久以前的）
```

**阶段 0 判据：三条全过才继续。任何一条不过 → 停下，先解决脏状态。**

---

## 3. 阶段 1：只挂 securitycenter（单个包）

### 3.1 构造最小模块

```bash
# 在电脑上（PowerShell）
$M = "<LOCAL_PATH>\Desktop\oldgameturbo\_testmod"
Remove-Item -Recurse -Force $M -ErrorAction SilentlyContinue
New-Item -ItemType Directory -Path "$M\system\product\priv-app\MIUISecurityCenter" -Force | Out-Null

# 只放 securitycenter 一个 APK
Copy-Item "<LOCAL_PATH>\Desktop\oldgameturbo\system\product\priv-app\MIUISecurityCenter\MIUISecurityCenter.apk" `
          "$M\system\product\priv-app\MIUISecurityCenter\MIUISecurityCenter.apk"

@"
id=oldgameturbo_test
name=Old Game Turbo Test (securitycenter only)
version=0.1
versionCode=1
author=Dohn
description=Discriminating test: securitycenter 12.3.5 only
"@ | Set-Content -Encoding ASCII "$M\module.prop"
```

### 3.2 推到设备并启用

```bash
$ADB -s $D shell "su -c 'rm -rf /data/adb/modules/oldgameturbo_test'"
$ADB -s $D push "$M" /data/local/tmp/oldgameturbo_test
$ADB -s $D shell "su -c 'cp -r /data/local/tmp/oldgameturbo_test /data/adb/modules/ && chmod -R 755 /data/adb/modules/oldgameturbo_test && rm -rf /data/local/tmp/oldgameturbo_test'"

# 确认结构
$ADB -s $D shell "su -c 'find /data/adb/modules/oldgameturbo_test -type f'"
# 期望只有两个文件：module.prop 和 .../MIUISecurityCenter.apk
```

### 3.3 重启

```bash
$ADB -s $D reboot
```

**开机后立刻**（不要等界面）：

```bash
# 给它 60 秒
Start-Sleep -Seconds 60
$ADB -s $D shell "getprop sys.boot_completed"
```

---

## 4. 阶段 2：判定（三条判据）

### 判据 1：包版本是否真的切过去了

```bash
$ADB -s $D shell "dumpsys package com.miui.securitycenter | grep -m1 versionName"
```

| 输出 | 含义 |
|---|---|
| `versionName=12.3.5-260211.0.1` | ✅ 挂载生效 |
| `versionName=13.6.5-261003.0.1` | ❌ 模块没生效（检查挂载 / 权限 / 有没有 disable 文件） |

### 判据 2：**核心判据** —— om_settings 崩溃是否还在

```bash
$ADB -s $D shell "logcat -d -b crash | grep -E 'Failed to parse XML|PreferenceScreen|om_settings'"
```

| 输出 | 含义 |
|---|---|
| **空** | ✅ **假失败成立**：之前是混装，干净替换不崩 → 这条路可行 |
| 有 `Failed to parse XML configuration from om_settings` | ❌ **真失败**：确实是跨版本不兼容 → 这条路彻底死 |

**这一条是本次实验的唯一目的。其他都是附带信息。**

### 判据 3：还有没有别的死法

```bash
$ADB -s $D shell "logcat -d -b crash | grep -A3 'Process: com.miui.securitycenter'" | head -40
```

看栈顶类型：

| 栈顶 | 含义 | 后续 |
|---|---|---|
| `XmlConfigSource` / `network-security-config` | 同上，崩溃点 A | 走 §5-A |
| `NoClassDefFoundError` / `NoSuchMethodError` | 跨版本 API 缺失 | 走 §5-B |
| `No package ID 7f` | 资源表没注册 | 走 §5-C |
| 空 / 其他 | 可能起来了 | 直接看 §5-D 的界面验证 |

---

## 5. 分支处置

### §5-A 仍然报 om_settings

**判定**：干净替换也崩 → 说明 `0x7f15004a` 撞车不是混装造成的，而是
**PMS 在加载时用了旧版的 manifest 属性但读了库里的资源**（框架层行为，非 APK 可控）。

**此时唯一活路**：改旧版 APK 的 manifest，把 `networkSecurityConfig` 属性删掉，让框架跳过 NSWC 解析。

```powershell
# 1) 反编译（保留资源，改 manifest）
java -jar apktool.jar d -f -o sec_mod system/product/priv-app/MIUISecurityCenter/MIUISecurityCenter.apk

# 2) 编辑 sec_mod/AndroidManifest.xml，删除这一行：
#    android:networkSecurityConfig="@xml/network_security_config"

# 3) 重编译
java -jar apktool.jar b sec_mod -o sec_mod.apk
```

**但这会破坏签名** → 需要 CorePatch → 而 CorePatch 在本机不加载（见 `DEVELOPMENT.md` 16.5）
→ **此路基本死**。

### §5-B 报 NoClassDefFound / NoSuchMethod

**判定**：旧版调用 A17 已删除/改签名的 API → 真正的跨版本不兼容。

**处置**：放弃。改 smali 适配每个 API 变化是无底洞，成功率极低。

### §5-C 报 No package ID 7f

**判定**：APK 没被 PMS 接受（资源表解析失败或签名问题）。

**检查顺序**：
```bash
# 1) 签名对不对
$ADB -s $D shell "su -c 'dumpsys package com.miui.securitycenter | grep -E \"signatures|pkgFlags\"' | head -3"

# 2) APK 本身可读
$ADB -s $D shell "su -c 'ls -l /product/priv-app/MIUISecurityCenter/MIUISecurityCenter.apk'"
# 对比旧版原始大小 57906706

# 3) PMS 解析日志
$ADB -s $D shell "logcat -d | grep -iE 'PackageManager.*securitycenter|Failed to parse.*MIUISecurityCenter'"
```

### §5-D 没崩，起来了

**验证界面**（这条才是最终目标）：

```bash
# 1) 进程在跑
$ADB -s $D shell "ps -A | grep securitycenter"

# 2) 设置→安全 能打开
$ADB -s $D shell "am start -a android.settings.SECURITY_SETTINGS"
Start-Sleep -Seconds 4
$ADB -s $D shell "dumpsys window | grep mCurrentFocus"

# 3) 进游戏看面板
$ADB -s $D shell "settings put system pref_open_game_booster 1"
$ADB -s $D shell "am start -n com.tencent.tmgp.dfm/com.epicgames.ue4.GameActivity"
Start-Sleep -Seconds 30
$ADB -s $D shell "input swipe 60 60 800 800 400"
Start-Sleep -Seconds 10
# 截图看面板是不是旧版（251×54dp 曲线 + 大数字 + 底部 RadioGroup）
$ADB -s $D shell "su -c 'screencap -p /data/local/tmp/p.png'"
$ADB -s $D pull /data/local/tmp/p.png ./panel.png
```

**如果这里起来了** → 记录结果，进入阶段 3（渐进加包）。

---

## 6. 阶段 3：渐进增加（仅在 §5-D 成功后）

**一次只加一个包，每次重启后验证判据 1+2。**

```bash
# 3.1 加 MIUISecurityAdd 9.12.03
#     system/product/app/MIUISecurityAdd/MIUISecurityAdd.apk

# 3.2 加 SecurityCoreAdd 3.2.7
#     system/product/app/SecurityCoreAdd/SecurityCoreAdd.apk
```

每次加完都要查：
```bash
$ADB -s $D shell "dumpsys package com.miui.securityadd | grep -m1 versionName"   # 9.12.03-250829.0.1
$ADB -s $D shell "dumpsys package com.miui.securitycore | grep -m1 versionName"  # 3.2.7-3-260203
$ADB -s $D shell "logcat -d -b crash | grep -cE 'FATAL EXCEPTION'"
```

---

## 7. 回滚（任何阶段失败）

### 7.1 常规回滚

```bash
$ADB -s $D shell "su -c 'touch /data/adb/modules/oldgameturbo_test/disable'"
$ADB -s $D reboot
# 等 60s
$ADB -s $D shell "pm path com.miui.securitycenter"
# 必须回到 /product/priv-app/MIUISecurityCenter/MIUISecurityCenter.apk
```

### 7.2 boot loop 时（adb 连不上）

1. 长按电源键强制关机
2. **音量上 + 电源** 进入 TWRP
3. `Mount` → 勾选 `Data`
4. `Advanced` → `File Manager` → `/data/adb/modules/`
5. 进入 `oldgameturbo_test` → 创建文件 `disable`
6. 重启

### 7.3 彻底清除

```bash
$ADB -s $D shell "su -c 'rm -rf /data/adb/modules/oldgameturbo_test'"
$ADB -s $D shell "su -c 'pm uninstall-system-updates com.miui.securitycenter'"
$ADB -s $D reboot
```

### 7.4 回滚后必查

```bash
$ADB -s $D shell "pm path com.miui.securitycenter"
$ADB -s $D shell "dumpsys package com.miui.securitycenter | grep -m1 versionName"
# 期望: /product/priv-app/...  +  13.6.5-261003.0.1
```

**如果 `pm path` 不对**，用原版备份恢复：
```bash
# 模块方式挂回原版（_backup_stock 里的三个）
# 或 pm uninstall-system-updates + 重启
```

---

## 8. 记录模板

执行完请把结果填进这张表，追加到 `OM-SETTINGS-TRACE.md` 末尾：

```markdown
## 判别实验结果（YYYY-MM-DD HH:MM）

| 检查项 | 结果 |
|---|---|
| 阶段 0 清脏完成 | 是 / 否 |
| 阶段 1 挂载成功 | 是 / 否 |
| 判据 1：versionName | 12.3.5-260211.0.1 / 13.6.5 / 其他 |
| **判据 2：om_settings 崩溃** | **空 / 仍报错** |
| 判据 3：其他崩溃栈 | （贴栈顶 3 行） |
| 结论 | 假失败（可行）/ 真失败（死路）/ 部分可用 |

### 附：完整 crash log 片段
（贴 logcat -d -b crash 的相关段）
```

---

## 9. 时间与风险

| 阶段 | 耗时 | 风险 |
|---|---|---|
| 阶段 0 清脏 | 10 min（含重启） | 无 |
| 阶段 1 挂载 | 5 min | 低（只是放文件） |
| 阶段 2 判定 | 5 min | 中（可能需要回滚） |
| 阶段 3 加包 | 15 min | 中 |
| **总计** | **约 40 分钟** | — |

**最坏情况**：boot loop → 进 TWRP 建 disable → 重启，约 10 分钟恢复。

**已有兜底**：
- `oldgameturbo\_backup_stock\` 三个原版 APK
- Magisk 模块 `disable` 机制
- TWRP 可用
- `boot` / `vbmeta` 备份在 `F:\device_backup\`（F 盘当前离线，需重新挂载）

---

## 10. 一句话

**这次实验不修任何东西，只回答一个问题：旧版 securitycenter 单独挂上去，会不会再次报 `om_settings`。**

- 不报 → 之前的失败是假的，整包替换可行，继续推
- 报 → 是真失败，这条路彻底死，别再花时间
