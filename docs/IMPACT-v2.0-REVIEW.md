# v2.0 现状评审：影响面清单 / 未验证风险 / 优化建议

> 日期：2026-12-09（设备时间 00:37 实测）。**本次为只读评审，未对设备做任何改动。**
> 证据来源：`PLAN-C.md` / `PLAN-B.md` / `WORKFLOW.md` / `README.md` / `DEVELOPMENT.md`
> ＋ 本次 adb 只读命令（192.168.0.108:43187）＋ 仓库/设备 md5 交叉比对。
> 每条结论标注【实证】（本次或文档中有实测数据）或【推测】（未实测，需验证）。

---

## A. 现状快照（全部本次实测）

| 项 | 值 | 判定 |
|---|---|---|
| 设备 | M2007J17C / OS4.0.5.0.XPCCNXM / SDK 37 / Magisk 31.1 | 与文档一致 |
| 设备模块 | `oldgameturbo` v2.0 (versionCode 20)，无 disable | ✅ |
| 脚本一致性 | 设备 `post-fs-data.sh` md5 `1357efe1…` = 仓库文件 | ✅ 设备跑的就是仓库 v2.0 |
| APK 一致性 | SC md5 `3472a043…`（= 文档原版）；AM md5 `374253d4…` = 仓库 | ✅ 未改一个字节 |
| 版本/路径 | SC `12.3.5-260211.0.1` @ `/product`；AM `1.9.2` @ `/system_ext` | ✅ 无 `/data/app` 更新层 |
| mtime | 挂载点与模块源共 4 个 APK 全部 `2114352000`（2037-01-01） | ✅ 透传成立 |
| package_cache | SC 条目 mtime≈上次开机（每次被脚本删后 PMS 重建）；**AM 条目 mtime 停在 12-07 21:05，从未重建**（每次开机判失效→重解析，旧文件滞留）；缓存总条目 570 | 机制生效 |
| 进程 | `.remote` PID 15044 **ETIME 23:41:52**；`:ui` 19:20；`com.lbe.security.miui` 01:04:25 | ✅ 远超 5 分钟判据 |
| crash buffer | SC 0 / LBE 0 / 全局 FATAL 0 | ✅ |
| 开机日志 | `/cache/oldgameturbo.log` 共 **6 次开机记录**（比 PLAN-C 记录多 3 次真实开机，均正常）；`/cache → /data/cache` 符号链接存在 | ✅ |
| 关键应用完整性 | camera / settings / home / phone / securitycenter / gallery / lbe 全 OK | ✅ |
| 原版 oat 残留 | SC odex 279,384 B + vdex 31,737,840 B；AM odex 50,008 B + vdex 118,668 B（均 2009 时间戳，属 13.6.5 / 4.0.0）；dalvik-cache 有 SC 重编译产物（classes.art/dex/vdex），**无 AM 条目** | 见 R8 |
| gamebooster.db | 24,576 B，mtime 12-07 21:25（含手工插入的 sgame 行） | 设备态，不在模块内 |
| 原版备份 | `/sdcard/AuthManager-A17-4.0.0-backup.apk`（9,407,906 B）✅；PC `GameTurbo-Panel\oldgameturbo\_backup_stock\MIUISecurityCenter.apk`（66,997,874 B，md5 `a02130ce2e890a7e6e1aa818fd229414`）✅；Temp 副本已消失 | 存在但分散 |
| Hook 环境 | Vector 2.2 (3080) 运行中，**12 个模块 enabled**（hyperceiler、corepatch、miuiperfsaver、hyperisland、hidemyapplist 等）；`com.xiaomi.fpsgraph` 已卸载 | 见 R7 |
| 他人模块 | `zn_magisk_compat` 带 disable+remove（待重启清理）——**非本任务产物，不动** | 仅记录 |

**总结论：v2.0 的核心机制（mtime→缓存永久失效）在设备上成立且已稳定运行近 24 小时；
但方案里有一部分"成功状态"是 12-07 手工操作留下的设备态，没有被脚本固化——这是最大的优化空间。**

---

## B. 阶段 0 影响面清单（WORKFLOW.md 10 项）

