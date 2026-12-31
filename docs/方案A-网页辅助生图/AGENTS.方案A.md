# AGENTS.md — 《风鸣海屿》项目协作与工程宪章

> **方案 A 网页辅助生图副本** · [Kettu 开场提示词](README.md) · [查看原件](../../AGENTS.md)

本副本供制作人明确指定方案 A 的美术会话使用。其余工程规范以项目根目录的 [AGENTS.md](../../AGENTS.md) 为准。

---

## 1. 项目概览与硬规格

- **项目定位**：2D 俯视角（3/4 Top-down）纯像素微缩开放世界日式西幻 ARPG（**AI 教学 + AI 协作开发**双轨项目）。
- **引擎版本**：**Godot 4.8**（`Forward Plus`）
- **本机控制台校验路径**：`F:\Godot\Godot_v4.8-stable_win64.exe\Godot_v4.8-stable_win64_console.exe`
- **画布与像素标尺**：虚拟画布 `640×360`（默认窗口 `1280×720`），`Nearest` 像素过滤，`snap_2d_transforms_to_pixel=true`；地块 `32×32`，主角单帧 `64×64`（净高约 `44px`，3~3.5 头身），所有角色/摆件原点锚定在脚底配合 `Y-Sort`。
- **详细进度、教学规范与美术锚点**：见 [AI教学与项目进度.md](AI教学与项目进度.md) 与 [设计文档.md](../../设计文档.md)。

---

## 2. Kettu 跨引擎协作协议（模式 1 · 双主力 + 一名非常驻专家）

本项目在 Kettu 中采用 **Gemini 4 Carbon（主力统筹/教学/验收）+ GPT 6.3 Astra（主力编码）+ Gemini 4 Neon（非常驻独立技术审查员与备用执行者）** 的分层协作架构；**制作人拥有全部最终决策权**。

### 2.1 Gemini 4 Carbon（`antigravity / gemini-4-carbon`，High）职责
- 担任**技术总监、总架构师、策划顾问、游戏设计导师与常规代码监理**。
- **严守“只聊不动手”边界**：在策划讨论、架构教学、互动图解演示、实战题复盘与方案收口阶段，**未收到制作人明确“开工/修改”指令前，严禁擅自改动代码或场景文件，也不得提前派单给编码 Agent**。
- **跨引擎派单规则**：制作人拍板开工后，通过 Kettu `start_session`（首次）或 `send_message`（同功能连续迭代）把完整**五段式工单**（① 玩法目标 → ② 架构与 `.tres` 落点 → ③ 状态机/信号/弹窗锁边界 → ④ 验收红线 → ⑤ 不动清单）派给 **`agent: "codex"`, `model: "gpt-6.3-astra"`**。
  - **权限继承**：派单给编码执行者时**省略 `mode`**，让其自动继承主会话权限，禁止误传 `read-only`（只读独立审查除外）。
  - **Astra 推理强度三档标准（兼顾稳定性与 ChatGPT Plus 额度）**：
    - **简单难度 → `effort: "medium"`**：数值/手感微调、文案/资源路径修改、新增简单 `.tres` 数据卡、定位明确的小 Bug 修复、复用现成美术脚本跑参或制作人授权的定点像素微调；
    - **常规开发（默认）→ `effort: "high"`**：新 NPC/交互物、一般 UI 面板、常规区块搭建与普通系统开发；
    - **极难任务 → `effort: "xhigh"`**：复杂多阶段 Boss 状态机、跨区块/存档系统重构、疑难物理或并发 Bug；
    - **默认不使用 `low` 与 `max`**（避免 `low` 漏看上下文引发返工，也避免 `max` 过度消耗 Plus 额度；仅当制作人明确指定时才破例使用）。
  - **会话复用**：同一功能连续迭代优先用 `send_message` 复用同一个 Codex 会话保持上下文；切换至独立大模块时再归档旧会话、开新会话防上下文漂移。
- **完工复核与沉淀**：Astra 回报完成后，读取改动、核对是否触碰下方工程红线并交付制作人 `F5` 实机验收，同步将工程进度与待讲实战素材沉淀进 [AI教学与项目进度.md](AI教学与项目进度.md)（完工交付回复不直接附带教学，待制作人发起后再单独开展教学，是否留在同一会话或另开新会话均由制作人决定）；遇到高风险架构改动或疑难卡点时，可向制作人提议启用 Neon 介入。

