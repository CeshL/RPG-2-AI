# AGENTS.md — 《风鸣海屿》AI 协作与工程规则

本文件供所有接入本项目的 AI 自动读取并严格遵守。

---

## 1. 项目规格与文档导航

- **项目定位**：2D 俯视角（3/4 Top-down）像素风微缩开放世界日式西幻 ARPG（AI 协作开发 + 边做边学）。
- **引擎与校验程序**：Godot 4.8（`Forward Plus`），控制台路径：`F:\Godot\Godot_v4.8-stable_win64.exe\Godot_v4.8-stable_win64_console.exe`。
- **画面与像素标尺**：逻辑画布 `640×360`（默认窗口 `1280×720`），`Nearest` 过滤，`snap_2d_transforms_to_pixel=true`；地块 `32×32`，主角单帧 `64×64`（净高约 `44px`，3~3.5 头身），脚底对齐并启用 `Y-Sort`（按上下位置遮挡排序）。
- **当前启用的生图方案（总开关）**：**方案 A** — 详见 [方案A-网页辅助生图.md](docs/生图方案/方案A-网页辅助生图.md)（备选：[原方案-手动生图.md](docs/生图方案/原方案-手动生图.md)；未启用方案忽略，切换只需改这一行）。
- **其他文档**：游戏蓝图见 [设计文档.md](设计文档.md)，实时进度与缺图清单见 [项目进度.md](项目进度.md)，通用生图模板与本地切图命令见 [美术指南.md](docs/美术指南.md)。

---

## 2. 多 AI 协作分工（制作人拥有最终决定权）

- **Gemini 4 Carbon（主力统筹 / 策划 / 教学 / 验收）**：
  - **讨论阶段严禁动手**：未获制作人明确“开工/修改”指令前，禁止改代码、改场景或提前派单。
  - **派单给编码 AI**：制作人拍板后，将清晰任务发给 `codex / gpt-6.3-astra`（写明玩法目标、`.tres` 与目录落点、状态与弹窗边界、验收要求、禁止修改范围）。派单时**省略 `mode`** 自动继承主权限；推理强度分三档：`medium`（调数值/改文案/小 Bug/跑脚本）、`high`（常规功能，默认）、`xhigh`（复杂 Boss/大重构/疑难 Bug），默认不用 `low`/`max`。同功能复用会话（`send_message`），换大模块再开新会话。
  - **完工复核**：核对改动、更新 [项目进度.md](项目进度.md) 并交付 `F5` 验收；**交付回复不顺带讲课**，等制作人发起再单独教学。
- **GPT 6.3 Astra（主力编码）**：负责写代码、搭场景与运行无头校验；遵守禁止修改范围，发现范围外隐患在回报中说明，不擅自大改无关系统。
- **Gemini 4 Neon（非常驻独立审查 & 备用编码）**：
  - **默认不参与日常开发**，仅在制作人批准后启用。
  - 高风险架构重构或同一 Bug 连续两轮未修好时，用**全新只读上下文**独立审查方案与代码，不改正式文件。
  - 仅在 Astra 额度耗尽/不可用或制作人指定时接替编码；接手前必须确认原会话已停手，若原 Codex/Astra 会话因限额失败，须立刻 `archive_session` 归档（防额度重置后自动唤醒覆盖代码）。**同一时间只允许一个 AI 修改正式文件。**

---

## 3. 代码分层与 8 层物理表

### 目录分层（严禁跨层硬路径引用，如 `get_node("../HUD")`）
- `project.godot`：像素设置、`InputMap`（代码只认动作名，禁止写死按键）、8 层物理表、4 个 Autoload。
- `autoload/`：全局单例
  - `event_bus.gd`：跨模块广播（相机、HUD、地名、对话、打造、任务）
  - `game_state.gd`：弹窗状态表 `_active_modals`、`world_flags`、装备加成汇总 `get_combat_modifiers()`、3 槽 JSON 存档
  - `game_feel.gd`：基于 `Time.get_ticks_msec()` 真实毫秒的顿帧与闪避子弹时间
  - `scene_transition.gd`：室内/洞窟黑屏淡入淡出切图与 `custom_spawn_pos` 落点
- `core/`：无业务通用底层（`CombatActor`、`DamageData`、`Hitbox`、`Hurtbox`、`Interactable`、`placeholder/`）。
- `data/`：只读 `.tres` 数据配置；`entities/`、`world/`（`chunks/` 室外无缝拼接区块 + `interiors/` 独立室内）、`ui/`：具体业务内容。
- **信号边界**：只影响单个个体用节点局部 `signal`；跨模块通知全局用 `EventBus`。

### 8 层 2D 物理碰撞表
| 层号 | 名称 | 用途 |
| :---: | :--- | :--- |
| 1 | `world` | 地形边界、悬崖、树干、静态阻挡 |
| 2 | `player` | 主角脚底碰撞（翻滚时关闭第 3 层实现穿怪） |
| 3 | `enemy` | 敌怪、木桩、NPC 实体占位（`collision_mask = 5`，只撞 `world` 与同类） |
| 4 / 7 | `player_hitbox` ↔ `enemy_hurtbox` | 玩家与友方攻击命中敌方或可破坏物 |
| 6 / 5 | `enemy_hitbox` ↔ `player_hurtbox` | 敌方攻击命中玩家 |
| 8 | `interactable` | 按 `E` 交互检测层 |