| # | 检查项 | 回答 | 证据级别 |
|---|---|---|---|
| 1 | 目标 APK 有 sharedUserId 吗？ | SC 12.3.5 有 `android.uid.system`，必须平台签名（`c9009d01…`）；AM 1.9.2 **无** sharedUserId（方案 B 探针证实）。v2.0 原包挂载 → reconcile 天然通过 | 【实证】PLAN-B §10 + 本次 md5 一致 + 6 次开机 |
| 2 | 还有什么依赖它？ | ① SC↔AM：`content://com.lbe.security.miui.permmgr` method 4，`PermissionInfo` 6 字段 vs 8 字段，降级 AM 才对齐；② securityadd / securitycore **未降级**（新旧接口混用）；③ 自启动管理 / 应用锁 / 隐私保护依赖 AM，未回归；④ Settings 安全页、侧边栏 `FloatAssistantView`、游戏经 gamebooster.db 依赖 SC；⑤ Vector 12 个 hook 模块可能作用于 uid 1000 进程 | ①【实证】②③⑤【未验证】④【实证】 |
| 3 | 改动会破坏签名吗？ | 只改 mtime（元数据），APK 内容零改动 → 不破坏。本次 md5 与文档原版完全一致 | 【实证】 |
| 4 | 重签后系统会接受吗？ | 不适用（v2.0 不重签）。教训存档：CorePatch 放行安装流，但放行不了开机 reconcile 的共享 UID 签名检查 | 【实证】PLAN-B §10.2 |
| 5 | 系统有哪些缓存/元数据依赖？ | ① `package_cache`：`pkg.st_mtime < cache.st_mtime` 判据，2037 恒失效；② `packages.xml`：重扫后与挂载包同源；③ dex2oat：原版 oat 校验和被拒，SC 已重编译进 dalvik-cache，AM 无持久编译（JIT）；④ `/data/app` 更新层：当前无，但无防再发措施；⑤ gamebooster.db：手工 sgame 行，作用未单独验证 | ①②③④【实证】⑤【部分实证】 |
| 6 | 相关的所有进程是哪些？ | SC：主 / `:ui` / `.remote` / `.power` / `.cache`（后两个按需启动）；AM：`com.lbe.security.miui`。当前存活 3 个，`.remote` PID 15044 稳定 23h42m | 【实证】 |
| 7 | 怎么判断"成功"？ | versionName=12.3.5 + `.remote` PID 不变且 ETIME 增长 + crash=0 + 8 项功能全过。本次实测全部满足 | 【实证】 |
| 8 | 怎么判断"失败"？ | ① PID 每秒变化=循环崩溃；② `BadParcelableException 0x4F4B4F01`=AM 字段错位；③ `Failed to parse XML configuration`=缓存漂移；④ `Reconcile failed: Signature mismatch`=包被拒扫消失；⑤ 面板无曲线/历史丢失；⑥ `pm path` 变 `/data/app`=更新层覆盖。逐条命令判据见 C 节 | 【实证】各对应一次真实事故 |
| 9 | 回滚路径是什么？ | disable + 清缓存 + reboot → 回 13.6.5 / 4.0.0。方案 B 已实滚验证；systemless 未动分区，原版永远在 `/product`、`/system_ext`。**但 v2.0 自己没做过"回滚→再装"演练**（WORKFLOW 阶段 4 要求）；备份分散在 /sdcard 与 PC 两处 | 路径【实证】v2.0 演练【未验证】 |
| 10 | 会影响哪些用户可见功能？ | 已测×3 轮：面板曲线+历史、模式切换、功能网格、设置-安全、权限管理、其他权限、游戏面板、息屏唤醒。**未测**：垃圾清理 / 电池 / 流量管理 / 骚扰拦截等 SC 子功能；自启动 / 应用锁 / 隐私保护 / 权限授予-撤销流程 / 新装应用权限弹窗（AM 依赖）；手机分身场景 | 已测【实证】未测【未验证】 |

---

## C. 未验证风险点（按"会怎么坏"排序）

### R1（高）AuthManager 的 mtime 修复没有固化进脚本 —— 本次评审发现的唯一真实缺口

