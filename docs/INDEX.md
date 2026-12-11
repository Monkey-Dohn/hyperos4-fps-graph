# docs/ 索引

> 目的：让人**30 秒内知道该读哪份**，并避免把历史存档当成当前方案。
> 更新：2026-12-11（v2.3 + P1 闭合 + 文档归档后）。

**当前版本：v2.3**（`module.prop`）。核心机制自 v2.0 起未变，v2.1–v2.3 只加保护层。

---

## 我要做什么？

| 你的目的 | 读这份 |
|---|---|
| **第一次装这个模块** | [`../README.md`](../README.md)「安装」→「已知限制」 |
| **出问题了，想自己修** | [`TROUBLESHOOTING.md`](TROUBLESHOOTING.md)（按症状查） |
| **改动设备/模块前** | [`WORKFLOW.md`](WORKFLOW.md) —— **强制流程，10 项影响面清单** |
| **决定下一步做什么** | [`ROADMAP.md`](ROADMAP.md) |
| **理解为什么用 mtime 这招** | [`PLAN-C.md`](PLAN-C.md) |
| **查某个回归测试做没做过** | [`VERIFICATION-LOG.md`](VERIFICATION-LOG.md) §1–§13 |
| **移植到别的机型/版本** | [`PORTING.md`](PORTING.md) |
| **看风险编号 R1–R12 的定义** | [`IMPACT-v2.0-REVIEW.md`](IMPACT-v2.0-REVIEW.md) |

---

## 当前文档（9 份）

| 文件 | 内容 | 何时读 |
|---|---|---|
| `WORKFLOW.md` | **强制流程**：阶段 0–5（影响面清单 10 项 / PID+ETIME 判据 / 3 次重启 / 自回滚 / 完整性检查） | **每次动设备前**，无条件 |
| `TROUBLESHOOTING.md` | **故障自查**：症状 → 判据 → 处置 | 面板/设置出问题时 |
| `ROADMAP.md` | 改进计划与**已闭合项**（P1–P3 / H1–H3 / 明确不做清单 / 收尾标准） | 决定下一步 |
| `PLAN-C.md` | **成功方案机制**：`pkg.st_mtime < cache.st_mtime` 为何导致崩溃，2037 如何解决 | 理解原理 / 排查缓存类问题 |
| `VERIFICATION-LOG.md` | **验证总记录**：v2.1 三轮回滚重装、v2.2/v2.3 装机、SC 子页、新装权限、自启动持久化 | 查"这个测过吗" |
| `P1-DB-EXPERIMENT.md` | R11 判定实验的**计划**（步骤、判据、报备） | 想复现 DB 实验 |
| `P1-DB-RESULT.md` | R11 **结论**：游戏登记行 = 侧边栏必需品；UI 添加会写行（实测） | 理解为什么装完要「添加游戏」一次 |
| `PORTING.md` | **移植指南**：别的机型/版本要改什么、必查约束 | 想用到别的机器 |
| `IMPACT-v2.0-REVIEW.md` | v2.0 评审基线 + **R1–R12 风险编号定义** | 论文档里提到的 "R1/R3/R9" |

---

## 历史存档（`archive/`，4 份，只作证据/教训）

**不代表当前方案，不要照着做。**

| 文件 | 内容 | 注意 |
|---|---|---|
| `archive/PLAN-B.md` | 失败方案：改资源 + 重签名 | 栽在 `sharedUserId` reconcile 拒绝。**不要重试这条路** |
| `archive/DEVELOPMENT.md` | v1.02–v1.06 LSPosed Hook 路线全量复盘（1022 行） | 路线**已废止**；§16.5/16.9 的教训仍被引用 |
| `archive/OM-SETTINGS-TRACE.md` | `om_settings` 崩溃取证 + 12-01 真机判别实验 | 历史证据 |
| `archive/CLEAN-TEST-PROTOCOL.md` | 早期清脏/测试协议 | 现行清脏以 README「1. 清脏」为准 |

---

## 阅读顺序建议

1. **新接手**：`README` → `PLAN-C` → `WORKFLOW`
2. **要动设备**：`WORKFLOW` 阶段 0 → `ROADMAP` 选项 → `VERIFICATION-LOG` 查判据
3. **排查故障**：`TROUBLESHOOTING`
4. **想知道当初为什么失败**：`archive/PLAN-B`、`archive/DEVELOPMENT`

---

## 版本速查

| 版本 | 关键改动 |
|---|---|
| v2.0 | mtime=2037 让 PMS 解析缓存永久失效，修复 `.remote` 循环崩溃 |
| v2.1 | AuthManager 纳入对称保护 + `stat` 断言 |
| v2.2 | `service.sh` 开机自检（mtime 透传 / codePath） |
| **v2.3** | `service.sh` 加期望版本 WARN（OTA / 更新层早发现，仅日志） |
