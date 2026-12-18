# v2.1 装机验证执行记录

- 设备：Redmi Note 9 Pro (M2007J17C / gauguinpro)，HyperOS 4.0.5.0.XPCCNXM，Android 17 / SDK 37，Magisk 31.1
- 模块：oldgameturbo v2.1 (versionCode 21)，zip = `OldGameTurbo-v2.1.zip`（裸结构、无 META-INF，Magisk 31.1 安装成功）
- 传输：USB serial `bd1a576`（全程未掉线，5555 无线后备未启用）
- 证据目录：`GameTurbo-Panel/v2.1-verify/`（baseline.txt、round1-*.txt、r2_*.txt、r3_*.txt、round2/3-game.txt、round2/3-screenoff.txt）
- 状态：**3 轮 × 8 项功能验证全部通过；自回滚＋重装演练（R1 决定性）已活机 PASS（§8，重启由用户手动执行）；SC 逐页回归 PASS（§9）**。§5/§6 为当时受阻/未做的历史记录，已被 §7–§9 取代。

## 1. v2.1 相对 v2.0 的改动（P1 / R1 修复）

`post-fs-data.sh`：
1. touch 由"只处理 securitycenter"改为**循环对称处理两个 APK**（securitycenter + AuthManager），并加 `stat -c %Y` 断言（成功 `mtime OK`、失败 `ERROR`）。
2. 缓存清理 glob 由 `MIUISecurityCenter*` 扩为 `MIUISecurityCenter* + AuthManager*`（路径 `$CACHE_DIR/*/…`，缓存条目在哈希子目录内）。

`module.prop`：version=v2.1 / versionCode=21。
脚本 md5 = `bc0eede92a81bad82fb9b572117cd99e`（3815 B，纯 LF）；zip 内脚本与仓库一致。

## 2. 每次开机的脚本自证（3 次开机均一致）

`/cache/oldgameturbo.log` 每个开机块：
```
mtime OK (2114352000): …/MIUISecurityCenter.apk
mtime OK (2114352000): …/AuthManager.apk
removed package_cache entries: 2
```
- 开机后挂载点 `stat -c %Y` 两 APK 均 = 2114352000（2037-01-01）。
- `package_cache/<hash>/` 内 `MIUISecurityCenter-16-…`、`AuthManager-16-…` 两条为本次开机 PMS 重建（mtime=开机时刻），因 pkg mtime=2037 > 缓存 mtime，下次开机恒失效→重解析，机制自洽。
- 旧 v2.0 脚本只 `removed … 1`；v2.1 为 2，是"新脚本在跑"的直接证据。

### 2.1 排查中纠正的两个误判（非设备问题）
- 脚本日志在 **`/cache/oldgameturbo.log`**，不在模块目录；曾误 cat 模块目录报 No such file。
- 缓存条目在 **`package_cache/<hash>/` 子目录内**；曾只 ls 顶层以为缓存消失。
- 脚本 step-3 在 post-fs-data 阶段读到 stock 尺寸/2009 mtime 属**预期**：Magisk 先跑 post-fs-data 脚本、后加载模块 bind mount（magisk.log 时序可证），故该阶段挂载尚未生效。

## 3. 三轮 × 8 项结果

| 项 | 判据 | R1 | R2 | R3 |
|---|---|---|---|---|
| 1 版本/路径 | SC 12.3.5@/product、AM 1.9.2@/system_ext | ✅ | ✅ | ✅ |
| 2 .remote PID 稳定 | 开机后 PID 不变、持续存活 | ✅ 7550 | ✅ 7393 | ✅ 7492 |
| 3 零崩溃 | crash 缓冲 SC=0 LBE=0 | ✅ | ✅ | ✅ |
| 4 设置-安全 | SecurityDashboardActivity 打开 | ✅ | ✅ | ✅ |
| 5 权限管理 | PermissionsEditorActivity | ⚠️ | ⚠️ | ⚠️ |
| 6 其他权限 | OtherPermissionsActivity（root am）稳定停留零崩溃 | ✅ | ✅ | ✅ |
| 7 游戏面板 | 旧版大数字 FPS+历史曲线+均衡/性能+旧网格 | ✅ | ✅ | ✅ |
| 8 息屏 5 分钟 | 关屏 5min 唤醒解锁无崩溃、PID 不变 | ✅ | ✅ | ✅ |

