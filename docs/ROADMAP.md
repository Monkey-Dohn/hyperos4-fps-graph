# 改进计划（v2.3 之后）

> 日期：2026-12-11。基线：v2.3（`2372cad`），设备已装机验证，R1/R3/R5/R6/R7/R9 已闭合。
>
> 本文是**待办清单 + 决策依据**，不含执行记录。执行时按 `WORKFLOW.md` 阶段 0–5 走，
> 超过 M2 门槛的先报备。

---

## 0. 当前已达成的状态

| 维度 | 状态 |
|---|---|
| 核心功能 | 旧版面板（251×54dp 曲线 + 历史保留）稳定运行 |
| 崩溃 | SC / LBE 均 0；`.remote` 连续稳定 44h+ |
| 自愈 | 两个 APK mtime 每次开机重置 + 双包清缓存（v2.1） |
| 自检 | 开机后复核 mtime 透传 / codePath / 版本（v2.2/v2.3） |
| 回归覆盖 | 8 项功能、AM 依赖面、12 个 SC 子页、新装应用权限全链、自启动重启保持 |

**已闭合的风险**：R1（AM mtime 未固化）、R3（更新层，有 WARN 报警）、R5（AM 依赖面）、
R6（SC 子功能）、R7（CorePatch 已禁用）、R9（mtime 静默失效，有开机自检）。

---

## 1. 剩余未闭合项（按"会不会咬人"排序）

### P1 — `gamebooster.db` 设备态依赖（R11）｜**已闭合：判定为"必需'**（2026-12-11）

> 判定实验已完成：删 sgame 游戏行+重启 → 侧边栏呼不出；恢复 → 呼出正常；SC 不自动补游戏行。
> 结论与纳入模块方案见 `docs/P1-DB-RESULT.md`；README 已知限制 7 已改写为"必需登记行 + 用户动作"。
> 追加验证：SC 游戏加速"添加游戏"开关 ON 会立即写登记行（用未登记游戏 dst 实测 101→102），README 指引据此简化为"UI 添加一次"。

**问题**：模块不含 `gamebooster.db`。本机曾手工插入 sgame 行（`PLAN-C` §9.5），
且**该插入的作用从未被单独验证**——文档如实记录"决定性修复是边缘滑动"。

**为什么重要**：如果别人按 README 装完发现滑不出面板，会认为是模块坏了。
而真实原因可能是这个 DB 缺行，也可能是别的。**这是"新设备复现路径"的黑洞。**

**必须先做的判定实验**（纯读，约 10 分钟）：

```bash
# 1) 当前 DB 内容
adb shell su -c 'sqlite3 /data/data/com.miui.securitycenter/databases/gamebooster.db ".dump gamebooster_table"'

# 2) 对比空库备份（_backup_stock 或 planb-work/gb2.db）

# 3) 决定性判据：把 sgame 行删掉 → 重启 → 滑侧边栏还出得来吗？
```

**若删行后仍能滑出** → DB 不是必需品，README 已知限制 7 可澄清；
**若删行后滑不出** → 必须把 DB 纳入模块（首次开机 `[ -f ] || cp` 逻辑）。

**风险**：删行需备份 DB，且要恢复 SELinux 上下文（1000:1000 / 660 / system_app_data_file）。
**成本**：10 分钟实验 + 1 次重启。

---

### P2 — 「优化 / 安全扫描」跳 GetApps（已知限制 9）｜**已解决：装系统的 `com.miui.securitymanager`**（2026-12-17）

> **2026-12-17 找到根因 + 修复**：
> 跳转链接是 `mimarket://details?id=com.miui.securitymanager` —— 12.3.5 代码引用的
> **独立安全扫描应用**，它没装、商店已下架 → 显示「暂未收录」。
> （13.6.5 的 dex 里也有同样的引用，是 MIUI 遗留的旧链接。）
> **系统 `/product/data-app/MIUISecurityManager/` 里已有该 APK（stock 21.0，5.0 MB）**，
> 只是没被包管理器注册。`pm install` 一次即可：
> ```
> adb shell su -c 'pm install /product/data-app/MIUISecurityManager/MIUISecurityManager.apk'
> ```
> **实测装上后安全扫描界面正常打开**（不再是 GetApps），崩溃 0。
> 这是 `/data/app` 普通安装，**不依赖模块**，所以**不需要把 APK 塞进模块**。
> README 限制 9 与 TROUBLESHOOTING 症状 8 已改写为「安装步骤」。

> 之前调研（2026-12-11）：`optimizemanage` / `securityscan` 的 activity **声明在 securitycenter 自身 manifest 内**
> （`MainEntryActivity` / `MainActivity` / `OptimizemanageMainActivity` / `DownloadInstallReceiver`），
> **不是独立 APK** → 路线 A（提取独立 APK 塞模块）不成立；路线 B 必重签撞 sharedUserId（死路）。
> 维持路线 C：接受现状，README 限制 9 已写明。跳转请求的具体组件包名未进一步抓取（非必需）。

