# 《风鸣海屿》美术工作台目录与本地像素工具手册

## 目录约定（`art_workbench/` 已挂 `.gdignore`，Godot 自动忽略）

> 审核入库红线以 [AGENTS.md](../../AGENTS.md) 第 5 节为准，生图 Prompt 与 Neon/Astra 分工见 [NB3与Sunburst美术分工指南.md](../../docs/NB3与Sunburst美术分工指南.md)。

- `01_candidates/<类别>/`：制作人网页端 `Sunburst` 抽卡原图，及按需 `NB3` 精修稿（`*_nb3.png`）。
- `02_staged/<与 assets 同路径>/`：阶段 ② 脚本整理后的**最新唯一同名待审成品**（禁混留 `v2`/`v3`），等待制作人终检。
- `previews/`：放大对比图、6× 眼部自检与实机模拟图（已 `.gitignore`，每次更新 `02_staged/` 必须同步刷新）。
- `tools/`：本目录沉淀的可复用 PowerShell + 内嵌 C# 处理/质检脚本（入 Git 追踪）。
- `res://assets/...`：**严禁未经制作人签字直接写入**；放行后拷入对应热插拔路径，按 `F5` 即刻生效。

---

## 运行环境

在项目根目录使用 **Windows PowerShell 5.1** 运行（仅依赖系统内置 `.NET Framework` / `System.Drawing`）。若本机限制脚本执行，可先启动 `powershell.exe -NoProfile -ExecutionPolicy Bypass`。所有脚本默认不自动入库。

---

## 1. NPC 透明底破框立绘（`PortraitTool.cs` · `128×160`）

```powershell
# 单图整理
.\art_workbench\tools\process_portrait.ps1 -Id merchant -BaseImage .\art_workbench\01_candidates\portraits\merchant_v01.png

# 底图 + 自动发现全部 <id>_<expr>_nb3.png（示例输出至隔离测试目录）
$s = '.\art_workbench\previews\tools_smoke_test'
.\art_workbench\tools\process_portrait.ps1 -Id blacksmith -OutDir "$s\multi" -PreviewDir "$s\multi_previews"

# 眼部 6x 扫相调优（横向步长 0.25，纵向 0.20；严禁按坐标手涂五官）
$job = @{Id='blacksmith'; OutDir="$s\tune"; PreviewDir="$s\tune_previews"}
.\art_workbench\tools\process_portrait.ps1 @job -PhaseSweep
.\art_workbench\tools\process_portrait.ps1 @job -PhaseOffsetY -0.40 -ExpressionOffsets @{laugh=@(0,0.40); surprised=@(0,0.48)}

# 只读质检正式入库版（$LASTEXITCODE 为 0 代表硬指标全通）
.\art_workbench\tools\validate_preview.ps1 -Id blacksmith -InputDir .\assets\portraits -PreviewDir "$s\official_check"
```

| 常用参数 | 作用与默认值 |
| :--- | :--- |
| `-Id` | 必填，输出 `<id>[_<expr>].png` |
| `-InputDir` / `-OutDir` / `-PreviewDir` | 默认 `01_candidates/portraits`、`02_staged/portraits`、`previews` |
| `-BaseImage` / `-Expressions` / `-Single` | 手动指定底图或 `@{smile='.\a.png'}` 表情表，或只跑单张 |
| `-TopMargin` / `-BackgroundTolerance` | 默认 `8`（硬检 `6~10`）、纯底去背容限 `32` |
| `-FaceCrop` / `-FaceRegion` | 成品坐标 `x,y,w,h`；分别控制扫相裁切框与允许差分脸区 |
| `-Colors` / `-HighlightThreshold` / `-BandThreshold` | 共享色板上限 `72`（含 `#231c24`）、高光峰阈值 `204`、细水平带阈值 `43` |
| `-PhaseOffsetX` / `-PhaseOffsetY` / `-ExpressionOffsets` | 成品像素级相位微调（`-1..1`），单表情增量为相对全局值 |
| `-PhaseSweep` / `-SweepExpression` / `-PassThru` | 生成 3×5 眼部 6× 扫相图 / 指定单表情扫相 / 返回结果对象 |

