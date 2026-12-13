# 美术候选与待检工作台（Godot 已通过 .gdignore 忽略本目录）

> [!CAUTION]
> **给所有协助美术整理与入库的 AI Agent（Antigravity / Codex 等）的最高红线：**
> 1. 未经制作人明确审图拍板并下达“入库”指令，**严禁将任何图片直接写入或覆盖 `res://assets/`**！
> 2. **严禁误用 Codex 内置生图（`gpt-image-2`）替代 `GPT Image 2.6 Sunburst` 抽首版底图**：阶段 ① 一律由制作人在 **ChatGPT 网页端（`GPT Image 2.6 Sunburst`）** 手动生图并放入 `01_candidates/`，AI 专注出 Prompt 卡、按需调 `NB3` 精修以及自动跑本地脚本完成阶段 ② 像素整理。

## 半自动四阶人工审核目录规范

1. **`01_candidates/<类别>/`（阶段 ① · ChatGPT 网页端 `2.6 Sunburst` 手动抽卡）**
   - 先由 AI 按 [AI教学与项目进度.md](../AI教学与项目进度.md) 第十一章生成现成 Prompt 卡与参考图清单，制作人在 ChatGPT 网页端使用 `GPT Image 2.6 Sunburst` 抽卡，将看顺眼的候选原图下载放入本目录（如 `01_candidates/portraits/blacksmith_v01.png`）。
   - **暂停点 1**：制作人选定最满意的底图编号，告知 AI 进入下一步。
2. **`01_candidates/<类别>/*_nb3.png`（阶段 ①.5 · 可选 `Nano Banana 3` 精修 / 拆层 / 提透明 / 派差分）**
   - 仅当选中原图需要局部纠偏门窗/烟囱坐标、拆视差透明图层、Hex 换色、派生表情/开关差分或提取原生 RGBA 透明底时，喂入底图交由 `NB3` 加工（规范见 [NB3与Sunburst美术分工指南.md](../docs/NB3与Sunburst美术分工指南.md)）；单张已满意的图可直接跳过此步。
3. **`02_staged/<与 assets 一致的子路径>/`（阶段 ② · AI 本地脚本全自动像素化整理）**
   - 仅针对制作人选中的原图/精修稿，由 AI 运行本地图像处理脚本，按第十一章精确画布尺寸、Pixel Grid Snap 网格对齐、Alpha 二值化、去溢色与脚底/门窗锚点规范自动产出标准 PNG。
   - 目录结构与目标 `res://assets/` 一一对应（如 `02_staged/portraits/blacksmith.png`、`02_staged/sprites/buildings/blacksmith_shop.png`）。
   - **暂停点 2**：供制作人做第二轮像素成品终检（检查颗粒、杂边、比例、门窗与脚底锚点）。
4. **`res://assets/...`（阶段 ③ · 制作人终检签字入库）**
   - 仅在制作人二次检查通过并亲自复制（或明确下达入库指令）后，将成品 PNG 放入 `res://assets/` 对应热插拔插槽，无需修改任何代码即可按 F5 在游戏内生效。