- **事实链**：PLAN-C §9.1 记录"两个 APK 的 mtime 均设为 2037"，但那是 12-07 **手工** touch 的；
  v2.0 `post-fs-data.sh` 只 touch SC、只清 `MIUISecurityCenter*` 缓存。
  仓库里 AM.apk 的 Windows mtime = 2026-12-06（本次实测），zip 重装后 AM 的 mtime 必然回落到 2026。
  当前设备 AM=2037 全靠那次手工操作残留在 `/data/adb/modules` 里。【实证】
- **会怎么坏**：AM 缓存条目一旦内容是 4.0.0 的解析结果（三种途径：a. 禁用模块期间开机；
  b. OTA 后开机；c. 新设备装机时跳过 README 的"清脏"步骤），再重装/启用模块后，
  AM apk mtime(2026) < 缓存 mtime → 缓存判有效 → **4.0.0 manifest + 1.9.2 资源表** →
  与 v1.x 的 SC 崩溃同构：权限提供方进程崩溃或 `BadParcelableException` 复发。
  SC 有"touch+清缓存"双保险，AM 两层都没有。【推测，机制与 v1.x 事故完全同构】
- **判据**：重装后 `stat -c %Y` 模块内 AM.apk ≠ 2114352000；logcat 出现 lbe 进程崩溃或 0x4F4B4F01。
- **验证方法（需批准后才动设备）**：禁用→开机→确认 4.0.0→重装 v2.0 zip→开机→看 AM mtime 与 lbe 稳定性。

### R2（中高）v2.0 没走完 WORKFLOW 阶段 3/4 的"状态残留"与"自回滚"专项

- 3 次开机验证是**稳态**测试；"装→卸→再装"（阶段 3）和"自己回滚一次再装上"（阶段 4）没有记录。
  而重装恰好是 R1 的触发器。发布 tag 已打，流程上欠这两步。【实证：文档无记录】
- 判据：回滚后 versionName 必须回 13.6.5 / 4.0.0、crash=0；再装后 8 项全过。

### R3（中）`/data/app` 更新层覆盖无任何防护

- 应用商店（GetApps）或系统推送可能把 securitycenter / AuthManager 当普通应用静默更新到 `/data/app`，
  优先级高于 `/product` 挂载 → 面板悄悄变回新版圆环 UI，或新旧混用崩溃。
  当前 codePath 干净【实证】，但没有任何机制阻止或发现它再发生。【推测】
- 判据：`pm path com.miui.securitycenter` 出现 `/data/app` 即中招。
- 缓解：README 明示关闭这两个包的自动更新；可选 service.sh 巡检 codePath（见 P2）。

### R4（中）OTA 后的兼容漂移没有验证清单

- README 已知限制 3 只说"重新确认模块是否仍生效"。实际链条更长：OTA 后框架前进、
  权限 DB schema 可能被新框架迁移成 1.9.2 读不懂的格式；原版 AM/SC 缓存内容刷新 + R1 的 mtime 回落叠加。
  12.3.5（A15 时代）/1.9.2（A16 时代）跑在 A17 上已验证，跨到 A18 未验证。【推测】
- 缓解：docs 增加"OTA 后必测清单"（8 项 + stat + cache + codePath），OTA 前先 disable 模块。

### R5（中）AuthManager 依赖面未回归（README 已自认，这里给出具体判据）

- 未测：自启动管理、应用锁、隐私保护、**权限授予/撤销实际操作**、新装应用触发权限弹窗。
  8 项清单只"打开页面"，没有走完整数据流。1.9.2 读 4.0.0 时代写入的权限记录，schema 漂移是按需崩溃点。
- 判据：装一个测试 APK→触发弹窗→授予/撤销→`logcat -d -b crash | grep -c com.lbe` 增量为 0；
  自启动开关拨动后重启仍保持。

### R6（低中）SC 子功能未回归

- 垃圾清理、电池、流量管理、骚扰拦截等由 12.3.5 代码读 13.6.5 时代的数据，按需崩溃风险。
  判据：逐页打开 + 每页操作后 crash 增量为 0。

### R7（中）Vector 12 个 enabled 模块与降级包的交互未验证

