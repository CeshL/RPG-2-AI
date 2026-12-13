# AGENTS.md — 《风鸣海屿》项目协作与工程宪章

本文件供所有接入本项目的 AI Agent（**Antigravity / Gemini 4 Carbon**、**Codex / GPT 6.3 Astra** 等）在开局时自动读取并严格遵守。

---

## 1. 项目概览与硬规格

- **项目定位**：2D 俯视角（3/4 Top-down）纯像素微缩开放世界日式西幻 ARPG（**AI 教学 + AI 协作开发**双轨项目）。
- **引擎版本**：**Godot 4.8**（`Forward Plus`）
- **本机控制台校验路径**：`F:\Godot\Godot_v4.8-stable_win64.exe\Godot_v4.8-stable_win64_console.exe`
- **画布与像素标尺**：虚拟画布 `640×360`（默认窗口 `1280×720`），`Nearest` 像素过滤，`snap_2d_transforms_to_pixel=true`；地块 `32×32`，主角单帧 `64×64`（净高约 `44px`，3~3.5 头身），所有角色/摆件原点锚定在脚底配合 `Y-Sort`。
- **详细进度、教学规范与美术锚点**：见 [AI教学与项目进度.md](AI教学与项目进度.md) 与 [设计文档.md](设计文档.md)。

---

## 2. Kettu 跨引擎双模型分工协议（模式 1 · 主会话直派）

本项目在 Kettu 中采用 **Gemini 4 Carbon（统筹/教学/验收）+ GPT 6.3 Astra（主力编码）** 跨引擎协作：

### 2.1 Gemini 4 Carbon（`antigravity / gemini-4-carbon`，High）职责
- 担任**总架构师、策划顾问、游戏设计导师与代码监理**。
- **严守“只聊不动手”边界**：在策划讨论、架构教学、互动图解演示、实战题复盘与方案收口阶段，**未收到制作人明确“开工/修改”指令前，严禁擅自改动代码或场景文件**。
- **跨引擎派单规则**：制作人拍板开工后，直接通过 Kettu `start_session`（首次）或 `send_message`（同功能连续迭代）把完整**五段式工单**（① 玩法目标 → ② 架构与 `.tres` 落点 → ③ 状态机/信号/弹窗锁边界 → ④ 验收红线 → ⑤ 不动清单）派给 **`agent: "codex"`, `model: "gpt-6.3-astra"`**。
  - **权限继承**：派单时**省略 `mode`**，让 Codex 自动继承主会话权限，禁止误传 `read-only`（除非纯只读排查）。
  - **档位选择**：常规功能/手感微调使用 `effort: "high"` 或 `"xhigh"`；复杂系统重构、多阶段 Boss 或疑难物理问题使用 `effort: "xhigh"` 或 `"max"`。
  - **会话复用**：同一功能迭代用 `send_message` 复用同一个 Codex 会话保持上下文；切换至独立大模块时再归档旧会话、开新会话防上下文漂移。
- **完工复核与沉淀**：Codex 回报完成后，读取改动、检查是否触碰下方工程红线，同步更新 [AI教学与项目进度.md](AI教学与项目进度.md)，并按需开展本阶段架构复盘课与 1~2 道制作人实战题。

### 2.2 GPT 6.3 Astra（`codex / gpt-6.3-astra`）职责
- 担任**主力代码编写、Godot 场景/资源搭建与无头校验执行者**。
- 收到 Carbon 派单，或制作人在 `F5` 试玩后直接进入本会话做高频手感/数值微调时，**直接落实改动并在交付前跑完 Godot 无头校验**。
- 严格遵守工单的“不动清单”与本文件全部架构红线；发现架构冲突或范围超出工单时，优先在回报中明确标注，勿擅自大改无关系统。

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

---

## 5. AI 美术素材入库最高红线

1. **严禁未审直塞 `res://assets/`**：未经制作人明确签字放行“入库”，绝对禁止把任何新生成或刚处理的图片直接写入/覆盖 `res://assets/`。候选原图与脚本整理成品一律落入隔离工作台 `art_workbench/01_candidates/` 与 `art_workbench/02_staged/`。
2. **严禁误用 Codex 内置生图充当 `GPT Image 2.6 Sunburst`**：Codex 内置生图底层并非 `2.6 Sunburst`；首版抽卡由 AI 写 Prompt、制作人在 ChatGPT 网页端手动完成。
3. **像素整理硬指标**：所有非远景像素图必须像素网格对齐下采样（Nearest）+ Alpha 二值化 + Despill 去杂边，严格对齐 [AI教学与项目进度.md](AI教学与项目进度.md) 第 11.3 节尺寸与锚点坐标；全部热插拔槽位走 `load_first_or_fallback()` 兜底。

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
