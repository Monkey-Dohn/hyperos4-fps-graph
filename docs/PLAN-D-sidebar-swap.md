# 方案 D（待验证）：澎湃 4 侧边栏 + 澎湃 3 帧率图

> **状态：未证实、未实施。** 本文是给另一个执行方（AI 或人）的**完整任务书 + 事实底稿**。
>
> 我（前一个执行方）此前给出的结论是「**做不到，因为要改 dex 重签，会被 sharedUserId 拒**」。
> 该结论**基于间接推理**（拿方案 B 的失败反推），**没有直接实验过**。
> 请按本文实验顺序自行验证，**不要假设我的结论正确**。
>
> 前置阅读：`WORKFLOW.md`（强制流程）、`PLAN-B.md` §10（sharedUserId 拒签的实证）、
> `VERIFICATION-LOG.md` §10–§15。

---

## 1. 用户要什么

**字面需求**：把**游戏工具箱侧边栏**换成澎湃 4 的样式，但**帧率图保持澎湃 3 的旧曲线**。

### 1.1 两版的样子（2026-12-18 截图实测）

| 区域 | 12.3.5（澎湃3）← 帧率图要保留这个 | 13.6.5（澎湃4）← 侧边栏要换成这个 |
|---|---|---|
| 左侧快捷应用 | 微信/QQ/抖音/短信/MT/用户**带中文标签**，可上下滑 | 5 个无标签图标 + 4 格图标 |
| 顶部 tab | 游戏工具 / 游戏中心（蓝色） | 游戏工具 / 游戏中心（**红色高亮**） |
| **帧率显示** | **`平均71FPS 抖动51FPS 实时120FPS` + 红色点阵曲线** | **圆环 FPS 59 + 红橙光晕** |
| CPU/内存 | 无 | **`CPU 39%` / `内存 49%`** |
| 模式按钮 | 均衡模式 \| 性能模式（文字切换） | 均衡模式 / 性能模式（**红色立体按钮**） |
| 功能格子 | 性能配置 / 内存清理 / 变声器 / 截屏 / 录屏 / 消息屏蔽 / 攻略站 / 攻略合集 / 准星辅助 / 息屏挂机 / 弹幕通知 / 亮度 / WLAN / 更多工具 | 显示增强 / 网络加速 / 内存优化 / 变声器 / 截屏 / 录屏 / 防误触 / 亮度 / 攻略站 / 攻略合集 / 消息屏蔽 / 更多工具 |
| 右侧竖排 | 无 | 6 个圆形按钮（音效/二维码/日志/…） |

### 1.2 目标组合

```
  13.6.5 的侧边栏外壳（左边图标列 + 顶部 tab + 按钮 + 功能格 + 右侧竖排）
  +
  12.3.5 的帧率显示（平均/抖动/实时 三读数 + 红色点阵曲线）
```

### 1.3 两版的归属（已实测）

- 侧边栏窗口：`FloatAssistantView`（在 `com.miui.securitycenter` 内，不是独立 APK）
- 帧率图类：`newbox/PerformancePanelView`（12.3.5）vs `newbox/newpanel/PerformancePanelViewNew$`（13.6.5）
- 控件：`FrameRateView` 两版都有（12.3.5 在 classes.dex + classes2.dex；13.6.5 在 classes.dex + classes3.dex）

---

## 2. 已知事实底稿（供核对，勿当结论）

### 2.1 两版 APK 基本盘

| | 12.3.5 | 13.6.5 |
|---|---|---|
| versionCode / versionName | 40001235 / 12.3.5-260211.0.1 | 40001365 / 13.6.5-261003.0.1 |
| 平台 | Android 15 (SDK 35) | Android 16 (SDK 36) |
| APK 大小 | 57,906,706 B | 66,997,874 B |
| dex | 4 个，26.7 MB | 4 个，29.5 MB |
| **sharedUserId** | **`android.uid.system`** | **`android.uid.system`**（两版都是，需自行核对） |
| 签名 | 平台签名 `c9009d01…` | 平台签名 `c9009d01…` |

### 2.2 `newbox` 类数量（从 dex 字符串统计）