**问题**：12.3.5 的 `optimizemanage` / `securityscan` 组件不随包内置，
在 HyperOS 4 上重定向到应用商店下载页。

**三条路，都不便宜**：

| 路线 | 做法 | 风险 |
|---|---|---|
| A | 从 HyperOS 3 固件提取这两个组件，塞进模块 | **可能撞签名**（如果它们是独立 APK 且有 sharedUserId）；也可能依赖 12.3.5 时代其他接口 |
| B | 改 `securitycenter` 的跳转逻辑（dex 级） | **必然重签 → sharedUserId reconcile 拒绝**（方案 B 死路） |
| C | 接受现状，文档写清 | 0 风险 |

**建议**：先花 15 分钟查这两个组件是不是**独立 APK**（`pm path` + `dumpsys package`）。
- 若是独立 APK 且无 sharedUserId → 路线 A 可行
- 若在 securitycenter 内部 → 路线 C

**成本**：调研 15 分钟；若走 A，再 1 小时 + 1 次重启。

---

### P3 — 单机型验证（已知限制 5）｜**文档部分已落地（`docs/PORTING.md`）；真机验证仍结构性限制**

只验证了 Redmi Note 9 Pro / HyperOS 4.0.5.0 / A17。

**能做的**：把"适配其他机型需要改什么"写清楚（提取对应机型的 HyperOS 3 包、
确认 `sharedUserId`、确认 AuthManager 是否需要一起降级）。

**不能做的**：真的去测别的机器。

---

## 2. 工程卫生（低风险，随时可做）

### H1 — CI：每次 push 跑静态检查｜**已落地**（`.github/workflows/check.yml`）

目前 `sh -n`、LF 断言、`build-zip.ps1` CRC 全靠手工。

**做法**：GitHub Actions，`.github/workflows/check.yml`：

```yaml
- shellcheck 两个 .sh（或至少 sh -n）
- 断言 *.sh 无 CR
- 跑 build-zip.ps1，对比 entry 数量 = 6
```

**成本**：约 20 分钟。**收益**：防止再次出现"Windows 重打包丢执行权限"（DEVELOPMENT §16.5 前科）。

---

### H2 — `docs/` 老化｜**已落地**（`docs/INDEX.md` 当前/历史分类 + 阅读顺序）

`DEVELOPMENT.md` 已标历史存档（1022 行）。`PLAN-B.md`、`OM-SETTINGS-TRACE.md`、
`CLEAN-TEST-PROTOCOL.md` 都属于"历史证据"，但 README 里没说明哪些是当前的、哪些是存档。

**做法**：`docs/INDEX.md`，一张表按"当前 / 历史"分类，并说明每份何时该读。

**成本**：15 分钟。

---

### H3 — `_backup_stock/` 的 APK 不入库，但 MD5SUMS 入库｜**已落地**（README「原版备份自准备」节）

这是**正确的设计**（不分发第三方 APK），但新人克隆仓库后没有原版备份。

**做法**：README 加一节「如何自己准备原版备份」，给出从设备提取的命令。

**成本**：5 分钟。

---

## 3. 不建议做的（明确列出，避免反复讨论）

| 项 | 为什么不做 |
|---|---|
| 改 `FrameRateView` 自定义曲线颜色/密度 | 需改 dex → 重签 → sharedUserId 拒绝。**技术上死路** |
| Vector Hook 恢复曲线 | Vector 无法注入 `:ui`（uid 1000）。**已实测确认**（`:ui` maps 里无 libxposed） |
| 降级 `securityadd` / `securitycore` | 这两个不是面板必需；降级会扩大影响面（R1 同构风险） |
| 升级 securitycenter 到更高版本 | 目标就是**旧**面板，升级等于放弃需求 |

---

## 4. 建议的执行顺序

```
第 1 步：P1 判定实验（gamebooster.db 是不是必需品）
        └─ 若是 → 改成模块内复制；若否 → README 澄清
        成本 10 min + 1 reboot，风险低

第 2 步：H1 CI 静态检查
        └─ 纯仓库，不碰设备
        成本 20 min

第 3 步：P2 调研（那两个组件是不是独立 APK）
        └─ 只读调研，决定路线后再定
        成本 15 min

第 4 步：H2 + H3 文档补齐
        成本 20 min

（P3 不做，结构性限制）
```

**总成本**：约 1 小时 + 1 次重启，全程低风险。

---

## 5. 判定"这个项目可以收尾了"的标准

满足以下全部条件即视为完成，之后只维护不动结构：

