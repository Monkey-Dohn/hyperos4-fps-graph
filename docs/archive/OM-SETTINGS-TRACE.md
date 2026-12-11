# om_settings 崩溃的真实成因（第 1 步 A-1 定位结论）

> 范围：纯本地静态取证，**未连设备、未改任何 APK**。
> 结论推翻早期方案文档（`PORT-FEASIBILITY.md`，已从仓库移除，见 git 历史）§1 的「崩溃点 A」判断，
> 也否定了它的 A-1/A-2/A-3 三档修复路径。

---

## 0. 结论速览

1. **崩溃点在 `Application` 之外**：发生在 `LoadedApk.makeApplicationInner` 里构造网络安
   全配置时，`com.miui.securitycenter.Application` 的构造和 `onCreate` 根本没执行。
   所以「在 Application 里包 try-catch」（A-2）从原理上救不了，改 smali 零收益。
2. **`om_settings` 不是框架 API 的返回值，而是 APK 自己的一个 XML 资源**
   （`com.miui.securitycenter:xml/om_settings`，实体文件 `res/_R2.xml`，根标签
   `<PreferenceScreen>`）。它被框架当成 **network-security-config** 去解析，才报的错。
3. **真实病因是跨版本资源 ID 错位**：`0x7f15004a` 在 12.3.5 里是 `xml/om_settings`，
   在 13.6.5 里是 `xml/network_security_config`。崩溃现场用的是 **13.6.5 的 manifest +
   12.3.5 的资源表**——两个完整 APK 都不可能单独产生这个组合（已逐一验证自洽）。

---

## 1. 真正的崩溃点（栈已在历史 logcat 里）

崩溃进程是 `com.miui.securitycenter.remote`（不是主进程），crash buffer 里同一栈重复 936 次，
时间跨 11-28 13:19 → 11-29 14:54：

```
FATAL EXCEPTION: main
Process: com.miui.securitycenter.remote, PID: 7594
java.lang.RuntimeException: Unable to instantiate application
    com.miui.securitycenter.Application package com.miui.securitycenter
  at android.app.LoadedApk.throwForNewApplicationFailure(LoadedApk.java:1824)
  at android.app.LoadedApk.onNewApplicationFailed(LoadedApk.java:1814)
  at android.app.LoadedApk.makeApplicationInner(LoadedApk.java:1764)
  ...
Caused by: java.lang.RuntimeException: Failed to parse XML configuration from om_settings
  at android.security.net.config.XmlConfigSource.ensureInitialized(XmlConfigSource.java:117)
  at android.security.net.config.XmlConfigSource.getPerDomainConfigs(XmlConfigSource.java:75)
  at android.security.net.config.ManifestConfigSource.getPerDomainConfigs(ManifestConfigSource.java:65)
  at android.security.net.config.ApplicationConfig.ensureInitialized(ApplicationConfig.java:287)
  at android.security.net.config.ApplicationConfig.isCleartextTrafficPermitted(ApplicationConfig.java:203)
  at android.security.net.config.NetworkSecurityConfigProvider.handleNewApplication(NetworkSecurityConfigProvider.java:85)
  at android.app.LoadedApk.callNetworkSecurityConfigProviderHandleNewApplication(LoadedApk.java:1808)
  at android.app.LoadedApk.makeApplicationInner(LoadedApk.java:1759)
Caused by: org.xmlpull.v1.XmlPullParserException:
    Unexpected start tag: found PreferenceScreen, expected network-security-config
  at com.android.internal.util.XmlUtils.beginDocument(XmlUtils.java:1580)
  at android.security.net.config.XmlConfigSource.parseNetworkSecurityConfig(XmlConfigSource.java:372)
```

读栈要点：

- `makeApplicationInner:1759` → `NetworkSecurityConfigProvider.handleNewApplication`
  → `isCleartextTrafficPermitted` → 解析 → 抛 `RuntimeException`，
  **整条链在 `makeApplicationInner:1764` 的失败分支里**，也就是说 Application 实例还没造出来。