| | 12.3.5 | 13.6.5 |
|---|---|---|
| `Lcom/miui/gamebooster/windowmanager/newbox/*` 类 | **75** | **172** |
| 多出来的 | — | `DockAppAnimLauncher`（侧边栏动画）等 |

### 2.3 layout 资源差异（aapt2 dump resources）

**13.6.5 独有（12.3.5 没有）**：
```
game_toolbox_performance_panel_view_new
game_toolbox_gesture_control
gd_miui_dock_gallery_card_layout
item_enhanced_tool_bar
layout_sidebar_panel_abstract_dock
gb_game_gesture_control_main_switch_item
gb_game_gesture_control_sub_switch_item
gb_game_gesture_control_footer_item
dialog_toolbox_invocation_user_guide
```

**12.3.5 独有**：
```
gb_notification_float_incall
```

### 2.4 方案 B 的失败实证（**这是「改 dex 重签」结论的来源，请复核**）

`PLAN-B.md` §10：

```
disabling module -> modifying MIUISecurityCenter 12.3.5 res/xml/om_settings.xml
-> re-sign with debug key -> install -> boot:

W/PackageManager: Failed to scan /product/priv-app/MIUISecurityCenter:
  Reconcile failed: Signature mismatch for shared user:
  SharedUserSetting{7aa0f48 android.uid.system/1000}
```

**结论（当时）**：`sharedUserId="android.uid.system"` 的包，重签后开机扫描的
reconcile 检查会拒；CorePatch 放行不了这一步。
**注意**：方案 B 改的是**资源**；「改 dex 后重签」是否同样被拒，**没有单独实验过**。
理论上同一机制生效（签名主体变了），但请自行验证。

---

## 3. 可能的路线（按可行性从高到低，需逐条验证）

### 路线 H1：改 13.6.5 的 dex，把 `FrameRateView` 相关类换成 12.3.5 的

**思路**：以 13.6.5 为底（它有澎湃4侧边栏），把 12.3.5 的 `FrameRateView` 及其
调用点移植进去。

**步骤草案**：

```
1. apktool d 13.6.5 -> 反编译出 smali + res
2. 找出 12.3.5 的 FrameRateView 类（文件位置）与它在 PerformancePanelView 里的调用点
3. 把 12.3.5 的 FrameRateView.smali 整个复制到 13.6.5 的 smali 里
   （类名、包名相同 -> 同名覆盖？注意 13.6.5 的 PerformancePanelViewNew 是否还引用 FrameRateView）
4. 改 13.6.5 的 PerformancePanelViewNew：
   - 让旧版曲线控件可见（原来是 gone + 0dp）
   - 或把 12.3.5 的 PerformancePanelView 整体搬进来（风险更高）
5. 重新打包 -> 签名 -> 装 -> 验证
```

**致命问题（要先验证）**：**重签后开机是否被 sharedUserId reconcile 拒？**

→ 需要**独立的实验**来验证「改 dex 重签后开机能被扫到」，别拿来就做。

### 路线 H2：先单独验证「改 dex + 重签」是否真被拒

**这是 H1 的前置**。找个**无害的小改动**（比如改个字符串）→ 重签 → 挂载 → 开机看：

- 若 `Reconcile failed` → 确认「改 dex 重签」这条路死了
- 若**能扫到** → 说明方案 B 的失败也许另有原因（例如资源层面的问题），H1 有戏

### 路线 H3：CorePatch 能否放行 boot scan 的 sharedUserId reconcile

方案 B 的结论是「CorePatch 只放行安装流，不放行开机 reconcile」。但**没有深挖** ——
也许有 CorePatch 的配置项、或者它的更新版本能处理。
→ 查 CorePatch（LSPosed 的 org.lsposed.corepatch）的源码，看有没有 boot-scan 相关 hook。

### 路线 H4：改 12.3.5 的侧边栏（以 12.3.5 为底）

以 12.3.5 为底（帧率图已经是旧的），把 13.6.5 的侧边栏（`newbox` 等）搬进来。
→ **同样要改 dex → 同样撞重签问题**。

