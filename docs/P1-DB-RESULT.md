# P1 判定实验结果：gamebooster.db 的 sgame 游戏行 = 侧边栏必需品（R11 闭合）

> 执行日期：2026-12-11。基线 v2.3。依据 `P1-DB-EXPERIMENT.md` 计划、`WORKFLOW.md` 阶段 0–5。
> 结论：**必需**。删行+重启后侧边栏呼不出；恢复后（待复验）应可呼出。

## 1. 关键事实修正（相对 PLAN-C §9.5）

- `gamebooster_table` **并非空库**：实验前 101 行 = 14 条已安装游戏行（`package_name`=包名、`app_name`=中文名）+ 87 条渠道占位行（`package_name`='none'、`pop_game`=渠道包名）。
- sgame 有**两条**相关行：游戏行 `_id=4`（package_name=com.tencent.tmgp.sgame / app_name=王者荣耀）；渠道行 `_id=151`（pop_game=sgame）。实验只删**游戏行 _id=4**，渠道行保留。
- schema 列：`_id, package_name, app_name, package_uid, pop_game, flag_white, is_del, sort_index, settings_gs…settings_touch_mode, game_ratio, game_gravity, add_db_version`。
- 设备**无 sqlite3** → 读/改在 PC python sqlite3（3.13/3.53.1）做再回推。
- 空库参考 `gb2.db` **确认已丢失**；对比基准用实验前 before-dump。

## 2. 实验过程与判据

| 步 | 操作 | 结果 |
|---|---|---|
| 1 备份 | /sdcard/gamebooster.db.bak-20261211-202006 + PC gb-backup-….db；无 -wal/-shm/-journal | ✅ |
| 2 导出 | gb-dump-before.sql：101 行，sgame 游戏行 _id4 在 | ✅ |
| 3 基线 | 横屏 ROTATION_90 + swipe → FloatAssistantView=14（呼出） | ✅ |
| 4 删行 | PC 删 _id4 → 回推 + chown 1000:1000 + chmod 660 + chcon system_app_data_file；设备 100 行 | ✅ |
| 5 重启#1+判定 | 横屏 ROTATION_90 + swipe → **FloatAssistantView=0（呼不出）**；截图确认游戏登录界面无把手；DB 仍 100 行（**游戏行未被 SC 自动补回**，渠道行被重写成 _id238）；crash 0、PID 稳定 | **必需** |
| 6 恢复 | cp 备份回 + chown/chmod/chcon；设备 101 行 | ✅（待重启#2 复验呼出） |

**判据命中**：删行后呼不出 + 行未自愈 → DB 游戏行是侧边栏（FloatAssistantView）对该游戏出现的必要条件。
**排除干扰**：游戏确在前台登录界面（截图）、横屏坐标门禁通过、SC/.remote/lbe 无崩溃且 PID 稳定 → 呼不出不是进程崩溃或手势/分辨率问题。

## 3. 若必需 → 纳入模块方案（建议，未实施）

模块自带**种子行**而非整库（整库会覆盖用户其他游戏/设置）：

- 模块内放 `seed/gamebooster_sgame.sql`（仅 INSERT 游戏行，`INSERT OR IGNORE` 以 package_name 唯一约束判重；若无唯一约束则先 SELECT 判存在）。
- `service.sh`（late_start，SC 已起）首次开机逻辑：
  `[ -f "$DB" ] || { cp 空库模板 "$DB"; chown 1000:1000; chmod 660; chcon u:object_r:system_app_data_file:s0; }`
  然后**仅当 sgame 已安装且游戏行缺失**时插入种子行（用设备无 sqlite3 → 需随模块带一个静态 sqlite3 二进制或改用 SC 自身 UI 指引）。
