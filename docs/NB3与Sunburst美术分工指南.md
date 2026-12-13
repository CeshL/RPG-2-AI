# 《风鸣海屿》Nano Banana 3 与 GPT-Image-2.6 Sunburst 双模型美术分工指南

> [!IMPORTANT]
> **适用对象**：制作人 / 美术总监，以及后续负责生图与素材整理的 AI Agent。  
> **配套基准规范**：精确画布尺寸、像素锚点与 `res://assets/` 热插拔插槽以 [AI教学与项目进度.md](../AI教学与项目进度.md) 第十一章为准；人工审核隔离目录规矩以 [art_workbench/README.md](../art_workbench/README.md) 为准。  
> **最高红线**：未经制作人审图拍板并下达“入库”指令，**严禁将任何模型产出直接写入或覆盖 `res://assets/`**。

---

## 一、核心分工铁律（一句话记住）

> **GPT-Image-2.6 Sunburst 负责「从 0 到 1 抽神图、定审美」；**  
> **Nano Banana 3（NB3）负责「从 1 到 N 做精修、拆图层、提透明、派差分、出法线」；**  
> **本地像素后处理脚本继续负责「真像素网格对齐（Pixel Grid Snap）+ Alpha 二值化」守住像素底线。**

### 为什么必须这样分工？

| 角色比喻 | 模型 | 核心基因 | 绝对不要拿它干的事 |
| :--- | :--- | :--- | :--- |
| **概念主美 / 原画抽卡机 / 动效草图师** | **GPT-Image-2.6 Sunburst** | 极强审美、自然光影与空气纵深感、32-bit 吉卜力清透像素氛围、最多 **16 张参考图**锚定画风、**原生 2～16 帧循环 GIF**、涂鸦标注改图（Markup） | 不要拿它反复重抽微调建筑局部坐标，或硬生几十张“背景不动只改开关/表情”的差分图（极易整体微漂移） |
| **外科级修图师 / 拆层技美 / 视觉感知引擎** | **Nano Banana 3** (`gemini-nano-banana-3`) | **非破坏性局部编辑**（硬遮罩 0px 漂移）、**精确 Hex 色号换色**、**单图一键拆 3～6 层透明 PNG 并脑补遮挡背景**、**原生真 RGBA 透明通道**、**分层可编辑 SVG**、**单图直出 3D 法线/深度图**、8K 放大 | **严禁用它从零文生图定画风**（直出审美偏僵硬刻板，写实/二次元/像素底子均明显弱于 Sunburst） |

---

## 二、双模型能力全景对比

| 能力维度 | GPT-Image-2.6 Sunburst | Nano Banana 3 (NB3) | 本项目采用策略 |
| :--- | :---: | :---: | :--- |
| **从 0 到 1 审美与清透光影** | ★★★★★ | ★★☆☆☆ | **一律用 Sunburst 抽首版原图** |
| **多参考图锁整岛统一画风** | ★★★★★（最多 16 张参考图） | ★★★☆☆ | **Sunburst 挂概念图 + 首张定稿批量抽卡** |
| **指定局部修改 / 挪位防走形** | ★★★★☆（支持 Markup 涂鸦改图） | ★★★★★（对象级锁定 + 硬遮罩 0px 漂移） | **大结构调整可用 Markup；精确坐标纠偏与状态差分用 NB3** |
| **指定 Hex 色号精准改色** | ★★★☆☆ | ★★★★★ | **描边色、狂暴红纹、同模换色交 NB3** |
| **扁平图一键拆透明分层** | 不支持 | ★★★★★（3～6 层全画布 RGBA + 背面补全） | **观景图视差化、北岸海天远景、标题页动效独家交 NB3** |
| **原生透明通道（RGBA PNG）** | ★★★★☆ | ★★★★★（边缘极净，告别绿幕/洋红溢色） | **选定 Sunburst 原图后，可交 NB3 原样提真透明底** |
| **循环小动画 / 动作参考** | ★★★★★（原生 2～16 帧循环 GIF） | 不支持（仅静态图与图层） | **走路/披风/喷泉/火苗用 Sunburst 出 GIF 抽关键帧** |
| **法线贴图 / 深度图（CV 感知）** | 不支持 | ★★★★★（像素对齐法线/度量深度） | **进阶 HD-2D 夜景动态光影彩蛋独家交 NB3** |
| **矢量与复杂排版（封面/UI）** | ★★★★★（复杂排版审美极强 + SVG） | ★★★★☆（分层可编辑 `<text>`/`<g>` SVG） | **Sunburst 出封面主视觉，NB3 拆分层 SVG 改字复用** |

