#!/usr/bin/env python3
"""《风鸣海屿》Vertex NB3。默认本地预览，--submit 才上传并计费。
Python 3.10+，python -m pip install -U google-auth requests Pillow
gcloud services enable aiplatform.googleapis.com --project=PROJECT_ID
gcloud auth application-default login
python banana_gcp.py --project PROJECT_ID -p "单个木箱" -o props/box_nb3.png --transparent
详见同目录 banana_gcp_使用说明.md。独立工具，不改变项目当前生图方案。
"""

import argparse
import base64
import hashlib
import io
import json
import math
import os
import re
import secrets
import sqlite3
import sys
import tempfile
import warnings
from contextlib import ExitStack, closing
from datetime import datetime, timedelta
from pathlib import Path
from urllib.parse import quote

GAME = Path("F:/Godot/Godot Project/第三个游戏项目-开放世界rpg")
CANDIDATES = Path("art_workbench/01_candidates")
DB = Path(os.environ.get("LOCALAPPDATA", Path.home())) / "banana_gcp" / "history.sqlite3"
STOP_AT = datetime(2027, 1, 12)  # 本机时间，保守按到期日零点停止新提交
MODEL = "gemini-nano-banana-3"
API = "https://aiplatform.googleapis.com/v1/"
STORAGE = "https://storage.googleapis.com"
RATIOS = ["1:1", "3:2", "2:3", "3:4", "1:4", "4:1", "4:3", "4:5", "5:4", "1:8", "8:1", "9:16", "16:9", "21:9"]
IMAGE_TOKENS = {"AUTO": 1120, "1K": 1120, "2K": 1680, "4K": 3780, "8K": 11340}
# USD / 100 万 token，分别为输入、文字及思考、图片。2027-01-02 离线快照。
# https://cloud.google.com/model-garden/pricing
RATES = {"standard": (1.5, 7.5, 30), "priority": (2.7, 13.5, 54), "batch": (0.75, 3.75, 15)}
THINKING = ("MINIMAL", "MEDIUM", "HIGH")
MIB = 1024 * 1024


def check(ok, message):
    if not ok:
        raise ValueError(message)


def log(*items):
    print(*items, file=sys.stderr, flush=True)


def encode(obj):
    return json.dumps(obj, sort_keys=True, ensure_ascii=False, separators=(",", ":"))


def digest(obj):
    return hashlib.sha256(encode(obj).encode()).hexdigest()


def parse():
    p = argparse.ArgumentParser(
        description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter, allow_abbrev=False
    )
    p.add_argument("--project", help="绑定目标结算账号的 GCP 项目 ID")
    p.add_argument(
        "--mode", default="standard", help="standard 默认 | priority 加价 | batch 仅 1K，NB3 无 Flex"
    )
    p.add_argument("-p", "--prompt", help="中文提示词")
    p.add_argument("-i", "--input", action="append", default=[], help="每张已获准参考图单独加一次 -i")
    p.add_argument("-o", "--output", help="相对 01_candidates 的新 PNG 路径")
    p.add_argument("--tasks", type=Path, help="UTF-8 JSON 任务数组，与 -p/-i/-o 互斥")
    p.add_argument(
        "--size",
        type=str.upper,
        choices=list(IMAGE_TOKENS),
        default="AUTO",
        help="AUTO 省略尺寸，文生图默认 1K，小图编辑可保留原尺寸",
    )
    p.add_argument("--aspect-ratio", "--ratio", choices=RATIOS, help="固定画幅，默认自动")
    p.add_argument("--transparent", action="store_true", help="请求原生透明 PNG 并核对透明度")
    p.add_argument("--thinking", type=str.upper, choices=THINKING, default="MEDIUM")
    p.add_argument("--gcs", help="Batch 专用，已获准的私有存储路径 gs://bucket/prefix")
    p.add_argument("--max-requests", type=int, default=20, help="单次最多提交任务数，默认 20")
    p.add_argument(
        "--daily-usd", type=float, default=5, help="本机项目每日估算预算，默认 5 美元，非硬性账单限额"
    )
    p.add_argument("--allow-repeat", action="store_true", help="核对上次状态后才允许重复内容，仍不覆盖文件")
    p.add_argument("--allow-paid", action="store_true", help="接受可能自费，解除本地日期拦截")
    p.add_argument("--job-id", help="仅当 Batch 提交回执丢失，配合 --status 用云端数字编号找回，不会重新提交")
    how = p.add_mutually_exclusive_group()
    how.add_argument("--dry-run", action="store_true", help="仅离线检查和估算（默认）")
    how.add_argument("--submit", action="store_true", help="上传并执行可能收费的请求")
    how.add_argument("--history", action="store_true", help="本地最近 30 条记录")
    how.add_argument("--status", metavar="ID", help="查询本地 Batch 编号对应的云端状态")
    how.add_argument("--fetch", metavar="ID", help="取回已结束 Batch 的结果，可重复执行")
    return p.parse_args()