### 2.2 GPT 6.3 Astra（`codex / gpt-6.3-astra`）职责
- **独立美术会话（Medium）**由 Astra 负责网页辅助。Carbon 整理需求与中文提示词，Astra 填写已授权的网页并整理已下载的候选图。美术会话与主开发会话分开，按类别复用，无需为每张图重开会话。美术任务不授权修改代码、场景或正式素材。
- 担任**首席程序员**：主力代码编写、Godot 场景/资源搭建与无头校验执行者。
- 收到 Carbon 派单，或制作人在 `F5` 试玩后直接进入本会话做高频手感/数值微调时，**直接落实改动并在交付前跑完 Godot 无头校验**。
- 严格遵守工单的“不动清单”与本文件全部架构红线；发现架构冲突、隐藏隐患或范围超出工单时，优先在回报中明确标注，勿擅自大改无关系统。

### 2.3 Gemini 4 Neon（`antigravity / gemini-4-neon`，XHigh）职责：非常驻独立技术审查员与备用执行者
- **非常驻原则**：默认**不参与日常开发**，严禁每次开发完成后机械调用 Neon，避免重工与额外额度消耗。常规调手感、加普通 NPC/道具、常规功能开发一律仅由 Carbon + Astra 双主力完成。
- **独立技术审查（高风险按需触发）**：
  - 适用于重大底层架构重构、存档系统兼容迁移、开放世界区块加载机制、跨场景状态同步等高风险改动；
  - 审查范围涵盖 **Carbon 的原始设计方案** 与 **Astra 的实际代码实现**（打破同源验收盲区）；
  - 必须使用**全新独立上下文**，仅提供原始需求、工程规范与实际代码，**避免提前剧透 Carbon 与 Astra 的既有结论**；
  - 审查期间**仅做只读审查，严禁直接修改正式项目文件**；输出须标明具体代码位置、触发条件、游戏内实际表现与建议方案，并明确区分**已验证缺陷**与**潜在风险**。
- **疑难 Bug 第二意见**：同一 Bug 由 Astra 连续两轮修复仍未解决时，Carbon 可提议调用 Neon 在全新上下文里独立分析根因，避免在同一错误假设上持续兜圈。
- **备用编码执行（额度/可用性兜底）**：
  - 当 Astra 额度耗尽、不可用或制作人明确指定时，Neon 可临时接替主力编码；
  - 切换编码 Agent 前，必须确认原执行 Agent 已停止修改文件，**若原 Codex/Astra 会话因限额失败而改由备用 Agent 接手，必须立刻通过 `archive_session` 归档/关闭该失败会话**（严防 Kettu 在 Plus 额度重置后自动向该会话发 `plan limit has reset` 唤醒偷跑扣额度并覆盖新代码），同时核对 `git status` 或按阶段做本地 `git commit` 划清交接边界；接替期间严守本文件全部工程红线与无头校验。
- **调度权限与写锁红线**：
  - Neon 的调用由**制作人决定**，Carbon 可主动提议，**严禁未经制作人授权自动启动额外审查会话**；
  - 同一时间仅允许**一个**编码 Agent 修改正式项目文件；最终技术决策由 Carbon 汇总，制作人拍板。

---

## 3. 四层解耦架构与 8 层物理规范

### 3.1 目录分层（严禁跨层写死硬引用，如 `get_node("../HUD")`）
- `project.godot`：像素设置、`InputMap`（按动作名解耦，严禁硬编码按键）、8 层物理表、4 个 Autoload。
- `autoload/`：常驻全局单例
  - `event_bus.gd`：跨模块全局广播（相机、HUD、地名、对话、打造、任务更新）
  - `game_state.gd`：实名弹窗锁 `_active_modals`、`world_flags`、四槽装备与纯数据 `get_combat_modifiers()`、3 槽 JSON 存档
  - `game_feel.gd`：基于真实毫秒时钟 `Time.get_ticks_msec()` 的顿帧与极限闪避子弹时间
  - `scene_transition.gd`：室内/地下洞窟黑屏淡入淡出切图及 `custom_spawn_pos` 精确落点路由