---

## 三、接入 `art_workbench` 的半自动四阶流水线

> [!NOTE]
> **渠道避坑说明**：Codex 内置生图工具底层仍为 `gpt-image-2`（**并非 `GPT-Image-2.6 Sunburst`**）。因此阶段 ① 采用**“AI 写 Prompt 卡 → 制作人在 ChatGPT 网页端用 `2.6 Sunburst` 手动抽卡”**，抽中底图丢进 `01_candidates/` 后，阶段 ①.5（NB3 精修/拆层）与阶段 ②（本地脚本像素对齐与锚点整理）继续全自动衔接，所有中间稿依然严格隔离在 `art_workbench/`（已挂 `.gdignore`）：

```mermaid
flowchart LR
    Ref["视觉锚点 & Prompt 卡<br/>docs/concept/*.jpg<br/>AI 输出英文 Prompt"] --> S1
    S1["阶段 ① ChatGPT 网页手动抽卡<br/>GPT-Image-2.6 Sunburst<br/>保存至 art_workbench/01_candidates/"] --> G1{"🛑 暂停点 1<br/>制作人选出最美底图"}
    G1 -->|"需要改坐标 / 换表情<br/>拆视差层 / 提透明 / 派差分"| S15["阶段 ①.5 精修与派生<br/>Nano Banana 3<br/>局部改图 · 拆层 · 换色 · 去背"]
    G1 -->|"单张成品直达"| S2
    S15 --> S2["阶段 ② AI 本地脚本全自动整理<br/>Pixel Grid Snap + Nearest<br/>+ Alpha 二值化 + 锚点校验<br/>art_workbench/02_staged/"]
    S2 --> G2{"🛑 暂停点 2<br/>制作人放大终检"}
    G2 -->|"签字放行"| S3["阶段 ③ 热插拔入库<br/>res://assets/...<br/>按 F5 即刻生效"]
```

---

## 四、《风鸣海屿》全资产分工实战表（对齐第十一章 T1～T3）

> 视觉锚点始终先读 [concept_cliff_vista.jpg](concept/concept_cliff_vista.jpg) 与 [concept_island_overview.jpg](concept/concept_island_overview.jpg)，死守 **32-bit 清透日式西幻像素风 + 左上角柔和暖阳 + 低饱和克制配色**。

### 【T1 第一梯队 · 静态核心资产（最快出效果）】