def destination(value):
    check(isinstance(value, str) and value.strip(), "缺少输出文件名 -o")
    path = Path(value)
    root = GAME / CANDIDATES
    check(
        root.is_dir() and root.resolve() == GAME.resolve() / CANDIDATES,
        "找不到可信的 01_candidates 目录，请核对脚本顶部 GAME。",
    )
    if not path.is_absolute():
        check(not path.anchor, "不接受盘符相对路径")
        check(
            path.parts
            and path.parts[0].lower() != "assets"
            and (path.parts[0].lower() != "art_workbench" or path.is_relative_to(CANDIDATES)),
            "请指定 01_candidates 下的路径，禁止写入 assets 或其他项目目录。",
        )
        path = (GAME if path.is_relative_to(CANDIDATES) else root) / path
    check(
        path.is_relative_to(root) and path.suffix.lower() == ".png",
        "只允许在 art_workbench/01_candidates 下新建 .png。",
    )
    for name in path.relative_to(root).parts:
        check(
            name not in (".", "..")
            and not name.endswith((" ", "."))
            and not re.search(r'[<>:"/\\|?*\x00-\x1f]', name)
            and not re.fullmatch(r"(?i)(CON|PRN|AUX|NUL|COM[1-9]|LPT[1-9])", name.split(".")[0].strip()),
            f"非法文件名 {name}",
        )
    check(path.resolve() == path and not path.is_symlink(), "输出路径越界或经过目录链接")
    return path


def inspect_image(data, output=False):
    try:
        from PIL import Image
    except ImportError as e:
        raise ValueError("请安装 Pillow：python -m pip install -U Pillow") from e
    with warnings.catch_warnings():
        warnings.simplefilter("error", Image.DecompressionBombWarning)
        try:
            with Image.open(io.BytesIO(data), formats=["PNG"] if output else ["PNG", "JPEG", "WEBP"]) as im:
                fmt = im.format
                check(
                    im.width * im.height <= 80_000_000 and getattr(im, "n_frames", 1) == 1,
                    "仅支持不超过 8000 万像素的单帧图片。",
                )
                im.verify()
            with Image.open(io.BytesIO(data)) as im:
                im.load()
                alpha = None
                if output and ("A" in im.getbands() or "transparency" in im.info):
                    alpha = im.convert("RGBA").getchannel("A").getextrema()
                return Image.MIME[fmt], im.size, alpha
        except (OSError, SyntaxError, Image.DecompressionBombError, Image.DecompressionBombWarning) as e:
            raise ValueError("图片损坏、过大或格式不对，请检查 PNG/JPEG/WebP。") from e


def load_ref(path):
    check(
        path.is_file() and path.stat().st_size <= 32 * MIB,
        f"参考图不存在或超过本工具单张 32 MiB 限制：{path}",
    )
    data = path.read_bytes()
    return {
        "path": path,
        "sha": hashlib.sha256(data).hexdigest(),
        "mime": inspect_image(data)[0],
        "bytes": len(data),
    }


def ref_data(ref):
    data = ref["path"].read_bytes()
    check(hashlib.sha256(data).hexdigest() == ref["sha"], "检查后参考图已变动，停止上传。")
    return data


