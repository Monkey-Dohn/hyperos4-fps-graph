# docs/ 索引：当前 vs 历史

> 目的：避免把**历史存档**当成当前方案读（DEVELOPMENT.md 的 LSPosed 路线已废止）。
> 更新日期：2026-12-11（v2.3 + P1 闭合后）。

## 当前（执行 / 维护必读）

| 文件 | 何时读 |
|---|---|
| `WORKFLOW.md` | **每次动设备前**。强制流程阶段 0–5：10 项影响面清单、PID+ETIME 判据、3 次重启、自回滚、完整性检查 |
| `ROADMAP.md` | 决定"下一步做什么"。待办 P1(已闭合)/P2/H1/H2/H3 与"不建议做"清单 |
| `PLAN-C.md` | 理解**成功方案**的机制：mtime=2037 使 PMS 解析缓存恒失效；§9 验证、§9.5 侧边栏/DB 来龙去脉 |
| `V2.1-VERIFICATION.md` | 查某项回归**是否做过、怎么做**：§1–13（装机 3 轮、自回滚/重装演练、SC 子页、新装权限、v2.2/v2.3、自启动） |
| `P1-DB-EXPERIMENT.md` | 复现 R11 判定实验的**计划**（影响面清单、步骤、判据、报备） |
| `P1-DB-RESULT.md` | R11 **结论**：gamebooster.db 游戏登记行=侧边栏必需品；UI 添加写行已验证；纳入模块方案 |
| `PORTING.md` | **移植指南**：其他机型/版本需要改什么、必查约束、验证清单（真机未验证） |
| `IMPACT-v2.0-REVIEW.md` | v2.0 评审基线与风险编号 R1–R11 的定义 |
| `../README.md` | 用户入口：安装/清脏/验证/OTA 必测/回滚/已知限制 |

## 历史存档（只作证据 / 教训，不代表当前方案）

| 文件 | 内容 | 注意 |
|---|---|---|
| `DEVELOPMENT.md` | v1.02–v1.06 LSPosed Hook 路线 + 工具路径 + §16 结论 | 已加历史存档横幅；**路线已废止**；§7.1 工具路径、§16.5/16.9 仍被交叉引用 |
| `PLAN-B.md` | 失败方案：改资源+重签名 | 栽在 `sharedUserId` reconcile 拒绝；**不要重试这条路** |
| `OM-SETTINGS-TRACE.md` | 旧设置页 trace 证据 | 历史证据 |
| `CLEAN-TEST-PROTOCOL.md` | 清脏/测试协议早期版本 | 现行清脏以 README「1. 清脏」为准 |

## 阅读顺序建议

1. 新接手：`README` → `PLAN-C` → `WORKFLOW`。
2. 要动设备：`WORKFLOW` 阶段 0 → `ROADMAP` 选项 → 对应 `*-RESULT/VERIFICATION` 看判据。
3. 排查"为什么当初失败"：`PLAN-B` / `DEVELOPMENT`（存档）。