| 资产类别与规格 | Sunburst 负责什么（从 0 到 1） | Nano Banana 3 负责什么（从 1 到 N） | 阶段 ② 必检要点 |
| :--- | :--- | :--- | :--- |
| **T1-1. 4 位 NPC 对话立绘**<br>`128×160` 竖版透明底破框<br>（巴尔多/玛尔塔/阿海伯/小洛） | 挂概念图在纯中灰/纯洋红单色底上抽每位 NPC 的**完整双肩半身定妆神图**（中性柔和暖光，严禁裁切左右双肩，下身延伸至底边） | ① **原样提取原生 RGBA 透明底**（彻底告别大胡子与头发丝抠图毛边）；<br>② 选中定妆照后，**只做局部五官编辑**派生 `开心 / 惊讶 / 严肃` 表情差分，轮廓与透明底 0 漂移 | 严格执行 Alpha 二值化、去溢色与 1px `#231c24` 外描边；核对左右不裁肩、底边贴齐 `y=160` 不悬空 |
| **T1-2. 观景石碑远眺图 & 北岸视差远景**<br>`1280×720` 或 `640×360` | 绘制高精 16:9 横版像素全景图（悬崖远眺、港镇黄昏码头、后续海风崖道/神殿） | **一键 Layer Decomposition 拆 3～5 层全画布透明 PNG**（云层 / 远方神殿 / 海湾港镇 / 近景悬崖，自动补全遮挡背面） | 直接导入 Godot `Parallax2D` 做动态远景与呼吸感观景窗，**免做小像素强制二值化** |
| **T1-3. 港镇建筑与松树**<br>铁匠铺 `168×148` · 酒馆 `156×140`<br>民居 `124×116` · 松树 `64×80` | 用 16 参考图锁死红瓦白墙统一风格，批量抽选审美最高的主体外观图 | ① **精准纠偏门/窗/烟囱坐标**（严格对齐 `crescent_harbor_chunk.gd` 的门毯、冒烟与夜窗光晕坐标，不用弃图重抽）；<br>② **原样提取原生 RGBA 透明底**（根治松树绿幕误抠与洋红幕溢色）；<br>③ 可选派生“夜窗亮暖光”版本或 **Surface Normals 法线图** | 必须做 Pixel Grid Snap 下采样 + Alpha 二值化 + 核对墙基/树干 `y` 脚底线与 1px `#231c24` 暖深描边 |
| **T1-4. 9 个核心装备与素材图标**<br>`32×32` 透明底 | 一次生成 3×3 九宫格同画风高辨识度图标集，天然统一色调与笔触 | 按对象拆出独立透明 PNG；用 **Hex 色号微调**统一明度/金属高光色系 | 缩至 `32×32` 留 `2~3px` 边距，强检查剪影辨识度与 1px 实色外描边 |
| **T1 可选：烟火与室内摆件**<br>杂货摊/喷泉/矿簇/路灯/长椅/室内红炉 | 画首版静态定妆图；**喷泉水花 / 红炉火苗**可用 Sunburst 出 **4 帧循环 GIF** 拿节奏 | 派生**两态差分**：蓝晶矿簇 `满矿 → 采空 depleted`、室内红炉 `燃火 lit → 熄火 dim`、杂货摊换棚布颜色（红白蔬果 → 蓝白海产） | 核对底边锚点 `y`（如喷泉 `y=62`、矿簇 `y=37`）与透明二值化 |

### 【T2 第二梯队 · 角色与 Boss 定格帧（先定妆再拓帧）】

| 资产类别与规格 | Sunburst 负责什么（从 0 到 1） | Nano Banana 3 负责什么（从 1 到 N） | 阶段 ② 必检要点 |
| :--- | :--- | :--- | :--- |
| **T2-5. 红斗篷主角**<br>`64×64`（人物净高 `42~44px`，靴底踩 `y=54`） | ① 死磕抽出 1 张最帅的 **3.5 头身正面定妆照**（`player_down_idle`）；<br>② **4 帧走路 / 疾跑飞披风**可试喂定妆照让 Sunburst 输出 **4～8 帧循环 GIF**，拆帧挑出自然步态 | 喂入已过审定妆照做**强一致单帧定格编辑**：<br>• 切换朝向（`up` 背面 / `side` 朝右）；<br>• 派生单帧姿态：`attack`（挥剑定格）、`aim`（举短弓）、`drink`（举红药瓶）、`roll`（收身翻滚）；<br>• 修正 GIF 拆帧中的个别细节错位 + 统一原生透明底 | 严格对齐脚底 `y=54, x=32`；左右只画朝右（朝左靠代码 `flip_h`）；绝不让 AI 画刀光特效 |
| **T2-6. 苍苔树精 Boss & 4 镇民小人**<br>Boss `96×96`（足底 `y=84`）<br>NPC `64×64`（脚底 `y=54`） | 抽出树精 `idle` 威严定妆图与 4 位镇民基础站姿图 | ① 树精关键定格帧派生：`telegraph_slam`（举右臂蓄力）、`attack_slam`（双臂猛砸）、`cast`（引地刺）；<br>② **Hex 色号精准改色**派生半血狂暴态 `_enraged`（胸口与树皮符文变暗红发光，身形 0 漂移）；<br>③ 镇民 2 帧轻摆动/换服饰微调 | 核对 Boss 双足 `y=84` 与胸口符文位置；半血变体叠加原图应严丝合缝 |

