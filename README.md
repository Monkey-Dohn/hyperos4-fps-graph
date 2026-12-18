# HyperOS4 FPS Graph v2.3

把 HyperOS 4 / Android 17 上的 Game Turbo 性能面板换回 HyperOS 3 的旧版有帧率图的样式。

旧版本 LSPosed 模块 v1.02–v1.06 已淘汰，源码仅保留在 git 历史中。

本仓库的包源自 HyperOS 4 设备（Redmi Note 9 Pro）的移植，**只在这一台机器上验证过**。
原理上其他机型也适用，详见下方「已知限制」。

---

## 30 秒速览

| 问题 | 答案 |
|---|---|
| **这是什么** | Magisk 模块，把 HyperOS 4 的 Game Turbo 面板换回旧版（251×54dp 帧率曲线 + 历史保留） |
| **怎么装** | 清脏 → `magisk --install-module` → 重启。见 [安装](#安装) |
| **装完注意** | 进「手机管家 → 游戏加速 → 添加游戏」把目标游戏开一次，否则侧边栏不出。见 [已知限制 7](#已知限制) |
| **出问题了** | 查 [`docs/TROUBLESHOOTING.md`](docs/TROUBLESHOOTING.md)，按症状对号入座 |
| **要改这个模块** | **先读 [`docs/WORKFLOW.md`](docs/WORKFLOW.md)**，那是强制流程 |
| **当前版本** | v2.3 / versionCode 23 |
| **稳定性** | **已通过 7 天连续运行验证**（2026-12-11 → 12-17：SC/LBE 崩溃 0、`.remote` PID 稳定） |

> **v2.0（2026-12-07）修复了 v1.x 的致命缺陷**：`com.miui.securitycenter.remote`
> 进程循环崩溃（`Failed to parse XML configuration from ...`）。
> 根因是 PackageManager 的解析缓存永不失效——erofs 镜像里 APK 的 mtime 固定为
> 2009-01-01，永远小于缓存生成时间，于是 PMS 一直复用旧 manifest 配新资源表。
> 修法见 [`docs/PLAN-C.md`](docs/PLAN-C.md)：模块在开机时把 APK 的 mtime 推到 2037，
> 强制缓存失效。**如果你之前装过 v1.0–v1.2，请升级到 v2.0。**

> **v2.1（2026-12-09）把 AuthManager 纳入对称保护（R1 修复）**：v2.0 的脚本只 touch
> securitycenter、只清它的缓存；AuthManager 的 mtime=2037 当时只是手工设备态，
> 重装 zip 后会回落，一旦缓存内容是 4.0.0 的解析结果就会复发 manifest-资源错位崩溃。
> v2.1 的 `post-fs-data.sh` 对**两个 APK** 同等 touch（带 `stat` 断言）+ 清**两个包**的缓存。
> 装机验证见 [`docs/VERIFICATION-LOG.md`](docs/VERIFICATION-LOG.md)（3 轮 × 8 项通过）。

> **v2.2（2026-12-09）新增开机自检 `service.sh`**：`post-fs-data.sh` 跑在**挂载之前**，
> 只能 touch 模块源文件，无法确认 mtime 是否真的透传到挂载点。`service.sh` 在 `late_start`
> 阶段（挂载已生效）复核两件事——**mtime 是否 = 2037**（R9：Magisk 换挂载实现则会静默失效）、
> **`pm path` 是否被 `/data/app` 更新层覆盖**（R3：GetApps 静默更新会盖掉挂载）。
> 任一检查失败即清掉两个包的解析缓存，让**下次开机**重新解析自愈，并写日志报警。

---

## 工作原理

用 Magisk 模块把两个包放在 systemless 覆盖路径下，启动时 bind mount 覆盖系统原文件：

```
system/product/priv-app/MIUISecurityCenter/MIUISecurityCenter.apk  →  /product/...（12.3.5）
system/system_ext/priv-app/AuthManager/AuthManager.apk              →  /system_ext/...（1.9.2）
```

**另外，`post-fs-data.sh` 做一件关键的事**：把模块内**两个** APK 的 mtime 都设为 2037-01-01（v2.1 起对称）。

因为 AOSP 的 `PackageCacher.isCacheUpToDate()` 判据是：

```java
return pkg.st_mtime < cache.st_mtime;   // APK 更旧 → 复用缓存
```

erofs 镜像里所有文件 mtime 都是 `2009-01-01`（固定值），永远比缓存旧，
所以 PMS 会一直复用**旧的解析结果**（新 manifest）+ **挂载的资源表**（旧资源），
`networkSecurityConfig` 的资源 ID 因此指向错误的 XML → 崩溃。

把 mtime 推到 2037 后：`2037 < 2026` = `false` → 缓存失效 → 每次开机重新解析 → 自洽。

---

## 效果

| | HyperOS 4 原生（13.6.5） | 本模块（12.3.5） |
|---|---|---|
| 帧率曲线 | 被隐藏 | **`251×54dp`，恢复可见** |
| 曲线历史 | 关面板再开就清空 | **常驻保留，关了再开接得上** |
| 顶部读数 | 圆环 + 单个数字 | **`平均31FPS 抖动1FPS  实时29FPS`** |
| 模式切换 | 圆角按钮 | **变回旧版** |
| 功能网格 | 改版布局 | **变回旧版** |

---

## 模块内容

| 路径 | 包 | 版本 |
|---|---|---|
| `system/product/priv-app/MIUISecurityCenter/MIUISecurityCenter.apk` | `com.miui.securitycenter` | **12.3.5-260211.0.1** |
| `system/system_ext/priv-app/AuthManager/AuthManager.apk` | `com.lbe.security.miui` | **1.9.2** |
| `post-fs-data.sh` | — | 两个 APK 对称设 mtime + 清双缓存（v2.1 核心） |
| `service.sh` | — | 开机后自检 mtime 透传 / codePath / 版本（v2.2）＋版本不符 WARN（v2.3，可选保险） |

### 为什么还要带 AuthManager

`com.lbe.security.miui`（AuthManager）是权限系统的实际提供方。securitycenter 通过
ContentProvider 调它拿权限列表：

```
content://com.lbe.security.miui.permmgr   method "4" (GET_ALL_PERMISSIONS)
  Bundle key  = "extra_data"
  元素类型    = com.miui.permission.PermissionInfo
```

| 版本 | `PermissionInfo.writeToParcel` 字段 |
|---|---|
| **1.9.2**（本模块） | id, name, desc, flags, appCount, group —— **6 个** |
| **4.0.0**（Android 17 原版） | 同上 6 个 **+ int + int[] ops —— 8 个** |

12.3.5 只读 6 个字段。如果把它和 4.0.0 放一起，Parcel 反序列化会在末尾遭遇多出的字节，
抛：

```
android.os.BadParcelableException:
  Unmarshalling unknown type code 1330664193 (0x4F4B4F01) at offset 184
```

表现：**设置 → 应用管理 → 任意应用 → 权限管理 → 其他权限**，打开约 1 秒后闪退。

所以 v1.2 把 AuthManager 一起打包，一次安装两边都对齐，开箱即用。

> **注意**：如果你之前单独装过 `authmanager_a16` 之类模块，先删掉再装本模块，避免重复挂载。

---

## 测试环境

| 项目 | 详细 |
|---|---|
| 机型 | Xiaomi `M2007J17C` / `gauguinpro`（Redmi Note 9 Pro） |
| 系统 | HyperOS `4.0.5.0.XPCCNXM` |
| Android | 17 / SDK 37 |
| Build | `CP2A.260605.016` |
| 替换包 | `com.miui.securitycenter` **12.3.5-260211.0.1**（来自 HyperOS 3提取） |
| 原版本 | `13.6.5-261003.0.1` |
| Root | Magisk（31.1 实测）/ KernelSU / APatch |

其它机型可以复用思路。



---

## 安装

### 0. 前置

1. 已 root；
2. 设备上没有其它「安全中心降级」类残留模块（会互相打架）；
3. 先备份原包：

```bash
adb shell su -c 'cp /product/priv-app/MIUISecurityCenter/MIUISecurityCenter.apk /sdcard/MIUISecurityCenter-stock.apk'
```

### 1. 清脏（不能省）

```bash
# 1) 卸掉 /data/app 的更新层
adb shell su -c 'pm uninstall-system-updates com.miui.securitycenter'

# 2) 清 PMS 解析缓存
adb shell su -c 'rm -rf /data/system/package_cache/*'

# 3) 确认已回 /product
adb shell pm path com.miui.securitycenter
# 必须输出: package:/product/priv-app/MIUISecurityCenter/MIUISecurityCenter.apk
```

**为什么**：挂载只换了 APK 文件，不会让 PMS 重新解析。如果 PMS 仍留着新版的元数据，
`0x7f15004a` 在旧资源表里是 `xml/om_settings`（根标签 `<PreferenceScreen>`），框架却拿它当
`network-security-config` 解析 → `XmlPullParserException` → `Unable to instantiate application`
→ 循环崩溃。清缓存 + 重启让元数据与文件同源，这个坑就不会出现。

### 2. 安装模块

```bash
adb push OldGameTurbo-v2.1.zip /sdcard/
adb shell su -c 'magisk --install-module /sdcard/OldGameTurbo-v2.1.zip'
adb reboot
```

也可以在 Magisk App → 模块 → 从本地安装，选择该 zip。

### 3. 验证

```bash
# 版本切过去了
adb shell dumpsys package com.miui.securitycenter | grep -m1 versionName
# 期望: versionName=12.3.5-260211.0.1

# 零崩溃
adb shell "logcat -d -b crash | grep -c 'Process: com.miui.securitycenter'"
# 期望: 0

# 挂载生效
adb shell "mount | grep -c 'product.*MIUISecurityCenter'"
# 期望: 1
```

进任意游戏 → 左上角向内滑出侧边栏 → 看到旧版面板即为成功。

---

## 升级 / OTA / 重装后必测清单

任何一次**重装 zip、OTA、或换 Magisk 版本**之后，逐项过一遍（对应评审 R1/R3/R4）：

```bash
# 1) 两个挂载点 mtime 都必须是 2037（v2.1 脚本自愈的直接证据）
adb shell su -c 'stat -c %Y /product/priv-app/MIUISecurityCenter/MIUISecurityCenter.apk /system_ext/priv-app/AuthManager/AuthManager.apk'
# 期望: 2114352000 两行

# 2) 脚本日志：两个 mtime OK + removed 2
adb shell su -c 'cat /cache/oldgameturbo.log' | tail -6

# 3) 版本 / 无更新层
adb shell dumpsys package com.miui.securitycenter | grep -m1 versionName   # 12.3.5
adb shell dumpsys package com.lbe.security.miui  | grep -m1 versionName   # 1.9.2
adb shell pm path com.miui.securitycenter        # 必须 /product，不能 /data/app
adb shell pm path com.lbe.security.miui          # 必须 /system_ext

# 4) 零崩溃 + .remote PID 稳定（间隔几分钟两次 ps 对比 PID 不变）
adb shell su -c 'logcat -d -b crash' | grep -c 'Process: com.miui.securitycenter\|Process: com.lbe'
adb shell su -c 'ps -A -o PID,ETIME,NAME' | grep securitycenter.remote
```

再走一遍 8 项功能（设置-安全 / 权限管理 / 其他权限 / 游戏面板 / 息屏 5 分钟等，
判据见 [`docs/VERIFICATION-LOG.md`](docs/VERIFICATION-LOG.md)）。**OTA 前建议先 disable 模块**，
OTA 后再启用并过本清单，避免新框架迁移权限 DB 与降级包叠加。

---

## 回滚

```bash
# 模块级禁用
adb shell su -c 'touch /data/adb/modules/oldgameturbo/disable'
adb reboot
```

彻底移除：

```bash
adb shell su -c 'rm -rf /data/adb/modules/oldgameturbo'
adb shell su -c 'pm uninstall-system-updates com.miui.securitycenter'
adb reboot
```

**boot loop 时**（adb 连不上）：

1. 长按电源键强制关机；
2. 音量上 + 电源进 Recovery（TWRP）；
3. `Mount` → 勾选 `Data`；
4. `Advanced` → `File Manager` → `/data/adb/modules/oldgameturbo/` → 新建 `disable` 文件；
5. 重启。

回滚后必查：

```bash
adb shell pm path com.miui.securitycenter
# 必须是 /product/priv-app/MIUISecurityCenter/MIUISecurityCenter.apk
adb shell dumpsys package com.miui.securitycenter | grep -m1 versionName
# 必须回到 13.6.5-261003.0.1
```

---

## 原版备份自准备

克隆仓库后 `_backup_stock/` 只有 `MD5SUMS.txt`（APK 不入库）。**装模块之前**自行提取原版备份：

```bash
# stock 还在 /product 时（装模块前）提取：
adb pull /product/priv-app/MIUISecurityCenter/MIUISecurityCenter.apk _backup_stock/MIUISecurityCenter.apk
adb pull /system_ext/priv-app/AuthManager/AuthManager.apk _backup_stock/AuthManager.apk
# 记录 md5 追加进 _backup_stock/MD5SUMS.txt（Windows: certutil -hashfile <f> MD5）
# 侧边栏登记行参考（可选，含本机游戏登记）：
adb shell su -c 'cp /data/data/com.miui.securitycenter/databases/gamebooster.db /sdcard/gb.ref'
adb pull /sdcard/gb.ref _backup_stock/gamebooster.db.device-state
```

若**已装模块**，`/product` 被挂载覆盖：先 disable 模块+重启回 stock 再 pull，
或从同机型 HyperOS 4 OTA/固件的 `product.img`/`system_ext.img` 提取对应 priv-app。
回滚 DB 时记得恢复 `1000:1000 / 660 / system_app_data_file` 上下文。

---

## 已知限制

1. **`securityadd` / `securitycore` 未降级**。旧面板里个别跳转（如「游戏中心」）可能因新版接口差异行为不同，主面板与曲线正常。
   **用户动作**：无需处理；若个别跳转异常且影响使用，按「回滚」回 stock 对照确认是否本模块引起。
2. **AuthManager 被降级到 1.9.2**。「其他权限」页已修复；自启动 / 隐私保护 / 权限使用记录 / 真实授予-撤销往返已回归通过（见验证 §7-E）。**应用锁 `AppLockActivity` 会调 `miui.os.DeviceFeature.hasPopupCameraSupport()`，Android 17 无此方法 → 反射失败后 finish（原版 13.6.5 同样如此，见验证 §16）**。若发现其他依赖异常，优先怀疑它。
   **用户动作**：出现权限/自启动异常时先按「回滚」回 stock 对照；确认由 1.9.2 引起再决定保留或回退。
3. **系统更新会覆盖**。OTA 后 `/product` 被重写，需要重新确认模块是否仍生效；务必过上方「升级 / OTA / 重装后必测清单」。
4. **每次开机会重新解析 securitycenter**（mtime 修复的必然结果），多花约 100–300 ms。
   **用户动作**：无需处理（属预期代价）；**不要**为"提速"改 mtime 或清缓存策略——那会重新引入 `.remote` 循环崩溃。
5. **只在一台设备上验证过**（Redmi Note 9 Pro / HyperOS 4.0.5.0 / Android 17）。
   **用户动作**：其他机型按 `docs/PORTING.md` 移植指南提取**对应机型**的 HyperOS 3 包自行打包验证，勿直接套用本仓库 APK。
6. **应用商店可能静默更新这两个包**（GetApps / 系统推送）到 `/data/app`，优先级高于挂载，
   会让面板悄悄变回新版或新旧混用崩溃。**请关闭 GetApps 对 `com.miui.securitycenter` 与
   `com.lbe.security.miui` 的自动更新**；发现 `pm path` 出现 `/data/app` 即中招，按「清脏」处理。
7. **`gamebooster.db` 的"游戏登记行"是侧边栏必需品，不在模块内**（2026-12-11 判定实验证实，见 `docs/P1-DB-RESULT.md`）。
   删掉 `gamebooster_table` 中该游戏的游戏行（`package_name`=包名）后重启，侧边栏 `FloatAssistantView` 呼不出；
   恢复该行后呼出正常。**仅启动游戏或重启都不会自动补回该行**（SC 只自愈渠道占位行）。
   新设备装完若滑不出把手：在 手机管家→游戏加速→添加游戏 里把目标游戏的开关打开一次
   （**已验证**：开关 ON 会立即向 `gamebooster_table` 写入该游戏的游戏行）；
   仍无效则按 `docs/P1-DB-RESULT.md` §3 的种子行方案处理。改 DB 后必须恢复 1000:1000 / 660 / system_app_data_file 上下文。
   原空库备份 `gb2.db` 已丢失；现有参考副本在 `_backup_stock/gamebooster.db.device-state` 与 `v2.1-verify/gb-backup-*.db`。
8. **回滚→再装演练已活机通过**（两次重启由用户手动执行）。disable+重启干净回 stock；
   重装后在「AM 缓存投毒 + 源 mtime 回落」的 R1 决定性链上 v2.1 自愈成功，见 `docs/VERIFICATION-LOG.md` §8。
   **用户动作**：无需处理；如需自行演练，按「回滚」disable+重启 → 重装+重启 → 过必测清单。
9. **「优化 / 安全扫描」跳 GetApps → 已找到原因并修复：装上系统的 `com.miui.securitymanager`**。
   跳转链接是 `mimarket://details?id=com.miui.securitymanager`，即 12.3.5 代码里
   引用的**独立安全扫描应用** `com.miui.securitymanager`。**它没装**，应用商店也搜不到
   （已下架）→ 显示「应用商店暂未收录该应用」。
   （13.6.5 的 dex 里也有同样的引用——这是 MIUI 遗留的旧链接，官方原版同样会跳。）

   **修复（2026-12-17 实测，装上后安全扫描界面正常打开）**：
   系统 `/product/data-app/MIUISecurityManager/` 里**已有**这个 APK 文件（stock 21.0），
   只是没被包管理器注册。执行一次安装即可：

   ```bash
   adb shell su -c 'pm install /product/data-app/MIUISecurityManager/MIUISecurityManager.apk'
   ```

   安装后 `安全扫描 / 优化` 入口直接打开界面（不再跳 GetApps），崩溃 0。
   这是 `/data/app` 的普通安装，**不依赖模块**；重置数据或刷机后需重新执行一次。

   > **最稳妥的做法**：不要直接装本仓库的 APK，而是**从适合你机型的 HyperOS 3 固件里提取
   > `MIUISecurityCenter.apk`**，按 `system/product/priv-app/MIUISecurityCenter/` 放好再打包。
   > 提取来源：旧版本的系统包、或同机型的 HyperOS 3 OTA 包（`product.img` → `priv-app/`）。
   > 这样版本与你的设备匹配，也不会涉及本仓库分发第三方 APK 的问题。
   >
   > 手上没有 HyperOS 3 固件的话，Release 页也单独放了原版 APK 可直接下载：
   > [`MIUISecurityCenter-12.3.5-260211.0.1.apk`](https://github.com/Monkey-Dohn/hyperos4-fps-graph/releases/download/v1.1/MIUISecurityCenter-12.3.5-260211.0.1.apk)
   > （57,906,706 B，md5 `3472a0433f2f859ce92cf93d6ade4aad`）——**先校验 md5 再放进模块目录**，
   > 57 MB 的文件从 GitHub 拉取时有概率截断。

---

## 仓库结构

| 路径 | 用途 |
|---|---|
| `module.prop` | Magisk 模块描述（`id=oldgameturbo`，`version=v2.3`） |
| `post-fs-data.sh` | **v2.1 核心**：两个 APK 对称设 mtime 为未来 + 清双解析缓存 |
| `service.sh` | **v2.2/v2.3**：开机后自检（mtime 透传 / codePath / 版本不符 WARN） |
| `build-zip.ps1` | 可复现打包脚本（裸结构、LF 断言、逐 entry CRC 报告） |
| `system/product/priv-app/MIUISecurityCenter/MIUISecurityCenter.apk` | 被挂载的 securitycenter 12.3.5 |
| `system/system_ext/priv-app/AuthManager/AuthManager.apk` | 被挂载的 AuthManager 1.9.2 |
| `_backup_stock/` | 原版备份 + `MD5SUMS`（APK 本身 gitignore，只在本地） |
| `docs/WORKFLOW.md` | **改动系统组件的强制流程**（阶段 0–5，先读这个） |
| `docs/TROUBLESHOOTING.md` | **故障自查手册**（症状 → 判据 → 处置，装完出问题先看这个） |
| `docs/INDEX.md` | **docs 索引**：当前 vs 历史存档分类 + 阅读顺序 |
| `docs/ROADMAP.md` | **v2.3 之后的改进计划**（待办 P1–P3 / 工程卫生 H1–H3 / 明确不做的项） |
| `docs/P1-DB-EXPERIMENT.md` | R11 判定实验计划（影响面清单 / 步骤 / 判据 / 报备） |
| `docs/P1-DB-RESULT.md` | R11 结论：gamebooster.db 登记行=必需品；UI 添加写行已验证 |
| `docs/PORTING.md` | 其他机型/版本移植指南（必查约束 + 验证清单；真机未验证） |
| `.github/workflows/check.yml` | CI：sh -n / LF 断言 / shellcheck(errors) / build-zip entry=6 |
| `docs/PLAN-C.md` | **v2.0 方案设计与实测**（mtime 机制、3 次开机验证） |
| `docs/archive/PLAN-B.md` | 失败的方案 B（改资源 + debug 签名被 sharedUserId 拒绝） |
| `docs/IMPACT-v2.0-REVIEW.md` | v2.0 评审：影响面清单 / R1–R12 风险 / P1–P6 建议 |
| `docs/VERIFICATION-LOG.md` | **装机验证总记录**（v2.1 三轮回滚重装、v2.2/v2.3 装机、§11 新装权限、§13 自启动持久化） |
| `docs/archive/DEVELOPMENT.md` | 全量开发复盘（**历史存档**，含 v1.02–v1.06 的 LSPosed 路线，已废止） |
| `docs/archive/OM-SETTINGS-TRACE.md` | `om_settings` 崩溃取证 + 12-01 真机判别实验 |
| `docs/archive/CLEAN-TEST-PROTOCOL.md` | 判别实验手册（已执行，结果见 TRACE 末尾） |
| `LICENSE` | MIT + APK 版权声明 |

发布包（`.zip`）不入库，用 `OldGameTurbo-*.zip` 规则忽略。
复现发布包：`git checkout <tag>` 后 `pwsh -File build-zip.ps1`，逐 entry CRC 应与 Release 资产一致。

---

## 更新历程

### v2.3 — 版本不符 WARN（2026-12-11）

| 项 | 内容 |
|---|---|
| 问题 | OTA 重写 `/product`、`/system_ext` 或 GetApps 更新层覆盖后，挂载静默失效；v2.2 只记录版本不比对，需人工看日志才发现 |
| 修法 | `service.sh` 增加期望版本常量（12.3.5-260211.0.1 / 1.9.2），不符则写 `WARN[…] version mismatch`；**仅日志、不推送通知、不置 bad**（清缓存救不了 OTA，需按 README 清单人工处理） |
| 覆盖风险 | OTA / 更新层导致的静默失效（R3 的早发现） |
| 验证 | 见 `docs/VERIFICATION-LOG.md` §12 |

### v2.2 — 开机自检 `service.sh`（2026-12-09）

| 项 | 内容 |
|---|---|
| 问题 | `post-fs-data.sh` 在挂载**之前**跑，只 touch 源文件；mtime 若未透传（换 Magisk 挂载实现）或包被 `/data/app` 覆盖，无人发现 |
| 修法 | `service.sh`（late_start）复核挂载点 mtime、`pm path`、版本号；失败则清目标缓存供下次开机自愈 + 日志报警 |
| 覆盖风险 | **R9**（mtime 透传静默失效）、**R3**（GetApps 更新层覆盖） |
| 验证 | 正常路径 / 强制异常（`ACTION: cleared 2`）/ 还原复验 / 真实重启（日志两块齐） |
| 工程 | `build-zip.ps1` 条目加 `service.sh`，LF 断言改为遍历两个脚本 |

> `service.sh` 是**可选保险**，不影响 v2.1 已闭合的核心修复；即使它全部失败也不会 boot loop。

---

### v2.1 — AuthManager 对称保护（2026-12-09）

| 项 | 内容 |
|---|---|
| 问题 | v2.0 脚本只保护 securitycenter；AuthManager 的 mtime=2037 是手工设备态，重装后回落（R1） |
| 修法 | `post-fs-data.sh` 循环 touch 两个 APK + `stat` 断言；清缓存 glob 扩为两个包 |
| 验证 | 3 次开机 × 8 项全过；`.remote` PID 稳定；SC/LBE 零崩溃；游戏旧面板带历史曲线 |
| 工程 | 新增 `build-zip.ps1` 可复现打包；`.gitattributes` 强制 `*.sh` LF |
| 文档 | [`docs/VERIFICATION-LOG.md`](docs/VERIFICATION-LOG.md) |

---

### v2.0 — 修复 `.remote` 循环崩溃（2026-12-07）

**这是第一个真正可用的整包替换版本。**

| 项 | 内容 |
|---|---|
| 问题 | `com.miui.securitycenter.remote` 每秒重启一次，连带设置页面异常 |
| 根因 | PackageManager 解析缓存永不失效（erofs 的 mtime 固定为 2009-01-01，永远比缓存旧） |
| 修法 | `post-fs-data.sh` 把 APK 的 mtime 推到 2037-01-01，强制缓存失效 |
| 验证 | 3 次开机 × 8 项检查全过，`.remote` 稳定 12+ 分钟无 PID 变化 |
| 文档 | [`docs/PLAN-C.md`](docs/PLAN-C.md) |

关键的一行 AOSP 源码（`PackageCacher.isCacheUpToDate`）：

```java
return pkg.st_mtime < cache.st_mtime;   // APK 更旧 → 复用缓存
```

---

### v1.2 — 尝试修「其他权限」崩溃（2026-12-06）

⚠️ **有严重缺陷，勿用**（`.remote` 循环崩溃）

| 项 | 内容 |
|---|---|
| 问题 | 「其他权限」页打开约 1 秒闪退（`BadParcelableException: 0x4F4B4F01`） |
| 做法 | 打包 AuthManager 1.9.2（A16），让两侧 `PermissionInfo` 字段数一致（6 vs 8） |
| 结果 | 该页修好了，但引入了 `.remote` 循环崩溃（当时未发现） |

**教训**：只测了一个页面就宣布修好，没观察进程是否在循环重启。

---

### v1.1 — 整包替换 securitycenter（2026-12-01）

⚠️ **有严重缺陷，勿用**

| 项 | 内容 |
|---|---|
| 做法 | 用 Magisk systemless 挂载 securitycenter 12.3.5（旧版面板） |
| 结果 | 面板、曲线历史都正常，但间歇性触发 `om_settings` 崩溃 |

当时以为是「PMS 元数据污染」，清缓存就好——**这个判断是错的**，见 v2.0。

---

### 方案 B — 改资源 + debug 签名（2026-12-07，失败）

| 项 | 内容 |
|---|---|
| 思路 | 把 `res/xml/om_settings.xml` 改成合法的 `<network-security-config>`，让 `0x7f15004a` 在两种 manifest 下都能解析 |
| 结果 | ❌ **上机即死**：`Reconcile failed: Signature mismatch for shared user: android.uid.system/1000` |
| 原因 | 12.3.5 声明了 `sharedUserId="android.uid.system"`，共享 UID 成员必须与平台签名一致；CorePatch 只放行安装流检查，不覆盖开机扫描的 reconcile |
| 文档 | [`docs/archive/PLAN-B.md`](docs/archive/PLAN-B.md) |

**教训**：改系统核心 APK 前，必须先查它有没有 `sharedUserId`。

---

### v1.02 – v1.06 — LSPosed Hook 路线（2026-11-22 ~ 11-28）

**已废止。** 目标已经用「换包」直接达成，不需要再绕 Hook。

| 版本 | 做法 | 结果 |
|---|---|---|
| `v1.02` | LSPosed Hook：恢复曲线、36dp 圆环、内联 FPS 读数 | ✅ 可用，但关面板再开历史丢失 |
| `v1.06` | LSPosed 现代 API + 旧面板还原 | ❌ 未生效（框架对本机 `uid 1000` 进程不加载 libxposed） |

**为什么放弃**：新版面板 `detach` 时调 `stopService`，而数据只在内存里，Hook 无法保活历史曲线；
唯一能保住历史的是**旧版面板 View 常驻不销毁**，这就必须换包。

---

### v17 — 最初的曲线恢复（2026-11-22）

项目起点。LSPosed Hook `PerformancePanelViewNew.onAttachedToWindow`，
把布局里 `gone + 0dp` 的 `FrameRateView` 拉出来显示。

---

## 版本对照

| 版本 | 路线 | 状态 |
|---|---|---|
| `v17` | LSPosed Hook | 历史 |
| `v1.02` | LSPosed Hook（视觉稳定） | 历史，可用 |
| `v1.06` | LSPosed 现代 API | ❌ 未生效 |
| `v1.1` | Magisk 整包替换 | ❌ 有缺陷 |
| `v1.2` | 整包 + AuthManager 1.9.2 | ❌ 有缺陷 |
| 方案 B | 改资源 + debug 签名 | ❌ 失败（sharedUserId） |
| `v2.0` | 整包 + mtime 缓存失效 | 历史，可用（AM 保护未固化） |
| `v2.1` | 整包 + 两 APK 对称 mtime/清缓存 | 历史，可用 |
| `v2.2` | v2.1 + 开机自检 `service.sh` | 历史，可用 |
| **`v2.3`** | **v2.2 + 版本不符 WARN（OTA/更新层早发现）** | ✅ **当前版本** |

---

## License

[MIT](LICENSE)。`MIUISecurityCenter.apk` 版权归小米科技所有，本模块仅作 systemless 挂载，
不修改其内容。使用风险自负；本项目与小米 / 澎湃 OS 官方无关。