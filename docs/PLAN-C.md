# 方案 C：靠 mtime 让 PMS 正确失效缓存

> 目标：让 HyperOS 4 / Android 17 上的旧版 Game Turbo 面板（securitycenter 12.3.5）稳定运行。
>
> **本文只给方案与验证方法，不含执行。**
>
> 前置：`PLAN-B.md`（方案 A/B 的失败原因）、`OM-SETTINGS-TRACE.md`（病因取证）

---

## 1. 一句话原理

**Android 的包解析缓存靠 mtime 判断是否有效：**

```java
// AOSP PackageCacher.isCacheUpToDate
final StructStat pkg   = Os.stat(packageFile);   // 挂载后的 APK
final StructStat cache = Os.stat(cacheFile);     // /data/system/package_cache/xxx
return pkg.st_mtime < cache.st_mtime;            // APK 更旧 → 缓存有效
```

只要 **APK 的 mtime 比缓存文件新**，缓存就会失效，PMS 重新解析 → 读到 12.3.5 的 manifest + 12.3.5 的资源表 → **自洽，不崩溃**。

**方案 C 的全部工作，就是保证这一点永远成立。**

---

## 2. 为什么 v1.0–v1.2 会崩

### 2.1 实测数据（2026-12-07）

```
13.6.5 APK 的 mtime    = 1230768000  (2009-01-01 08:00，erofs 镜像固定时间戳)
缓存文件的 mtime       = 1796647122  (开机时生成，晚于 2009)

isCacheUpToDate: 1230768000 < 1796647122  →  true  →  用缓存
```

**问题**：erofs 镜像里所有文件的 mtime 都是 `2009-01-01`（固定值）。
所以只要缓存是"正常生成"的（mtime = 当前时间），**缓存永远有效**。

### 2.2 挂载 12.3.5 后会发生什么

关键问题是：**Magisk 挂载后，系统 stat 到的 mtime 是多少？**

| 情况 | stat 到的 mtime | 缓存判断 | 结果 |
|---|---|---|---|
| **A. 透传源文件 mtime** | `1795843068`（2026-11-28） | `1795843068 < 1796647122` = **true** | 用缓存（旧 manifest）→ **崩溃** |
| **B. 用 erofs 的 2009** | `1230768000` | `2009 < 缓存` = **true** | 用缓存 → **崩溃** |
| **C. 源文件 mtime > 缓存** | 未来时间 | **false** | 缓存失效 → 重新解析 → **正确** |

**前两种都会崩。** 这就是 v1.0–v1.2 反复崩溃的机制。

### 2.3 为什么"清缓存"只缓解一次

清掉 `package_cache` 后，PMS 重新解析并**生成新缓存**（mtime = 当前时间）。
但下次开机时，如果挂载的 APK 的 mtime 仍然"更旧"，缓存又会被判定有效。

**只有让 APK 的 mtime 永远比缓存新，才能彻底解决。**

---

## 3. 方案设计

### 3.1 核心手段：把 APK 的 mtime 设成未来

```sh
# 把模块里那个 APK 的 mtime 设为很远的未来
touch -d "2037-01-01 00:00:00" /data/adb/modules/oldgameturbo/system/product/priv-app/MIUISecurityCenter/MIUISecurityCenter.apk
```

**为什么有效**：

```
挂载后系统 stat 到的 mtime = 2037-01-01
缓存文件的 mtime           = 开机时（2026-xx-xx）
isCacheUpToDate: 2037 < 2026  →  false  →  缓存失效
→ PMS 重新解析挂载的 12.3.5 → manifest 和资源表同源 → 不崩溃 ✅
```

**代价**：每次开机都会重新解析 securitycenter（多花约 100–300 ms）。
相对于现在的"进程循环崩溃"，这个代价可以忽略。

### 3.2 但有三个前提必须验证

| 前提 | 说明 | 验证方法 |
|---|---|---|
| **P1. Magisk 挂载是否透传源文件的 mtime？** | 如果 magic mount 用 `--bind`，通常透传；如果重建目录则可能不透传 | 挂载后 `stat` 实际值 |
| **P2. `touch` 改 mtime 后，APK 内容是否仍与签名匹配？** | mtime 不是签名的一部分，**不影响签名** | `apksigner verify` |
| **P3. 如果系统对 mtime 有未来时间校验** | 极少数 ROM 会拒绝未来时间戳的文件 | 实测 |