### 【T3 第三梯队 & Phase 2 扩建预留】

| 资产类别与规格 | Sunburst 负责什么 | Nano Banana 3 负责什么 | 备注 |
| :--- | :--- | :--- | :--- |
| **林地小怪**（`48×48`）与 **Phase 2 巨钳蟹 / 终局 Boss** | 抽选首张定妆照（苔藓史莱姆、哥布林、幽蓝巨钳蟹、白石守护者） | 派生 `telegraph` / `attack` 关键定格帧 + 原生透明去背（彻底避免绿皮哥布林/史莱姆抠图翻车） | 统一遵循脚底锚点（小怪 `y=42`） |
| **野外交互物**（石碑/宝箱/草丛/水晶/木桩） | 抽选初始完整态原图 | **一键派生开关/破坏态**：宝箱 `closed → open`、草丛 `full → cut`、水晶 `off → on`、石碑 `未点亮 → 点亮蓝光` | 两态画布尺寸与底座像素完全锁定 |
| **地面无缝瓦片**（`32×32`） | 生成低饱和清透草地/土路/石板/水面/海蚀洞地面质感原图 | 可用于局部去重、压低高光噪点或统一整套地砖色温（Hex 色板约束） | **必须过 `3×3` 无缝平铺测试**，绝不能有网格接缝线 |
| **游戏封面 / 标题 UI / 宣发图** | 生成带氛围与艺术字排版的精美主视觉封面 | 跑 **Layer Decomposition** 做动态标题界面，或 **Layered SVG** 拆出可编辑标题层方便随时改名/多语言 | 可使用 NB3 **4K/8K 原生放大**出高清宣发图 |

---

## 五、直接可用的 5 套高频协作模板

### 模板 1：Sunburst 抽卡定审美（阶段 ①）
> **操作**：附带 `docs/concept/concept_cliff_vista.jpg`（以及同类别第一张已定稿参考图）。
>
> **Prompt 结构**：  
> `32-bit Japanese fantasy pixel art style matching the attached reference color palette and Ghibli-like crisp sunlit atmosphere (inspired by Eastward and Sea of Stars). Low-saturation natural colors, soft warm sunlight from top-left, 1px dark warm outline (#231c24). [主体描述与 3/4 俯视角要求]. Clean centered composition on a flat neutral mid-grey background, no text, no cast shadow on ground.`

### 模板 2：NB3 外科级纠偏坐标（专治建筑门窗/烟囱对不齐）
> **操作**：传入 Sunburst 选中的定稿图（可选叠加二值 Hard Mask 遮罩，仅标出需移动的局部区域）。
>
> **Prompt 结构**：  
> `Keep the exact pixel-art style, roof tiles, lighting, and overall building proportions strictly unchanged. Only edit the following localized regions: shift the stone chimney to the upper-right roof edge, center the arched wooden entrance door toward the lower-right side, and place the glowing red-forge window on the lower-left wall. Preserve all other pixels identically without repainting the rest of the house.`

### 模板 3：NB3 宽屏观景图一键拆视差层（`T1-2` + 北岸悬崖）
> **操作**：传入 Sunburst 生成的 `1280×720` 风景图，开启 NB3 **Layer Decomposition** + `background: transparent` + `thinking_level: high`。
>
> **Prompt 结构**：  
> `Decompose this 16:9 pixel-art landscape into 4 pixel-aligned full-canvas RGBA layers with transparent backgrounds (back to front): (1) sky and drifting clouds, (2) distant white stone sky-temple and horizon sea, (3) midground pine valley and crescent harbor town, (4) foreground cliff edge with grass and wildflowers. Cleanly inpaint all occluded areas behind foreground elements while strictly preserving the original pixel-art style and color palette.`

