# 移植到其他机型 / 其他 HyperOS 版本指南

> 状态：**文档指南**（2026-12-11）。本仓库只在一台设备活机验证过
> （Redmi Note 9 Pro / gauguinpro / HyperOS 4.0.5.0.XPCCNXM / Android 17 / Magisk 31.1）。
> 其他机型**未验证**；本指南给出"需要改什么、怎么查、怎么验"，不保证开箱即用。
> 动手前必读 `WORKFLOW.md`（阶段 0 的 10 项影响面清单一张都不能少）。

## 0. 机制是否机型无关

核心机制**与机型无关**，可直接复用：

- `post-fs-data.sh` 把两个被挂载 APK 的 mtime 设为未来（`2114352000` = 2037-01-01），
  使 PMS 判据 `pkg.st_mtime < cache.st_mtime` 恒不成立 → 解析缓存恒失效 → 每次开机重解析挂载包。
- 清缓存 glob：`$CACHE_DIR/*/MIUISecurityCenter*` 与 `…/AuthManager*`（条目在 `package_cache/<hash>/` 子目录内）。
- `service.sh` 开机自检 mtime 透传 / codePath / 版本不符 WARN。

**机型相关的只有"放什么 APK、放哪、以及依赖面"**，见下。

## 1. 提取目标机型的旧版包（不要套用本仓库 APK）

1. 来源：目标机型的 **HyperOS 3（或更早、带旧版面板的版本）OTA/固件**，解 `product.img` / `system_ext.img`。
2. 取 `product/priv-app/MIUISecurityCenter/MIUISecurityCenter.apk`（旧版圆环前、251×54dp 曲线版本）。
3. 取 `system_ext/priv-app/AuthManager/AuthManager.apk`（与旧 SC 配套的老版本，本仓库配对为 1.9.2）。
4. 记录 md5/size，放入模块 `system/product/priv-app/MIUISecurityCenter/` 与
   `system/system_ext/priv-app/AuthManager/`（目录名须与目标机 stock 的 codePath 末段一致）。
5. **先校验再打包**：`aapt2 dump badging` 看 versionName/packageName；与本仓库版本对照表核对思路而非数值。

> 为什么不能直接用本仓库 APK：priv-app 的证书/权限与机型固件绑定，跨机型套用可能 boot scan 拒绝或功能缺失。

## 2. 必查约束（对应 WORKFLOW 阶段 0）

| # | 查什么 | 命令 / 判据 |
|---|---|---|
| 1 | 目标 SC 是否 `sharedUserId=android.uid.system` | `aapt2 dump xmltree X.apk --file AndroidManifest.xml \| grep -i sharedUserId`。**有 → 绝不能改资源/dex 后重签**（方案 B 死路） |
| 2 | AuthManager 是否需一起降级 | 旧 SC 的"其他权限/自启动'依赖老 AM 接口；只降 SC 不降 AM 会 BadParcelableException（v1.2 前科）。查目标机 stock AM 版本与旧 SC 发布年代配对 |
| 3 | 依赖面 | `grep -r <包名>` dex + `<uses-library>` + provider；AM 影响权限系统全局 |
| 4 | 缓存路径 | 目标机 `/data/system/package_cache/<hash>/` 命名是否同构；glob 是否覆盖 |
| 5 | 全部子进程 | `ps -A \| grep securitycenter` 主 / `.remote` / `:ui`；判据 **PID 不变 + ETIME 增长** |
| 6 | 侧边栏登记行 | `gamebooster.db` 游戏登记行是必需品（P1 已证）；新设备装完需在 游戏加速→添加游戏 开关 ON 一次（已验证写行） |
| 7 | GetApps 自动更新 | 关闭对 SC/AM 的自动更新；`pm path` 出现 `/data/app` 即中招需清脏 |

## 3. 打包与装机

1. 替换 APK 后跑 `pwsh -File build-zip.ps1`（LF 断言 + 逐 entry CRC）；CI `check.yml` 会复核 entry=6。
2. 装机前按 README「1. 清脏」卸 `/data/app` 更新层 + 清解析缓存 + 确认回 `/product`。
3. Magisk 安装 zip → **手动重启** → 过 README「升级/OTA/重装后必测清单」（mtime=2037 两行、removed 2、版本、零崩溃、PID 稳定）。
4. 侧边栏：横屏进游戏登录界面，右边缘顶部向内滑（坐标按目标机分辨率重算；窗口真名 `FloatAssistantView`，**别按 dock/toolbox grep**）。

## 4. 验证清单（复用本仓库判据）

- 3 次重启 × 每次 ≥5 分钟观察（WORKFLOW 阶段 3）。
- 8 项功能 + AM 依赖面 + SC 子页逐页（参照 `V2.1-VERIFICATION.md` §9/§7-E 的页列表与判据）。
- 自回滚一次 + 重装一次（WORKFLOW 阶段 4）。
- 收尾关键应用完整性：camera/settings/home/phone/securitycenter/gallery/lbe（WORKFLOW 阶段 5）。

## 5. 明确不要做

- 改 dex/资源后重签（sharedUserId reconcile 拒绝）。
- Vector/LSPosed hook `:ui`（uid 1000 注不进，已实测）。
- 降级 `securityadd`/`securitycore`（非面板必需，扩大影响面）。
- 为"开机提速"改 mtime/清缓存策略（重新引入 `.remote` 循环崩溃）。

## 6. 反馈

移植成功/失败都请带：机型/固件版本/Android SDK/Magisk 版本、`post-fs-data`/`service` 日志
（`/cache/oldgameturbo.log`）、`pm path` 两包、crash buffer 增量、PID/ETIME 两次采样。