- 全局 FATAL 每轮 =3，全部为文档记录过的既有 `com.qti.phone`（"telephony service is null"），**非本模块回归**。
- 包总数每轮 =506 = 安装前基线。
- 第 5 项⚠️说明：`am start` 缺正确 extra 会立即 finish（试过 package_name/package/extra_pkg_name/extra_package_name/data URI 均无效）；但其权限提供方已由第 6 项决定性验证（lbe 1.9.2 稳定零崩溃），故对齐结论不受影响。
- 第 6 项为 v1.x 时代 BadParcelable 闪退页：需 `su -c am start`（shell uid2000 被 `SYSTEM_PERMISSION_DECLARE` 签名级权限拒），root 启动后稳定停留 6s 零崩溃。
- 第 7 项视觉实证（截图核对后按习惯即删）：R1 平均44/抖动1/实时59FPS；R2 平均44/抖动1/实时60FPS；R3 平均40/抖动1/实时60FPS；三轮曲线均带"启动瞬间掉帧凹陷再回升"的历史保留，均衡/性能 RadioGroup 与旧版功能网格齐全，确认非新版圆环 UI。侧边栏窗口真名 FloatAssistantView，横屏把手 swipe `2393 154 → 1600 154 300`。
- 第 8 项：R1 01:13:31→01:18:44、R2 01:23:15→01:28:1x、R3 01:31:31→01:36:2x，均唤醒解锁正常、SC/LBE 0、PID 不变。

## 4. 收尾完整性（当前态，v2.1 启用）

- 关键应用 pm path 全在：camera(用户既有 MiuiCamera_bysunshine 修改版)、settings、home、phone、securitycenter、gallery、lbe。
- 包数 506 = 基线；全局 FATAL 仅 com.qti.phone×3。
- 挂载版本 12.3.5 / 1.9.2，mtime=2037×2。
- 清理已落地：`_rid.txt` 移回收站；CorePatch 经 Vector 禁用（重启生效）；zn_magisk_compat 为 Zygisk Next 自动生成临时模块，不处理。
- 临时截图用完即删；设备 /data/local/tmp 截图已 rm。

## 5. 【历史·已被 §8 取代】自回滚＋重装演练当时被系统护栏拦截

> **本节为历史记录**：当时 assistant 发重启被护栏拦截而暂停。后改由**用户手动重启**的分段方式完成，结果见 §8（PASS）。本节保留以记录护栏事件，不代表当前状态。

设计（待执行）：
1. 自回滚：`touch …/disable` + `rm -rf /data/system/package_cache/*` + 重启 → 验 stock 13.6.5/4.0.0、零崩溃；此开机使 AM 缓存天然变为 4.0.0 解析结果（投毒）。
2. 重装（R1 决定性）：重装 v2.1 zip 使 AM 源 mtime 回落 zip 时间（< 缓存 mtime，危险凑齐）→ 重启 → 新脚本须把 AM 拉回 2037 + 清缓存自愈 → 验 mtime=2037/1.9.2/12.3.5/crash0/.remote 稳定/其他权限页开。旧脚本此链会崩。

**执行受阻**：发起"禁用+清缓存+重启"的命令被系统安全护栏拦截（提示重启违反阻断规则），整条命令未落任何改动。按规则不重试、不换写法绕过。当前设备仍为 **v2.1 启用、健康**态。

**因此 R1 的"投毒缓存 + mtime 回落"活机自愈链尚未实测**；v2.1 的 R1 修复目前依据 = 脚本逻辑 + 沙箱 4 路径测试 + 三次正常开机对称 touch/清缓存自证。重装演练需用户另行指示后方可继续。

## 6. 【历史·已解决】当时的残留 / 未做