- 本次实测：`hyperceiler`、`corepatch`、`miuiperfsaver`、`hyperisland`、`hidemyapplist` 等 12 个模块 enabled。
  HyperCeiler 大量 hook 系统框架/安全中心，其 hook 点按 13.x 类名/资源 ID 编写，对 12.3.5 可能空转也可能误伤；
  `fpsgraph` 已卸载（该风险解除）。**CorePatch 仍 enabled**——方案 B 遗产，v2.0 完全不需要它，
  它却在全局放宽签名校验（安全面扩大）。【实证：enabled 状态；交互后果推测】
- 判据：`cli scope ls`（或逐模块查作用域）确认哪些模块作用域含 `com.miui.securitycenter` / `android`；
  关闭可疑模块后对比 crash 增量。是否禁用 CorePatch 由用户决定。

### R8（低）原版 oat 残留与编译状态

- 挂载只换 APK 文件，旁边 13.6.5/4.0.0 的 odex/vdex（共 ~32 MB）仍在。ART 按校验和拒绝它们：
  SC 已重编译进 dalvik-cache【实证】；**AM 无 dalvik-cache 条目**→ 纯 JIT 运行【实证】，性能开销未量化【推测】。
  正确性无虞（校验和机制兜底），属性能/存储观察项。

### R9（低）脚本健壮性与可移植性

- `touch` 失败只回显不报错（无断言）；挂载发生在脚本之后，**透传是否成立在开机后无人复核**——
  Magisk 未来版本若改变挂载实现（如换 overlayfs），mtime 方案会静默失效，SC 靠每 boot 清缓存兜底，AM 直接裸奔（R1）。
- `/cache` 在本机是 `/data/cache` 符号链接【实证】，其他机型可能没有 → 日志静默丢失，可观测性失效。
- 冲突检测只查 `authmanager_*` 模块，不查其他 securitycenter 降级类模块。

### R10（信息）方案固有的安全回退

- 降级的是**安全类应用**：12.3.5（260211 构建）相对 13.6.5（261003）回退了约 8 个月的安全修复；
  AM 1.9.2 同理。这是整包降级路线的固有代价，方案内无解，只能知情接受。
  另 FUTURE_TS=2114352000 < 2^31-1，2038 年前无溢出问题（设计得当）。

### R11（低）gamebooster.db 是设备态依赖，且其备份在易失目录

- sgame 行是手工插入，模块不复制该状态；PLAN-C 如实记录"DB 插入的作用未单独验证，决定性修复是边缘滑动"。
  空库备份 `gb2.db` 在会话工作目录 `planb-work\`（可能被清理）。新设备复现时面板行为待观察。

### R12（低）文档/仓库卫生

- `PLAN-C.md` 有**两个 §9**，且口径不一（一个说"无需开机清缓存保险"，实际脚本每次都清；模块结构图还写 v1.2）。
- README 安装命令仍写 `OldGameTurbo-v1.1.zip`（应为 v2.0 包名）。
- 仓库根 `_rid.txt`（内容 470923763）用途不明。
- **仓库无打包脚本**：zip 如何生成（含 META-INF、时间戳、权限）无记录，不可复现；
  DEVELOPMENT §16.5 已有 Windows 重打包丢执行权限的前科。
- 原版备份分散（/sdcard 一处、PC `oldgameturbo\_backup_stock\` 一处），无 md5 清单。

---

## D. 优化建议（按优先级；全部仓库侧，本次不动设备）

### P1（核心，~10 行）把 AuthManager 纳入脚本对称保护 —— 直接消除 R1

`post-fs-data.sh` 改为对两个 APK 同等处理，并加断言：

```sh
# 1) 两个 APK 都推到未来
for APK in "$MODDIR/system/product/priv-app/MIUISecurityCenter/MIUISecurityCenter.apk" \
           "$MODDIR/system/system_ext/priv-app/AuthManager/AuthManager.apk"; do
  [ -f "$APK" ] || { echo "WARN missing $APK"; continue; }
  touch -d "@$FUTURE_TS" "$APK" 2>/dev/null || busybox touch -d "@$FUTURE_TS" "$APK" 2>/dev/null
  GOT=$(stat -c %Y "$APK" 2>/dev/null)
  if [ "$GOT" = "$FUTURE_TS" ]; then echo "mtime OK: $APK"; else echo "ERROR: mtime=$GOT want=$FUTURE_TS: $APK"; fi