### 路线 H5：能否在 Hook 层（Vector）做

当前结论：Vector 无法注入 `:ui`（uid 1000），已实测（`/proc/<ui pid>/maps` 里无 libxposed）。
→ 除非换别的注入方式（Zygisk 模块自身 hook `:ui`？值得调研）

### 路线 H6：换一个思路——别改 securitycenter

`FloatAssistantView` 的侧边栏是 securitycenter 的窗口。有没有**别的来源**的侧边栏
可以替代（如 MIUI 自带的 Dock / 第三方侧边栏）
→ 偏离用户需求，优先级最低，列出供参考

---

## 4. 给执行方的硬性要求（来自 WORKFLOW.md）

1. **先写影响面清单**（WORKFLOW.md 阶段 0 的 10 项）再动手
2. **任何改动前先备份**：12.3.5 / 13.6.5 的 apk → `_backup_stock/` 已有
3. **设备 SDK 37 / HyperOS 4.0.5.0**；adb `C:\platform-tools\adb.exe`，serial `bd1a576`
4. **重签测试必须走「装→卸→重装」的完整闭环**，且要**验证开机扫描不会被拒**
5. 验证判据：`dumpsys package` 能扫到 + `logcat` 无 `Reconcile failed` + `.remote` PID 稳定 + 崩溃 0
6. **一旦失败要能回到 v2.3**（disable + 清 package_cache + 重启 → 13.6.5 / 4.0.0）

### 4.1 关键命令速查

```bash
# 设备
ADB = C:\platform-tools\adb.exe；serial bd1a576（USB；无线 192.168.x.x 端口会变）

# 当前状态（v2.3，12.3.5 挂载中）
adb shell dumpsys package com.miui.securitycenter | grep versionName     # 12.3.5
adb shell dumpsys package com.lbe.security.miui | grep versionName       # 1.9.2
adb shell su -c 'stat -c %Y /product/priv-app/MIUISecurityCenter/MIUISecurityCenter.apk'  # 2114352000

# 禁用 → 回原版（13.6.5）
adb shell su -c 'touch /data/adb/modules/oldgameturbo/disable'
adb shell su -c 'rm -rf /data/system/package_cache/*'
adb reboot

# 恢复 → 12.3.5
adb shell su -c 'rm -f /data/adb/modules/oldgameturbo/disable'
adb shell su -c 'rm -rf /data/system/package_cache/*'
adb reboot

# 关键工具
apktool.jar   C:\Users\Dohn\Desktop\DSH\tools\apktool.jar   (Java 8, -Xmx1000m)
aapt2.exe     C:\Users\Dohn\Desktop\DSH\tools\bt34\android-14\aapt2.exe
apksigner.bat 同目录
```

### 4.2 已备好的文件

| 文件 | 位置 |
|---|---|
| 12.3.5 原版 APK | `<repo>/system/product/priv-app/MIUISecurityCenter/MIUISecurityCenter.apk` |
| 13.6.5 原版 APK | `<repo>/_backup_stock/MIUISecurityCenter.apk` |
| 12.3.5 反编译产物 | 临时目录（会话已结束可能被清，需重新 `apktool d`） |
| 13.6.5 反编译产物 | 无（需自行 `apktool d`） |

### 4.3 已知的「不能做」

- 改 **资源** + 重签 → 方案 B 实证被拒（`sharedUserId` reconcile）
- Vector 注入 `:ui`（uid 1000）→ 已实测不行

---

## 5. 结论 / 给执行方的一句话

**我的判断是「这条路大概率走不通（卡在 sharedUserId 重签）」，但这是推理不是实测。**

**给你们的第一个动作**：按 §3 路线 **H2** 做一个小实验——
**改 13.6.5 的一个无害字符串 → 重签 → 挂载 → 开机 → 看 logcat 的 `Reconcile failed` 是否出现。**

- 出现 → 「改 dex 重签」这条路确认死掉，H1/H4 也不用做了
- 没出现 → 我的判断错了，H1（改 dex 混搭）可以继续做

**在 H2 出结果之前，不要碰 securitycenter 的正式改动。**
