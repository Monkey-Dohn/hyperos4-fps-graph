# 改动系统组件的标准流程

> 本项目在 v1.1 / v1.2 / 方案 B 上反复出错，根因不是判断力，是**流程缺失**：
> 动手前没查约束、测试只覆盖"能用"不覆盖"会坏"、验证不足就发布。
>
> 本文是硬性流程。**任何改动系统 APK / 系统服务 / Magisk 挂载的操作，必须逐条走完。**

---

## 阶段 0：写「影响面清单」，再动手

**动手前必须先回答这张表。答不上来的项，就是没搞清楚的项。**

| # | 检查项 | 怎么查 | 失败案例 |
|---|---|---|---|
| 1 | 目标 APK 有 `sharedUserId` 吗？ | `aapt2 dump xmltree X.apk --file AndroidManifest.xml \| grep -i sharedUserId` | **方案 B 栽在这**：12.3.5 有 `android.uid.system`，重签名后被 boot scan 拒绝 |
| 2 | 除了目标本身，还有什么依赖它？ | `grep -r <包名>` 查 dex + 查 `<uses-library>` + 查 provider | v1.2 降级 AuthManager 时没查它会连带影响权限系统 |
| 3 | 改动会破坏签名吗？ | 改资源/改 dex → 必破坏；只改 mtime 等元数据 → 不破坏 | 方案 B 改资源后必须重签 |
| 4 | 重签后系统会接受吗？ | 先用**无害应用**做探针，不要直接上主包 | 方案 B 的 CorePatch 探针通过了，但主包仍被拒（因为 sharedUserId） |
| 5 | 系统有哪些缓存/元数据依赖？ | 查 `/data/system/package_cache`、`packages.xml`、dex2oat 缓存 | **v1.x 全系列栽在这**：`package_cache` 靠 mtime 判断有效性 |
| 6 | 相关的所有进程是哪些？ | `ps -A \| grep <包名>` — 注意 `.remote` / `:ui` / `:cache` 子进程 | v1.2 只看了主进程，漏了 `.remote` 循环崩溃 |
| 7 | 怎么判断"成功"？ | 不只看进程存在，要看 **PID 不变 + ETIME 增长** | v1.2 看进程在就以为好了 |
| 8 | 怎么判断"失败"？ | 列出所有可能的崩溃形式，逐条设判据 | v1.2 没设判据，所以没发现崩溃 |
| 9 | 回滚路径是什么？ | 走一遍，确认能恢复 | — |
| 10 | 会影响哪些用户可见功能？ | 逐个列出，测试时全覆盖 | v1.2 只测了「其他权限」一页 |

**这张表不写完，不许动手。**

---

## 阶段 1：静态验证（上机前）

```bash
# 改完后，先做静态检查
aapt2 dump badging out.apk | head -1              # 版本/包名没变
unzip -l out.apk | grep '\.dex'                   # dex 数量对
aapt2 dump xmltree out.apk --file AndroidManifest.xml | grep -iE 'sharedUserId|networkSecurityConfig'
apksigner verify --print-certs out.apk            # 签名主体
```

**任何一项与原始 APK 不一致，先解释清楚为什么再继续。**

---

## 阶段 2：上机验证（关键：判据要精确）

### 2.1 进程稳定性 —— 不能只看"存在"

```bash
# 错：只看进程在不在
ps -A | grep com.miui.securitycenter

# 对：看 PID 和运行时长
ps -A -o PID,ETIME,NAME | grep securitycenter

# 正确判据：等 60 秒后再看一次，PID 必须不变、ETIME 必须增长
```

**PID 变化 = 循环重启 = 失败**，哪怕 crash buffer 里暂时没记录。

### 2.2 崩溃判据

```bash
logcat -c && （执行操作） && sleep 5
logcat -d -b crash | grep -c 'Process: <包名>'
# 期望: 0
```

**注意**：crash buffer 会滚动。长时间观察时，要定期检查增量。

### 2.3 用户可见功能 —— 按影响面清单逐条测

影响面清单（阶段 0 第 10 项）里列的每个功能，都要实际点开确认。

**不能"点开一个代表其他都好"。**

---

## 阶段 3：间歇性故障专项

**下列问题只在多次重启/长时间运行后才出现，必须专项验证：**

| 类型 | 验证方法 | 本项目实例 |
|---|---|---|
| **缓存/mtime 类** | 连续重启 3 次，每次重复阶段 2 | v1.x 的 `package_cache` 问题 |
| **时序类** | 重启后立刻测 + 等 5 分钟再测 | `.remote` 崩在启动后几十秒 |
| **状态残留类** | 装 → 卸 → 再装，看是否还有效 | 模块重装后 mtime 丢失 |
| **跨重启一致性** | 每次开机后对比 `stat`/`dumpsys` 输出 | 缓存 mtime vs APK mtime |

**至少 3 次重启，每次 5 分钟以上观察。**

---

## 阶段 4：发布前

1. **自己回滚一次**，确认能恢复到原版
2. **再装上**，确认重装后依然工作
3. **检查有没有污染其他东西**：
   ```bash
   ps -A | grep -E '<相关进程>'      # 其他进程正常吗
   logcat -d -b crash | wc -l        # 全局崩溃数有没涨
   pm list packages | wc -l          # 包总数有没减少
   ```
4. **关键系统应用逐个确认**（相机、电话、设置、文件管理、桌面）

---

## 阶段 5：结尾自检（每次任务结束前）

**我在 v1.2 之后就没做这一步，导致相机可能被误删而没发现。**

```bash
# 系统关键应用完整性检查
for p in com.android.camera com.android.settings com.miui.home \
         com.android.phone com.miui.securitycenter com.miui.gallery; do
  printf "%-32s " "$p"
  pm path "$p" >/dev/null 2>&1 && echo "OK" || echo "MISSING"
done
```

**任何一项 MISSING 都是必须报告的严重问题。**

---

## 教训总结（每条都对应一次真实事故）

| 教训 | 事故 |
|---|---|
| 改系统包前先查 `sharedUserId` | 方案 B 整个失败 |
| 缓存依赖要挖到源码（`pkg.st_mtime < cache.st_mtime`） | v1.1/v1.2/.remote 循环崩溃 |
| 进程要看 PID 稳定性，不是"存在" | v1.2 误判成功 |
| 测试要覆盖"会怎么坏"，不是"能不能用" | v1.2 只测一页 |
| 间歇性故障至少 3 次重启 | v1.1"清缓存就好"是错觉 |
| 每次任务结束检查系统关键应用 | 相机消失后才发现 |
| 未经确认的操作要立即报告，不要"顺手修" | `adb push` 路径错误污染了模块脚本 |

---

## 一句话

**先写影响面清单 → 静态验证 → 精确判据上机测 → 3 次重启 → 自己回滚一次 → 检查全局完整性。**

**任何一步跳过，就是在赌。** 本项目已经赌输三次了。