- 报错是**硬失败**（`XmlConfigSource` 抛 RuntimeException），不是 `LocaleConfig` 那种
  「只打 warning 然后置 `STATUS_PARSING_FAILED`」的软失败——这一条把「om_settings 是
  按 A15 schema 解析失败」的说法排除掉了，格式问题不是重点，**根标签不对**才是。
- 反推框架行为：这一串（`handleNewApplication` 里直接 `isCleartextTrafficPermitted`）在
  A15 上并不在 `makeApplication` 路径里——否则这份 APK 在自家 A15 机上自己就会崩。A17 把它
  提前到了建 Application 之前，于是「以前只在首次联网才踩的解析」变成了开机即崩。

---

## 2. `om_settings` 到底是什么

用 `resources.arsc` 查表（androguard 4.1.4）：

| 旧版 12.3.5 | |
|---|---|
| `AndroidManifest` `<application android:networkSecurityConfig>` | `@7F150045` |
| `0x7f150045` 资源名 | `xml/network_security_config` |
| 实体文件 | `res/8GD.xml`，根标签 `<network-security-config>`，**合法** |
| `0x7f15004a` 资源名 | `xml/om_settings` |
| 实体文件 | `res/_R2.xml`，根标签 `<PreferenceScreen>`（里面是 `miuix.preference.TextPreference` 等设置项） |

所以：

- `om_settings` 是**安全中心自己的「优化设置」页布局**，不是运营/云配置，也不是
  `miui-framework.jar` 里的东西（框架只负责「按 manifest 指向去解析」）。
- 原文 §1 的方法论错在这一步：**去 dex 里搜 `om_settings`**。资源名活在 `resources.arsc`
  里，dex 里当然搜不到；`grep -ac om_settings` 在框架 jar 里那 1 次命中只是同名巧合，
  与崩溃无关。
- 旧版自己指向的 `network_security_config` 是合格的——**这份 APK 单独放上去不该崩**。

---

## 3. 关键对照：`0x7f15004a` 在两版里是两个东西

| 资源 ID | 12.3.5（A15 构建） | 13.6.5（A17 现役） |
|---|---|---|
| `0x7f150045` | `xml/network_security_config` → `res/8GD.xml`（合法） | `xml/m_settings_privacy` → `res/i17.xml`（PreferenceScreen） |
| `0x7f15004a` | **`xml/om_settings` → `res/_R2.xml`（PreferenceScreen）** | **`xml/network_security_config` → `res/8GD.xml`（合法）** |
| `xml/om_settings` 的 ID | `0x7f15004a` | `0x7f15004f` |

崩溃现场：框架拿 **`0x7f15004a`** 去解析，解出来是 `om_settings` → 说明这次运行里
**manifest 是 13.6.5 的（NSWC = 0x7f15004a），资源表是 12.3.5 的（该 ID = om_settings）**。

反证：这三份 APK 我都按同一方法验过，**没有任何一份会单独产生这个错**——

| APK | NSWC 属性 | 该 ID 在自己的表里 | 结论 |
|---|---|---|---|
| 模块里的旧版 `system/.../MIUISecurityCenter.apk`（55.2 MB） | `0x7f150045` | `xml/network_security_config` ✔ | 自洽 |
| `_backup_stock` 新版（63.9 MB，13.6.5） | `0x7f15004a` | `xml/network_security_config` ✔ | 自洽 |
| `%TEMP%\patched_sec.apk`（64.0 MB，apktool 重建版） | `0x7f15004a` | `xml/network_security_config` ✔ | 自洽 |

也就是说：**这个崩溃不是「旧版 API 不兼容」，而是那次上机时跑的那份东西里，
manifest 和资源表来自不同版本**（整包挂载 + PMS 元数据/包缓存混用，或拼装 APK）。
这正是原文 §2 想说的「资源 ID 语义错位」，只是方向被写反了：
不是「system_server 拿旧 ID 去新表里查」，而是「新 manifest 的 ID 撞上旧表」。

---

## 4. 对原方案三档的影响

