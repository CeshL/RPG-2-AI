# 《风鸣海屿》AI 教学与项目进度档案

> [!IMPORTANT]
> **给后续接手本项目的 AI Agent 必读（项目定位与协作协议）**
> 1. **双轨性质**：这是一个 **AI 教学 + AI Agent 协作开发** 的独立游戏项目（Godot 4.8，2D 俯视角纯像素开放世界 ARPG）。推进开发的同时，承担**向用户教授游戏架构与设计思维**的职责。
> 2. **用户定位与分工**：用户是本项目制作人 / 策划 / 美术总监（负责拍板玩法、验收体验，并用 AI 生图制作游戏像素素材）；AI 负责架构搭建、编写代码与场景集成。
> 3. **教学规范（必须遵守）**：
>    - **教什么**：聚焦**游戏设计思维、系统解耦架构、手感原理、策划取舍、如何给 AI 下达精准需求及验收方法**；不深究“传统手写编程 vs AI 编程”的路线讨论，**不教**逐行语法细节，也**不教**“纯代码画像素图”的实现。
>    - **怎么教**：采用**短模块循序渐进**（每节 1 个核心主题），**善用 AI 的画图与交互可视化能力**（如交互图解、动画演示、时间轴、空间层次、状态流转、对比模拟等，**不限制图表类型**，哪种最直观好懂就画哪种），并适度展示**关键变量、函数名和极简核心代码片段**帮助建立心智模型；遇到易混淆边界（如全局 vs 局部）要提前讲透。
>    - **课后出题与复盘规范（每节必带）**：
>      - **绝不考死记硬背或代码语法**，每节结束只出 **1～2 道“制作人实战题”**，轮换以下 4 种题型：① **AI 方案挑刺题**（AI 假装提出有隐患的方案让用户排雷）；② **新需求推演题**（结合本项目后续功能推演该挂哪层/怎么连线）；③ **策划二选一拍板题**（无标准答案的玩法取舍，由用户拍板后补全各方案代价）；④ **给 AI 下单题**（把模糊玩家吐槽翻译成 1～2 句含专业架构词的精准 AI 工单）。
>      - **复盘 3 铁律**：① 保持轻量不变成做作业；② 答偏时用“真写进游戏会出什么离谱 Bug 画面”直观复盘；③ 若顺势牵出未讲概念不怪用户，当场补小图讲透，并把该认知突破记入本档案。
>    - **文档同步**：每完成一个开发里程碑或讲完一节新课，请同步更新本档案中的进度表与知识沉淀。
> 4. **双模型协作模式（Kettu 模式 1 · 跨引擎主会话直派 · 制作人偏好）**：
>    - **默认运行模式**：在 Kettu 中以 **`antigravity / gemini-4-carbon (High)`** 作为常驻主会话（负责策划探讨、架构教学、互动可视化图解、实战题复盘、收口五段式工单与代码/交付验收），拍板开工后通过 Kettu 跨会话工具（`start_session` / `send_message`）派单给 **`codex / gpt-6.3-astra`**（负责编写/修改 Godot 代码、搭场景/资源与跑 Godot 4.8 无头校验），写完自动回报 Carbon 复核并同步本档案。
>    - **跨引擎派单规范**：Carbon 派单给 Codex 时**省略 `mode`** 以继承主会话权限（禁止误传 `read-only`）；常规开发/手感迭代用 `effort: "high"` 或 `"xhigh"`，复杂 Boss/大重构用 `"xhigh"` 或 `"max"`；同一功能的连续修改优先用 `send_message` 复用现有 Codex 会话保持上下文，换独立大模块再归档开新会话；项目级硬规矩已同步固化在根目录 `AGENTS.md` 供 Codex 开局自动读取。
>    - **严守“只聊不动手”边界**：在架构教学、实战题复盘、方案探讨阶段，**未收到制作人明确的动工/修改指令前，只做讲解与规划，严禁擅自改动代码或场景文件**，也不要提前派单给 Codex 改代码。
>    - **高频微调灵活口子**：在 Godot 按 `F5` 试玩后若需连续高频微调手感/数值，制作人可直接切进侧边栏中正在干活的 **Codex (`gpt-6.3-astra`)** 会话连续对话迭代，无需每次经由 Carbon 中转；待手感满意后再回到 Carbon 主会话同步进度与复盘。

---

## 一、项目当前开发进度

### 1.1 基础规格与已拍板决策
| 项目维度 | 当前确定方案 | 备注 |
| :--- | :--- | :--- |
| **引擎版本** | **Godot 4.8**（`Forward Plus`） | 本机控制台校验路径：`F:\Godot\Godot_v4.8-stable_win64.exe\Godot_v4.8-stable_win64_console.exe` |
| **美术路线** | **纯像素风**（32-bit 清透风格） | `docs/concept/` 两张概念图仅作尺度与氛围参考；后续由用户用 AI 生图产出真实 PNG 替换占位图 |
| **分辨率与渲染** | 虚拟画布 `640×360`，默认窗口 `1280×720` | `stretch/mode="canvas_items"`、`stretch/aspect="expand"`、`Nearest` 像素过滤、`snap_2d_transforms_to_pixel=true` |
| **实体比例规格** | 地块 `32×32`，主角单帧 `64×64`（人物高约 44px） | 3~3.5 头身修长红斗篷旅人，所有角色与摆件原点锚定在脚底以配合 Y-Sort |
| **拾取与打造反馈** | **方案 C（分级混合流）** | 普通矿石/草药秒捡飘 Toast 不打断跑图；稀有武器/防具/关键任务道具弹居中展示卡并触发 `GameState.is_modal_open` 锁操作 |
| **大世界地图架构** | **室外乐高拼接无缝整岛 + 仅室内/洞窟切图** | 室外全部区域作为独立子场景（`world/chunks/`）无缝拼进 `island_overworld.tscn`，跨区浮现诗意地名条且远处小怪自动休眠；`SceneTransition` 专用于推门进室内建筑与地下洞窟 |
| **极限闪避与反击** | **视听全套 + 瞬发满蓄反击（方案 A）** | 无敌帧穿招触发：快门定格 + 短暂慢动作子弹时间（主角保持高敏捷）+ 镜头微推拉 + 青光微闪 + 扩散光环 + 回蓝 + 青色风环反击窗（制作人已自调为 `1.8s`），窗内点左键秒发「疾风反击斩」、点右键秒射「瞬发贯风箭」；全部参数已在 `player.gd` 以 `@export_group("极限闪避与反击")` 暴露 |
| **月牙港镇风格（Step A）** | **风格 B · 热闹烟火海港集镇** | 中心石板小广场/海风喷泉 + 红炉铁匠铺/海风酒馆/杂货摊围合 + 2~3 位走动闲聊的镇民（死守 `MOTION_MODE_FLOATING`）+ 临海木码头，经典 JRPG 城镇烟火气 |
| **铁匠铺首批词条配方** | **三大手感质变词条全收录** | ① 主武器「蓄力风刃剑气」（满蓄额外射穿透青白风刃波）；② 副手弓「扇形三连矢」（满弓扇形齐射 3 箭）；③ 防具/斗篷「疾风滑步」（翻滚增距、翻滚/疾跑耗耐降 `35%`、极限闪避反击窗延长）；并与溪谷宝箱「海风轻剑」「古树护符」统一接入 `Tab` 装备槽真实生效 |
| **`F` 键快捷喝药（Step B）** | **方案 B · 慢走举瓶 + 翻滚打断博弈流** | 按 `F` 进入 `0.55s` 慢走举瓶动作（`ActionState.DRINKING`，可随时按 `Shift`/侧键翻滚取消保命）；死守**“读条满帧喝进肚子才扣药（中途取消绝不白吞药）”**与**“满血防误触不进硬直”**两条护栏 |
| **长椅小憩与刷怪规矩（Step C）** | **方案 A · 魂系篝火刷新流** | 悬崖与港镇码头观海长椅按 `E` 可小憩切换四时段并回满血耐，同时刷新野外普通小怪与可割草丛（保障草药熬药与试刀循环）；宝箱/机关/矿簇/支线与已净化苍苔树精凭 `world_flags` 永久保留 |
| **昼夜光影与存档封箱（Step C）** | **四时段平滑昼夜 + 3 槽本地 JSON 存档** | 清晨/午后/晚霞/星夜（含夜景路灯与屋窗加色暖光、林间萤火、星夜神殿青光、120s 自然流转 + 长椅直切）；`Esc` 呼出暂停菜单读写 `user://save_slot_1..3.json`（含类型安全反序列化与两步确认重开新档） |

### 1.2 全套键鼠 `InputMap` 清单（按动作名解耦）
| 动作名（Action） | 绑定键位 | 当前状态 | 玩法定义 |
| :--- | :--- | :---: | :--- |
| `move_up / down / left / right` | `W / S / A / D` | ✅ 已实装 | 八向平滑移动 |
| `jump` | `Space` | ✅ 已实装 | 2D 伪 Z 轴跳跃（含输入缓冲、阴影缩放与落地尘土） |
| `dodge_sprint` | `Left Shift` | ✅ 已实装 | 按下立刻翻滚（`0.28s` 含 `0.26s` 无敌帧 + `0.12s` 输入缓冲 + 穿怪闪避 + 极限闪避触发子弹时间与瞬发满蓄反击），结束仍按住无缝衔接疾跑（专属前倾飞披风姿态 + 慢耗耐力） |
| `dodge_only` | `鼠标侧键 (XButton1)` | ✅ 已实装 | 纯翻滚备用键，永不衔接疾跑 |
| `attack_melee` | `鼠标左键` | ✅ 已实装 | 轻点三段连招（鼠标瞄准 + 缓冲） / 长按蓄力重斩 |
| `interact` | `E` | ✅ 已实装 | 通用交互（对话 / 推门 / 宝箱 / 观景石碑 / 长椅） |
| `attack_ranged` | `鼠标右键` | ✅ 已实装 | 副手远程短弓（`.tres` 数据驱动：按住慢走拉弓瞄准，满弓发射贯风暴击箭，可随时翻滚取消） |
| `skill_1` / `skill_2` | `Q` / `R` | 🟡 已预埋 | 主动技能槽 1 / 2 |
| `use_potion` | `F` | ✅ 已实装 | 快捷消耗品喝药（方案 B：0.55s 慢走举瓶，满帧才扣药回 45 HP，全程可翻滚打断，满血/空药防误触不进硬直） |
| `toggle_menu` | `Tab` | ✅ 已实装 | 旅人行囊与四槽装备面板（主武器 / 副手弓 / 斗篷 / 饰品穿卸 + 实时生效词条总览 + 采集素材清点） |
| `toggle_map` | `M` | 🟡 已预埋 | 岛屿地图 |
| `pause` | `Esc` | ✅ 已实装 | 无弹窗时呼出暂停与 3 槽本地 JSON 存档菜单（带 150ms 关窗防穿透保护）；有弹窗时优先关闭当前弹窗 |