- **SELinux/属主**：任何写 DB 后必须 `chown 1000:1000`+`chmod 660`+`chcon u:object_r:system_app_data_file:s0`，否则 SC 读不到或拒绝。
- **更稳妥的替代（推荐，已验证可行）**：不随模块带 sqlite3/DB，改为 README 明确"装完模块后在 手机管家→游戏加速→添加游戏 里把目标游戏开关打开一次"。
  - **UI 写行已验证**（2026-12-11 追加实验）：用未登记的已安装游戏 `com.playdigious.dst`（DontStarveTogether）在 `SelectGameLandActivity` 开关 ON → DB 立即新增游戏行 `_id277`（101→102）；"14个已添加"列表与 DB 14 条游戏行一一对应。
  - 注意：**启动游戏或重启不会自动补行**（主实验已证）；必须 UI 添加或模块种子行。
  - 追加实验的恢复：UI 开关 OFF 的两次坐标 tap 未落（焦点/坐标问题），改用 cp 原始备份恢复 101 行（force-stop SC 防内存回写），复验 sgame 行在、dst 行除、crash 0。

## 4. 证据文件

- v2.1-verify/gb-backup-20261211-202006.db（原始备份）
- v2.1-verify/gb-dump-before.sql / gb-dump-after-install.sql / gb-dump-post-reboot.sql / gb-dump-restored.sql
- v2.1-verify/gb-nosgame.db / gb-after-install.db / gb-post-reboot.db / gb-restored.db
- v2.1-verify/gb-context-before.txt / gb-ts.txt
- 截图 gb_base.png / gb_judge.png / gb_final.png 已按"用完即删"偏好清理；判据以窗口计数（14→0→14）+ dump 行数（101→100→101）为准。

## 5. 复验与收尾（已完成）

- 重启#2 复验：恢复后 swipe → `FloatAssistantView`=14（呼出，旧面板+曲线+均衡/性能）；sgame 游戏行 _id4 在（101 行）；SC/LBE crash 0；PID 稳定（.remote 7385 / :ui 8053 / lbe 9023）。✅
- 收尾完整性：camera/settings/home/phone/securitycenter/gallery/lbe 7/7 OK；包数 508（=基线）；全局 FATAL=3 均为既有 com.qti.phone（非回归）。✅
- 临时文件已清：/data/local/tmp 的 gb-*.db、/sdcard 截图均已 rm；PC 证据保留于 v2.1-verify/。
- 文档同步：README 已知限制 7 改写为"必需登记行 + 用户动作"；ROADMAP P1 标已闭合、§5 首项勾选。

## 6. 追加实验与收尾（已完成）

- **UI 添加写行验证**：`SelectGameLandActivity`（添加游戏页）"14个已添加"==DB 14 游戏行；对未登记的 `com.playdigious.dst` 开关 ON → 新增 `_id277` 游戏行（101→102）。**结论：UI 添加一次即写登记行**，README 指引可据此简化。
  - 入口事实：主界面"+"跳 `com.miui.securityadd/…GameBoosterRichWebActivity`（Web 页，未降级包）；原生添加列表为 `com.miui.securitycenter/com.miui.gamebooster.ui.SelectGameLandActivity`。
  - 恢复：UI OFF tap 两次未落 → cp 原始备份恢复 101 行（force-stop SC 防回写），sgame 行在、dst 除、crash 0。
- 证据追加：v2.1-verify/gb-ui-on.db / gb-dump-ui-on.sql（102 行含 dst _id277）、gb-ui-off.db / gb-ui-off2.db / gb-restored2.db 及对应 dump（恢复 101 行）。
- UI 截图 gb_ui1–6.png 已按"用完即删"清理。
- 文档同步：README 限制 7 改为"UI 添加一次（已验证写行）+ 种子行兜底"；ROADMAP P1 闭合注记更新。

## 7. 剩余可选（未做）

- 若要把种子行纳入模块（§3 方案），需另立任务报备（涉及 service.sh 改动 + 随模块带 sqlite3 或空库模板）。当前推荐走 README 的 UI 添加指引（零风险、已验证）。