| 原方案 | 判断 | 原因 |
|---|---|---|
| **A-1 定位调用点** | 已完成，**调用点不存在** | 崩溃在 Application 之前；`Application.smali` 里没有任何 om_settings / SettingsHelper / ExtraSettings 调用，全 dex 也搜不到独立的 `om_settings`（只有 `is_from_settings_homepage`、`gd_setting_group_custom_settings` 这类巧合子串） |
| **A-2 改 smali 包 try-catch** | **无效** | 异常在 `LoadedApk.makeApplicationInner` 抛出，App 代码一行都没跑 |
| **A-3 预置 om_settings 配置文件** | **无效** | 它要的是合格的 `network-security-config` XML，且是 APK 内资源；既不是 `Settings` key，也不是 `/data/system/*.xml` |
| **B-2 全表资源重映射** | 方向对，但对象错 | 真正的错位是「manifest 与资源表不同源」，不是「旧 ID 里 3–4 万个条目要逐个对齐」 |

原文 §6 的成功率表（A-3 20–30%、A-2 <10%、B-2 <5%）建立在错误的崩溃点判断上，整表作废。

---

## 5. 下一步（要上机，本轮按你的要求没做）

旧版自己的 NSWC 是合法的，所以**干净、整包的 12.3.5 理论上不该触发这条错**。要确认这点，
最小代价的判别实验（下次上机再跑）：

1. 清干净脏状态：`pm uninstall-system-updates com.miui.securitycenter`；
   必要时删 `/data/system/package_cache`（HyperOS 的解析缓存）后重启。
2. 只挂旧 `MIUISecurityCenter.apk`（三个包一次只换一个，别批量）。
3. 起来后先看三行：
   - `dumpsys package com.miui.securitycenter | grep versionName` → 必须是 `12.3.5-...`
   - `logcat -d -b crash | grep -E "Failed to parse XML|PreferenceScreen"` → 应为空
   - `logcat -d -b crash | grep -E "Process: com.miui.securitycenter"` → 看还有没有别的死法

若第 3 步仍报 `Failed to parse XML configuration from om_settings`，那才是「PMS 元数据用新版、
资源用旧版」的死结——真机跑下来确实出现过一次，但根因不是「干净环境不够干净」，而是 PMS 的
解析缓存根本没随挂载刷新，详见 §7。

---

## 6. 本轮产物（都在 `Desktop\oldgameturbo\`）