> 质检项：`128×160` RGBA8、零半透明/脏色、内侧四邻接 `#231c24` 描边、底边贴齐 `y=160`、单八连通域、差分 `AlphaDiff=0` 且脸外变化 `Outside=0`；同步刷新 `_1x`、`_3x`、`_eyes_6x`、`_dialogue_mock` 预览。

---

## 2. 建筑、树木与大型地图静态图（`SpriteTool.cs` · `process_sprite.ps1`）

```powershell
.\art_workbench\tools\process_sprite.ps1            # 按批次表整批整理至 02_staged/sprites/
.\art_workbench\tools\process_sprite.ps1 -Audit     # 只读待审成品重建预览与质检
.\art_workbench\tools\process_sprite.ps1 -Trial -Search -Id pine_tree -Category nature -Tree -Width 64 -Height 80 -Baseline 74 -PitchX 18.1 -PitchY 17.6
```
- `-Trial` 输出隔离至 `previews/sprite_trial/`；`-Search` 扫 `5×5` 相位；新资产传 `-Id`、`-Width`、`-Height`、`-Baseline`（建筑加阶底 `-Bottom`，树加 `-Tree -Category nature`，可传 `-Candidate` 指定原图名）。

---

## 3. `32×32` 装备与素材图标（`IconTool.cs` · `process_icons.ps1`）

```powershell
.\art_workbench\tools\process_icons.ps1 -Trial
.\art_workbench\tools\process_icons.ps1 -Trial -Id tide_triple_bow -Search -Width 27 -Height 28 -PhaseX 0 -PhaseY 0
.\art_workbench\tools\process_icons.ps1             # 整批写入 02_staged/icons/ 并刷新对比与 UI 模拟图
.\art_workbench\tools\process_icons.ps1 -Audit      # 无需原图只读质检
```
- 自动按 Alpha≥128 提取九宫格八连通主体，宽高建议 `26~28`（含 1px 外描边），检查居中、留白、零孤点与零半透明。

---

## 4. RPG 九宫格 UI 套件（`UiTool.cs` · `process_ui.ps1`）

```powershell
.\art_workbench\tools\process_ui.ps1
.\art_workbench\tools\process_ui.ps1 -Audit
.\art_workbench\tools\process_ui.ps1 -MainAlpha 237 -HudAlpha 209 -SlotNormalAlpha 224 -SlotActiveAlpha 235
```
- 产出 `ui_panel_{main,hud}.png`（`48×48`，切边 `10`）与 `ui_slot_{normal,active}.png`（`32×32`，切边 `6`），硬检八向对称误差 `SymErr=0` 与拉伸一致误差 `StretchErr=0`。

---

## 5. 场景摆件与 NB3 锁底状态差分（`PropTool.cs`）

复用同一套等比保芯采样 + 1px 外描边 + 基准图锁底零漂移（`BaseDrift=0`）引擎，涵盖 3 套历史已沉淀批次脚本（新增摆件可直接仿照扩参数）：

```powershell
# 批次 1：宝箱/矿簇/草丛/长椅/木桩/石块
.\art_workbench\tools\process_props.ps1 -IncludeDiffs      # 加 -BuildNb3Base 导出差分底图，加 -Trial -Search -Id <id> 单件试算
.\art_workbench\tools\process_props.ps1 -Audit -IncludeDiffs

# 批次 2：杂货摊/喷泉 4 帧/红炉 3 帧+熄火/铁砧/武器架/门毯/路灯/渔船
.\art_workbench\tools\process_props_batch2.ps1 -IncludeDiffs   # 可选 -Search -BuildNb3Bases / -Audit

# 批次 3：风灵传送碑/共鸣水晶/古林祭坛/图腾/指路牌
.\art_workbench\tools\process_props_batch3.ps1 -IncludeDiffs   # 可选 -Search -BuildNb3Base / -Audit
```
