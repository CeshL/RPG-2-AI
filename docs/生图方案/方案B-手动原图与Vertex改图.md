# 方案 B｜手动原图与 Vertex 改图分工

> **当前状态**：由 [AGENTS.md](../../AGENTS.md) 第 1 节“当前启用的生图方案”统一控制。

**Kettu 里只有 Carbon 参与。** 制作人自己操作 ChatGPT 网页，Neon 在反重力（Antigravity）里调用 Vertex 和本地切图脚本。两个 AI 不自动联系，Astra 不参与。

## 1. Carbon 负责准备任务
根据 [项目进度.md](../../项目进度.md) 第 4 节与现有素材核对需求（未指定范围时列出全部缺图），把以下内容整理成一条消息发给制作人：
- 每张图的 Sunburst 中文提示词、参考图完整路径、画幅、成品尺寸、对齐位置和文件名。
- 需要 NB3 修改的部位、动作或表情，以及对应的中文提示词和文件名。
- 项目根目录、原图和预览存放路径，以及从 [美术指南.md](../美术指南.md) 和 [AGENTS.md](../../AGENTS.md) 查到的切图命令与检查要点。

## 2. 制作人负责 Sunburst 原图
制作人自己打开 ChatGPT 网页，选择 **GPT Image 2.6 Sunburst**，上传参考图、填写提示词并生图。选定原图后下载到 `art_workbench/01_candidates/<类别>/`，把原图路径和任务消息转发给 Neon。

## 3. Neon 负责 NB3 改图与本地切图
- 需要局部修改、动作或表情差分时，直接用 [banana_gcp.py](../../art_workbench/tools/banana_gcp.py) 调用 Vertex 的 **Nano Banana 3**。差分保持底图位置不动，纯换色优先用本地脚本。
- 在项目根目录用 PowerShell 调用，`-o` 相对于 `art_workbench/01_candidates/`，需要透明背景时加 `--transparent`。

```powershell
& "$env:LOCALAPPDATA\banana_gcp\venv\Scripts\python.exe" .\art_workbench\tools\banana_gcp.py --project steel-shine-511513-d2 -i "原图完整路径" -p "中文修改要求" -o "portraits/merchant_smile_nb3.png" --submit
```

- 保留原件，用现有脚本整理到 `art_workbench/02_staged/`，只提交 `1~2` 张合成预览并标注水印、背景或裁切问题。**不改代码和场景，不写入 `res://assets/`**。

正式入库仍需制作人单独批准。