| 路径 | 内容 |
|---|---|
| `_a1_dex\` | 从旧 APK 抽出的 `classes.dex` / 2 / 3 / 4（27.8 MB） |
| `_a1_smali1..4\` | 四个 dex 的 baksmali 输出（共 192.9 MB，已关 debug info） |
| `_a1_tools\lib\` | baksmali 2.5.2 + dexlib2/util/guava/jcommander（Java 8 可用） |
| `_a1_tools\inspect_nsc.py` / `rid_name.py` / `show_xml.py` | 本报告用到的 manifest / arsc 取证脚本 |

可复现（Java 8 32 位，堆上限 1 GB，单 dex 约 150–250 s）：

```powershell
java -Xmx1024m -cp "_a1_tools\lib\*" org.jf.baksmali.Main d _a1_dex\classes3.dex -o _a1_smali3 --debug-info false
python _a1_tools\inspect_nsc.py "...\MIUISecurityCenter.apk" "OLD"   # manifest -> NSWC 资源 ID
python _a1_tools\rid_name.py  "...\MIUISecurityCenter.apk" 7f15004a # ID -> 资源名
```

> 这些中间产物（约 235 MB）随时可删，等你确认后再清。

---

## 7. 判别实验结果（真机，2026-12-01）

只挂旧 `securitycenter` 的最小模块，设备 `<DEVICE_SERIAL>`，`CP2A.260605.016` / SDK 37。

### 7.1 第一次：模块挂上了，但 PMS 没重扫

| 检查项 | 结果 |
|---|---|
| 挂载生效 | `/product/priv-app/MIUISecurityCenter/MIUISecurityCenter.apk` = **57,906,706 B**（旧包），`/system/product -> /product` 软链不影响覆盖 |
| PMS 元数据 | `dumpsys package` 仍报 `versionName=13.6.5-261003.0.1` |
| 崩溃 | `am_crash` **44 条**，`XmlUtils.java:1580` `Unexpected start tag: found PreferenceScreen, expected network-security-config`，进程 `com.miui.securitycenter.remote`，PID 7173 → 12385 → 12495 持续漂移，`:ui` 同时殉 |
| 旁证 | `ActivityThread` 的 `AppLaunchEvent` 里 `mVersionCode='40001365'`（13.6.5 的 code），即 PMS 认定的版本仍是新版 |

也就是说：**文件是旧的、元数据是新的**，`ApplicationInfo.networkSecurityConfigRes` 仍取 `0x7f15004a`
（新版里它是合法的 `network_security_config`，可实际资源表是旧版，`0x7f15004a` 在旧版是 `om_settings`
的 `PreferenceScreen`）。跨版本 ID 撞车在这个状态下 100% 复现，与「是不是干净」无关。

`pm uninstall-system-updates` 只清 `/data/app` 的更新层，**不会**让 PMS 重新解析 `/product` 下的文件；
`/data/system/package_cache` 虽然阶段 0 清过，但那次重启后 PMS 又按 13.6.5 重新生成了一份缓存。

### 7.2 第二次：再清一次缓存并重启，元数据才对齐

操作：`rm -rf /data/system/package_cache/*` → 重启（这次没有再动过 APK）。

| 检查项 | 结果 |
|---|---|
| versionName | **12.3.5-260211.0.1**（终于变回旧版） |
| APK | 57,906,706 B（旧包） |
| securitycenter 崩溃 | **0 条** |

**结论：`om_settings` 那条错的直接触发条件是「PMS 留着新版的包元数据」，而它能被
「清 `package_cache` + 重启」修掉。** 这条之前被误判成「干净单挂仍复现 → 真失败」，
实际是「挂载换了文件，PMS 的解析结果没换」。

### 7.3 但还没算真跑通

第二次开机后 `am_proc_start` 里 **securitycenter 一条都没有**——本次开机没有任何组件把它拉起来，
所以「0 崩溃」目前只是**没人触发**，不能当成功。原因：设备停在 `State: RUNNING_LOCKED`
（有锁屏密码，滑屏和 `dismiss-keyguard` 都解不开），而旧包不是 direct-boot aware，
解锁前它的 Activity / Provider 都不会被创建，`am start` 一律回
`Error type 3: Activity class ... does not exist`（与手册里「锁屏下 am start 报不存在」同源）。

**判定结论（20:04 补测，已通过）：** 解锁后 `am start` 主入口返回 `Status: ok`、`WaitTime 313ms`，
`com.miui.securitycenter`（PID 11188）与 `:remote`（9817）隔 25 秒两次采样 PID 不漂，
crash buffer 保持 0。B 分支成立——旧 12.3.5 在 A17 上能正常建进程、起 Activity。

### 7.5 目标达成：旧版帧率面板已回来，且只换了一个包

在王者荣耀（`com.tencent.tmgp.sgame`）里呼出游戏工具箱，面板内容与旧版一致：

- 顶部大数字：`平均35FPS`、`抖动0FPS`、`实时60FPS`
- 中部：红色帧率曲线正常绘制（不再是新版被设成 `GONE` 的空位）
- 底部 RadioGroup：`均衡模式` / `性能模式`（性能模式选中时整块转红）

同时 `com.miui.gamebooster.service.VideoToolBoxService`、`NotificationListener` 均在运行，
`加速设置 → 全局设置/性能增强/游戏防打扰/高级设置` 四个页签也都是旧版样式。

**关键结论：不需要换 `securityadd` 和 `securitycore`。** 这两个包目前仍是新版
（9.12.12 / 4.4.4.4），旧 `securitycenter` 与它们混跑没有出现 provider / AIDL 崩溃，
面板也照常工作。原计划的「三件套整包替换」可以降级为「只替换 securitycenter」，
风险面显著缩小（不动 `InputProvider`、不动 system uid 的 securitycore 核心服务）。

### 7.6 后续动作清单

1. 最终模块只放 `MIUISecurityCenter.apk`。
2. 安装说明必须写明：装完后清 `/data/system/package_cache/*` 再重启，否则会回到
   「新元数据 + 旧资源」的 `om_settings` 崩溃态（这是本方案唯一的坑）。
3. 手册阶段 3（渐变 `securityadd` / `securitycore`）**建议不做**：没有收益，只有
   provider 互调与 system uid 服务的风险。

### 7.4 对整条路线的影响

- 原判「跨版本 ID 撞车」成立，但它是**结果**不是**原因**；原因是挂载不触发 PMS 重扫。
- 每次用模块换这三个包，必须同时清 `/data/system/package_cache` 再重启，否则一定回退到
  「新元数据 + 旧资源」的崩溃态。这条要写进最终模块的安装说明。
- 因此 §5-A 里「改 manifest 删 `networkSecurityConfig`」那套补救（破签名 + 重排资源 ID + 要 CorePatch）
  现在看是**不必要**的：先保证元数据同源，再看还有没有别的死法。
- 单挂 securitycenter 时 `securityadd` / `securitycore` 还是新版，跨版本 provider / AIDL 互调
  会不会在解锁后冒出来，要等 §7.3 跑完才知道。

---

## 判别实验结果（2026-12-01 20:30）

**执行方：YG 委托的另一个 agent。结果：替换成功，判据 2 通过。**

### 结果表

| 检查项 | 结果 |
|---|---|
| 阶段 0 清脏完成 | 是 |
| 阶段 1 挂载成功 | 是 |
| **判据 1：versionName** | **`12.3.5-260211.0.1`** ✅ |
| **判据 2：om_settings 崩溃** | **空** ✅ |
| 判据 3：其他崩溃栈 | 无（`crash: 0 条`） |
| **结论** | **假失败成立 → 整包替换可行** |

### 实测细节

```
pm path com.miui.securitycenter
  → /product/priv-app/MIUISecurityCenter/MIUISecurityCenter.apk
  （bind mount 生效）

ps -A | grep securitycenter
  → com.miui.securitycenter
  → com.miui.securitycenter.remote
  → com.miui.securitycenter:ui

logcat -d -b crash | grep -c 'Process: com.miui.securitycenter'
  → 0

设置 → 安全
  → com.android.settings/Settings$SecurityDashboardActivity  ✅ 正常打开
```

### 面板实测（核心目标达成）

进《三角洲行动》滑出侧边栏，截图确认：

| 特征 | 实测 |
|---|---|
| 曲线区尺寸 | `251×54dp`（旧版布局，非新版的 gone+0dp） |
| 曲线内容 | **连续历史数据**，铺满 251dp 宽度，非单点 |
| 顶部文字 | `平均31FPS  抖动1FPS          实时29FPS`（旧版布局） |
| 右侧刻度 | 60 / 30 / 0，字号 8dp |
| 底部 | `均衡模式 | 性能模式`（旧版 RadioGroup，红色高亮性能模式） |
| 功能网格 | 性能配置 / 内存清理 / 变声器 / 截屏 / 录屏 / 消息屏蔽 / 攻略站 / 准星辅助 / 息屏挂机 / 弹幕通知 / 亮度 / WLAN / 更多工具 |

**关掉侧边栏再打开，曲线接上历史**（旧版 View 常驻，不走 `release()`）。

### 本次只替换了 securitycenter

`securityadd` 仍是 9.12.12、`securitycore` 仍是 4.4.4.4 —— 按协议"一次只换一个包"，
**单换 securitycenter 即可达成目标**，另外两个无需降级。

### 结论修正

早期方案文档（`PORT-FEASIBILITY.md`，已移除）与 `DEVELOPMENT.md` 16.3 里"整包替换不可行"的结论**作废**。
11-27 那次崩溃的真实原因是当时反复 `pm install -r` + 清 `package_cache` 造成的
**PMS 元数据污染**（新 manifest + 旧资源表混装），不是跨版本不兼容。