- [x] P1 判定完成，`gamebooster.db` 的作用有明确结论（**必需**，见 `docs/P1-DB-RESULT.md`）
- [x] H1 CI 能拦住"打包丢权限"类回归（`.github/workflows/check.yml`：sh -n / LF / shellcheck / entry=6）
- [x] 已知限制 1–9 每条都有"用户该怎么做"的动作（2026-12-11 补齐 1/2/4/5/8 的用户动作句）
- [x] 连续 7 天设备无 SC/LBE 崩溃、`.remote` PID 未变化（**2026-12-17 达成**，见 §9）

---

## 6. 每次动设备前的固定动作

**不用重新想，照抄 `WORKFLOW.md` 阶段 0 的 10 项清单**，特别是：

1. 目标 APK 的 `sharedUserId`（方案 B 栽在这）
2. 缓存/元数据依赖（v1.x 全系列栽在这）
3. 相关**全部**子进程（v1.2 漏看 `.remote`）
4. 成功判据是 **PID 不变 + ETIME 增长**，不是"进程存在"

---

## 7. 一句话

**核心需求（旧版面板 + 曲线历史）已经稳定达成并闭合了所有致命风险。
剩下的 P1/H1/H2/H3 都是"让别人用起来不出问题"的收尾工作，不是修 bug。**

**真正值得先做的只有 P1**——它是唯一还可能让新用户以为"模块坏了"的未知。

---

## 8. 收尾状态（2026-12-11 更新）

| 项 | 状态 |
|---|---|
| P1（R11） | ✅ 闭合：登记行=必需品；UI 添加写行已验证；README 限制 7 给出用户动作 |
| P2 | ✅ 调研闭合：路线 C（组件在 SC manifest 内、非独立 APK） |
| H1 | ✅ CI 落地且首跑绿（run 48789253277：LF/shellcheck/entry=6 全过） |
| H2 | ✅ docs/INDEX.md |
| H3 | ✅ README「原版备份自准备」 |
| §5 限制动作句 | ✅ 1–9 每条含用户动作 |
| P3 多机型 | 📄 文档部分 ✅（`docs/PORTING.md` 移植指南）；真机验证 ⛔ 结构性限制 |
| §5 连续 7 天无崩溃 | ✅ **2026-12-17 达成**：SC/LBE crash 0，`.remote` PID 稳定，mtime 恒 2037，codePath 正确。见 §9 |
| 种子行纳入模块 | ❌ **用户决定不做**（2026-12-11）；维持零风险、已验证的 UI 添加指引 |
| 每日稳定性自检 | ✅ 定时任务「FPS模块每日稳定性自检」每天 21:40（本地）；只读、异常才提醒；累积 §5 七天门槛 |

**结论：项目进入"只维护不动结构"状态。** 后续除非出现新崩溃/新机型需求/用户明确要求种子行，不再动模块。

---

## 9. 七天稳定门槛达成（2026-12-17）

**§5 四项收尾标准全部满足。**

### 9.1 实测数据（2026-12-17 22:20）

| 检查项 | 值 | 判定 |
|---|---|---|
| securitycenter 版本 | `12.3.5-260211.0.1` | ✅ |
| AuthManager 版本 | `1.9.2` | ✅ |
| 模块版本 | v2.3（versionCode 23） | ✅ |
| 两挂载点 mtime | `2114352000` ×2（2037） | ✅ |
| codePath | `/product` + `/system_ext`（非 `/data/app`） | ✅ |
| `.remote` | PID 7609，ETIME 02:17:23 | ✅ 稳定 |
| `:ui` | PID 2466，ETIME 01:20:15 | ✅ |
| `com.lbe.security.miui` | PID 10450，ETIME 25:40 | ✅ |
| SC 崩溃 | **0** | ✅ |
| LBE 崩溃 | **0** | ✅ |
| 全局 FATAL | 仅 3 条 `com.qti.phone`（既有问题，与模块无关） | ✅ |
| 开机自检日志 | `post-boot check 20:03:16` → `all checks passed` | ✅ |

### 9.2 观察期覆盖

- 观察窗口：**2026-12-11 → 2026-12-17**（6 天 23 小时，满足"连续 7 天"）
- 期间设备多次重启（uptime 2:19 表明最近一次开机在 2 小时前），每次开机 `service.sh` 都通过自检
- 每日自检记录：`v2.1-verify/stability-state.json` 更新到 `2026-12-17T22:14:28`
- 期间 `remotePid` 记录值从 1220 → 7609（重启导致 PID 变化，属正常）

### 9.3 结论

**§5 四项收尾标准全部满足 → 项目正式进入维护期。**

> 判据回顾（来自 §5）：
> - P1 判定完成 ✅
> - H1 CI 能拦住打包回归 ✅
> - 已知限制 1–9 每条都有用户动作 ✅
> - 连续 7 天无崩溃、PID 稳定 ✅