def make_plan(a):
    check(a.mode != "flex", "NB3 不支持 Flex。请选择 standard、priority 或 batch，未自动切换。")
    check(a.mode in RATES, "未知模式，请选择 standard、priority 或 batch。")
    check(
        re.fullmatch("[a-z][a-z0-9-]{4,28}[a-z0-9]", a.project or ""), "请用 --project 指定真实 GCP 项目 ID。"
    )
    check(a.max_requests > 0 and math.isfinite(a.daily_usd) and a.daily_usd > 0, "预算和请求数必须为正数。")
    if a.mode == "batch":
        check(a.size in ("AUTO", "1K"), "Vertex Batch 仅支持默认 1K，不会改走实时接口。")
        if a.gcs:
            check(
                re.fullmatch(r"gs://[a-z0-9][a-z0-9._-]{1,61}[a-z0-9](?:/[A-Za-z0-9_-]+)*/?", a.gcs),
                "请用 gs://bucket 或 gs://bucket/简单前缀（英文、数字、下划线、短横线）。",
            )
        check(a.gcs or not a.submit, "提交 Batch 必须用 --gcs 指定授权的私有存储桶。")
    else:
        check(not a.gcs, "实时模式无需 --gcs，请核对 --mode。")
    if a.tasks:
        check(a.prompt is None and not a.input and a.output is None, "--tasks 不能与 -p、-i、-o 混用。")
        rows = json.loads(a.tasks.read_text(encoding="utf-8-sig"))
        base = a.tasks.resolve().parent
    else:
        rows = [{"prompt": a.prompt, "inputs": a.input, "output": a.output}]
        base = Path.cwd()
    check(
        isinstance(rows, list) and 1 <= len(rows) <= a.max_requests,
        "请提供非空 JSON 数组且不要超过 --max-requests。",
    )
    refs, plan, seen, outputs = {}, [], set(), set()
    for n, row in enumerate(rows, 1):
        check(
            isinstance(row, dict)
            and not set(row)
            - {"prompt", "inputs", "output", "size", "aspect_ratio", "transparent", "thinking"},
            f"第 {n} 项格式错误或含未知字段。",
        )
        prompt = row.get("prompt")
        check(
            isinstance(prompt, str) and prompt.strip() and len(prompt.encode()) <= 32000,
            f"第 {n} 项需要非空提示词（最多 32000 字节）。",
        )
        prompt = prompt.strip()
        size = str(row.get("size", a.size)).upper()
        ratio = row.get("aspect_ratio", a.aspect_ratio)
        transparent = row.get("transparent", a.transparent)
        thinking = str(row.get("thinking", a.thinking)).upper()
        check(a.mode != "batch" or size in ("1K", "AUTO"), f"第 {n} 项超过 Batch 默认 1K，整批未提交。")
        check(
            size in IMAGE_TOKENS
            and thinking in THINKING
            and (ratio is None or ratio in RATIOS)
            and type(transparent) is bool,
            f"第 {n} 项的尺寸、思考级别、比例或透明参数错误。",
        )
        out = destination(row.get("output"))
        check(not out.exists() and out not in outputs, f"输出已存在或重复：{out}")
        outputs.add(out)
        files = row.get("inputs", [])
        check(
            isinstance(files, list) and len(files) <= 14 and all(isinstance(f, str) and f for f in files),
            "inputs 需要路径列表，最多 14 张参考图。",
        )
        images = []
        for f in files:
            path = (base / f).resolve()
            if path not in refs:
                refs[path] = load_ref(path)
            images.append(refs[path])
        check(sum(i["bytes"] for i in images) <= 64 * MIB, "本工具限制每项参考图合计不超过 64 MiB。")
        img = {"imageOutputOptions": {"mimeType": "image/png"}}
        if size != "AUTO" and a.mode != "batch":
            img["imageSize"] = size
        if ratio:
            img["aspectRatio"] = ratio
        if transparent:
            img["background"] = "TRANSPARENT"
        config = {
            "responseModalities": ["TEXT", "IMAGE"],
            "imageConfig": img,
            "thinkingConfig": {"thinkingLevel": thinking, "includeThoughts": False},
        }
        source = [i["sha"] for i in images]
        key = digest([prompt, source, config])
        marker = digest([prompt, source]) if a.mode == "batch" else key
        check(marker not in seen, "同批有重复提示词和参考图，请拆分或明确区分任务。")
        seen.add(marker)
        inp, txt, pic = RATES[a.mode]
        # 一张图、按 UTF-8 字节数粗估输入、为文字和推理预留 token，不能充当硬上限。
        estimate = (
            (1120 * len(images) + len(prompt.encode())) * inp
            + {"MINIMAL": 512, "MEDIUM": 2048, "HIGH": 8192}[thinking] * txt
            + IMAGE_TOKENS[size] * pic
        ) / 1e6
        plan.append(
            {
                "prompt": prompt,
                "images": images,
                "out": out,
                "config": config,
                "estimate": estimate,
                "key": key,
                "transparent": transparent,
                "size": size,
                "marker": marker,
            }
        )
        log(
            f"{n}. {size}  {ratio or '自动画幅'}  {thinking}  {'透明' if transparent else '自动背景'}  预计 {estimate:.5f} USD -> {out}"
        )
        if not a.submit:
            log("   提示词", encode(prompt))
        for i in images:
            log("   参考图", i["path"])
    log(
        f"{a.project} | {MODEL} | global | {a.mode} | {len(plan)} 项合计预计 {sum(x['estimate'] for x in plan):.5f} USD（含推理预留，不含存储等费用）。"
    )
    return plan