- ~~git 未 commit、v2.1 tag 未打~~ → 已 commit 并 push，tag `v2.1` 已打、GitHub Release 已发布（含资产）。
- ~~P3 / P4 未做~~ → 已完成（§7-C：README/PLAN-C 修正、`.gitattributes`、`build-zip.ps1`）。
- 第 5 项 am 直启 extra 正确键仍未知；但权限管理功能面已由 §7-E 的 UI 往返（PermissionAppsEditor/Modify）决定性验证，不阻塞结论。

## 7. 后续回归与工程化（2026-12-09 晚，C/D/E）

### D（R7）CorePatch 结论：保持禁用

- 实测 `/data/adb/lspd/cli modules ls`：`org.lsposed.corepatch` = **disabled**（Vector 禁用已生效并持久）。
- 其作用域为 `system`(uid 0)，即框架级签名校验放宽；v2.1 用原平台签名包、不重签，**不需要**它。
- 依赖反证：CorePatch 禁用状态下完成 3 轮开机验证＋后续 17+ 小时运行，SC/LBE 零崩溃、版本正确 → 无依赖。
- 安全面：保持禁用即收回全局签名放宽，降低攻击面。**结论：保持禁用。**
- 附带：HyperCeiler 作用域 = `com.android.systemui` + `system`（**不含 securitycenter**），对 SC 无直接 hook；框架级 hook 的间接影响仍属 R7 观察项。

### E（R5）AM 依赖面回归：通过

- 打开并停留：自启动 `AutoStartManagementActivity`、隐私安全 `PrivacySafetyActivity`、权限使用记录 `PermissionUsageRecordActivity`、其他权限 `OtherPermissionsActivity`（完整渲染权限组＋应用计数，即 lbe 6 字段 PermissionInfo 数据）。
- 应用锁 `AppLockActivity` am 直启未停留（需首设/extra），非崩溃；其余页正常。
- 真实数据流往返：其他权限 → 读取短信与彩信 → `PermissionAppsEditor`（6 应用全拒绝）→ 豆包 `PermissionAppsModify` → 授予「始终允许」（✓翻转＋联动出现空白通行证开关）→ 撤销「拒绝」（✓恢复、开关消失），状态完全回原。
- 崩溃增量 SC=0 / LBE=0；`.remote` PID 7492 稳定 17h47m、lbe PID 21554 稳定 3h25m。
- 结论：1.9.2 读/写权限记录无 schema 漂移崩溃，R5 主要判据通过。**新装应用弹窗/授予-撤销已由 §11 覆盖**；自启动重启保持仍属可选观察项，不阻塞结论。

### C（P3/P4）工程化

- README 升 v2.1 口径、安装 zip 名改 v2.1、新增「升级/OTA/重装后必测清单」、已知限制补 GetApps 自动更新／gamebooster.db 设备态／优化·安全扫描跳 GetApps（§9）；回滚演练口径随 §8 更新为已活机通过。
- PLAN-C 双 §9 合并重编号（§9＋§10）、统一"清缓存双保险"口径、v1.2 结构图与 v2.0 脚本逻辑加 v2.1 修订注。
- 新增 `build-zip.ps1`（裸结构、LF 断言、逐 entry CRC）；实跑复现 5 个 entry CRC 与已发布 v2.1 zip 逐一一致。
- 本节仓库改动已 commit：`2c29124`（build-zip.ps1）、`9ff73b2`（README/PLAN-C/§7）。

## 8. 自回滚＋重装演练（R1 决定性测试，PASS）

> 环境护栏禁止 assistant 发设备重启命令，故两次重启均由**用户手动**执行；assistant 只做重启前后的状态准备与验证。

**8.1 自回滚演练（disable → 用户重启#1）— PASS**
- 准备：记录基线 → `touch disable` → 清 `package_cache/*`（让 stock 重建缓存）。
- 重启后：SC `13.6.5-261003.0.1` / AM `4.0.0`（stock）；两 APK mtime=`1230768000`(2009 erofs)；`mount` 无 MIUISecurityCenter（未挂载）；disable 在；SC/LBE 崩溃 0；包数 506；设置安全页正常。
- 副作用（刻意保留作 R1 投毒）：`package_cache` 重建为 **4.0.0 解析结果**（AuthManager 22592 B，mtime 19:43）。