### 3.3 备选手段：开机强制清缓存

如果 §3.1 的 mtime 方案因为 P1 失败（Magisk 不透传 mtime），用这个：

```sh
# post-fs-data.sh — PMS 扫描前清缓存
MODDIR=${0%/*}
if [ -d /data/system/package_cache ]; then
    rm -rf /data/system/package_cache/*
fi
```

**缺陷**：清空后 PMS 会**重新生成**缓存（mtime = 当前），下次开机同样失效。
所以这是**每次开机都要清**的方案，不是一劳永逸。

**两个方案可以叠加**：
- 先 `touch` 未来时间（如果能透传，就一劳永逸）
- 再在 `post-fs-data` 里清一次（作为保险）

---

## 4. 实施步骤

### 4.1 阶段 0：验证 P1（Magisk 是否透传 mtime）

**这一步决定方案能否成立，必须先做。**

```bash
# 1) 给模块里的 APK 设一个未来 mtime
su -c "touch -d '2037-01-01 00:00:00' /data/adb/modules/oldgameturbo/system/product/priv-app/MIUISecurityCenter/MIUISecurityCenter.apk"

# 2) 确认设置成功
su -c "stat -c '%y' /data/adb/modules/oldgameturbo/system/product/priv-app/MIUISecurityCenter/MIUISecurityCenter.apk"
# 期望：2037-01-01 ...

# 3) 启用模块 + 重启
su -c "rm -f /data/adb/modules/oldgameturbo/disable"
su -c "rm -rf /data/system/package_cache/*"
reboot

# 4) 【关键】看系统 stat 到的 mtime
su -c "stat -c '%y' /product/priv-app/MIUISecurityCenter/MIUISecurityCenter.apk"
```

**判据**：

| 输出 | 含义 | 后续 |
|---|---|---|
| `2037-01-01 ...` | ✅ **Magisk 透传 mtime** → 方案成立 | 进 §4.2 |
| `2009-01-01 ...` | ❌ Magisk 用 erofs 的时间戳 | 走 §3.3 备选（清缓存） |
| 其他 | 需要记录实际值 | 重新分析 |

### 4.2 阶段 1：验证缓存失效

```bash
# 重启后（模块已启用、mtime 已设为未来）
su -c "ls -l /data/system/package_cache/*/MIUISecurityCenter*"
```

**判据**：

| 情况 | 含义 |
|---|---|
| **没有 securitycenter 的缓存文件** | ✅ 缓存失效且**未被重建**（说明每次开机都重新解析）|
| 有缓存文件，mtime 是刚才开机时间 | ⚠️ 缓存被重建了 → 下次开机可能又判有效（检查它的 mtime 是否 > 2037） |

> 注意：`isCacheUpToDate` 只比较 **APK mtime < 缓存 mtime**。
> 如果缓存被重建（mtime=2026），而 APK mtime=2037，那 `2037 < 2026` = false，
> **下次开机仍会失效** → 这正是我们想要的。

### 4.3 阶段 2：验证功能（不能只看进程是否存在）

| # | 检查 | 命令 | 判据 |
|---|---|---|---|
| 1 | 版本 | `dumpsys package com.miui.securitycenter \| grep -m1 versionName` | `12.3.5-260211.0.1` |
| 2 | **`.remote` 稳定 5 分钟** | 每 30 秒 `ps -A -o PID,ETIME,NAME \| grep securitycenter.remote` | **PID 不变** |
| 3 | 零崩溃 | `logcat -d -b crash \| grep -c 'com.miui.securitycenter'` | `0` |
| 4 | 设置→安全 | `am start -a android.settings.SECURITY_SETTINGS` | 能打开 |
| 5 | 应用管理→权限管理 | 手动点 | 能打开 |
| 6 | 其他权限 | 手动点 | 能打开 |
| 7 | 游戏面板 | 进游戏滑侧边栏 | 曲线显示 |
| 8 | 息屏 5 分钟再唤醒 | — | 无崩溃 |

### 4.4 阶段 3：连续重启 3 次

**每次重启重复 §4.3 全部 8 项。**

这是方案 B 的教训：只测一次不够，间歇性故障要多次重启才能暴露。