def request_body(task, cloud=None):
    parts = []
    for ref in task["images"]:
        if cloud is None:
            parts.append(
                {
                    "inlineData": {
                        "mimeType": ref["mime"],
                        "data": base64.b64encode(ref_data(ref)).decode("ascii"),
                    }
                }
            )
        else:
            parts.append({"fileData": {"mimeType": ref["mime"], "fileUri": cloud[ref["sha"]]}})
    parts.append({"text": task["prompt"]})
    return {"contents": [{"role": "user", "parts": parts}], "generationConfig": task["config"]}


def open_db(preview=False):
    if not preview:
        DB.parent.mkdir(exist_ok=True, parents=True)
    db = sqlite3.connect(
        ":memory:" if preview and not DB.exists() else DB.as_uri() + "?mode=" + ("ro" if preview else "rwc"),
        uri=True,
        timeout=15,
    )
    db.row_factory = sqlite3.Row
    if not preview or not DB.exists():
        db.executescript("""
        CREATE TABLE IF NOT EXISTS runs (id TEXT PRIMARY KEY,project TEXT, mode TEXT,
            created TEXT, prefix TEXT, job TEXT);
        CREATE TABLE IF NOT EXISTS tasks (run TEXT, key TEXT, marker TEXT, out TEXT,
            transparent INTEGER, estimate REAL, state TEXT, usage TEXT, cost REAL,
            PRIMARY KEY (run,key));
        """)
    return db


def check_time(a):
    margin = timedelta(hours=96 if a.mode == "batch" else 0)
    if not a.allow_paid and datetime.now() + margin >= STOP_AT:
        msg = f"本机 {STOP_AT:%Y-%m-%d} 起停止新提交，Batch 提前 96 小时。核实结算并接受自费风险才加 --allow-paid。"
        if a.submit:
            raise ValueError(msg)
        log("预警：", msg)


def reserve(db, a, plan, rid, prefix):
    check_time(a)
    with db:
        if a.submit:
            db.execute("BEGIN IMMEDIATE")
        today = datetime.now().isoformat(timespec="seconds")
        spent = db.execute(
            """SELECT coalesce(sum(max(estimate,coalesce(cost,0))),0)
               FROM tasks t JOIN runs r ON r.id=t.run
               WHERE project=? AND substr(created,1,10)=? AND state!='SKIPPED'""",
            (a.project, today[:10]),
        ).fetchone()[0]
        total = sum(t["estimate"] for t in plan)
        check(
            spent + total <= a.daily_usd,
            f"预计超过本项目当日预算 {a.daily_usd} USD，已计入 {spent:.5f} USD。",
        )
        for t in plan:
            old = db.execute(
                """SELECT run,state,out FROM tasks t JOIN runs r ON r.id=t.run
                WHERE (project=? AND key=? AND state!='SKIPPED' AND ?=0)
                OR (lower(out)=lower(?) AND state IN ('PENDING','SUBMITTED'))
                LIMIT 1""",
                (a.project, t["key"], int(a.allow_repeat), str(t["out"])),
            ).fetchone()
            if old:
                raise ValueError(
                    f"重复任务或输出已预留，记录 {old['run']}（{old['state']}）。先核对 --history，确需再生请用新文件名和 --allow-repeat。"
                )
        if a.submit:
            db.execute("INSERT INTO runs VALUES(?,?,?,?,?,NULL)", (rid, a.project, a.mode, today, prefix))
            db.executemany(
                "INSERT INTO tasks VALUES(?,?,?,?,?,?,'PENDING',NULL,NULL)",
                [(rid, t["key"], t["marker"], str(t["out"]), t["transparent"], t["estimate"]) for t in plan],
            )