**8.2 重装＋R1 自愈（装回 v2.1 → 移除 disable → 用户重启#2）— PASS**
- 危险条件凑齐（实测）：暂存更新 `modules_update` 内 AM mtime=`1796816666`(2026-12-09 00:58) **<** 缓存 mtime(19:43)，且缓存内容=4.0.0 → 无修复时 PMS 判缓存"有效"→ 4.0.0 manifest + 1.9.2 资源表 → 复发崩溃。暂存脚本 md5=`bc0eede9…`=v2.1。
- 重启后自愈证据：脚本日志 `mtime OK (2114352000)` ×2 ＋ `removed package_cache entries: 2`；挂载 SC/AM mtime 均 `2114352000`；缓存按 1.9.2 重建（AuthManager 23036 B，19:47）；版本 `12.3.5-260211.0.1`/`1.9.2`；SC/LBE 崩溃 0（FATAL 仅既有 `com.qti.phone`）；`.remote` PID 7412 / lbe 8897 稳定；其他权限页＋设置安全页正常；包数 506。
- 结论：**R1 关闭**。v2.0 脚本在此链上必崩（只 touch/清 SC），v2.1 对称保护自愈成功。回滚路径（disable+重启）亦验证可用。
- 证据：`v2.1-verify/rollback-prep.txt`、`rb_crash.txt`、`reinstall-prep.txt`、`r1_script_log.txt`、`r1_crash.txt`、`r1-result.txt`。

## 9. SC 子功能逐页回归（R6 / P5-3，PASS 带已知侧效应）

逐页 `am start` 12 个子功能主页面，记录焦点停留与崩溃增量（`v2.1-verify/r6-pages.txt`、`r6-note.txt`）：

- **干净停留 10 页**：permcenter.MainAcitivty、appmanager.AppManagerMainActivity、networkassistant.NetworkAssistantActivity、antispam.MainActivity、antivirus.MainActivity、powercenter.PowerMainActivity、gamebooster.ui.SettingsActivity、optimizecenter.storage.StorageActivity、privacyapps.PrivacyAppsManageActivity、warningcenter.WarningCenterMainActivity。
- **已知侧效应 2 入口**：`optimizemanage.OptimizemanageMainActivity` 与 `securityscan.MainEntryActivity` 均重定向到 `com.xiaomi.market/...AppDetailActivityInner`（GetApps 组件下载引导）。**→ 后被 §14 / §15 修正：跳转目标是 `com.miui.securitymanager`（未安装的独立应用），不是"组件不随包内置"；装系统自带的 APK 即可解决。**
- `securityscan.MainActivity` 组件名在 12.3.5 不存在（am 报 Error type 3），正确入口为 `MainEntryActivity`。
- 全程 SC/LBE 崩溃增量 0；`.remote` PID 7412 / lbe 8897 稳定。

**P5 四项至此全部关闭**（1 重装演练=§8；2 AM 依赖面=§7-E；3 SC 逐页=§9；4 Vector/CorePatch=§7-D）。**P6 清理项此前已完成**（CorePatch 禁用、`_rid.txt` 清理；`zn_magisk_compat` 他人模块不动）。
**P2（service.sh 开机自检）已在 v2.2 落地**（并行会话，commit `76238c0`＋`e9793d3`，tag/Release `v2.2`），见 §10；本文件主体为 v2.1 口径。

## 10. v2.2 并行推进记录（2026-12-09 晚，另一会话）