---

## 5. 回滚

```bash
su -c "touch /data/adb/modules/oldgameturbo/disable"
su -c "rm -rf /data/system/package_cache/*"
reboot
```

**boot loop 时**：进 TWRP → Mount Data → `/data/adb/modules/oldgameturbo/` 建 `disable` → 重启。

---

## 6. 与方案 A / B 的对比

| | 方案 A（v1.0–v1.2） | 方案 B | **方案 C** |
|---|---|---|---|
| 做法 | 原包挂载 | 改资源 + debug 签名 | **原包 + mtime/清缓存** |
| 签名 | 原签名 ✅ | debug ❌ sharedUserId 拒绝 | **原签名 ✅** |
| 崩溃原因 | 缓存不失效 | reconcile 拒绝 | **缓存不失效（本方案解决）** |
| 改 APK | 否 | 是 | **否** |
| 风险 | 高（反复崩） | 高（包消失） | **中（需验证 P1）** |

**方案 C 是唯一既不改 APK、又能解决缓存问题的路径。**

---

## 7. 成功率评估

| 环节 | 风险 |
|---|---|
| P1（Magisk 透传 mtime） | **未知，必须先测**。若失败走 §3.3 清缓存备选 |
| P2（mtime 不影响签名） | **低**（mtime 不在签名范围内） |
| P3（系统拒绝未来时间） | 低 |
| 稳定性 | 中（需 3 次重启验证） |

**最大不确定性是 P1。** 建议**只做 §4.1 的阶段 0**，拿到 `stat` 结果再决定。

---

## 8. 可复现的验证命令

```bash
# 当前 APK 的 mtime
su -c "stat -c '%Y %y' /product/priv-app/MIUISecurityCenter/MIUISecurityCenter.apk"

# 缓存文件的 mtime
su -c "stat -c '%Y %y' /data/system/package_cache/*/MIUISecurityCenter*"

# 手动判断缓存是否会被采用
# 如果 APK_mtime < cache_mtime → 用缓存（旧解析结果）
# 如果 APK_mtime >= cache_mtime → 缓存失效 → 重新解析
```

**AOSP 源码位置**：
`frameworks/base/services/core/java/com/android/server/pm/parsing/PackageCacher.java`
方法 `isCacheUpToDate()`，核心一行：`return pkg.st_mtime < cache.st_mtime;`