def update(db, rid, key, state, usage=None, mode=None):
    cost = None
    if usage:
        rate = "standard" if mode == "priority" and usage.get("trafficType") == "ON_DEMAND" else mode
        inp, txt, pic = RATES[rate]
        details = usage.get("candidatesTokensDetails") or []
        if details:
            imgs = sum(int(d.get("tokenCount", 0)) for d in details if d.get("modality") == "IMAGE")
            other = max(0, int(usage.get("candidatesTokenCount", 0)) - imgs) + int(
                usage.get("thoughtsTokenCount", 0)
            )
            cost = round((int(usage.get("promptTokenCount", 0)) * inp + other * txt + imgs * pic) / 1e6, 7)
    with db:
        db.execute(
            """UPDATE tasks SET state=?,usage=coalesce(?,usage),cost=coalesce(?,cost)
                      WHERE run=? AND key=?""",
            (state, encode(usage) if usage else None, cost, rid, key),
        )
    return cost


def session_for(project):
    try:
        import google.auth
        from google.auth.transport.requests import AuthorizedSession
    except ImportError as e:
        raise ValueError("请运行 python -m pip install -U google-auth requests Pillow") from e
    try:
        creds, _ = google.auth.default(
            scopes=["https://www.googleapis.com/auth/cloud-platform"], quota_project_id=project
        )
        return AuthorizedSession(creds, max_refresh_attempts=0)
    except google.auth.exceptions.GoogleAuthError as e:
        raise ValueError("请检查 ADC，运行 gcloud auth application-default login。") from e


def http(session, method, url, **kwargs):
    try:
        resp = session.request(method, url, timeout=(20, 600), allow_redirects=False, **kwargs)
    except Exception as e:
        raise RuntimeError(
            f"认证或网络异常 {type(e).__name__}，未自动重试。如已提交，可能已计费，请核对状态。"
        ) from e
    if not 200 <= resp.status_code < 300:
        with resp:
            hint = {
                400: "检查参数和参考图",
                401: "重登 ADC",
                403: "核对项目、结算、API 和 IAM/存储桶权限",
                404: "核对项目、模型、桶或任务 ID",
                429: "检查配额和容量",
            }.get(resp.status_code, "请检查 Cloud 控制台")
            try:
                message = resp.json()["error"]["message"][:400]
            except (ValueError, KeyError, TypeError):
                message = ""
            raise RuntimeError(f"HTTP {resp.status_code}，{hint}。{message}")
    return resp


def api(session, method, url, **kwargs):
    with http(session, method, url, **kwargs) as response:
        try:
            return response.json()
        except ValueError as e:
            raise RuntimeError("云端返回非 JSON 数据，请先检查调用状态。") from e


def atomic_png(path, data, resume):
    destination(str(path))
    if path.exists():
        if resume and path.read_bytes() == data:
            return
        raise ValueError(f"拒绝覆盖 {path}")
    with tempfile.NamedTemporaryFile(dir=path.parent, delete=False, suffix=".tmp") as tmp:
        scratch = Path(tmp.name)
        try:
            tmp.write(data)
            tmp.flush()
            os.fsync(tmp.fileno())
            tmp.close()
            if os.name == "nt":
                scratch.rename(path)
            else:
                os.link(scratch, path)
        finally:
            tmp.close()
            scratch.unlink(missing_ok=True)


def unpack(result):
    # streamGenerateContent 默认返回 JSON 数组。只接受完整、正常结束的单候选。
    chunks = result if isinstance(result, list) else [result]
    reason = blocked = None
    parts = []
    usage = {}
    for chunk in chunks:
        usage = chunk.get("usageMetadata") or usage
        blocked = (chunk.get("promptFeedback") or {}).get("blockReason") or blocked
        for candidate in chunk.get("candidates") or []:
            if candidate.get("index", 0) != 0:
                continue
            reason = candidate.get("finishReason") or reason
            parts.extend((candidate.get("content") or {}).get("parts") or [])
    return usage, blocked or reason, [p for p in parts if not p.get("thought")]