- `core/`：通用无业务底座（`CombatActor` / `DamageData` / `Hitbox` / `Hurtbox` / `Interactable` / `placeholder/` 热插拔像素占位工厂）
- `data/`：只读 `Resource` 模板与 `.tres` 数据卡（武器、道具、配方、宝箱、敌怪）
- `entities/`、`world/`（`chunks/` 室外无缝乐高区块 + `interiors/` 独立室内）、`ui/`：具体游戏内容

### 3.2 信号边界口诀
- **仅影响单个具体个体**（这扇门 / 这只木桩 / 这位 NPC）→ 节点局部 `signal`（如 `Interactable.interacted`、`CombatActor.damaged`）。
- **跨模块通知全场总管**（HUD / 相机 / 全局锁 / 音效）→ 全局 `EventBus`。

### 3.3 8 层 2D 物理碰撞表
- Layer 1 `world`：地形边界、悬崖、树干、静态阻挡
- Layer 2 `player`：主角脚底刚体（翻滚期间关闭 Layer 3 碰撞实现穿怪）
- Layer 3 `enemy`：敌怪 / 木桩 / 城镇 NPC 实体占位（`collision_mask = 5`，只撞 `world` 与同类）
- Layer 4 `player_hitbox` ↔ Layer 7 `enemy_hurtbox`：玩家及友方命中敌方/可破坏物
- Layer 6 `enemy_hitbox` ↔ Layer 5 `player_hurtbox`：敌方命中玩家
- Layer 8 `interactable`：所有按 `E` 交互雷达层

---

## 4. Godot 4 工程与玩法铁律（改动必检）

1. **俯视角活物必开 `MOTION_MODE_FLOATING`**：主角、敌怪、NPC 等 `CharacterBody2D` 一律 `motion_mode = 1`，禁止保留默认横版 `GROUNDED`。
2. **击退严禁累乘进 `velocity`**：必须拆分 `_move_velocity` 与 `_hurt_knockback_velocity` 赋值叠加（`velocity = _move_velocity + _hurt_knockback_velocity`）。
3. **攻击判定提前 1 帧转枪口**：`TELEGRAPH` 前摇首帧就旋转好 `AttackPivot`（确保 2D 物理重叠缓存刷新），且地面视觉红圈略宽于实际 `Hitbox`。
4. **无敌帧闪避即销账**：敌方 `Hitbox` 擦碰到处于 `is_dodge_evading` 的 `Hurtbox` 时，立即加入本次挥砍的 `_hit_hurtboxes` 去重名单并触发 `Hurtbox.dodged`；主角保持 `process_physics_priority = -10`。
5. **敌怪与 Boss 状态机防死锁**：
   - 室外普通小怪超距 `460px` 自动休眠；脱战走独立 `RETURN_HOME` 返巢态，禁止边界处 `CHASE ↔ PATROL` 互切死锁。
   - Boss 蓄力与出招阶段霸体（挨打仅闪白微退不进 `HURT`），招后留独立 `RECOVERY` 破绽窗；选招按距离分桶并带 `_same_move_streak` 防复读衰减（用 1 次 `×0.45`，连用 2 次归零）。
6. **跨区块动态生成必“先入树再设坐标”**：在带全局偏移的无缝区块内动态生成投射物/地刺/特效时，必须先 `add_child()` 入树，再赋 `global_position`。
7. **数据驱动红线**：
   - `.tres` 为出厂只读说明书，严禁运行期改写；动态世界进度按唯一 ID 写入 `GameState.world_flags`。
   - 装备词条统一经 `GameState.get_combat_modifiers()` 汇总，主角与 UI 共读同一份 `_combat_mods`，严禁在 `player.gd` 硬写装备 ID `if` 分支。
8. **弹窗锁与可打断读条红线**：
   - 多层弹窗统一通过 `GameState` 的 `_active_modals` 实名数组开关，关窗须 `set_input_as_handled()`，同键双义（如 `Esc`）遵守 `150ms` `was_modal_closed_recently` 余震冷却。
   - 慢走读条消耗品（如喝药）前置拦满血/空库，仅在读条完成帧扣减物品，中途翻滚或受击打断绝不白吞药。