### 1.3 8 层 2D 物理碰撞规范（`project.godot`）
- **Layer 1 `world`**：地图边界、悬崖边缘、树干、石块、石碑底座（静态阻挡）
- **Layer 2 `player`**：主角脚底移动刚体（`MOTION_MODE_FLOATING`，常态碰撞 `world` + `enemy`，翻滚期间关闭 Layer 3 碰撞以丝滑穿怪）
- **Layer 3 `enemy`**：敌怪 / 训练木桩实体占位（`MOTION_MODE_FLOATING`，`collision_mask = 5` 只撞 `world` 与同类，避免翻滚穿怪时反顶主角）
- **Layer 4 `player_hitbox`** ↔ **Layer 7 `enemy_hurtbox`**：玩家及友方攻击命中敌人/可破坏物
- **Layer 6 `enemy_hitbox`** ↔ **Layer 5 `player_hurtbox`**：敌方攻击命中玩家
- **Layer 8 `interactable`**：所有按 `E` 交互物体雷达层（不挡路、不受伤）

### 1.4 工程已完成文件清单（🎉 Phase 1 首版 MVP 全量封箱达成：Step 1 + 无缝整岛 + Step A + Step B + Step C ✅ 无头校验通过）
> 当前版本已通过 Godot 4.8 `--headless --import`、[island_overworld.tscn](file:///f:/Godot/Godot%20Project/第三个游戏项目-开放世界rpg/world/island_overworld.tscn) 与 [blacksmith_interior.tscn](file:///f:/Godot/Godot%20Project/第三个游戏项目-开放世界rpg/world/interiors/blacksmith_interior.tscn) 全量无头校验（零报错、零警告、零泄漏）。已完整打通 **Phase 1 首版可玩 Mini 成品全部闭环**：风鸣悬崖 + 松林溪谷 + 月牙港镇 `106×18` 无缝整岛、四时段昼夜光影与夜景路灯/屋窗暖光/林间萤火/神殿夜光、悬崖与东码头双观海长椅方案 A 篝火小憩、铁匠铺独立室内与三大质变词条神装打造（巴尔多 5 套精绘表情立绘已首批入库并接通逐句切表情）、草丛真实采集松林草药与玛尔塔草药熬药、`F` 键慢走博弈喝药与左上角血量/药瓶 HUD、古林守卫树精小 Boss 霸体多招式战与顶部残血白条血条、以及正式 `Esc` 暂停与 3 槽位本地 JSON 存档读档系统。

```text
res://
├── project.godot                             # 像素设置、16 动作 InputMap、8 层物理表、4 个 Autoload、主场景 island_overworld.tscn
├── 设计文档.md                                # 总体游戏设计文档（GDD）
├── AI教学与项目进度.md                        # 本档案（供用户复盘 & 后续 AI 续接）
├── autoload/
│   ├── event_bus.gd                          # 全局广播站（战斗反馈、地名、观景/稀有卡、立绘对话、红炉打造、装备变更、任务更新）
│   ├── game_state.gd                         # 全局状态总管（ID 级防漏弹窗锁、world_flags、任务阶段、四槽装备、纯数据 get_combat_modifiers 汇总器）
│   ├── game_feel.gd                          # 防卡死真实时钟顿帧 + 极限闪避「一顿一慢」平滑子弹时间控制器
│   └── scene_transition.gd                   # 室内/地下洞窟专用的黑屏淡入淡出切图管理器（支持命名 spawn_id 与血量保留）
├── core/
│   ├── combat/                               # CombatActor / DamageData / Hitbox(含闪避去重消耗防尾帧补刀) / Hurtbox(含 dodged 局部信号)
│   ├── interaction/interactable.gd           # 通用 E 键交互组件（局部信号 interacted，Layer 8）
│   └── placeholder/
│       ├── pixel_art_factory.gd              # 核心程序像素占位图工厂（主角含喝药帧/自然地貌/怪物/全套物品与药水指环图标/load_or_fallback）
│       ├── pixel_art_town.gd                 # 月牙港镇建筑/喷泉/室内红炉/蓝晶矿簇/4 位 NPC 帧与 128×160 透明底破框半身立绘模块
│       └── pixel_art_boss.gd                 # 古林守卫树精 96×96 多姿态帧、荆棘地刺、古林祭坛石台与共鸣石柱像素工厂
├── data/                                     # 纯数据驱动配置（.gd 模板 + .tres 只读卡片）
│   ├── ranged_weapon_data.gd & weapons/starter_shortbow.tres
│   ├── item_data.gd & items/{pine_herb, blue_crystal_ore, healing_potion, ancient_tree_charm, treant_heart_ring, sea_breeze_blade, gale_cleaver_blade, tide_triple_bow, zephyr_stride_cloak}.tres
│   ├── forge_recipe_data.gd & recipes/{recipe_gale_cleaver, recipe_tide_triple_bow, recipe_zephyr_cloak}.tres
│   ├── chest_data.gd & chests/{common_herb, common_ore, common_potion, rare_charm, rare_blade}_chest.tres
│   └── enemy_data.gd & enemies/{moss_slime, forest_goblin}.tres
├── entities/
│   ├── player/player.tscn & player.gd        # 主角（纯数据 _combat_mods 词条注入 + F 键慢走举瓶喝药方案 B 与翻滚打断）
│   ├── projectiles/
│   │   ├── arrow_projectile.tscn/.gd         # 副手弓箭投射物（Layer 4↔7，飞越水面，满弓贯穿暴击）
│   │   └── wind_wave_projectile.tscn/.gd     # 词条 ①「蓄力风刃剑气」穿透青白风刃波投射物
│   ├── enemies/
│   │   ├── woodland_enemy.tscn & .gd         # 数据驱动林地小怪（红圈充能预警、RETURN_HOME 返巢态、460px 自动休眠）
│   │   ├── ancient_treant_boss.tscn & .gd    # 古林守卫 · 苍苔树精小 Boss（重锤/荆棘地刺/半血狂暴共鸣环/霸体/首杀稀有限定指环）
│   │   └── treant_root_spike.gd              # 两段式地脉荆棘突刺陷阱（裂土预警环 -> 破土 Hitbox，支持极限闪避）
│   ├── npcs/town_npc.tscn & town_npc.gd      # 通用城镇 NPC（MOTION_MODE_FLOATING、巡步闲逛、悬空任务浮标、局部信号交互）
│   └── props/
│       ├── training_dummy.tscn & .gd         # 训练木桩
│       ├── cuttable_bush.tscn & .gd          # 可割草丛
│       ├── vista_stele.tscn & .gd            # 通用罗盘观景石碑（悬崖 + 港镇码头共 2 座）
│       ├── treasure_chest.tscn & .gd         # 方案 C 探索宝箱
│       ├── crystal_switch.tscn & .gd         # 远程共鸣水晶机关
│       ├── ore_vein.tscn & .gd               # 可挥剑开采的发光蓝晶矿簇（world_flags 持久记忆）
│       └── door_portal.tscn & .gd            # 按 E 推门进出室内建筑传送组件
├── world/
│   ├── island_overworld.tscn & .gd           # 《风鸣海屿》室外无缝大世界（106×18 贯通海天远景、命名 SpawnPoint 路由）
│   ├── chunks/                               # 乐高独立子场景区块
│   │   ├── windsong_cliff_chunk.tscn & .gd   # 区块 1：风鸣悬崖（30×18）
│   │   ├── pine_valley_chunk.tscn & .gd      # 区块 2：松林溪谷（36×18，东侧敞开无缝接港镇 + 蓝晶矿簇）
│   │   └── crescent_harbor_chunk.tscn & .gd  # 区块 3：月牙港镇（40×18，风格 B 喷泉广场/铁匠铺/酒馆/杂货摊/东码头石碑/3 镇民）
│   ├── interiors/
│   │   └── blacksmith_interior.tscn & .gd    # 独立室内：红炉铁匠铺（巴尔多三段式寻矿支线、动态红炉火光、铁砧打造与出口地毯）
│   └── common/                               # follow_camera.gd / floating_text.gd / portal_zone.gd
└── ui/
    ├── test_hud.tscn & test_hud.gd           # 主 HUD 总控（实时 HP 数值、耐力/蓄力条、药瓶角标、顶部残血白条 Boss 血条、昼夜时段徽章、全套弹窗协调）
    ├── dialogue_overlay.gd                   # 经典 JRPG 底部破框立绘对话框（128×160 透明底半身立绘、逐句表情差分/默认兜底、打字机、键鼠分支选择、吃键防穿透）
    ├── forge_overlay.gd                      # 红炉铁匠铺打造台（纯读 ForgeRecipeData .tres、打造自动穿戴并弹出方案 C 稀有卡）
    ├── inventory_overlay.gd                  # Tab 旅人行囊与四槽装备穿戴面板（点击穿卸 + 实时生效词条总览 + 药水与素材清点）
    └── pause_save_overlay.gd                 # Esc 暂停菜单与 3 槽本地 JSON 存档/读档/两步确认新开旅程面板（接入 _active_modals 锁）
```

### 1.5 本阶段真机实测沉淀的 7 条 Godot 4 避坑铁律（后续新会话接手 AI 严守）
1. **俯视角 `CharacterBody2D` 一律用 `MOTION_MODE_FLOATING`（`motion_mode = 1`）**：绝不能留默认的横版 `GROUNDED`，否则敌我接触会触发移动平台黏附与互相弹飞。
2. **击退速度严禁 `velocity += knockback` 累乘进持久化 `velocity`**：必须拆分 `_move_velocity` 与 `_hurt_knockback_velocity` 用赋值叠加（`velocity = _move_velocity + _hurt_knockback_velocity`），防指数火箭弹飞。
3. **攻击判定 `Area2D` 必须提前于 `begin_swing()` 至少 1 帧旋转到位**：Godot 2D 物理服务器的 `get_overlapping_areas()` 读取上一物理步缓存；在 `TELEGRAPH` 阶段即转好 `AttackPivot`，杜绝“同帧刚转身却扫到旧朝向背后幽灵挨打”，且实际判定箱略小于视觉红圈预警。
4. **无敌帧闪避必须消耗掉本次 `Hitbox` 挥击**：`Hitbox` 检测到 `hurtbox.is_dodge_evading` 时立即将该 `hurtbox` 加入 `_hit_hurtboxes` 去重名单并触发 `Hurtbox.dodged`，同时主角 `process_physics_priority = -10` 抢跑物理帧，杜绝尾帧补刀与压哨吃亏。
5. **敌怪脱战必须走独立 `RETURN_HOME` 状态**：严禁在 `CHASE` 超距直接切回 `PATROL` 而 `PATROL` 又立刻被近处玩家拉回 `CHASE`，否则引发每帧 `return` 的原地僵直死循环。
6. **无缝区块内动态生成投射物/地刺/粒子必须先 `add_child` 入树，再赋 `global_position`**：节点未进树前写 `global_position` 等同写局部 `position`，挂进带偏移的区块（如 `PineValleyChunk` `+960`）后会二次叠加偏移飞出地图。
7. **GDScript 强类型 `Array[T]` 严禁直赋三元数组或 `JSON.parse_string()` 返回的无类型 `Array`**：强类型数组只能逐项 `append()` 填充，JSON 反序列化数字须经 `int(round(float(v)))` 还原整数；且运行 `--headless` 校验时勿用 `-s` 独立 `SceneTree` 脚本（会跳过 `[autoload]`），应直接 `--headless --quit-after` 跑主 `.tscn`。

> **提示**：编辑器里当前看到蓝底空壳是因为所有贴图都在运行期由 `pixel_art_factory.gd` 动态生成，后续替换为真实 PNG 与 `TileMapLayer` 即可在编辑器中所见即所得。

---

## 二、AI 教学总进度表

| 课节 | 主题 | 状态 | 核心目标 |
| :---: | :--- | :---: | :--- |
| **第 1 节** | **从空白项目开始：大项目防崩盘的“部门架构”** | ✅ **已完成**（含信号专题补强） | 理解地基配置、四层解耦架构、战斗/交互通用零件、**局部信号 vs 全局信号**边界 |
| **第 2 节** | **俯视角 2D 动作手感的“魔术原理”** | ✅ **已完成**（含互动实验台与实战题复盘） | 掌握脚底碰撞与 Y-Sort、2D 伪 Z 轴跳跃、四态状态机与取消后摇、Shift 翻滚接疾跑、输入缓冲、防死锁顿帧与打击感四件套 |
| **第 3 节** | **制作人控场工具箱：下单话术与零代码验货** | ✅ **已完成**（基础三部曲毕业🎉） | 掌握数据驱动（`.tres`）与状态红线、AI 素材换皮规范、五段式防翻车工单、零代码 6 步魔鬼验货法 |
| **第 4 节** | **无缝乐高整岛、怪物大脑与动作物理三大排雷** | ✅ **已完成**（含双互动实验台与实战题复盘） | 掌握室外无缝区块 vs 室内切图边界、距离休眠、敌怪 `RETURN_HOME` 防死锁与红圈对齐、浮点模式与闪避防尾刀 |
| **第 5 节** | **铁匠铺背后的防崩盘魔术：词条零 `if` 管道、跨图任务记忆与叠窗防漏锁** | ✅ **已完成**（含双互动实验台与实战题复盘） | 掌握装备词条三段式纯数据汇总、NPC 任务状态机写进 `world_flags` 防切图失忆、名单制 `_active_modals` 防叠罗汉假解锁与关窗吃键 |
| **第 6 节** | **Boss 战与动作博弈的底层魔术：霸体回合制、防复读大脑与读条扣费红线** | ✅ **已完成**（含全链路图解与实战题复盘） | 掌握 Boss 霸体与 `RECOVERY` 破绽窗回合制、双层残血白条、距离分桶与事不过三防复读权重、半血插队狂暴、读条满帧扣费与跨区块先 `add_child` 再赋 `global_position` 排雷 |
| **第 7 节** | **封箱与光影的三大架构魔术：2D 昼夜图层隔离、篝火读档同源管道与 JSON 反序列化排雷** | ✅ **已授课（Phase 1 毕业课🎉 · 2 题待新会话开场复盘或直进 Phase 2）** | 掌握 `CanvasModulate` + `CanvasLayer` 图层隔离与 `BLEND_MODE_ADD` 加色破夜、`custom_spawn_pos + SceneTransition` 篝火/读档同源管道、JSON 只存 ID + 洗类型防崩与 `Esc` 150ms 关窗余震锁 |
| **后续追加** | 随 Phase 2 扩建同步开课（地下荧光迷宫机关 / 终局多阶段 Boss 与音频管理） | 🔜 **按 Phase 2 节奏动态开课** | 每做完一个核心系统，拆解其架构思维再进下一阶段 |

---

## 三、第 1 节学习内容完整复盘（已掌握）

### 3.1 空白 Godot 项目起步的 3 块地基（`project.godot`）
1. **统一像素标尺**：先定死逻辑画布 `640×360` + `Nearest` 过滤 + 像素对齐，防止后期画面糊或素材颗粒打架。
2. **操作解耦（`InputMap`）**：代码只认抽象动作名（如 `Input.get_vector("move_left", ...)`、`is_action_just_pressed("dodge_sprint")`），绝不写死按键。以后加改键或手柄支持，角色逻辑零改动。
3. **8 层物理分流**：把“挡路（1~3）”、“玩家砍怪（4↔7）”、“怪打玩家（6↔5）”、“按 E 交互（8）”分成独立车道，根治误伤与空气墙冲突。

### 3.2 四层部门架构（防 AI 越写越乱）
- **0. 地基规则**（`project.godot`）→ 定全局交通规则。
- **1. 全局中枢**（`autoload/`）→ 常驻总管：`EventBus`（全局广播）、`GameState`（`is_modal_open` 弹窗锁 + `world_flags` 存档旗标）、`GameFeel`（防卡死顿帧）。
- **2. 通用零件库**（`core/`）→ 标准化模块：
  - `CombatActor`：统一身份底座，`enum Faction { PLAYER, ALLY, ENEMY, NEUTRAL }` 与 `apply_damage(damage: DamageData)`，为未来怪物与 AI 队友铺好兼容路。
  - `DamageData`：统一“伤害快递盒”，打包伤害、击退方向、暴击、顿帧时长、震屏强度和来源阵营。
  - `Hitbox`（矛）与 `Hurtbox`（盾）：矛在挥剑瞬间打开并用 `_hit_hurtboxes` 名单做**单次挥砍去重**（防贴脸连扣多帧血）；盾用 `invincible` 开关一键实现翻滚无敌帧。
  - `Interactable`：万能 `E` 键交互插槽。
- **3. 具体内容层**（`entities/`、`world/`、`ui/`）→ 主角、木桩、草丛、石碑、场景、HUD，彼此不写死硬引用（拒绝 `get_node("../HUD")` 式面条代码）。

### 3.3 左键砍中木桩的全链路（0.05 秒闭环）
1. **输入翻译**：左键 → `InputMap` 翻译为 `attack_melee` → 主角打包 `DamageData` 并开启挥剑。
2. **矛碰盾**：`MeleeHitbox`（层 4）扫到木桩 `Hurtbox`（层 7），去重记录防止多帧重复伤害。
3. **个体结算**：`Hurtbox` 校验无敌帧与 `CombatActor.is_hostile_to()` 阵营 → 扣血 → 触发木桩自身闪白、摇晃与血条变化。
4. **全场广播**：命中后通知 `GameFeel` 顿帧，并通过 `EventBus` 喊出震屏与飘字，相机和飘字系统各自响应。

### 3.4 重点补强：局部信号 vs 全局信号（`EventBus`）
> **本次学习关键纠偏记录**：在“镇上新增铁匠与铁匠铺门按 `E` 交互”的思考题中，用户正确判断出“无需修改 `player.gd`”，但最初误以为按 `E` 是通过 `EventBus` 全局信号通知目标。经补充图解后已彻底理清二者边界：

- **为什么不能用全局大喇叭（`EventBus`）触发具体个体交互？**
  如果铁匠、房门、石碑都监听同一个全局按 `E` 信号，玩家按一次 `E` 全场物体就会同时串台触发！
- **实际 3 步局部信号接力**：
  1. 主角雷达只锁定**离自己最近的 1 个** `Interactable`，按 `E` 时只调用它的 `trigger_interact(self)`；
  2. 该 `Interactable` 发射**定义在自己节点上的局部信号** `signal interacted(interactor)`；
  3. 只有绑定了这个子节点的父物体（如 `vista_stele.gd` 里的 `interactable.interacted.connect(_on_interacted)`）会醒来响应；醒来后如需弹出全屏 UI，再由它拿起 `EventBus` 大喇叭通知 HUD。
- **项目内同类局部信号案例**：`CombatActor.damaged`（只让挨打的那一只木桩晃动）、`Hitbox.hit_landed`（只通知挥剑者自身触发顿帧）。
- **已掌握的制作人判断口诀**：
  - **只影响这一个具体个体**（这扇门 / 这只木桩 / 这个铁匠）→ **局部信号（一对一对讲机）**；
  - **跨模块通知全场唯一总管**（相机 / HUD / 全局锁 / 音效）→ **全局 `EventBus`（校园大喇叭）**。

### 3.5 已沉淀的“指挥 AI 高频词典”
- `按动作名解耦进 InputMap`
- `划清 2D 物理碰撞层（挡路 / 攻击 / 受击 / 交互分离）`
- `单体内部走节点局部 signal，跨模块通知 UI/相机走 EventBus`
- `走统一 CombatActor + Hitbox/Hurtbox + DamageData 伤害包 + Faction 阵营`
- `弹窗打开时通过 GameState.is_modal_open 锁住角色操作`

---

## 四、第 2 节学习内容完整复盘（已掌握）

### 4.1 空间立体感：脚底小碰撞体 + `Y-Sort` 遮挡
- **`Y-Sort` 铁律**：地图容器 `Entities` 开启 `y_sort_enabled = true`，引擎按每个物体原点（统一锚定在脚底）的 `Y` 坐标排序，脚更靠下（`Y` 更大）的画在前面。
- **小脚底圆防卡壳**：主角 `BodyCollision` 半径仅 `6.5px`，松树脚底碰撞半径仅 `9px`，才能顺滑绕到树冠背后形成前后遮挡。
- **核心边界区分**：**脚底挡路碰撞（`BodyCollision`）≠ 全身受击箱（`Hurtbox`）**。前者只管走路不卡墙，后者贴合上半身（`CapsuleShape2D`）确保战斗判定公平。

### 4.2 立体跳跃：2D 伪 Z 轴跳跃（真身留地，皮囊升空）
- **为什么不能直接改真实 `position.y`？** 直接减真实 `Y` 会导致角色原地起跳时 `Y-Sort` 错乱（瞬间闪现到树后），靠近悬崖甚至会撞死在北侧空气墙上。
- **正确拆法**：`Player` 根节点、脚底碰撞与 `GroundShadow` 永远贴地运行；用虚拟 `z_height / z_velocity / z_gravity` 驱动 `VisualPivot.position.y = -z_height`，同步缩放淡化地面影子 + 起跳/落地挤压拉伸（`_squash_scale`）+ `0.12s` 跳跃输入缓冲（`_jump_buffer_timer`）。

### 4.3 动作丝滑与救命：有限状态机 + 翻滚取消 + 耐力迟滞锁
- **四态有限状态机（`ActionState`）**：`LOCOMOTION / DODGE / CHARGING / ATTACK` 四个互斥房间，消灭多布尔开关组合出的“边滚边蓄力”鬼畜 Bug。
- **翻滚取消后摇（Action Cancel）**：在出刀或蓄力时按翻滚，`_try_start_dodge()` 立刻强制 `melee_hitbox.end_swing()` 关刀、清缓冲、切入 `DODGE` 并开启 `hurtbox.invincible = true`（`0.24s` 翻滚含 `0.21s` 无敌帧）。
  - **武器厚重感进阶取舍**：轻剑可“全阶段随时翻滚取消”保丝滑；未来做大剑等重武器时，可改为**“仅允许后摇（Recovery）阶段翻滚取消”**，兼顾沉重感与不发呆。
- **`Shift` 接疾跑与耐力迟滞锁**：`Left Shift` 翻滚结束若仍按住无缝切 `_is_sprinting = true`；鼠标侧键 `dodge_only` 传 `false` 永不接疾跑。耐力耗空触发 `_stamina_exhausted` 迟滞锁，必须回满到 `18.0` 才解锁，防止耐力在 `0` 附近反复抽搐切换跑/走。

### 4.4 左键双义时间轴 + 单刀时间片 + 打击感四件套（Juice）
- **左键双义分界**：`< 0.16s` 松手打轻击三连（含 `_combo_buffered` 预存下一刀与 `0.52s` 连招重置窗）；`>= 0.16s` 进 `CHARGING`（保留 34% 慢走微调）；满 `0.55s` 满蓄打必暴击重斩，半途松手温和降级为轻击不吞操作。
- **一刀三段时间片**：前摇（Startup）→ 生效（Active，仅此窗口开 `MeleeHitbox` 并加前冲位移）→ 后摇（Recovery，可翻滚取消）。
- **打击感四件套**：
  1. **防死锁全局顿帧（`GameFeel`）**：降 `Engine.time_scale` 至 `0.06`，并用 `PROCESS_MODE_ALWAYS` + **真实世界毫秒时钟 `Time.get_ticks_msec()`** 控制恢复与叠加，根治 `time_scale = 0.0` 冻死引擎计时器的永久卡死 Bug；
  2. **方向性震屏（`FollowCamera`）**；
  3. **受击闪白 + `TRANS_ELASTIC` 弹性摇晃（`TrainingDummy`）**；
  4. **普通/暴击分级飘字**。

### 4.5 第 2 节实战题复盘与新增“指挥 AI 高频词典”
- **实战表现**：2 题全部精准命中核心——一眼揪出 `Engine.time_scale = 0.0` 冻死 `create_timer()` 导致游戏永久卡死的底层死锁，并准确将“黏手/吞键/躲不开”拆解为**输入缓冲**与**取消后摇**两大机制。
- **新增指挥 AI 高频词典**：
  - `脚底锚定原点 + 小脚底碰撞圆 + Y-Sort（与全身 Hurtbox 分离）`
  - `2D 伪 Z 轴跳跃（根节点贴地、VisualPivot 抬升、阴影缩放 + 跳跃输入缓冲）`
  - `四态有限状态机（ActionState 互斥）+ 仅后摇/全程翻滚取消后摇（Action Cancel）`
  - `延长连招输入缓冲窗口与连招重置窗，缩短后摇 Recovery 时长`
  - `顿帧走 GameFeel 真实时钟（Time.get_ticks_msec），严禁依赖受 time_scale 影响的 create_timer`
  - `耐力力竭迟滞锁（耗空后回满到阈值再解锁），防边界鬼畜抖动`

---

## 五、第 3 节学习内容完整复盘（已掌握 · 基础三部曲毕业）

### 5.1 数据驱动思维（`.tres`）与静态/动态红线
- **1 份模板 × N 张卡片**：用继承 `Resource` 的数据脚本（如 `WeaponData`、`ChestData`、`EnemyData`）定字段，每加新内容只新建 `.tres` 纯数据卡，核心逻辑代码零改动，杜绝 `if/elif` 硬编码垃圾山。
- **静态 vs 动态红线**：
  - **只读出厂说明书 → `.tres`**（满血、伤害、贴图、词条，运行期绝不改写）；
  - **玩家玩出来的动态痕迹 → `GameState.world_flags` / 本地存档 JSON**（每只宝箱凭唯一 `chest_id` 记状态，切图和开新档绝不串台）。

### 5.2 AI 生图素材零痛感换皮工作流
- 依托 `PixelArtFactory.load_or_fallback()`（及后续 `SpriteFrames`/`TileSet`），玩法开发与 AI 美术并行不互相卡死。
- **美术总监 4 条验图铁规**：① 像素颗粒统一（防 Mixels，死守 `32×32` 地块与 `64×64` 角色基准，禁用大图强缩）；② 脚底/底座锚点固定以对齐 `Y-Sort` 与阴影；③ 动作帧瘦身（4 帧移动 + 2~3 帧攻击定格，特效交给 Godot）；④ 放大排查抠图 1px 绿/粉杂边。

### 5.3 五段式制作人防翻车工单
- 下达新系统需求的标准模板：**① 玩法目标 → ② 架构与 `.tres` 落点 → ③ 状态机/信号/弹窗锁边界 → ④ 验收红线 → ⑤ 不动清单**。

### 5.4 零代码“6 步魔鬼验货法”
1. **弹窗偷动测试**（开弹窗狂按 `WASD`/左键/`Shift`，且重点验 **按 `E`/点击关闭弹窗的那一帧会不会穿透再次触发 NPC/宝箱造成套娃死循环或挥剑**，需用 `set_input_as_handled()` 吃掉输入）；
2. **狂点与中途打断测试**（连按交互/攻击、出刀中途按翻滚取消）；
3. **贴脸单刀与阵营测试**（验证去重防多帧连扣、验证 `Faction` 防友军误伤）；
4. **极值与墙角测试**（耐力归 0 防抽搐、贴悬崖墙角防穿模、数值不扣成负数）；
5. **空状态重复重入测试**（已开箱/已砍完反复按 `E` 不报空指针不重复发奖）；
6. **切图与存档持久测试**（出图再进图校验 `GameState.world_flags` 记忆生效）。

### 5.5 第 3 节实战题复盘与新增“指挥 AI 高频词典”
- **已拍板设计规矩**：拾取与打造反馈确定采用 **方案 C（分级混合流）**——普通素材秒捡飘 Toast，稀有装备/关键道具弹居中展示卡并锁操作。
- **实战表现**：精准识破 `.tres` 资源内存共享会导致同款宝箱“开一个全岛集体变空且重开档不还原”的深坑，并自发写出秒捡狂按防刷与弹窗锁操作测试。
- **新增指挥 AI 高频词典**：
  - `内容配置抽成 Resource (.tres) 数据驱动，核心逻辑零硬编码`
  - `静态配置走 .tres 绝不运行期改写；动态世界进度按唯一 ID 写入 GameState.world_flags`
  - `关闭弹窗时调用 set_input_as_handled() 吞掉输入，防同帧穿透触发交互套娃或挥剑`
  - `拾取/打造按分级混合流：普通素材秒捡 Toast，稀有装备弹展示卡并锁 is_modal_open`
  - `严格对齐像素颗粒与脚底锚点，新贴图走 load_or_fallback 零改代码替换`

---

## 六、第 4 节学习内容完整复盘（已掌握）

### 6.1 大世界空间边界：室外无缝拼乐高 vs 室内黑屏切图
- **室外看景走乐高拼接**：各室外区域保持独立 `.tscn` 子场景（防 AI 改东边误伤西边），在 `island_overworld.tscn` 中敞开接缝无缝拼合，跨界用 `Area2D` 广播 `EventBus.area_changed` 浮现诗意地名。
- **室内与地洞必须走 `SceneTransition` 切独立场景**：屋子外观仅几格大，内部需容纳完整家具、铁砧与演出，内外空间比例是两套账；同时独立场景能天然隔离室外昼夜雨雪与野怪追击。
- **全岛无缝省电护栏**：敌怪离主角超过 `460px`（`distance_squared_to > 460 * 460`）立刻清空速度并 `return` 停表装死，确保全岛扩建后帧率依旧稳定。

### 6.2 敌怪状态机防死锁：独立 `RETURN_HOME`（栓狗绳返巢态）
- **边界死锁根因**：若在 `CHASE` 超出领地（`> 290px`）时直接切回 `PATROL`，下一帧 `PATROL` 又会检测到玩家仍在 `155px` 警戒圈内而切回 `CHASE`，引发每秒 60 次互切、一步不走的原地抽风 Bug。
- **正确拆法**：超距必须切入独立的 `RETURN_HOME` 状态——返巢途中屏蔽边界外的玩家仇恨，一路小跑回老窝 `_home_pos` 附近再解锁回 `PATROL`。

### 6.3 俯视角动作物理三大排雷
1. **俯视角活物必开 `MOTION_MODE_FLOATING`**：禁用 `CharacterBody2D` 默认的横版 `GROUNDED` 模式，彻底根治角色/怪物/城镇 NPC 碰撞接触时把对方当“脚下移动电梯”引发的黏附与火箭弹飞。
2. **前摇首帧提前转枪口 + 视觉红圈略大于真判定箱**：进入 `TELEGRAPH`（红圈蓄力）第 1 帧即锁定并旋转 `attack_pivot.rotation`（留足 30+ 帧让 Godot 2D 物理服务器刷新重叠缓存，消灭出刀首帧扫到旧朝向背后的幽灵伤害）；视觉红圈半径（`17.5`）比实际伤害圆（`14.0`）宽 `3.5px`，宁让玩家擦边躲过爽，绝不圈外挨打冤。
3. **闪避即销账（防同一刀尾帧补刀）**：敌方 `Hitbox` 在挥砍期间实际擦碰到正处于翻滚无敌帧（`is_dodge_evading`）的主角 `Hurtbox` 时，立刻将该 `Hurtbox` 记入本次挥砍的 `_hit_hurtboxes` 去重白名单并触发极限闪避反击窗，废掉**当前这一刀**的残余尾帧判定（下一轮新挥刀 `begin_swing()` 时再清空重置）。

### 6.4 第 4 节实战题复盘与新增“指挥 AI 高频词典”
- **实战表现**：
  - **题 1 满分排雷**：一针见血指出“室外小屋比例撑不起室内家具陈设与体验，必须切图”以及“村民留 `GROUNDED` 会在玩家瞎撞时引发黏附或弹飞”。
  - **题 2 核心命中 + 两处精准下单微调**：准确写出“提前旋转 `attack_pivot.rotation` + 红圈半径比真伤害圈宽 `3.5`”与“闪避时加入已攻击去重数组”；复盘中进一步磨尖了两处防笨 AI 误读的边界词——① 旋转时机必须明确点名**“进入前摇预警 `TELEGRAPH` 首帧”**（而非真正出刀 `ATTACK` 那一帧）；② 加去重名单的条件是**“刀光实际擦碰到翻滚中的玩家 `Hurtbox` 时，仅对本次挥砍免伤防尾刀”**（防止十米外空滚白嫖免伤，也不影响怪物下一轮正常二次出刀）。
- **新增指挥 AI 高频词典**：
  - `室外区域做独立子场景无缝拼入大世界（超距 460px 休眠），室内/洞窟走 SceneTransition 切独立场景`
  - `俯视角所有活物（主角/怪/NPC）一律设 MOTION_MODE_FLOATING，禁留默认 GROUNDED`
  - `敌怪脱战走独立 RETURN_HOME 返巢态，严禁边界处与 PATROL/CHASE 互切死锁`
  - `进入 TELEGRAPH 前摇首帧提前旋转 AttackPivot，且地面红圈半径略宽于实际 Hitbox`
  - `敌方 Hitbox 擦碰到翻滚无敌态 Hurtbox 时立刻记入本次挥砍 _hit_hurtboxes 去重名单，防残余尾帧补刀`

---

## 七、第 5 节学习内容完整复盘（已掌握）

### 7.1 装备词条零 `if` 注入：三段式「纯数据账房汇总管道」
- **严禁在 `player.gd` 硬点名装备 ID**：
  1. **出厂只读卡（`ItemData` `.tres`）**：每件装备只声明通用词条修饰字段（如 `charged_wind_wave`、`ranged_multishot_count`、`stamina_cost_multiplier`）；
  2. **单一数据源账房（`GameState.get_combat_modifiers()`）**：遍历 4 个已穿戴装备槽（`weapon / ranged / cloak / accessory`）做纯数据加总与相乘，输出唯一总账单 `_combat_mods`；
  3. **下游统一认账单**：`Player` 出招/移动与 `Tab` 装备栏词条总览读取**同一份 `_combat_mods`**，加第 50 件新装备也无需改 `player.gd`，且 UI 面板与真实战斗手感天生 100% 同步。

### 7.2 跨图任务状态机：拒绝节点局部变量“切图失忆”
- **核心边界**：独立室内（如 `blacksmith_interior.tscn`）在推门切回大世界时整棵节点树会被引擎销毁重建。任务状态机（`not_started` → `in_progress` → `completed`）必须统一写入常驻总管 `GameState.world_flags["quest_xxx"]`，既防切图失忆，又让后续 JSON 存档只需序列化 `world_flags` 即可零遗漏保存全岛动态进度。

### 7.3 多层弹窗防漏锁与防套娃护栏
- **名单制弹窗锁（`_active_modals`）**：面对“打造台上面再叠一层稀有获得卡”的多层 UI，绝不能在关单个弹窗时直接设 `is_modal_open = false`；必须按弹窗实名登记进 `_active_modals` 数组，仅当数组彻底清空时才解锁主角操作。
- **防关窗同帧穿透套娃**：开启弹窗设 `150~180ms` 防抖保护窗，关闭弹窗时调 `set_input_as_handled()` 吞掉按键，且分支选项坚持**“先关闭旧弹窗释放名单 → 再执行新弹窗/业务回调”**。

### 7.4 第 5 节实战题复盘与制作人认知突破沉淀
- **实战表现（超纲高分！）**：
  - **题 1 不仅命中核心，还主动挖出 3 层工程级深坑**：除了识破“多弹窗关一个就提前解锁角色偷跑”和“`player.gd` 千行代码继续膨胀”，制作人还一针见血点出了硬写 `if id == "xxx"` 的两大隐蔽杀手——**① 字符串拼写错误引发的“无报错静默失效 Bug”**（编译器不报错但词条暗中罢工）；**② 多处漏改引发的“面板与实际两张皮”**（只改了挥剑却漏改拉弓耗耐和 `Tab` 面板词条统计）。
  - **题 2 策划拍板**：`F` 键快捷喝药确定采用 **方案 B · 慢走举瓶 + 翻滚可打断博弈流**，并补全“读条走满才扣药防白吞”与“满血防误触”两条商业级手感护栏。
- **新增指挥 AI 高频词典**：
  - `装备词条走 .tres 字段 -> GameState 单一数据源汇总 -> 主角与 UI 共读同一份修饰账单，严禁在 player.gd 硬写装备 ID if 分支`
  - `NPC 任务状态机一律落盘进 GameState.world_flags，严禁存室内节点局部变量防切图失忆`
  - `弹窗锁采用 _active_modals 实名登记数组，严禁单弹窗关闭时直接把 is_modal_open 置 false`
  - `慢走读条动作（如喝药）加入独立 ActionState 互斥态，坚持“读条完成帧才扣消耗品”且全程允许翻滚取消`

---

## 八、第 6 节学习内容完整复盘（已掌握）

### 8.1 Boss 战核心节奏：伪装成即时动作的“4 拍回合制”
- **小怪 vs Boss 分水岭**：小怪挨刀进 `HURT` 硬直给割草爽感；Boss 若无霸体会沦为平 A 锁死的“大号沙袋”，若删硬直又不留停顿则会变“0 停顿疯狗”。
- **4 拍呼吸环**：`CHASE` 追击 → `TELEGRAPH` 红圈霸体（挨刀仅闪白与微弱后仰，绝不打断蓄力） → `ATTACK` 出招（全招走标准 `Hitbox`，每一招都能触发玩家极限闪避子弹时间） → `RECOVERY` 破绽领奖窗（固定喘息 0.40~0.68s 留给玩家输出或按 `F` 喝药）。
- **双层 Boss 血条**：顶层红条瞬扣 + 底层亮白残血追赶条（`_boss_lag_fill`）延迟消融，直观放大爆发爽感。

### 8.2 Boss 聪明选招三件套与半血插队狂暴
- **距离分桶打底分**：贴脸优先近战重锤/共鸣环，中远距优先地脉荆棘刺，杜绝隔空拍巴掌。
- **事不过三防复读（`_same_move_streak`）**：刚用过 1 次的招式权重 `×0.45`，连用 2 次的招式第 3 次前权重直接清 `0`，消灭复读机。
- **半血狂暴插队立威（`_pending_enrage_nova`）**：血量首次跌破 `50%` 强制插队释放共鸣环震飞贪刀玩家，且地刺升格三叉扇形、共鸣环追加外圈 6 根延迟地刺形成内外双拍节奏。

### 8.3 读条消耗品扣费红线 & 跨区块“先上户口再定坐标”排雷
- **读条扣费红线**：`ActionState.DRINKING` 前置先拦满血与空药防误触；按下 `F` 首帧绝不扣药，仅在 `0.55s` 读条完成帧一手扣药一手回血，途中翻滚/挨打/开弹窗打断绝不白吞药。
- **无缝大世界跨区块瞬移坑**：`PineValleyChunk` 全局偏移 `(+960, +128)`。动态生成地刺/投射物/粒子时，若在 `add_child` 入树前就赋 `global_position`，孤儿节点会把它当局部坐标存下，入树后再叠加 `+960` 飞出地图！铁律：**永远先 `add_child` 入树上户口，再赋 `global_position` 定世界坐标**。

### 8.4 第 6 节实战题复盘与新增“指挥 AI 高频词典”
- **实战表现（98 分高分毕业！）**：
  - **题 1（给 AI 下单题）**：精准命中霸体防锁死、权重 `×0.45` / 事不过三归零衰减、以及先 `add_child` 再赋 `global_position` 根除区块偏移叠加（复盘微调主语精确到“水泡投射物”并补齐“按距离分桶 + 招后留 `RECOVERY` 窗”）。
  - **题 2（策划拍板）**：果断拍板 **方案 A（魂系篝火刷新流）**，一针见血指出方案 B 会导致后期草药枯死与神装无怪可试刀，并顺带获得存档轻巧零膨胀的架构红利。
- **新增指挥 AI 高频词典**：
  - `Boss 采用蓄力/出招霸体（挨打只闪白微退不切 HURT），招后必留独立 RECOVERY 破绽窗`
  - `Boss 选招按距离分桶设权重，并加 _same_move_streak 防复读衰减（用1次×0.45、连用2次清零）；阶段转场用插队旗标强放立威大招`
  - `可打断读条消耗品前置拦满血与空库，坚持读条完成帧才扣物品，中途翻滚或受击打断绝不吞药`
  - `无缝区块内动态生成投射物/地刺/特效，必须先 add_child 入树，再赋 global_position 防叠加区块偏移`

---

## 九、第 7 节学习内容完整复盘（Phase 1 封箱毕业课 🎉）

### 9.1 2D 昼夜光影三层隔离 + `BLEND_MODE_ADD` 加色破夜
- **空间与图层结界（绝不误伤血条与室内）**：
  - `CanvasModulate` 仅挂在室外 `IslandOverworld` 下 → 推门进独立室内（`BlacksmithInterior`）天然隔绝室外黑夜，室内恒保红炉暖光；
  - `TestHud` 位于独立 `CanvasLayer`（Layer 10）→ `CanvasModulate` 管不到独立画布层，无论室外多黑，血条、药瓶、对话框与存档菜单永远 100% 原色清晰。
- **加色混合破夜（`CanvasItemMaterial.BLEND_MODE_ADD`）**：给港镇路灯光晕、屋窗暖光与松林萤火虫挂加色材质，暖光直接光学叠加在月夜蓝底片上而非被乘暗，零复杂阴影开销做出清透吉卜力夜景。

### 9.2 “一管两用”同源管道：篝火小憩 & 精确坐标读档 + `Esc` 关窗余震锁
- **篝火与读档同源（`custom_spawn_pos` + `SceneTransition`）**：依托方案 A（普通小怪/草丛不进 `world_flags`，关键里程碑全进 `world_flags`），观海长椅小憩只需记下当前坐标 `set_custom_spawn(pos)` → 切时段 → 调 `SceneTransition` 0.2s 淡入淡出重载大世界，就能零重复代码同时完成“回满状态 + 刷活小怪草丛 + 保留宝箱与已净化树精”；读取 3 槽 JSON 存档（含铁匠铺室内存档）走完全同一根管道。
- **`Esc` 150ms 关窗余震锁（`was_modal_closed_recently(150)`）**：`GameState._close_modal()` 记录关窗毫秒时间戳，确保按 `Esc` 关闭背包/对话/打造台时，同帧绝不会穿透再次呼出暂停存档菜单。

### 9.3 JSON 存档两大隐形炸弹：只存动态 ID + 反序列化洗类型
- **只存动态状态与 ID，绝不把 `.tres` 静态属性写死进存档**：存档只记坐标、血量、时段、物品 ID/数量与 `world_flags`，读档后按 ID 回查最新 `.tres` 说明书，确保未来做数值平衡补丁时老存档自动同步新版属性。
- **反序列化强类型洗数据**：`JSON.parse_string()` 返回的数组永远是无类型 `Array`、数字永远是 `float`。读档严禁直赋给 `Array[String]`（会直接爆 `Trying to assign "Array" to "Array[String]"` 崩溃），必须先 `.clear()` 再逐项 `append(str(v))`，并将背包数量 `int(round(float(v)))` 洗回纯整数。

### 9.4 第 7 课新增“指挥 AI 高频词典”
- `室外昼夜用 CanvasModulate 挂大世界节点（天然隔离独立室内与 CanvasLayer HUD），夜景路灯/屋窗/萤火挂 CanvasItemMaterial.BLEND_MODE_ADD 加色材质破夜`
- `长椅篝火小憩与跨图精确读档共用 GameState.set_custom_spawn + SceneTransition 重载管道，普通怪/草丛自然刷新，里程碑走 world_flags 持久保留`
- `JSON 存档只序列化动态进度与物品 ID（绝不固化 .tres 静态数值）；反序列化必须逐项 append(str()) 洗进强类型 Array[String]，数量转 int(round(float()))`
- `同键双义（如 Esc 既关子弹窗又开暂停菜单）在 _close_modal 记时间戳并加 150ms was_modal_closed_recently 冷却，防关窗同帧套娃弹起`

> **架构扩展加餐（逐句立绘表情沉淀 · 不单开课，直接入高频词典）**：
> - `数据粒度升级必须向后兼容：单句同时支持旧纯字符串与新字典对象，缺失字段由顶层默认配置自动兜底，不破坏老调用`
> - `热插拔差分资源走多级优雅降级（特定表情真图 → 该角色默认真图 → 程序占位图），缺图绝不报错或穿帮退回占位图`
> - `UI 演出按变更粒度拆动效：首次登场或切换主体（换人）播入场动画，同一主体更新属性（换表情）原地 0px 无缝瞬切`

### 9.5 第 7 课留档实战题（供新会话开场无缝复盘）
> [!NOTE]
> **给新会话接手 AI 的交接提示**：制作人已学完第 7 课并切换至新会话。若制作人在新会话首轮直接回复 `1、... 2、...`，即为回答下方两题，请先按“复盘 3 铁律”轻量复盘并同步勾选结课，再按其第 2 题拍板直接规划/开工 **Phase 2（海风崖道 & 幽蓝海蚀洞窟）**！
> - **实战题 1（AI 方案挑刺题）**：偷懒 AI 提出：① 存档时把穿戴装备的攻击力/省耐等属性全写进 `save_slot_1.json`，读档直接 `unlocked_equipment = json_data["unlocked_equipment"]`；② 给「海风崖道」做夜景时，直接在 `TestHud` 顶层盖一张半透明深蓝 `ColorRect` 压暗屏幕。请揪出这其中的 **3 个翻车隐患**。
> - **实战题 2（Phase 2 空间与夜景拍板题）**：第 4 区「海风崖道（半崖半浅滩 + 搁浅古船）」与「幽蓝海蚀洞窟（地下荧光迷宫 + 巨钳蟹精英怪）」选哪种空间架构？**A（推荐 · 无缝 + 切图混合流）**：海风崖道无缝拼在月牙港镇外侧共享室外昼夜与长椅刷新，海蚀洞走 `SceneTransition` 切独立地下场景隔离室外太阳恒保幽蓝荧光暗境；**B（全塞进室外大图）**：洞窟也直接画在室外大地图角落跟着太阳大中午亮堂堂。

---

## 十、下一步待推进（新会话直接从这里无缝续接 · Phase 2 启航 🚀）

> [!IMPORTANT]
> **🏆 Phase 1 首版 MVP（Step A + Step B + Step C）与基础进阶 7 课已全部圆满封箱！新会话可直接进入 Phase 2！**
> - **Phase 1 已完整闭环（全量无头校验零报错）**：
>   - `风鸣悬崖 + 松林溪谷 + 月牙港镇` 106×18 无缝整岛 + `红炉铁匠铺`独立室内 + 巴尔多支线 + 三大词条神装 + `Tab` 四槽装备栏；
>   - `古林祭坛` 苍苔树精多招式霸体 Boss + 顶部残血白条血条 + `F` 键慢走博弈喝药 + 割草真掉松林草药与玛尔塔熬药补给 + 玩家左上角实时血量；
>   - 四时段昼夜光影（清晨/午后/晚霞/星夜 + 夜景路灯屋窗暖光 + 萤火虫 + 星夜神殿青光）+ 悬崖/码头双观海长椅方案 A 篝火小憩 + 正式 `Esc` 暂停与 3 槽位本地 JSON 存档读档。
> - **新会话 Phase 2 推荐推进节奏**：
>   1. **Phase 2 · Step 1（第 4 区：海风崖道 + 幽蓝海蚀洞窟 & 巨钳蟹精英怪）**：无缝向东北扩建半崖半海浅滩与搁浅古船，崖壁入口走 `SceneTransition` 切入独立地下荧光海蚀洞窟，实装发光晶簇谜题与「巨钳蟹精英怪」（实战验收第 6 课霸体/防复读/先入树再设坐标！）；
>   2. **Phase 2 · Step 2（第 5 区：云端白石星陨神殿 & 终局多阶段大 Boss）**：跨海古桥通向终局白石神殿、星蓝魔导机关、多阶段终极 Boss 与通关收束；
>   3. **并行 AI 美术换皮线（四阶半自动人工过审入库）**：全项目 `PixelArtFactory` / `PixelArtTown` / `PixelArtBoss` 与观景石碑弹窗已 100% 接通 `load_first_or_fallback()` 热插拔插槽；鉴于 Codex 内置生图并非 `2.6 Sunburst`，阶段 ① 改为「AI 写 Prompt → 制作人在 ChatGPT 网页端用 `GPT Image 2.6 Sunburst` 手动抽卡放入 `art_workbench/01_candidates/`」，按需经阶段 ①.5（`NB3` 精修/拆层/提透明）后，再由 AI 跑本地脚本全自动整理像素成品到 `02_staged/`，**严禁未经制作人签字直接写入 `res://assets/`**！

---

## 十一、AI 生图与素材整理规范（ChatGPT 2.6 Sunburst + NB3 + 本地 AI 脚本协作版）

> [!CAUTION]
> **给所有协助美术整理与入库的 AI Agent（Antigravity / Codex 等）的最高红线禁令：**
> 1. **严禁未审直塞 `res://assets/`**：未经制作人明确审图拍板并下达“入库”指令，**绝对禁止**将任何刚生成或刚整理好的图片直接写入或覆盖 `res://assets/`！
> 2. **严禁误用 Codex 内置生图充当 `2.6 Sunburst`**：Codex 内置生图工具底层仍为旧版 `gpt-image-2`，**并非 `GPT Image 2.6 Sunburst`**；首版定审美底图一律由制作人在 **ChatGPT 网页端（`GPT Image 2.6 Sunburst`）** 手动抽卡产出，AI 负责提前出精准 Prompt 卡片与后续全自动精修/像素化整理。
> 3. **必须严格执行下方“半自动四阶审核入库流”**：所有候选图与待检成品一律先落在项目根目录的隔离工作台 `art_workbench/`（根目录已配置 `.gdignore`，Godot 引擎完全忽略此目录，不会触发资源导入卡顿或产生 `.import` 垃圾）。

### 11.1 半自动四阶审核工作流（网页 Sunburst 抽卡 → 按需 NB3 精修 → 脚本像素整理 → 终检入库）

| 阶段 | 执行主体 | 落地目录 | 职责与执行边界 | 人工放行关卡 |
| :---: | :---: | :--- | :--- | :--- |
| **阶段 ①**<br>**网页抽卡选秀** | **AI 出 Prompt 卡**<br>+<br>**制作人网页手动抽卡** | `art_workbench/01_candidates/<类别>/` | ① 代码 AI 读取本章尺寸/锚点与概念图，输出**即拷即用的英文 Prompt 卡片 + 参考图清单**；<br>② 制作人在 **ChatGPT 网页端**（切至 `GPT Image 2.6 Sunburst`）附参考图手动抽卡，只把看顺眼的原图保存进 `01_candidates/<类别>/`（清晰命名，如 `blacksmith_portrait_v01.png`）。 | 🛑 **暂停点 1**：制作人肉眼选出最美候选编号，告知 AI 进入下一步（单张已满意可跳过 ①.5 直进阶段 ②）。 |
| **阶段 ①.5**<br>**按需精修派生**<br>*(可选)* | **Nano Banana 3 (NB3)** | `art_workbench/01_candidates/<类别>/`<br>*(加 `_nb3` 后缀)* | 仅针对需要**局部纠偏门窗/烟囱坐标**、**拆 3～5 层视差透明 PNG**、**Hex 精准换色/派表情与开关差分**或**原样提原生 RGBA 透明底**的资产，喂入制作人选中的底图加工（详见 [NB3与Sunburst美术分工指南.md](docs/NB3与Sunburst美术分工指南.md)）。 | 🛑 **复核精修稿**：确认坐标/去背/差分无漂移后进入阶段 ②。 |
| **阶段 ②**<br>**全自动像素整理** | **本地 AI 脚本**<br>*(Antigravity / Codex)* | `art_workbench/02_staged/<与 assets 一致的子路径>` | **此阶段保持 100% 自动化**：制作人只需点名待整理原图，AI 自动执行本地图像处理脚本（Python/Pillow 等），严格按 **11.2 后处理硬指标** 与 **11.3 精确尺寸/锚点坐标** 完成网格对齐下采样、去背/Alpha 二值化、Despill 清溢色与脚底/门窗锚点对齐，输出与最终 `res://assets/` 同路径同名的标准 PNG（可附带锚点标尺预览图）。 | 🛑 **暂停点 2**：制作人二次放大复检 `02_staged/` 像素成品（查像素颗粒、描边、1px 杂边、门窗/脚底坐标）。 |
| **阶段 ③**<br>**终检签字入库** | **制作人拍板**<br>*(本人或授权 AI 复制)* | `res://assets/...` | 仅当制作人复检 `02_staged/` 无误并亲自复制（或明确下达“将某某成品拷入 `res://assets/`”指令）后，成品才正式进入游戏热插拔插槽；Godot 依靠已接通的 `load_first_or_fallback()` 零改代码即刻生效。 | ✅ **按 F5 真机验收**：未入库或回退删图时，程序像素占位图自动 100% 兜底。 |

---

### 11.2 视觉定调锚点与 `2.6 Sunburst` → 真像素 PNG 整理硬指标

1. **最高色彩与画风锚点（生图前必读参考图）**：
   - 生图与调色前先读取 [concept_cliff_vista.jpg](file:///f:/Godot/Godot%20Project/第三个游戏项目-开放世界rpg/docs/concept/concept_cliff_vista.jpg) 与 [concept_island_overview.jpg](file:///f:/Godot/Godot%20Project/第三个游戏项目-开放世界rpg/docs/concept/concept_island_overview.jpg)。
   - 风格锁定：**32-bit 清透日式西幻像素风 + 吉卜力自然暖阳通透感**（参考《风来之国》《星之海》），低饱和克制配色，**坚决杜绝高饱和荧光塑料盆景感、Q 版大头比例与欧美暗黑写实油画风**。
   - **跨批次一致性**：每类先抽出的第一张定稿（如铁匠铺外观、主角正面定妆照）应作为后续同类别抽卡的视觉参考图（Style Reference），防止不同批次拼凑割裂。
2. **统一比例、受光与 1px 硬描边**：
   - 人形主角与 NPC 统一 **3 ~ 3.5 头身修长比例**；场景光源统一**左上角柔和暖阳**。
   - 所有独立建筑、树木、角色、怪物、道具与图标外轮廓统一采用 **1px 深暖紫褐实色硬像素描边（`#231c24` ~ `#1e2024` 系）**，严禁无描边融进地面或纯黑死硬锯齿。
3. **背景色与去背红线（已统一拍板方案 B 透明底破框立绘！）**：
   - **NPC 对话半身立绘（`128×160` 竖版透明底，破框贴齐对话框底沿）**：采用**方案 B · 透明底破框半身立绘**！抽卡时必须使用**纯中灰或纯洋红单色背景 + 中性柔和受光**（避免过强单侧环境背光贴在不同地图上违和），**左右双肩与手部道具严禁被画框裁切**，下身自然延伸至画布底边 `y=160` 以贴齐对话框底框收口；选中底图后优先交 `NB3` 提原生 RGBA 透明底，再过本地脚本 Alpha 二值化与 1px `#231c24` 描边。
   - **所有需要透明底的立绘、建筑、树木、角色、怪物与图标**：生图时必须指定与主体色系无交集的纯色背景，**首选纯洋红底（`#FF00FF`）或纯中灰底**；**松树、草药、草丛、史莱姆、哥布林等含绿色主体严禁使用纯绿幕底**，防止去背误抠树叶和绿皮肤！
4. **`2.6 Sunburst` 高清图下采样与清边红线（本地 AI 脚本阶段 ② 必检）**：
   - `2.6 Sunburst` 直出大图缩回真像素目标尺寸（`32×32` / `64×64` / `96×96` / `168×148` 等）时，**严禁直接双线性糊缩或塞进超分大图导致颗粒打架（Mixels）**。
   - 必须执行：**像素网格对齐下采样（Pixel Grid Snap / Nearest 邻近采样）→ 透明区域 Alpha 二值化（`a < 128` 归 `0`、`a >= 128` 归 `255`，消灭半透明抗锯齿灰边虚影；半透明光效除外）→ 边缘溢色剥离（Despill，彻底清除洋红/粉/绿 1px 残留边）**。
   - 仅 `640×360` / `1280×720` 的**观景石碑远眺大图**免去背、可直接按 16:9 像素插画定稿。

---

### 11.3 T1 → T2 → T3 抽卡优先级、精确画布尺寸、构图锚点与热插拔插槽总表

> [!TIP]
> **渐进替换保障**：以下全部路径均已在 [pixel_art_factory.gd](file:///f:/Godot/Godot%20Project/第三个游戏项目-开放世界rpg/core/placeholder/pixel_art_factory.gd)、[pixel_art_town.gd](file:///f:/Godot/Godot%20Project/第三个游戏项目-开放世界rpg/core/placeholder/pixel_art_town.gd)、[pixel_art_boss.gd](file:///f:/Godot/Godot%20Project/第三个游戏项目-开放世界rpg/core/placeholder/pixel_art_boss.gd) 与 [test_hud.gd](file:///f:/Godot/Godot%20Project/第三个游戏项目-开放世界rpg/ui/test_hud.gd) 中接通 `load_first_or_fallback()`。**制作人每终检放行 1 张即可单独入库 1 张**，其余未换项无缝保持程序占位图。

#### 【T1 第一梯队 · 单张静态，最易出神图 & 换上质感跃升最大】

| 编号与类别 | 精确画布尺寸 | 构图方位、锚点与美术硬要求 | 终检入库目标路径（`res://assets/...`） |
| :--- | :---: | :--- | :--- |
| **T1-1. NPC 对话半身立绘**<br>*(4 位，**方案 B 竖版透明底破框**，支持逐句表情差分)* | `128×160 px` | 日式 RPG 像素透明底半身立绘（叠在对话框左侧前景，头肩破出对话框上沿、腰部底边齐平 `y=160` 贴对话框底沿；**⚠️ 左右双肩与手持物严禁被画框裁切**，头顶留 `6~10px` 呼吸余量，中性柔和暖光 + 1px `#231c24` 外描边）：<br>• `blacksmith`：豪爽壮硕大胡子铁匠「巴尔多」，皮围裙、厚重双肩、右肩扛钢头锻锤；<br>• `merchant`：热情杂货摊大婶「玛尔塔」，暖红头巾、蓝绿围裙、怀抱一把松林草药；<br>• `fisherman`：海港老渔夫「阿海伯」，深蓝渔夫帽、灰白大胡须、明黄防水海风衣；<br>• `sailor`：阳光见习水手「小洛」，红帽、蓝白海魂衫与领巾，朝气挥手或叉腰。 | **默认立绘**：<br>`res://assets/portraits/blacksmith.png`<br>`res://assets/portraits/merchant.png`<br>`res://assets/portraits/fisherman.png`<br>`res://assets/portraits/sailor.png`<br>**可选表情差分**（缺省自动兜底默认立绘）：<br>`res://assets/portraits/<id>_<expression>.png`<br>*(如巴尔多：`blacksmith_laugh.png` / `blacksmith_worried.png` / `blacksmith_surprised.png` / `blacksmith_serious.png`)* |
| **T1-2. 观景石碑远眺大图**<br>*(2 张，16:9 横版风景，不抠透明)* | `640×360 px`<br>或 `1280×720 px` | 高精横版像素风景宽屏画（缺省自动显示原 `docs/concept/*.jpg`，入库同名图后自动优先替换）：<br>• `windsong_cliff`：风鸣悬崖野花高坡，俯瞰松林溪谷、红瓦月牙港镇与云端白石神殿；<br>• `crescent_harbor`：月牙港镇东码头与渔船视角，回望热闹港镇集市、西侧松林与悬崖。 | `res://assets/vistas/windsong_cliff.png`<br>`res://assets/vistas/crescent_harbor.png`<br>*(亦支持 `.webp` / `.jpg`)* |
| **T1-3. 港镇建筑与松树**<br>*(3/4 俯视独立单图，透明底)*<br>**⚠️ 严格对齐门窗/烟囱代码坐标** | • 铁匠铺 **`168×148`**<br>• 酒馆 **`156×140`**<br>• 民居 **`124×116`**<br>• 松树 **`64×80`** | **方位坐标锁（对齐 [crescent_harbor_chunk.gd](file:///f:/Godot/Godot%20Project/第三个游戏项目-开放世界rpg/world/chunks/crescent_harbor_chunk.gd#L169-L263) 门毯/冒烟/夜窗暖光）**：<br>• **红炉铁匠铺**：墙基踩 **`y=140`**（下留 `8px` 石阶余量）；红瓦斜顶；**偏左发光红炉大窗（中心 `x≈50, y≈102`）**、**偏右可进拱形大门与铁锤招牌（中心 `x≈112, y≈118`）**、**右上屋顶粗壮石烟囱（烟口 `x≈134, y≈10`）**；<br>• **海风酒馆**：墙基踩 **`y=134`**；海蓝瓦白墙木构；**正中木门与红白遮阳篷（`x=78`）**、**左右对称暖窗（`x≈48` 与 `x≈108, y≈88`）**；<br>• **港湾红瓦民居**：墙基踩 **`y=110`**；红褐瓦白墙；**偏左木门（`x≈43`）+ 偏右花箱窗（`x≈80, y≈83`）**；<br>• **松林大树**：3 层清透松冠，**树干底部严格踩在 `y=74`**（居中 `x=28..36`，对齐脚底阴影与 `Y-Sort`）。 | `res://assets/sprites/buildings/blacksmith_shop.png`<br>`res://assets/sprites/buildings/sea_breeze_tavern.png`<br>`res://assets/sprites/buildings/harbor_cottage.png` *(支持 `_0/_1`)*<br>`res://assets/sprites/nature/pine_tree.png` |
| **T1-4. 核心装备与素材图标**<br>*(9 个，透明底，高辨识度剪影)* | `32×32 px` | 四周留 `2~3px` 呼吸边距 + 1px 深色外描边，高频亮相于稀有获得卡、打造台与 `Tab` 装备栏：<br>• 采集/消耗：`pine_herb`（松林草药）、`blue_crystal_ore`（发光蓝晶矿）、`healing_potion`（红药剂瓶）；<br>• 探索/Boss 装备：`sea_breeze_blade`（海风轻剑）、`ancient_tree_charm`（古树护符）、`treant_heart_ring`（苍苔木心指环）；<br>• 铁匠铺三大神装：`gale_cleaver_blade`（青白风刃裂空剑）、`tide_triple_bow`（蓝晶三连猎弓）、`zephyr_stride_cloak`（青金镶边疾风斗篷）。 | `res://assets/icons/pine_herb.png`<br>`res://assets/icons/blue_crystal_ore.png`<br>`res://assets/icons/healing_potion.png`<br>`res://assets/icons/sea_breeze_blade.png`<br>`res://assets/icons/ancient_tree_charm.png`<br>`res://assets/icons/treant_heart_ring.png`<br>`res://assets/icons/gale_cleaver_blade.png`<br>`res://assets/icons/tide_triple_bow.png`<br>`res://assets/icons/zephyr_stride_cloak.png` |

> **可选 T1 港镇烟火与室内摆件插槽**（已全部接通，随缘补充）：
> - 杂货摊 `76×60`（底 `y=54`，0=红白篷蔬果 / 1=蓝白篷海产）：`res://assets/sprites/buildings/market_stall_{0,1}.png`
> - 广场喷泉 `76×68`（底 `y=62`，2 帧水花或单图）：`res://assets/sprites/props/fountain_{0,1}.png` / `fountain.png`
> - 蓝晶矿簇 `42×40`（底 `y=37`）：`res://assets/sprites/props/ore_vein.png`、`ore_vein_depleted.png`
> - 路灯 `24×56` / 渔船 `76×38` / 观海长椅 `48×28`：`res://assets/sprites/props/{harbor_lamp, harbor_boat, bench}.png`
> - 室内红炉 `80×74` / 铁砧 `44×36` / 武器架 `56×48`：`res://assets/sprites/interiors/{red_furnace_lit_0..1, red_furnace_dim_0..1, forge_anvil, weapon_rack}.png`

---

#### 【T2 第二梯队 · 少量关键定格帧（必须先定妆 1 张过审再拓帧）】

| 编号与类别 | 精确画布尺寸 | 构图方位、锚点与美术硬要求 | 终检入库目标路径（`res://assets/...`） |
| :--- | :---: | :--- | :--- |
| **T2-5. 红斗篷旅人主角**<br>*(先抽 1 张正面定妆照锁死审美！)* | `64×64 px` | **3.5 头身修长比例（人物净高 `42~44 px`，双脚靴底严格踩在 `y=54`，水平居中 `x=32`）**；红褐色金边斗篷、亚麻束腰衣、深色靴子、肩背长剑。<br>• **严禁一口气硬生几十帧！**先只抽 1 张正面站立定妆照过审，再分批拓 `dir ∈ {down, up, side}`（`side` 统一朝右，朝左由代码 `flip_h` 镜像）；<br>• 姿态与帧数：`idle`(2帧)、`walk`(4帧)、`sprint`(4帧前倾大飘披风)、`attack`(1帧挥剑定格，刀弧归引擎)、`aim`(1帧举短弓)、`drink`(2帧慢走举红瓶)、`roll`(1帧收身翻滚)。 | **序列帧优先**：`res://assets/sprites/player/player_<dir>_<pose>_<frame>.png`<br>**单帧定格兜底**：`res://assets/sprites/player/player_<dir>_<pose>.png`<br>*(如先只放 `player_down_idle.png` 亦可直接站立试妆！)* |
| **T2-6. 苍苔树精小 Boss & 4 镇民小人** | • Boss **`96×96`**<br>• NPC **`64×64`** | • **古林守卫树精**：**盘根双足底边踩在 `y=84`**（居中 `x=48`），厚重古木躯干 + 胸口发光符文 + 苍苔树冠；最少只需 `idle` / `telegraph_slam`（高举右臂蓄力）/ `attack_slam`（双臂猛砸）/ `cast`（张臂引荆棘）3~4 张静态关键帧，狂暴红纹版与 `dormant`/`walk` 为可选增强；<br>• **城镇 4 位 NPC 地图小人**：脚底踩 `y=54`，单张静态或 2 帧 `idle/walk` 均可。 | **Boss**：`res://assets/sprites/enemies/treant_boss_<pose>.png`<br>*(支持 `_<frame>` 及半血狂暴 `_enraged` 变体，`<pose> ∈ {dormant, idle, walk, telegraph_slam, attack_slam, cast}`)*<br>**NPC**：`res://assets/sprites/npcs/<npc_id>_{idle,walk}_{0,1}.png` 或单张 `<npc_id>.png` |

---

#### 【T3 第三梯队 · 垫后随缘换（现有程序底砖与 T1 精绘建筑本身已很协调）】

| 编号与类别 | 精确画布尺寸 | 构图方位、锚点与美术硬要求 | 终检入库目标路径（`res://assets/...`） |
| :--- | :---: | :--- | :--- |
| **T3-7. 林地小怪、野外交互物与无缝地砖** | • 小怪 **`48×48`**<br>• 地砖 **`32×32`** | • **林地小怪**（脚底踩 `y=42`）：苔藓史莱姆（2帧或单帧/姿态）与林地哥布林（`walk` 4帧，其余 2帧或单帧），姿态 `idle / walk / telegraph / attack`；<br>• **野外交互物**（透明底）：石碑 `48×64`(底`y=58`)、宝箱 `36×32`(底`y=29`)、草丛 `32×32`、共鸣水晶 `36×48`(底`y=44`)、石块 `36×28`、木桩 `48×52`；<br>• **地面无缝瓦片**：`32×32 px` **必须通过 `3×3` 平铺测试确认四边零接缝网格线**，保持低饱和柔和明度衬托前景角色。 | **小怪**：`res://assets/sprites/enemies/{moss_slime, forest_goblin}_<pose>[_<frame>].png`<br>**交互物**：`res://assets/sprites/props/{vista_stele[_lit], chest_{common,rare}_{closed,open}, bush_{full,cut}, crystal_switch_{off,on}, training_dummy}.png`、`nature/cliff_rock.png`<br>**地砖**：`res://assets/tiles/{grass_0..3, dirt_0..2, water_0..2, cobble_0..2, pier_plank, stone_bridge, wood_bridge, cliff_edge, interior_floor_0..1, interior_wall}.png` |