---

## 4. Godot 4 工程防坑清单（改代码必查）

1. **俯视角角色模式**：所有角色/敌怪/NPC 的 `CharacterBody2D` 必设 `motion_mode = 1`（`MOTION_MODE_FLOATING`），不用横版默认模式。
2. **击退与移动分离**：必须写成 `velocity = _move_velocity + _hurt_knockback_velocity`，禁止把击退累乘进移动速度。
3. **攻击前摇提前转向**：前摇（`TELEGRAPH`）第 1 帧就转好 `AttackPivot` 刷新重叠检测，且地面红圈略宽于实际 `Hitbox`。
4. **闪避去重**：敌方 `Hitbox` 碰到处于 `is_dodge_evading` 的 `Hurtbox` 时，立刻记入本次攻击的 `_hit_hurtboxes` 并触发 `Hurtbox.dodged`；主角保持 `process_physics_priority = -10`。
5. **敌怪与 Boss 防卡死**：室外小怪超距 `460px` 休眠，脱战走独立 `RETURN_HOME` 返巢防边界抖动。Boss 蓄力与出招时霸体（受击只闪白微退不进 `HURT`），招后留 `RECOVERY` 破绽；按距离分桶选招，并用 `_same_move_streak` 降权防连放同一招（用 1 次 `×0.45`，连用 2 次归零）。
6. **跨区块动态生成顺序**：生成投射物/地刺/特效时，先 `add_child()` 入树，再设置 `global_position`。
7. **数据只读与装备汇总**：`.tres` 运行期只读不改；永久世界状态按 ID 写入 `GameState.world_flags`。装备词条统一由 `GameState.get_combat_modifiers()` 汇总，主角与 UI 共读，禁止在 `player.gd` 里按装备 ID 写 `if`。
8. **弹窗与可打断读条**：所有弹窗在 `GameState._active_modals` 登记开关，关窗须 `set_input_as_handled()`，同键冲突（如 `Esc`）遵守 `150ms` `was_modal_closed_recently` 冷却。喝药等读条前置拦截满血/空库，读条完成帧才扣道具，中途打断不扣。
9. **昼夜隔离与切图复用**：室外 `CanvasModulate` 只挂大世界节点（不干扰室内和 `CanvasLayer` HUD）；夜景光源用 `CanvasItemMaterial.BLEND_MODE_ADD` 叠亮。长椅休息与精确读档共用 `GameState.set_custom_spawn` + `SceneTransition`；普通小怪和草丛不进 `world_flags`，关键宝箱/矿簇/Boss/支线持久保存。
10. **存档与强类型数组**：JSON 存档只存动态状态与物品 ID，不存 `.tres` 静态属性。强类型 `Array[T]` 禁止直赋 JSON 解析结果，必须 `.clear()` 后逐项 `append()`，整数经 `int(round(float(v)))` 还原。
11. **信号防报错与像素整数比**：Autoload 信号禁止连接捕获场景节点的匿名 Lambda（切图后会报 `previously freed`），必须连到具名成员方法。像素图禁止小数 `scale`（石门升降等改用 `region_rect` 整像素裁切），防止像素颗粒大小不一。

---

## 5. 美术素材安全红线

1. **严禁未经批准写入 `res://assets/`**：原图放 `art_workbench/01_candidates/`，脚本整理后的待审成品放 `art_workbench/02_staged/`（同名只留最新 1 版）；全部素材走 `load_first_or_fallback()` 兜底，制作人签字后才入库。
2. **严禁擅自替换生图渠道**：禁止用内置生图工具或 API 替代指定网页模型（Sunburst / NB3）；具体网页操作与分工严格按第 1 节“当前启用的生图方案”执行。
3. **像素整理与自检标准**：非远景像素图必须对齐像素网格、清除半透明脏边（Alpha 二值化）与边缘杂色，差分图保持底图位置不动；**严禁未经授权手动修改五官像素**；自检只读 `1~2` 张合成预览图，不直读原图；`32×32` 图标和小摆件自动调参最多 1～2 轮，制作人点名的局部细节再定向修补。

---

## 6. 改动代码后的必跑无头校验

严禁使用 `-s` 独立脚本校验（会跳过 Autoload）。改完代码或场景后在根目录运行以下 PowerShell 命令，确认零报错：

```powershell
$godot = "F:\Godot\Godot_v4.8-stable_win64.exe\Godot_v4.8-stable_win64_console.exe"
& $godot --headless --path . --import
& $godot --headless --path . --quit-after 3 res://world/island_overworld.tscn
& $godot --headless --path . --quit-after 3 res://world/interiors/blacksmith_interior.tscn
```

若新增或修改了其他室内/洞窟 `.tscn`，一并追加 `--quit-after 3 res://<场景路径>` 检查。