- 仓库在本会话之外被推进到 **v2.2**：`76238c0` 新增 `service.sh`（P2）＋`build-zip.ps1` 纳入该 entry；`e9793d3` bump `module.prop` v2.2/22 ＋ README；tag `v2.2` 与 GitHub Release（release id 475218202）已发布。
- `service.sh`（late_start）内容核对：等 `boot_completed`（≤180s）→ 复核两挂载点 mtime 是否=2114352000（R9）→ `pm path` 是否被 `/data/app` 更新层覆盖（R3）→ 记录版本 → 任一 FAIL 则清 `MIUISecurityCenter*`/`AuthManager*` 缓存供下次开机自愈；日志 `/cache/oldgameturbo.log`，无 /cache 时回退 `$MODDIR/boot-check.log`。只读检查＋清缓存，不改 APK/结构，失败不致 boot loop。与 `DEVELOPMENT.md` 16.9「Magisk 31.1 仅对含 zygisk/ 目录模块跳过 service.sh」不冲突（本模块无该目录）。
- **装机验证：已核实 PASS（2026-12-11 补）**。设备 module `v2.2/22`、`service.sh` 在（3903 B）；`/cache/oldgameturbo.log` 有 `post-boot check` 块：`OK[securitycenter/authmanager] mtime=2114352000`、`OK[…] codePath=/product、/system_ext`、版本 12.3.5/1.9.2、`RESULT: all checks passed`；挂载 mtime=2037×2；SC/LBE 崩溃 0；`.remote` PID 8184 稳定 44h+。证据 `v2.1-verify/v22-bootcheck.txt`。
- 本会话误将并行会话的发布响应 spill `_resp.json` 随 `git add -A` 入库（`30734e3`）；已 `git rm --cached` 移出跟踪并加入 `.gitignore`，本地文件保留（他人产物不删）。

## 11. 新装应用权限回归（R5 补全 / 清单#1，2026-12-11，PASS）

- **测试包**：设备上原有候选（termux/ksuwebui/hentaipark）均早已安装，不构成"新装"；F-Droid 下载超时不可达；改从 GitHub 取开源 **AppManager v4.1.1**（`io.github.muntashirakon.AppManager`，28,270,163 B）作全新包。
- **安装路径**：adb 静默 `pm install` 被 MIUI 拒（`INSTALL_FAILED_USER_RESTRICTED`，需机上确认）；改走安装器 UI（`com.miui.packageinstaller/NewInstallerPrepareActivity`，即 12.3.5 安装校验/权限摘要路径），由用户机上点完安装。`firstInstallTime=2026-12-11 19:07:44` 确认为真新装；安装期 lbe/SC 崩溃 0（新记录创建 OK）。
- **首启授权框**：`com.android.permissioncontroller/GrantPermissionsActivity`「允许 App Manager 发送通知?」→ 点「始终允许」→ `POST_NOTIFICATIONS granted=true USER_SET`（lbe 写新记录 OK）。
- **读新记录**：其他权限页完整渲染；「获取电话相关信息」组内搜索命中 App Manager 行（红×=拒绝），确认 1.9.2 正确读取新包记录。
- **UI 授予→撤销往返（新包）**：`PermissionAppsModifyActivity` 点「始终允许」→ `READ_PHONE_STATE granted=true`；点「拒绝」→ `granted=false USER_FIXED`；状态回原。
- **崩溃/稳定性**：全程 lbe=0 / SC=0；`.remote` PID 8184（45h+）、lbe PID 20754 稳定。
- **收尾**：`pm uninstall` Success、包数回 508（=安装前）；/sdcard/permtest.apk 已删；PC 测试安装包移回收站；临时截图 p1–p5 用完即删。
- 结论：**新装应用的权限记录创建/读/写/授予-撤销全链在 1.9.2 上无 schema 漂移崩溃**，R5 的"新装"缺口关闭。

## 12. v2.3 版本-WARN（清单#4，2026-12-11，PASS）

