# P1 判定实验计划：gamebooster.db 的 sgame 行是否侧边栏必需品（R11）

> 状态：**计划，待用户确认后才执行**。依据 `WORKFLOW.md` 阶段 0–5、`ROADMAP.md` P1、`PLAN-C.md` §9.5。
> 日期：2026-12-11。基线：模块 v2.3，SC 12.3.5 + AM 1.9.2 稳定 44h+、崩溃 0。
> 约束：不改 APK、不改模块结构；不顺手修任何东西；发现问题立刻报告。

## 0. 工具事实（已只读核实）

- 设备**无 sqlite3**（`/system/bin/sqlite3` 不存在）→ 读/改 DB 在 **PC 侧 python sqlite3**（3.13 / sqlite 3.53.1）做，再回推。
- DB 现状：`/data/data/com.miui.securitycenter/databases/gamebooster.db`
  `-rw-rw---- system system 32768`，SELinux `u:object_r:system_app_data_file:s0`，mtime 2026-12-10 21:34。
- 侧边栏窗口真名 **`FloatAssistantView`**（**不要按 dock/toolbox grep，会漏**——PLAN-C §9.5 实测踩坑）。横屏 2400×1080 把手右边缘顶部；手势 `input swipe 2393 154 1600 154 300`；游戏登录界面即可呼出。
- **分辨率/旋转门禁**：当前物理 1080×2400@440、ROTATION_0（竖屏）。上述坐标**仅横屏 2400×1080 有效**。步骤 3/5 滑动前必须先断言 `mRotation=ROTATION_90/270` 且横屏 size=2400×1080；若游戏用别的分辨率/旋转，**重新计算坐标或报告，不得盲发**。
- **空库参考 gb2.db 确认已丢失**：GameTurbo-Panel 全递归 + Desktop/Temp 三层均无；`_backup_stock/` 仅有活库副本 `gamebooster.db.device-state`（含 sgame 行），**无空库**。故对比基准改用步骤 2 的 before-dump；"空库"语义以"删掉 sgame 行后的库"近似（其余行保留）。
- 已知：王者荣耀启动瞬间可能重置 USB 致 adb 掉线（PLAN-C §9.6）；掉线用 `adb kill-server; adb start-server` 重连，无线端口需用户报。

## 1. 阶段 0：影响面清单（10 项）

| # | 检查项 | 本实验的答案 / 怎么查 |
|---|---|---|
| 1 | 目标 APK 有 sharedUserId 吗 | **不涉及**：不改任何 APK、不重签。DB 属 system(uid1000) 数据，root 操作不触发签名/reconcile |
| 2 | 还有什么依赖它 | 读 `gamebooster_table` 的是 SC 的 GameBoosterService / FloatAssistantView / DockWindowManagerService / VideoToolBoxService；`GameBoosterProvider`(authority gamebooster_settings) 运行时未注册（content query 死路）。删 sgame 行只影响 sgame 的侧边栏/游戏模式识别 |
| 3 | 改动会破坏签名吗 | 不会：只改 DB 数据行，不动 APK/资源/dex |
| 4 | 重签后系统接受吗 | N/A（不重签） |
| 5 | 缓存/元数据依赖 | DB 非 PMS 缓存；不动 mtime/package_cache。SC 可能内存缓存游戏列表 → **需重启**才生效（实验含重启） |
| 6 | 相关全部进程 | SC 主 / `.remote` / `:ui`、GameBoosterService、DockWindowManagerService、VideoToolBoxService、sgame 游戏进程；lbe 作对照监控。判据看 PID+ETIME |
| 7 | 怎么判断成功 | 删行+重启后 swipe 能呼出 `FloatAssistantView`（dumpsys window 命中）→ **DB 非必需**；呼不出 → **必需**。辅以 PID 不变+ETIME 增长、SC/LBE crash 0 |
| 8 | 怎么判断失败 | 滑不出（窗口不存在）；SC/.remote PID 漂移=循环崩溃；crash buffer 增量>0；游戏起不来；SC 读 DB 抛异常（logcat SQLite/IllegalState）。逐条设判据 |
| 9 | 回滚路径 | /sdcard 带 ts 备份 + PC 备份双份；恢复 `cp` + `chown 1000:1000` + `chmod 660` + `chcon u:object_r:system_app_data_file:s0`；再重启验证面板可呼出（步骤 6） |
| 10 | 影响哪些用户可见功能 | sgame 侧边栏把手/面板/游戏模式（正是判据）；其他游戏侧边栏（只删 sgame 行、其他行不动，作对照）；自启动/权限/设置等无关。测试覆盖 sgame 登录界面滑侧边栏+面板内容 |

## 2. 执行步骤（确认后）

1. **备份**：`su -c 'cp …/gamebooster.db /sdcard/gamebooster.db.bak-<ts>'`；记录 `ls -Z`/`ls -l`；再 pull 一份到 PC `v2.1-verify/gb-backup-<ts>.db`。检查有无 `-wal/-shm/-journal` 一并备份。
2. **导出**：pull 当前 DB 到 PC，python sqlite3 `.dump`/SELECT 全表落 `v2.1-verify/gb-dump-before.sql`，确认 sgame 行存在（uid 10314）。
3. **基线**（删行前）：横屏进 sgame 登录界面；**先断言旋转=横屏且 size=2400×1080**，再 swipe 呼出侧边栏，确认 `FloatAssistantView` 存在＋截图面板（证明当前可呼出）。
4. **删行**：PC python 删除 sgame 行 → push 到 `/data/local/tmp/gb-nosgame.db` → `su -c 'cp …覆盖原 DB; chown 1000:1000; chmod 660; chcon u:object_r:system_app_data_file:s0'` → 核对 `ls -Z`/`ls -l`/行数。
5. **重启（用户手动）→ 判定**：横屏 sgame 登录界面；**先断言横屏 2400×1080** 再 swipe；判据见 §1-7/8。记录窗口/截图/crash/PID。
6. **恢复（无论结果）**：cp 备份回原路径 + chown/chmod/chcon → **重启（用户手动）** → 复验面板可呼出＋crash 0＋PID 稳定。
7. **收尾完整性**：camera/settings/home/phone/securitycenter/gallery/lbe `pm path` 全在；包数=基线；全局 FATAL 仅既有 com.qti.phone；清理 /data/local/tmp 与截图（用完即删）。

## 3. 报备四要素

- **做什么**：备份 DB → 导出 → 基线呼出 → 删 sgame 行 → 重启判定 → 恢复 DB → 重启复验 → 完整性检查。
- **耗时/轮次**：约 15–20 分钟、8–10 工具轮、**2 次用户手动重启**。
- **风险与回滚**：删行期间 sgame 侧边栏可能失效（这正是判据，非事故）；SC 读 DB 异常概率低。回滚=双备份 cp+属主/权限/上下文+重启。爆炸半径仅 sgame 一行；不动 APK/模块/其他行/缓存。
- **收益**：关闭 R11 黑洞——决定 DB 是否纳入模块（必需）或澄清 README 限制 7（非必需），消除新设备复现路径的未知。

## 4. 结果产出（执行后填）

- 结论：必需 / 非必需。
- 必需 → 纳入模块方案（首次开机 `[ -f ] || cp` + SELinux 上下文处理）。
- 非必需 → README 已知限制 7 澄清措辞。
- 证据文件路径清单。