def save_response(db, rid, t, mode, result):
    usage, reason, parts = unpack(result)
    cost = update(db, rid, t["key"], "RECEIVED", usage, mode)
    note = " ".join(p["text"] for p in parts if p.get("text"))[:350]
    check(reason == "STOP", f"未正常结束：{reason or 'UNKNOWN'}。{note}")
    images = [p["inlineData"] for p in parts if p.get("inlineData")]
    check(images, f"没有收到图片。{note or '请查看服务端响应。'}")
    out = destination(str(t["out"]))
    out.parent.mkdir(parents=True, exist_ok=True)
    paths = []
    for i, part in enumerate(images):
        check(part.get("mimeType", "image/png") == "image/png", "返回格式不是 PNG。")
        raw = base64.b64decode(part["data"], validate=True)
        _, size, alpha = inspect_image(raw, output=True)
        if t["transparent"] and (alpha is None or alpha[0] == 255 or alpha[1] == 0):
            log("警告：返回图未检测到有效透明背景，保留原图供检查。")
        path = out if not i else out.with_name(f"{out.stem}_extra_{rid}_{i + 1}.png")
        atomic_png(path, raw, mode == "batch")
        paths.append(str(path))
        log(f"已保存 {size[0]}×{size[1]} {path}")
    update(db, rid, t["key"], "SAVED")
    print(
        encode({"id": rid, "output": paths[0], "outputs": paths, "usage": usage, "estimated_usd": cost}),
        flush=True,
    )


def online(db, s, a, rid, plan, base):
    headers = {"X-Vertex-AI-LLM-Request-Type": "shared"}
    if a.mode == "priority":
        headers["X-Vertex-AI-LLM-Shared-Request-Type"] = "priority"
    for i, t in enumerate(plan):
        try:
            body = request_body(t)
            check_time(a)
            check(not destination(str(t["out"])).exists(), "输出已被占用，停止。")
            method = "streamGenerateContent" if t["size"] in ("4K", "8K") else "generateContent"
            url = f"{base}/publishers/google/models/{MODEL}:{method}"
            result = api(s, "POST", url, json=body, headers=headers)
            save_response(db, rid, t, a.mode, result)
        except BaseException:
            with db:
                db.execute("UPDATE tasks SET state='CHECK' WHERE run=? AND key=?", (rid, t["key"]))
                db.executemany(
                    "UPDATE tasks SET state='SKIPPED' WHERE run=? AND key=?",
                    [(rid, x["key"]) for x in plan[i + 1 :]],
                )
            log("已停止后续请求，本项可能已计费。请先核对 --history 和云端用量。")
            raise


def upload(s, uri, data, mime):
    bucket, name = uri[5:].split("/", 1)
    api(
        s,
        "POST",
        f"{STORAGE}/upload/storage/v1/b/{bucket}/o",
        params={"uploadType": "media", "name": name, "ifGenerationMatch": "0"},
        data=data,
        headers={"Content-Type": mime},
    )


def batch_body(plan, rid, prefix):
    refs = {im["sha"]: im for task in plan for im in task["images"]}
    cloud = {sha: f"{prefix}/refs/{sha}." + ref["mime"].split("/")[-1] for sha, ref in refs.items()}
    lines = "".join(encode({"request": request_body(task, cloud)}) + "\n" for task in plan).encode()
    check(len(lines) <= 1_000_000_000, "Batch 输入 JSONL 超过 1 GB。")
    job = {
        "displayName": "banana-" + rid,
        "model": "publishers/google/models/" + MODEL,
        "inputConfig": {"instancesFormat": "jsonl", "gcsSource": {"uris": [prefix + "/requests.jsonl"]}},
        "outputConfig": {
            "predictionsFormat": "jsonl",
            "gcsDestination": {"outputUriPrefix": prefix + "/results/"},
        },
    }
    return refs, cloud, lines, job