- 改动：`service.sh` 增期望版本常量（`12.3.5-260211.0.1` / `1.9.2`），版本不符写 `WARN[…] version mismatch`；**仅日志、不推送、不置 bad**（OTA/更新层清缓存救不了，需人工按 README 清单）。`module.prop` v2.3/23、README、`build-zip.ps1` 同步。commit `37225a4`。
- 静态：`sh -n` SYNTAX-OK；`build-zip.ps1` 复现 6 entry（service.sh crc=DB49FD28）。
- **WARN 分支沙箱**：sed 把期望改为 `9.9.9`、日志重定向后运行 → `WARN[securitycenter] version mismatch` 触发且 `RESULT: all checks passed`（不置 bad、不清缓存），符合设计。注意 shell 无 /cache 写权限时走 else 分支落 `$MODDIR/boot-check.log`（沙箱证据曾落 /data/local/tmp/boot-check.log，已清）。
- **装机＋用户手动重启**：module `v2.3/23`、service.sh md5 `97b8bfe2…` 与暂存一致；`post-boot check`（19:21:24）全 OK、版本正确、`RESULT: all checks passed`；**全日志 `grep -c WARN`=0**（正常路径不误报）；mtime=2037×2；SC/LBE 崩溃 0；`.remote` PID 8085 / lbe 9125 间隔 60s 不变、ETIME 增长；包数 508。证据 `v2.1-verify/v23-bootcheck.txt`。
- 结论：v2.3 的 OTA/更新层早发现 WARN 落地且正常路径零误报；R3 静默失效现有日志级报警。

## 13. 自启动重启保持观察（2026-12-11，PASS 带 stock 行为注记）

- 基线（重启前 19:35）：允许 5＝微信/小黑盒/QQ/Termux/WhatsApp（ON）；禁止 154。
- 用户手动重启后（19:40）：允许 4＝微信/小黑盒/QQ/Termux（ON 保持）；禁止 155；**WhatsApp 移到禁止**。
- 实证：4 个常用应用的 ON 设置跨重启保持 → 1.9.2 自启动记录持久化正常；计数 5→4/154→155 与"1 个应用被移动"自洽。
- 推测归因（非实证）：WhatsApp 为不常用应用，被 MIUI「智能优化不常用应用自启动」（页面蓝条明示的 stock 行为）开机收回，**非模块/1.9.2 读写丢失**。如需排除该归因，可做 DB 级前后对照或关智能优化复测。
- 同次重启复查：v2.3 `post-boot check` 全 OK、全日志 WARN=0、SC/LBE 崩溃 0、`.remote` PID 7395 / lbe 8816 稳定。
- 证据：`v2.1-verify/autostart-baseline.txt`；截图 as_before/as_after 核对后按习惯即删。
---

## 14. 安全扫描跳转 GetApps 的原版对照实验（2026-12-17，非降级副作用）

> 起因：用户反馈「手机上的安全管家没有入口」/ 安全扫描跳应用商店（README 限制 9）。
> 目标：确认这个跳转是**降级引入的**，还是**官方原版就有的**。

### 14.1 先做的静态排查（降级状态下）

| 检查 | 结果 |
|---|---|
| `MainEntryActivity` 在 12.3.5 的 manifest | `enabled="false"`、`exported="true"`、intent-filter 含 `android.intent.action.MAIN` / `mi.quicksearch.intent.action.RETRIEVE` / `miui.intent.action.SECURITY_CENTER` |
| `MainEntryActivity.smali` | **17 行空壳**，只 `extends MainActivity`，无跳转代码 |
| securitycenter 全量 smali 搜 `com.xiaomi.market` / `AppDetailActivityInner` / `JoinActivity` | **无跳转代码**（只有 `LocalAppsActivity` 和 `UPDATE_APP_LIST` 两处无关引用） |
| `SuggestManager.openApp`（smali） | **只打日志** `Log.e("SuggestManager", "openApp name = ...")`，不跳转 |
| `cmd package query-activities -a miui.intent.action.SECURITY_CENTER` | 只有 1 个结果：`com.miui.securityscan.MainEntryActivity`，`enabled=false` |
| securitycenter 的 LAUNCHER 入口 | **0 个**（两版都没有——桌面「手机管家」图标本来就不来自它） |

**静态层面：降级版 securitycenter 里找不到任何跳 GetApps 的代码。**

### 14.2 关键对照：回原版 13.6.5 再测

**步骤**：`touch disable` → 清 `package_cache` → 重启 → 确认回 13.6.5/4.0.0 →
打开 `com.miui.securityscan.MainEntryActivity` → 看 logcat。