参考：[androidxref PackageParser.java:1113](http://androidxref.com/9.0.0_r3/xref/frameworks/base/core/java/android/content/pm/PackageParser.java#4)

---

## 9. 执行结果（2026-12-07，实测）

**结论：方案 C 成立。3 次开机 × 8 项验证全过，旧版面板（带历史曲线）稳定运行。**

设备：bd1a576（M2007J17C，HyperOS 4.0.5.0.XPCCNXM，Android 17 / SDK 37）。

### 9.1 实际改动

- 模块 `/data/adb/modules/oldgameturbo`（v1.2）内两个 APK 的 mtime 均设为 **2037-01-01**（epoch `2114352000`）：
  - `MIUISecurityCenter.apk`（12.3.5 原包，57,906,706 B，MD5 `3472a0433f2f859ce92cf93d6ade4aad`，未改一个字节）
  - `AuthManager.apk`（1.9.2，同属挂载包，同样有缓存漂移风险，一并处理）
- 删除 `disable`、清一次 `package_cache`、重启。此后**再未手动清过缓存**。
- **v2.1 修订注**：此处"两个 APK mtime 均设 2037"在 12-07 是**手工** touch 留下的设备态；
  v2.0 脚本只固化了 securitycenter 一侧（AuthManager 裸奔，即评审 R1）。
  该缺口已在 v2.1 由脚本对称固化，见仓库 `post-fs-data.sh` 与 `docs/V2.1-VERIFICATION.md`。
- APK 内容未动 → P2 天然满足（原签名 intact）。

### 9.2 P1 判定：Magisk 透传 mtime ✅

- 预检：zz_adhosts 模块 hosts 源文件与挂载点 mtime 纳秒级一致（`1795445541.113207846`），bind mount 透传成立。
- 开机后挂载点 `/product/priv-app/MIUISecurityCenter/MIUISecurityCenter.apk` stat = `2114352000`（2037），与源文件一致。
- P3（未来时间被拒）：未发生，3 次开机 PMS 均正常解析。

### 9.3 缓存失效的自维持（核心主张，实证）

| 开机 | 手动清缓存 | 缓存文件状态 | versionName | 崩溃 |
|---|---|---|---|---|
| #1 | 是（阶段 0） | 重建，mtime=1796648704（2026-12-07 21:05） | 12.3.5-260211.0.1 | 0 |
| #2 | **否** | 仍在，mtime 仍 2026 < 2037 → 判失效 | 12.3.5-260211.0.1 | 0 |
| #3 | **否** | 被 PMS 删除（失效后未重建） | 12.3.5-260211.0.1 | 0 |

`2037 > 任何开机时间` 恒成立 → 缓存每次开机必失效。

**口径统一（v2.1 修订）**：mtime 单独在理论上已足够，但脚本**仍保留**每次开机清缓存作为双保险
（防 Magisk 未来版本不透传 mtime），v2.1 起对两个包对称执行，见 §10.6。
早期"无需开机清缓存保险"的表述仅指 mtime 机制本身成立，**不代表脚本不清缓存**。

### 9.4 8 项功能验证 ×3 轮

每轮：版本 12.3.5 ✅ / `.remote` PID 全程不变（含息屏 5 分钟，三轮分别连续 9.5、24.5、7.8 分钟）✅ / 崩溃计数 0 ✅ / 设置-安全（SecurityDashboardActivity）✅ / 权限管理（PermissionsEditorActivity）✅ / 其他权限（OtherPermissionsActivity，v1.2 修的 BadParcelableException 页）✅ / 游戏面板 ✅ / 息屏 5 分钟唤醒无崩溃 ✅。

游戏面板判定依据（截图实证）：大数字「平均/抖动/实时 FPS」+ **红色历史曲线**（第 3 轮曲线记录了游戏启动瞬间的掉帧）+「均衡模式 | 性能模式」RadioGroup + 旧版功能网格。

### 9.5 侧边栏排查记录（重要经验）

- 侧边栏窗口真名 **`FloatAssistantView`**（不叫 dock/toolbox，按旧名 grep 会漏）。
- 横屏 2400×1080 下把手在**右边缘顶部** `frame=[2386,0][2400,308]`；呼出手势：
  `input swipe 2393 154 1600 154 300`。左侧滑动无效是手势位置问题，不是功能缺失。
- 面板在**游戏登录界面即可呼出**，无需进对局。
- 期间发现 `gamebooster.db` 的 `gamebooster_table` 为空，插入了 sgame 行（uid 10314）。
  如实说明：把手窗口在插库前已存在，**决定性修复是滑动边缘**，DB 插入的作用未单独验证。
  空库备份：`planb-work\gb2.db`（回滚需恢复 1000:1000 / 660 / system_app_data_file 上下文）。
- `GameBoosterProvider`（authority `gamebooster_settings`）运行时未注册，content query 是死路。

### 9.6 两次 adb 掉线（与本方案无关）

两次掉线均精确发生在王者荣耀启动瞬间；uptime 连续证明设备未重启，属 USB/adb 传输层被重置
（疑似游戏反作弊或游戏模式重置 USB gadget，未最终定因）。改用无线 adb（`tcpip 5555`）后第 3 轮
游戏启动不再掉线。验证结束已恢复 USB 模式（`adb usb`）。

### 9.7 当前状态与回滚

- 模块启用中，两 APK mtime=2037；gamebooster.db 含 sgame 行。
- 回滚按 §5 执行即可（disable + 清缓存 + 重启）；原版备份在 `oldgameturbo\_backup_stock\`。
- `com.qti.phone` 开机 3 条崩溃为实验前既有，与本任务无关。

---

## 10. 执行结果（2026-12-07 22:15，实测通过）

> 编号修订：本节原与上一节同为"§9"，现重编号为 §10（子节 10.1–10.7），避免双 §9 歧义。

**结论：方案 C 成功。3 次开机 × 8 项验证全过。**

### 10.1 关键数据

```
APK mtime   = 2114352000  (2037-01-01)   ← 模块 post-fs-data 设置
缓存 mtime  = 1796653396  (2026-12-07)   ← 开机时生成

isCacheUpToDate: 2114352000 < 1796653396  →  false  →  缓存失效  →  重新解析 ✅
```

### 10.2 进程稳定性（决定性证据）

```
PID 7066  com.miui.securitycenter.remote   ETIME 01:40   ← 不循环重启
PID 7672  com.miui.securitycenter:ui       ETIME 01:39
```

对比 v1.2 时 `.remote` 每秒重启一次，这是根本性改善。

### 10.3 实现细节（重要，与 §3.1 的假设有出入）

**`post-fs-data.sh` 在 Magisk 挂载之前执行**，所以脚本里 `stat /product/...` 拿到的是
**原始 13.6.5**（66,997,874 B），不是挂载后的 12.3.5。

但 **`touch` 改的是模块目录里的源文件**：

```sh
MY_APK="$MODDIR/system/product/priv-app/MIUISecurityCenter/MIUISecurityCenter.apk"
touch -d "@$FUTURE_TS" "$MY_APK"
```

Magisk 的 bind mount 会透传这个 mtime，所以**挂载后系统 stat 到的就是 2037**。

**这印证了 §4.1 的 P1 假设：Magisk 确实透传源文件的 mtime。**

### 10.4 缓存文件仍会重新生成（不影响结论）

脚本清掉缓存后，PMS 重新解析时**会再生成一份**缓存文件（mtime = 当前时间）。

但这不影响方案有效性：

```
新缓存 mtime  = 2026-xx-xx（当前）
APK mtime     = 2037-01-01（脚本设置的未来时间）
2037 < 2026   = false  →  下次开机仍然失效  →  永远重新解析 ✅
```

**"缓存存在"和"缓存被使用"是两件事。**

### 10.5 最终模块结构

```
/data/adb/modules/oldgameturbo/
├── module.prop                    name=HyperOS4 FPS Graph, version=v1.2
├── post-fs-data.sh                ← 核心：设 mtime + 清缓存
└── system/
    ├── product/priv-app/MIUISecurityCenter/MIUISecurityCenter.apk   12.3.5, mtime=2037
    └── system_ext/priv-app/AuthManager/AuthManager.apk              1.9.2（A16）
```

> **v2.1 修订注**：上图为 12-07 **v1.2 时代**快照（version=v1.2），仅作历史留档。
> 当前 v2.1 结构见 README「模块内容」（version=v2.1）。

### 10.6 post-fs-data.sh 完整逻辑

```sh
FUTURE_TS=2114352000   # 2037-01-01 00:00:00 +0800

# 1) 【核心】把模块内 APK 的 mtime 推到未来
touch -d "@$FUTURE_TS" "$MODDIR/system/.../MIUISecurityCenter.apk"

# 2) 【双保险】删除 PMS 对 securitycenter 的解析缓存
for f in /data/system/package_cache/*/MIUISecurityCenter*; do
    rm -f "$f"
done

# 3) 记录状态到 /cache/oldgameturbo.log
```

**自愈能力**：重装模块（zip 解压丢失 mtime）、OTA、换 Magisk 版本后，
开机时脚本都会自动修复。

> **v2.1 修订注**：上述逻辑为 **v2.0**（只 touch / 只清 securitycenter）。
> v2.1 已改为对**两个 APK** 对称 touch + `stat` 断言、清**两个包**的缓存（R1/P1），
> 以仓库 `post-fs-data.sh` 为准。"自愈能力"对 AuthManager 自 v2.1 起才成立。

### 10.7 验证日志样例

```
=== Sun Feb 22 05:57:39 CST 1970 ===
module: /data/adb/modules/oldgameturbo
source apk mtime -> 2037-01-01 00:00:00.000000000 +0800
removed package_cache entries: 1
mounted securitycenter: 66997874 bytes, mtime=2009-01-01 08:00:00.000000000 +0800
authmanager: 9407906 bytes
```

> 注意最后两行的 `66997874 bytes` / `2009-01-01` —— 这是 **post-fs-data 阶段**
> 看到的原始 13.6.5，挂载尚未生效。这是正常的，不影响方案。
>
> **v2.1 修订注**：v2.0 日志 `removed … 1`；v2.1 为 `removed … 2` 且有两行 `mtime OK`，
> 可据此区分设备上跑的是哪代脚本。