done

# 2) 两个包的缓存条目都清
for f in "$CACHE_DIR"/*/MIUISecurityCenter* "$CACHE_DIR"/*/AuthManager*; do
  [ -e "$f" ] || continue
  rm -f "$f" && n=$((n + 1))
done
```

改完按 WORKFLOW 走：静态检查 → 上机 8 项 → 3 次重启 → **补做重装演练（R2）** → 自回滚一次。

### P2（可选增强）新增 `service.sh` 开机后自检 —— 覆盖 R3/R9 的"静默失效"

late_start 阶段挂载已生效，复核 mtime 透传、版本、codePath；异常则清目标缓存供下次开机自愈，并写日志：

```sh
#!/system/bin/sh
until [ "$(getprop sys.boot_completed)" = "1" ]; do sleep 2; done
M=$(stat -c %Y /product/priv-app/MIUISecurityCenter/MIUISecurityCenter.apk 2>/dev/null)
A=$(stat -c %Y /system_ext/priv-app/AuthManager/AuthManager.apk 2>/dev/null)
{ echo "=== post-boot check $(date) ==="
  echo "mounted mtime sc=$M am=$A (expect 2114352000)"
  [ "$M" = 2114352000 ] && [ "$A" = 2114352000 ] || {
    echo "ERROR: mtime not propagated, clearing target caches for next boot"
    rm -f /data/system/package_cache/*/MIUISecurityCenter* /data/system/package_cache/*/AuthManager* 2>/dev/null; }
  dumpsys package com.miui.securitycenter | grep -m1 versionName
  dumpsys package com.lbe.security.miui | grep -m1 versionName
  pm path com.miui.securitycenter | grep -q /data/app && echo "WARN: update layer present"
} >> /cache/oldgameturbo.log 2>&1
```

日志路径建议加回退：`/cache` 不存在时写 `$MODDIR/boot.log`（R9 可移植性）。

### P3（文档）修正与补清单

- 合并 PLAN-C 两个 §9，统一口径（脚本=touch+清缓存双保险，AM 目前仅靠手工态——P1 落地后改写）。
- README：zip 名改 v2.0；新增"关闭 GetApps 对这两个包的自动更新"提示；
  新增 **OTA 后必测清单** 与 **重装后必测清单**（8 项 + stat + cache + codePath）。
- 把 gamebooster.db 的设备态依赖与 gb2.db 备份位置写进 README 已知限制。

### P4（工程化）打包脚本 + 备份归拢

- 仓库加一个 `build-zip.ps1`：从仓库结构生成模块 zip（含 META-INF/com/google/android/update-binary、updater-script），
  输出 md5；杜绝手工 7z 重打包丢权限/丢结构的前科。
- 建 `_backup_stock/`（gitignore）集中存放：SC 13.6.5（md5 `a02130ce…`）、AM 4.0.0（9,407,906 B）、
  gamebooster 空库 gb2.db，附 md5 清单文件。备份文件本身不入库。

### P5（回归测试计划，需批准后另行执行）

1. 重装演练：disable→开机验证 13.6.5/4.0.0→重装 zip→开机→AM mtime 必须=2037（P1 生效）→8 项×3 重启。
2. AM 依赖面：自启动/应用锁/隐私保护/权限授予-撤销/新装应用弹窗（R5 判据）。
3. SC 子功能逐页（R6）。
4. Vector 作用域排查：确认 hyperceiler 等是否作用于 securitycenter/android；CorePatch 是否禁用由用户定（R7）。

### P6（环境清理建议，仅列出，不代删）

- `org.lsposed.corepatch`（Vector 内 enabled）：v2.0 不需要，建议用户确认后禁用。
- `zn_magisk_compat`：他人模块，带 remove 标记，不动。
- 仓库根 `_rid.txt`：用途待用户确认后再处理。

---

## E. 本次评审残留自检

- 未修改设备任何状态（全部命令为 getprop / dumpsys / stat / ls / ps / logcat -d / md5sum / pm path / date / cli ls）。
- 未修改仓库任何现有文件；本文件为新增。
- 未产生临时文件/截图；adb 无线连接保持原状。