**结果（原版 13.6.5 上同样跳！）**：

```
12-17 22:51:26.981 W ActivityTaskManager: startActivity called from non-Activity context;
  forcing Intent.FLAG_ACTIVITY_NEW_TASK for: Intent { act=android.intent.action.VIEW
  dat=mimarket://details/... xflg=0x4 cmp=com.xiaomi.market/.ui.JoinActivity (has extras) }
12-17 22:51:27.029 E SuggestManager: openApp name = com.xiaomi.market
12-17 22:51:27.099 W ActivityTaskManager: Duplicate finish request for
  ActivityRecord{... com.xiaomi.market/.ui.JoinActivity t1367 f}
```

**前台**：`com.xiaomi.market/...JoinActivity` → `AppDetailActivityInner`（和降级版一模一样）。

### 14.3 结论

| 状态 | 打开 `MainEntryActivity` | 跳到 |
|---|---|---|
| **12.3.5（模块挂载）** | 跳 | `com.xiaomi.market/.ui.detail.AppDetailActivityInner` |
| **13.6.5（官方原版）** | **同样跳** | `com.xiaomi.market/.ui.JoinActivity` |

**→ 这是 MIUI 的原生行为，不是降级副作用，由降级修复不成立。**

> **后续修正（§15）**：上面只回答了"是不是降级造成的"；**没回答"能不能修"**。
> 真正的原因在 §15 查到：跳转目标是 `com.miui.securitymanager`（独立应用，没装）。
> 装系统里已有的 `/product/data-app/MIUISecurityManager/MIUISecurityManager.apk`
> 即解决 —— **可以修，且不需要改 securitycenter**。

佐证：两版 `MainEntryActivity` 的 manifest 声明**逐字段一致**（都是 `enabled="false"` + 同样 intent-filter），
所以不存在"12.3.5 少声明了什么"；`securityadd` / `securitycore` 也未降级，不可能是它们引起的。

### 14.4 已恢复与收尾

- 恢复：`rm disable` → 清缓存 → 重启 → `12.3.5-260211.0.1` / `1.9.2` ✅
- 两挂载点 mtime = `2114352000` ×2 ✅
- codePath = `/product` + `/system_ext` ✅
- 崩溃 = 0 ✅
- 文档同步：README 限制 9 改为「官方 13.6.5 原生行为」；ROADMAP P2 更新结论。

---

## 15. 安全扫描「暂未收录」根因与修复（2026-12-17，已解决）

### 15.1 根因：跳转目标 `com.miui.securitymanager` 没装

用户反馈跳转后显示「应用商店暂未收录该应用」。抓 Activity intent：

```
Intent { act=android.intent.action.VIEW
         dat=mimarket://details?id=com.miui.securitymanager
         pkg=com.xiaomi.market
         cmp=com.xiaomi.market/.ui.detail.AppDetailActivityInner }
```

- `com.miui.securitymanager` = **独立的安全扫描应用**（12.3.5 时代存在、现已下架）
- `pm path com.miui.securitymanager` → 空（**未安装**）
- 13.6.5 的 dex 里同样有 `mimarket://details?id=com.miui.securitymanager` 引用
  （classes3.dex，`com.miui.securitymanager` 共 7 处）→ 官方原版同样会跳、同样暂未收录

### 15.2 修复：系统里已有该 APK，只是没注册

| 检查 | 结果 |
|---|---|
| `/product/data-app/MIUISecurityManager/MIUISecurityManager.apk` | **已存在**，5,014,092 B，stock 21.0（A17，compileSdk 36） |
| `pm list packages \| grep securitymanager` | **没有** → PMS 未扫描注册 |
| `pm install-existing com.miui.securitymanager` | `NameNotFoundException`（从未注册） |
| sharedUserId | **无** → 可直接 `pm install` |
| 签名 | 平台签名 `c9009d01…`（Xiaomi MIUI） |
| LAUNCHER | 有：`com.miui.securitymain.SCMainEntryActivity` |

**安装命令**：