9. **2D 昼夜与切图隔离**：
   - 室外昼夜 `CanvasModulate` 仅挂室外大世界节点（天然隔离独立室内与 `CanvasLayer` HUD）；夜景路灯/屋窗/萤火用 `CanvasItemMaterial.BLEND_MODE_ADD` 加色破夜。
   - 篝火小憩与精确坐标读档共用 `GameState.set_custom_spawn` + `SceneTransition` 管道；普通小怪与草丛不进 `world_flags`，关键宝箱/矿簇/Boss/支线持久入 `world_flags`。
10. **JSON 存档与强类型数组安全**：
    - 存档只序列化动态状态与物品 ID，绝不固化 `.tres` 静态属性。
    - GDScript 强类型 `Array[T]` 严禁直赋三元数组或 `JSON.parse_string()` 返回值，必须 `.clear()` 后逐项 `append()` 洗类型，整数经 `int(round(float(v)))` 还原。
11. **跨场景信号生命周期与 1:1 像素比例**：
    - 常驻 Autoload（如 `EventBus`）严禁直接 `.connect(func(...))` 挂匿名 Lambda 捕获场景节点（切图销毁后发信号必爆 `previously freed`），必须连接当前节点的具名成员方法。
    - 非柔光像素精灵严禁小数 `scale`（石门升降等用 `region_rect` 整像素裁切），杜绝大小像素（Mixels）。

---

## 5. AI 美术素材入库最高红线

1. **严禁未审直塞 `res://assets/`**：未经制作人明确签字放行“入库”，绝对禁止把任何新生成或刚处理的图片直接写入/覆盖 `res://assets/`；候选图与待审成品一律隔离在 `art_workbench/01_candidates/` 与 `02_staged/`（仅保留同名最新待审版，全部槽位走 `load_first_or_fallback()` 兜底）。
2. **方案 A · 网页辅助生图**。Carbon 按资产规格准备中文提示词。Astra 在 Kettu 已授权的美术标签页填写提示词、核对模型和参考图。阶段 ① 在 ChatGPT 网页用 Sunburst 出首版，阶段 ①.5 仅按需在 Google Flow 用 NB3 做精修或差分。由制作人确认提交并下载原图，遇登录或验证时交还控制权。Astra 将已下载的指定文件归档至 `art_workbench/01_candidates/<类别>/`，生成待审预览。禁止改用内置生图或 API、自动抓取网页输出、擅自重抽或入库。
3. **像素整理、原画保真与省流自检**：非远景像素图必须网格对齐下采样 + Alpha 二值化 + Despill 去杂边，差分图须基准图锁底零漂移；**严禁未经授权手写坐标涂改五官**；每批按类独立开新会话、只读 `1~2` 张合成预览图（`compare` / `ui_mock` / `eyes_6x`）完成首轮视觉自检（严禁直读数 MB 原图）。
4. **小图止损线、定点直通车与省额度分工**：`32×32` 图标与小摆件/小怪 AI 自主调参封顶 1～2 轮（以 `1x/2x` 剪影清晰为准），制作人明确点名在意的局部细节则 1 轮定点精准修补；阶段 ② 的 **Neon vs Astra 省额度分流细则、Prompt 模板与本地工具命令** 统一见 [NB3与Sunburst美术分工指南.md](NB3与Sunburst美术分工指南.md) 与 [art_workbench/tools/README.md](美术工作台手册.md)。

---

## 6. 代码改动后的必跑无头校验（Godot 4.8）

严禁使用 `-s` 独立 `SceneTree` 脚本校验（会跳过 `[autoload]`），改动代码或场景后请在项目根目录执行以下 PowerShell 校验并确认零报错、零泄漏：

```powershell
$godot = "F:\Godot\Godot_v4.8-stable_win64.exe\Godot_v4.8-stable_win64_console.exe"
& $godot --headless --path . --import
& $godot --headless --path . --quit-after 3 res://world/island_overworld.tscn
& $godot --headless --path . --quit-after 3 res://world/interiors/blacksmith_interior.tscn
```

若新增或修改了其他独立室内/地下洞窟 `.tscn`，请一并追加 `--quit-after 3 res://<场景路径>` 校验。