def submit_batch(db, s, a, rid, base, prefix, payload):
    refs, cloud, lines, job = payload
    try:
        for sha, ref in refs.items():
            check_time(a)
            upload(s, cloud[sha], ref_data(ref), ref["mime"])
        upload(s, prefix + "/requests.jsonl", lines, "application/jsonl")
        check_time(a)
    except BaseException:
        with db:
            db.execute("UPDATE tasks SET state='SKIPPED' WHERE run=?", (rid,))
        log("未创建生图任务，请检查存储桶中可能已上传的文件。")
        raise
    try:
        name = api(s, "POST", base + "/batchPredictionJobs", json=job)["name"]
    except BaseException:
        log(
            f"未确认是否受理。先在云端查 banana-{rid}，如存在请用 --status {rid} --job-id 云端数字编号 恢复。"
        )
        raise
    log("云端编号", name)
    with db:
        db.execute("UPDATE runs SET job=? WHERE id=?", (name, rid))
        db.execute("UPDATE tasks SET state='SUBMITTED' WHERE run=?", (rid,))
    print(encode({"id": rid, "job": name, "prefix": prefix}))
    log(f"已提交。用 --status {rid} 查询，完成后用 --fetch {rid} 下载。")


def result_rows(s, prefix):
    bucket, folder = prefix[5:].split("/", 1)
    url = f"{STORAGE}/storage/v1/b/{bucket}/o"
    params = {"prefix": folder + "/results/", "fields": "nextPageToken,items(name)"}
    while True:
        page = api(s, "GET", url, params=params)
        for obj in page.get("items", []):
            name = obj["name"]
            if not name.startswith(params["prefix"]) or not name.endswith(".jsonl"):
                continue
            with http(s, "GET", url + "/" + quote(name, safe=""), params={"alt": "media"}, stream=True) as r:
                for line in r.iter_lines(chunk_size=MIB):
                    if line.strip():
                        yield json.loads(line)
        if not page.get("nextPageToken"):
            break
        params["pageToken"] = page["nextPageToken"]


def row_key(row, prefix):
    # Vertex JSONL 会回显 request，按提示词和有序参考图匹配，绝不依赖行序。
    parts = row["request"]["contents"][0]["parts"]
    texts = [p["text"] for p in parts if p.get("text")]
    refs = []
    for part in parts:
        file = part.get("fileData") or part.get("file_data")
        if file:
            uri = file.get("fileUri") or file.get("file_uri") or ""
            check(uri.startswith(prefix + "/refs/"), "云端引用不属于本次任务。")
            refs.append(uri.rsplit("/", 1)[1].split(".")[0])
    check(len(texts) == 1, "回传提示词无法匹配，保留云端结果。")
    return digest([texts[0].strip(), refs])


def collect(db, s, run, fetch, job_id=None):
    rid = run["id"]
    name = run["job"]
    if job_id:
        check(not name and re.fullmatch("[0-9]+", job_id), "已有云端任务或云端编号不是纯数字。")
        name = f"projects/{run['project']}/locations/global/batchPredictionJobs/{job_id}"
    check(
        name and re.fullmatch(r"projects/[a-z0-9-]+/locations/global/batchPredictionJobs/[0-9]+", name),
        f"缺少已确认的云端编号，请在控制台核对 banana-{rid}，不要盲目重提。",
    )
    info = api(s, "GET", API + name)
    if job_id:
        check(
            info.get("displayName") == "banana-" + rid
            and info["outputConfig"]["gcsDestination"]["outputUriPrefix"].rstrip("/")
            == run["prefix"] + "/results",
            "云端任务名称或输出路径与本地记录不一致，未关联。",
        )
        with db:
            db.execute("UPDATE runs SET job=? WHERE id=?", (name, rid))
            db.execute("UPDATE tasks SET state='SUBMITTED' WHERE run=? AND state='PENDING'", (rid,))
    state = info["state"]
    log(name, state, info.get("completionStats", {}), info.get("error", ""))
    if not fetch:
        return
    check(
        state
        in {
            "JOB_STATE_SUCCEEDED",
            "JOB_STATE_PARTIALLY_SUCCEEDED",
            "JOB_STATE_FAILED",
            "JOB_STATE_CANCELLED",
            "JOB_STATE_EXPIRED",
        },
        "任务尚未结束，请稍后再取。",
    )
    tasks = {t["marker"]: t for t in db.execute("SELECT * FROM tasks WHERE run=?", (rid,))}
    done = set()
    errors = 0
    for row in result_rows(s, run["prefix"]):
        try:
            key = row_key(row, run["prefix"])
            check(key in tasks and key not in done, "结果重复或无法匹配，未写入。")
            task = tasks[key]
            if not row.get("response"):
                update(db, rid, task["key"], "FAILED")
                raise ValueError(f"{task['out']} 失败：{str(row.get('status', ''))[:350]}")
            save_response(db, rid, task, "batch", row["response"])
            done.add(key)
        except (ValueError, KeyError, TypeError, OSError, RuntimeError) as e:
            errors += 1
            log("未保存：", e)
    log(f"取回 {len(done)}/{len(tasks)} 项，云端文件保留在 {run['prefix']}/")
    check(
        not errors and len(done) == len(tasks), "有未完成项目，请检查云端记录或再次 --fetch，不会自动重提。"
    )