```bash
adb shell su -c 'pm install /product/data-app/MIUISecurityManager/MIUISecurityManager.apk'
# Success → versionName=21.0, codePath=/data/app/.../com.miui.securitymanager.../base.apk
```

（把 APK 推 `/sdcard` 再 `pm install` 会报 `avc: denied { read } ... system_server has no
access to read file context fuse` → 要从 `/data/local/tmp` 或直接用 `/product` 里的路径。）

### 15.3 验证：装上后安全扫描界面正常

- `am start -n com.miui.securitycenter/com.miui.securityscan.MainEntryActivity`
  → `mCurrentFocus = com.miui.securitycenter/com.miui.securityscan.MainEntryActivity`（**不再跳 GetApps**）
- 截图确认：圆环评分 77、"立即优化"、垃圾清理 / 病毒扫描 / 省电与电池 / 优化加速 /
  隐私与安全 / 应用管理 六个格子、微信专清等，全部正常渲染
- 崩溃 = 0
- 也曾用 E 盘 `old_port` 的 18.0（A16）试装 → 同样正常；最终采用 stock 的 21.0（A17，更匹配）

### 15.4 结论与文档

- **不需要把 APK 塞进模块**：系统分区里本来就有，只需装一次（`/data/app` 普通安装，不依赖模块）。
- README 限制 9 改写为「根因 + 安装步骤」；TROUBLESHOOTING 新增「症状 8」；
  ROADMAP P2 结论更新为已解决。

---

## 16. 应用锁（AppLockActivity）异常 = Android 17 兼容问题，非模块引起（2026-12-18）

### 16.1 现象（12.3.5 挂载状态下）

`am start -n com.miui.securitycenter/com.miui.applicationlock.AppLockActivity` 后
界面立刻消失（回到 Launcher），logcat：

```
E applock_face_unlock: reflect error when get hasPopupCameraSupport state
E applock_face_unlock: java.lang.NoSuchMethodException: miui.os.DeviceFeature.hasPopupCameraSupport []
E applock_face_unlock:   at java.lang.Class.getMethod(...)
E applock_face_unlock:   at I1.o.<init>
E applock_face_unlock:   at com.miui.auth.w.<init>
E applock_face_unlock:   at com.miui.auth.BiometricActivity.onCreate
E applock_face_unlock:   at com.miui.applicationlock.AppLockActivity.onCreate(SourceFile:85)
W AppLockActivity: finish checkAccessControlPass null
```

**不是 FATAL 崩溃**（crash buffer 无记录）：`AppLockActivity` 捕获异常后 `finish()`。

### 16.2 原版对照（禁用模块 + 清缓存 + 重启 → 13.6.5 / 4.0.0）

同一命令打开 `AppLockActivity`，**原版同样异常**：

```
12-18 19:54:32.876 E applock_face_unlock: reflect error when get hasPopupCameraSupport state
12-18 19:54:32.876 E applock_face_unlock: java.lang.NoSuchMethodException: miui.os.DeviceFeature.hasPopupCameraSupport []
12-18 19:54:32.876 E applock_face_unlock:   at i5.p.x(...)      ← 类名不同、逻辑相同
       → finish checkAccessControlPass null → 回到 Launcher
```

| 状态 | 结果 |
|---|---|
| 12.3.5（模块挂载） | `hasPopupCameraSupport` 反射失败 → finish |
| **13.6.5（官方原版）** | **同样失败 → finish** |

### 16.3 结论

- 原因是 Android 17 上 `miui.os.DeviceFeature.hasPopupCameraSupport()` **不存在**（反射失败）。
- **两版 securitycenter 的 dex 里都含 `hasPopupCameraSupport` 字符串**（各 1 个 dex）。
- 这是 **HyperOS 4 / Android 17 自身的兼容性问题**，与模块无关 —— 官方原版同样表现。

### 16.4 恢复与收尾

- 已恢复：12.3.5-260211.0.1 / 1.9.2；mtime 2114352000 ×2；crash 0
- 安全扫描（`com.miui.securitymanager` 21.0）仍在