### 模板 4：NB3 零漂移派生差分（立绘表情 / Boss 狂暴 / 宝箱开关）
> **操作**：传入 Sunburst 过审的基准图。
>
> **示例 A（NPC 表情差分）**：  
> `Keep the character's face shape, hair, beard, clothing, pose, 1px outline, lighting, and transparent RGBA background 100% pixel-identical. Only modify his facial expression to a hearty joyful laugh with crinkled eyes and open smile, matching the exact pixel-art rendering style.`
>
> **示例 B（树精 Boss 半血狂暴态，Hex 精准换色）**：  
> `Keep the exact silhouette, root stance, pose, canopy shape, and pixel grid 100% identical to the input sprite. Only recolor the glowing chest runes and bark cracks to intense crimson-orange (#E83B3B with #FF8C42 core glow) to represent an enraged state, adding subtle red rim lighting on adjacent moss without shifting the character's position.`

### 模板 5：NB3 原生透明去背 & 进阶法线贴图
> **操作**：传入 Sunburst 定稿图，设输出格式 `image/png`、`background: transparent`。
>
> **提透明底 Prompt**：  
> `Extract the exact subject from the input image onto a true RGBA transparent background. Preserve every original pixel, color, outline (#231c24), and leaf/hair silhouette identically. Remove the background completely with zero color spill or halo.`
>
> **生成 2D 像素法线贴图 Prompt（进阶彩蛋）**：  
> `Output a pixel-aligned camera-space 3D surface normal map (standard tangent-space RGB encoding, flat facing surface = #8080FF) strictly aligned 1:1 with the input pixel-art building/character silhouette, capturing the sloped roof facets, rounded foliage clusters, and cylindrical trunk volume on a transparent background.`

---

## 六、像素风专属避坑提醒与进阶彩蛋

### 1. 千万别跳过的阶段 ② 像素底线
- **两家模型都不是在真正 `32×32` / `64×64` 画布上逐格点像素的**；NB3 的原生 RGBA 透明图在边缘依然可能带有半透明抗锯齿虚边。
- 因此，凡是进入主世界同屏渲染的小尺寸资产（`T1-3` 建筑/松树、`T1-4` 图标、`T2` 角色/Boss、`T3` 小怪/交互物/地砖），**阶段 ② 依然必须严格执行**：
  1. **Pixel Grid Snap（网格对齐下采样 / Nearest 邻近采样）**，杜绝大小像素混杂（Mixels）；
  2. **Alpha 二值化**（`a < 128 → 0`，`a >= 128 → 255`，特殊发光粒子除外），消灭灰边毛刺；
  3. **锚点坐标校验**（脚底/墙基对齐 `Y-Sort` 基准线）。
- 唯有 `1280×720` 的**观景远眺视差大图**可以直接享受 NB3 的高清原生透明分层，无需强行二值化。

### 2. 进阶视觉彩蛋：NB3 法线贴图 + Godot 4 夜景动态光影
项目已在第 7 课完成四时段昼夜切换与 `BLEND_MODE_ADD` 夜景暖光。等 T1 精绘建筑与松树换装完毕后，如果想一键升维成《星之海》级别的 **HD-2D 动态受光质感**：
1. 用 **NB3** 给精绘后的铁匠铺、酒馆、松树与苍苔树精各吐一张 1:1 对齐的 **Surface Normals 法线贴图**；
2. 在 Godot 4 中为该贴图套一层 `CanvasTexture`（`diffuse_texture` 填原图、`normal_texture` 填 NB3 法线图）；
3. 在夜景路灯、红炉或主角提灯旁放一盏轻量 `PointLight2D`——玩家提灯走过红瓦白墙和松树冠时，瓦片斜面与树叶体积会随灯光角度**实时明暗流动**，几乎零额外美术工时就能拉出商业级质感。