def main():
    with ExitStack() as stack:
        execute(parse(), stack)


def execute(a, stack):
    check(a.job_id is None or a.status, "--job-id 只能配合 --status 使用。")
    if a.history or a.status is not None or a.fetch is not None:
        check(not (a.tasks or a.input or a.output or a.prompt or a.gcs), "查询时无需传入生成任务。")
        check(DB.exists(), "暂无本地记录。")
        db = stack.enter_context(closing(open_db(a.history or (a.status is not None and not a.job_id))))
        if a.history:
            for row in db.execute("""SELECT id,created,project,mode,job,prefix,out,state,estimate,cost,usage
                 FROM runs JOIN tasks ON runs.id=tasks.run ORDER BY created DESC LIMIT 30"""):
                item = dict(row)
                if item["usage"]:
                    item["usage"] = json.loads(item["usage"])
                print(encode(item))
            return
        run = db.execute("SELECT * FROM runs WHERE id=? AND mode='batch'", (a.status or a.fetch,)).fetchone()
        check(
            run is not None and (not a.project or run["project"] == a.project), "没有匹配的本地 Batch 记录。"
        )
        with session_for(run["project"]) as s:
            collect(db, s, run, a.fetch is not None, a.job_id)
        return
    plan = make_plan(a)
    rid = secrets.token_hex(8)
    prefix = None
    if a.mode == "batch":
        prefix = (a.gcs or "gs://preview").rstrip("/") + "/banana-" + rid
        payload = batch_body(plan, rid, prefix)
        log(
            "Batch 只使用默认 1K。提交后提示词、参考图和结果将保留在",
            prefix if a.submit else a.gcs or "你指定的私有存储桶",
        )
        if not a.allow_paid:
            log(
                "本地截止保护：Batch 自",
                (STOP_AT - timedelta(hours=96)).strftime("%Y-%m-%d %H:%M"),
                "停止新提交。",
            )
    if not a.submit:
        with closing(open_db(True)) as db:
            reserve(db, a, plan, rid, prefix)
        log("仅本地预览。未联网、未上传、未验证赠金。确认后添加 --submit 才会计费调用。")
        return
    check_time(a)
    try:
        from PIL import Image

        Image.init()
    except ImportError as e:
        raise ValueError("请先安装 Pillow。") from e
    log("真实提交，费用可能由付款方式承担。估算不保证赠金抵扣。")
    base = f"{API}projects/{a.project}/locations/global"
    with session_for(a.project) as s:
        for task in plan:
            parent = task["out"].parent
            parent.mkdir(parents=True, exist_ok=True)
            with tempfile.TemporaryFile(dir=parent):
                pass
        db = stack.enter_context(closing(open_db()))
        reserve(db, a, plan, rid, prefix)
        log("本地编号", rid)
        if a.mode == "batch":
            submit_batch(db, s, a, rid, base, prefix, payload)
        else:
            online(db, s, a, rid, plan, base)


if __name__ == "__main__":
    try:
        main()
    except KeyboardInterrupt:
        sys.exit("已中止，已提交的任务可能仍在运行，请勿盲目重试。")
    except (
        OSError,
        ValueError,
        RuntimeError,
        sqlite3.Error,
        KeyError,
        TypeError,
        IndexError,
        AttributeError,
    ) as e:
        sys.exit(f"错误：{e}")
