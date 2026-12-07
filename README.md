# HyperOS4 FPS Graph v2.0

把 HyperOS 4 / Android 17 上的 Game Turbo 性能面板换回 HyperOS 3 的旧版有帧率图的样式。

旧版本 LSPosed 模块 v1.02–v1.06 已淘汰，源码仅保留在 git 历史中。

本仓库的包源自 HyperOS 4 设备（Redmi Note 9 Pro）的移植，**只在这一台机器上验证过**。
原理上其他机型也适用，详见下方「已知限制」。

> **v2.0（2026-12-07）修复了 v1.x 的致命缺陷**：`com.miui.securitycenter.remote`
> 进程循环崩溃（`Failed to parse XML configuration from ...`）。
> 根因是 PackageManager 的解析缓存永不失效——erofs 镜像里 APK 的 mtime 固定为
> 2009-01-01，永远小于缓存生成时间，于是 PMS 一直复用旧 manifest 配新资源表。
> 修法见 [`docs/PLAN-C.md`](docs/PLAN-C.md)：模块在开机时把 APK 的 mtime 推到 2037，
> 强制缓存失效。**如果你之前装过 v1.0–v1.2，请升级到 v2.0。**

---

## 工作原理

用 Magisk 模块把两个包放在 systemless 覆盖路径下，启动时 bind mount 覆盖系统原文件：

```
system/product/priv-app/MIUISecurityCenter/MIUISecurityCenter.apk  →  /product/...（12.3.5）
system/system_ext/priv-app/AuthManager/AuthManager.apk              →  /system_ext/...（1.9.2）
```

**另外，`post-fs-data.sh` 做一件关键的事**：把模块内 APK 的 mtime 设为 2037-01-01。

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
| `post-fs-data.sh` | — | 设 mtime + 清缓存（v2.0 核心） |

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
adb push OldGameTurbo-v1.1.zip /sdcard/
adb shell su -c 'magisk --install-module /sdcard/OldGameTurbo-v1.1.zip'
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

## 已知限制

1. **`securityadd` / `securitycore` 未降级**。旧面板里个别跳转（如「游戏中心」）可能因新版接口差异行为不同，主面板与曲线正常。
2. **AuthManager 被降级到 1.9.2**。「其他权限」页已修复，但其他依赖它的功能（自启动管理 / 应用锁 / 隐私保护）未逐一回归——若发现异常，优先怀疑它。
2. **系统更新会覆盖**。OTA 后 `/product` 被重写，需要重新确认模块是否仍生效。
3. **只在一台设备上验证过**（Redmi Note 9 Pro / HyperOS 4.0.5.0 / Android 17）。

   > **最稳妥的做法**：不要直接装本仓库的 APK，而是**从适合你机型的 HyperOS 3 固件里提取
   > `MIUISecurityCenter.apk`**，按 `system/product/priv-app/MIUISecurityCenter/` 放好再打包。
   > 提取来源：旧版本的系统包、或同机型的 HyperOS 3 OTA 包（`product.img` → `priv-app/`）。
   > 这样版本与你的设备匹配，也不会涉及本仓库分发第三方 APK 的问题。
   >
   > 手上没有 HyperOS 3 固件的话，Release 页也单独放了原版 APK 可直接下载：
   > [`MIUISecurityCenter-12.3.5-260211.0.1.apk`](https://github.com/Monkey-Dohn/hyperos4-fps-graph/releases/download/v1.1/MIUISecurityCenter-12.3.5-260211.0.1.apk)
   > （57,906,706 B，md5 `3472a0433f2f859ce92cf93d6ade4aad`）——**先校验 md5 再放进模块目录**，
   > 57 MB 的文件从 GitHub 拉取时有概率截断。
4. 首次安装若跳过「清脏」，几乎必然循环崩溃——按安装第 1 步做。


---

## 仓库结构

| 路径 | 用途 |
|---|---|
| `module.prop` | Magisk 模块描述（`id=oldgameturbo`，`version=v1.1`） |
| `system/product/priv-app/MIUISecurityCenter/MIUISecurityCenter.apk` | 被挂载的 securitycenter 12.3.5 |
| `docs/DEVELOPMENT.md` | 全量开发复盘（含 v1.02–v1.06 的 LSPosed 路线，已废止） |
| `docs/OM-SETTINGS-TRACE.md` | `om_settings` 崩溃取证 + 12-01 真机判别实验 |
| `docs/CLEAN-TEST-PROTOCOL.md` | 判别实验手册（已执行，结果见 TRACE 末尾） |
| `LICENSE` | MIT + APK 版权声明 |

发布包（`.zip`）不入库，用 `OldGameTurbo-*.zip` 规则忽略。

---

## 旧版本说明

| 版本 | 方向 | 状态 |
|---|---|---|
| `v17` / `v1.02` | LSPosed Hook：恢复曲线、36dp 圆环 | 历史版本 |
| `v1.06` | LSPosed 现代 API + 旧面板还原 | 未生效（框架对本机 `uid 1000` 进程不加载 libxposed） |
| **`v1.1`** | **Magisk 整包替换 securitycenter 12.3.5** | **当前最终版本，真机验证通过** |

v1.1 起 LSPosed 路线废止：目标已经用「换包」直接达成，不需要再绕 Hook。

---

## License

[MIT](LICENSE)。`MIUISecurityCenter.apk` 版权归小米科技所有，本模块仅作 systemless 挂载，
不修改其内容。使用风险自负；本项目与小米 / 澎湃 OS 官方无关。
