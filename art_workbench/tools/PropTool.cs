using System;
using System.IO;
using System.Linq;
using System.Drawing;
using System.Drawing.Imaging;
using System.Runtime.InteropServices;
using System.Collections.Generic;

// Reusable 3/4 top-down prop processor for Windsong Island (C# 5 / PS 5.1).
// Supports 2x2 sheet splitting, single-image processing, aspect-preserving grid
// sampling, external 1px warm-ink contour, base-locked NB3 diff synthesis, and
// combined comparison + in-game mock previews.
public sealed class PropTool {
    public sealed class Pixels {
        public int W, H;
        public PixelFormat Format;
        public int[] Data;
        public int this[int x, int y] {
            get { return x < 0 || y < 0 || x >= W || y >= H ? 0 : Data[y * W + x]; }
            set { Data[y * W + x] = value; }
        }
        public Pixels(int w, int h) { W = w; H = h; Data = new int[w * h]; }
        public Pixels(string file) {
            using (var b = new Bitmap(file)) {
                W = b.Width; H = b.Height; Format = b.PixelFormat;
                Data = new int[W * H];
                Copy(b, false);
            }
        }
        public Pixels(Bitmap b, Rectangle crop) {
            W = crop.Width; H = crop.Height; Format = b.PixelFormat;
            Data = new int[W * H];
            var bits = b.LockBits(crop, ImageLockMode.ReadOnly, PixelFormat.Format32bppArgb);
            try {
                for (int y = 0; y < H; y++) {
                    var ptr = IntPtr.Add(bits.Scan0, y * bits.Stride);
                    Marshal.Copy(ptr, Data, y * W, W);
                }
            } finally { b.UnlockBits(bits); }
        }
        void Copy(Bitmap b, bool write) {
            var bits = b.LockBits(new Rectangle(0, 0, W, H), write ? ImageLockMode.WriteOnly : ImageLockMode.ReadOnly, PixelFormat.Format32bppArgb);
            try {
                for (int y = 0; y < H; y++) {
                    var ptr = IntPtr.Add(bits.Scan0, y * bits.Stride);
                    if (write) Marshal.Copy(Data, y * W, ptr, W);
                    else Marshal.Copy(ptr, Data, y * W, W);
                }
            } finally { b.UnlockBits(bits); }
        }
        public Bitmap Image() {
            var b = new Bitmap(W, H, PixelFormat.Format32bppArgb);
            Copy(b, true);
            return b;
        }
        public bool Edge(int x, int y) {
            return !Solid(this[x - 1, y]) || !Solid(this[x + 1, y]) || !Solid(this[x, y - 1]) || !Solid(this[x, y + 1]);
        }
        public bool Alone(int x, int y) {
            for (int j = -1; j <= 1; j++)
                for (int i = -1; i <= 1; i++)
                    if ((i != 0 || j != 0) && Solid(this[x + i, y + j])) return false;
            return true;
        }
        public Rectangle Bounds() {
            int l = W, t = H, r = -1, b = -1;
            for (int y = 0; y < H; y++)
                for (int x = 0; x < W; x++)
                    if (Solid(this[x, y])) {
                        if (x < l) l = x;
                        if (y < t) t = y;
                        if (x > r) r = x;
                        if (y > b) b = y;
                    }
            if (r < 0) throw new InvalidDataException("No opaque foreground.");
            return Rectangle.FromLTRB(l, t, r + 1, b + 1);
        }
    }

    static int A(int c) { return (int)((uint)c >> 24); }
    static int R(int c) { return (c >> 16) & 255; }
    static int G(int c) { return (c >> 8) & 255; }
    static int B(int c) { return c & 255; }
    static bool Solid(int c) { return c < 0; } // signed ARGB, alpha >= 128
    static int Luma(int c) { return (3 * R(c) + 6 * G(c) + B(c)) / 10; }
    static int DistSq(int a, int b) {
        int dr = R(a) - R(b), dg = G(a) - G(b), db = B(a) - B(b);
        return dr * dr + 2 * dg * dg + db * db;
    }
    static double Sq(double v) { return v * v; }
    static int Round(double v) { return (int)Math.Floor(v + 0.5); }
    static Color ColorOf(int rgb) { return Color.FromArgb(rgb | unchecked((int)0xff000000)); }

    public string Name, Category, Size, Format, Box;
    public int Semi, Dirty, Isolated, Components, InkErrors, Bottom, TargetBottom, Colors, BaseDrift, ChangedPx;
    public double Pitch, PhaseX, PhaseY;
    public bool Pass;

    Pixels src, staged;
    Rectangle srcBox;
    int w, h, targetSpanH, targetBottom, ink, maxSpanW;
    double cx, cy;
    bool foliage;
    int regDx, regDy;

    // Extract clean quadrant from a 2x2 sheet (q: 0=TL, 1=TR, 2=BL, 3=BR) or full image (q < 0).
    static Pixels LoadRegion(string path, int quad) {
        using (var b = new Bitmap(path)) {
            if (quad < 0) return new Pixels(b, new Rectangle(0, 0, b.Width, b.Height));
            int hw = b.Width / 2, hh = b.Height / 2;
            int qx = (quad % 2 == 0) ? 0 : hw;
            int qy = (quad < 2) ? 0 : hh;
            int qw = (quad % 2 == 0) ? hw : b.Width - hw;
            int qh = (quad < 2) ? hh : b.Height - hh;
            return new Pixels(b, new Rectangle(qx, qy, qw, qh));
        }
    }

    static double Boost(double delta, double luma) {
        return Math.Max(-36.0, Math.Min(36.0, 0.58 * delta + 0.14 * luma));
    }

    // Core-first sampling: selects real uncontaminated source colors (despill)
    // and skips dark outer antialiased border fringes so the external 1px ink
    // wrap never eats thin wooden legs or grass blades.
    int SampleCore(double u, double v, double pitch, out double cellLoss) {
        cellLoss = 0;
        int solidCount = 0, maxA = 0;
        double sumW = 0, avgR = 0, avgG = 0, avgB = 0;
        int[] samples = new int[49];
        int sampleCount = 0;

        for (int j = -3; j <= 3; j++) {
            for (int i = -3; i <= 3; i++) {
                int sx = (int)Math.Floor(u + i * pitch / 7.0);
                int sy = (int)Math.Floor(v + j * pitch / 7.0);
                int c = src[sx, sy];
                if (!Solid(c)) continue;
                solidCount++;
                int a = A(c);
                if (a > maxA) maxA = a;
                double weight = 1.0 / (1.0 + 0.25 * (i * i + j * j));
                sumW += weight;
                avgR += weight * R(c);
                avgG += weight * G(c);
                avgB += weight * B(c);
                samples[sampleCount++] = c;
            }
        }

        if (solidCount < 21 || sumW <= 0) {
            cellLoss = solidCount * 1500.0;
            return 0;
        }

        avgR /= sumW; avgG /= sumW; avgB /= sumW;

        // If on the sprite outer fringe and clearly the source's painted dark ink outline,
        // skip it from core so the crisp 1px external outline owns the contour.
        int center = src[Round(u), Round(v)];
        int roughLuma = (int)((3 * avgR + 6 * avgG + avgB) / 10.0);
        if (solidCount < 44 && roughLuma < (foliage ? 50 : 54)) {
            cellLoss = (49 - solidCount) * 800.0;
            return 0;
        }

        // Local contrast boost against 3x3 neighbor grid cells.
        double sL = 0, sR = 0, sG = 0, sB = 0, sn = 0;
        for (int j = -1; j <= 1; j++) {
            for (int i = -1; i <= 1; i++) {
                int nc = src[Round(u + i * pitch), Round(v + j * pitch)];
                if (Solid(nc)) {
                    sL += Luma(nc); sR += R(nc); sG += G(nc); sB += B(nc); sn++;
                }
            }
        }

        double tr = avgR, tg = avgG, tb = avgB;
        if (Solid(center) && A(center) >= maxA - 4) {
            double mix = foliage ? 0.30 : 0.38;
            tr += (R(center) - tr) * mix;
            tg += (G(center) - tg) * mix;
            tb += (B(center) - tb) * mix;
        }
        if (sn > 0) {
            double detail = (3 * tr + 6 * tg + tb) / 10.0 - sL / sn;
            tr += Boost(tr - sR / sn, detail);
            tg += Boost(tg - sG / sn, detail);
            tb += Boost(tb - sB / sn, detail);
        }

        // Pick best real uncontaminated interior color in the cell.
        double bestScore = double.MaxValue;
        int pick = 0;
        int minAcceptA = Math.Max(128, maxA - 3);
        int x0 = Round(u - pitch * 0.5), x1 = Round(u + pitch * 0.5);
        int y0 = Round(v - pitch * 0.5), y1 = Round(v + pitch * 0.5);
        for (int j = y0; j <= y1; j++) {
            for (int i = x0; i <= x1; i++) {
                int c = src[i, j];
                if (!Solid(c) || A(c) < minAcceptA) continue;
                int cr = R(c), cg = G(c), cb = B(c);
                double chroma = Math.Max(cr, Math.Max(cg, cb)) - Math.Min(cr, Math.Min(cg, cb));
                double score = -4.5 * chroma + Sq(cr - tr) + 2.0 * Sq(cg - tg) + Sq(cb - tb)
                    + 280.0 * (Sq((i - u) / pitch) + Sq((j - v) / pitch));
                if (score < bestScore) { bestScore = score; pick = c; }
            }
        }
        if (pick == 0) return 0;

        cellLoss = (49 - solidCount) * 1400.0;
        for (int k = 0; k < sampleCount; k++) {
            cellLoss += Math.Min(12000.0, DistSq(pick, samples[k]));
        }
        return pick | unchecked((int)0xff000000);
    }

    static List<List<int>> Components8(Pixels p) {
        var list = new List<List<int>>();
        var seen = new bool[p.W * p.H];
        var q = new Queue<int>();
        for (int y = 0; y < p.H; y++) {
            for (int x = 0; x < p.W; x++) {
                int idx = y * p.W + x;
                if (seen[idx] || !Solid(p.Data[idx])) continue;
                var comp = new List<int>();
                seen[idx] = true;
                q.Enqueue(idx);
                while (q.Count > 0) {
                    int cur = q.Dequeue();
                    comp.Add(cur);
                    int cx0 = cur % p.W, cy0 = cur / p.W;
                    for (int dy = -1; dy <= 1; dy++) {
                        for (int dx = -1; dx <= 1; dx++) {
                            if (dx == 0 && dy == 0) continue;
                            int nx = cx0 + dx, ny = cy0 + dy;
                            if (nx < 0 || nx >= p.W || ny < 0 || ny >= p.H) continue;
                            int nidx = ny * p.W + nx;
                            if (!seen[nidx] && Solid(p.Data[nidx])) {
                                seen[nidx] = true;
                                q.Enqueue(nidx);
                            }
                        }
                    }
                }
                list.Add(comp);
            }
        }
        return list.OrderByDescending(c => c.Count).ToList();
    }

    // Gentle color consolidation so micro-noise converges to crisp pixel ramps
    // while preserving highlights (flowers, bullseye, crystal glints, gem).
    static void ConsolidatePalette(Pixels p, int inkColor, int mergeDistSq) {
        var palette = new List<int> { inkColor };
        var counts = new Dictionary<int, int>();
        for (int i = 0; i < p.Data.Length; i++) {
            int c = p.Data[i];
            if (!Solid(c) || c == inkColor) continue;
            int key = ((R(c) >> 3) << 10) | ((G(c) >> 3) << 5) | (B(c) >> 3);
            int cur;
            counts[key] = counts.TryGetValue(key, out cur) ? cur + 1 : 1;
        }
        // Gather exact representative colors per bucket, sorted by frequency.
        var reps = new Dictionary<int, int>();
        for (int i = 0; i < p.Data.Length; i++) {
            int c = p.Data[i];
            if (!Solid(c) || c == inkColor) continue;
            int key = ((R(c) >> 3) << 10) | ((G(c) >> 3) << 5) | (B(c) >> 3);
            if (!reps.ContainsKey(key)) reps[key] = c;
        }
        foreach (var kv in counts.OrderByDescending(k => k.Value)) {
            int c = reps[kv.Key];
            if (palette.All(e => DistSq(e, c) > mergeDistSq)) palette.Add(c);
        }
        for (int i = 0; i < p.Data.Length; i++) {
            int c = p.Data[i];
            if (!Solid(c) || c == inkColor) continue;
            int best = c, bestD = int.MaxValue;
            for (int k = 1; k < palette.Count; k++) {
                int d = DistSq(palette[k], c);
                if (d < bestD) { bestD = d; best = palette[k]; }
            }
            p.Data[i] = best;
        }
    }

    Pixels RenderAt(double px, double py, out double totalLoss) {
        totalLoss = 0;
        var core = new Pixels(w, h);

        // Map sprite center horizontally to w/2 and bottom of core to (targetBottom - 1)
        // so that the 1px external outline lands exactly at y = targetBottom!
        double midSrcX = (srcBox.Left + srcBox.Right - 1) * 0.5;
        double coreBottomSrcY = srcBox.Bottom - 1 - Pitch * 0.55;
        double originX = midSrcX - (w * 0.5 - 0.5 - px) * Pitch;
        double originY = coreBottomSrcY - (targetBottom - 1 - py) * Pitch;
        cx = originX; cy = originY;

        for (int y = 1; y < h - 1; y++) {
            double sv = originY + y * Pitch;
            for (int x = 1; x < w - 1; x++) {
                double su = originX + x * Pitch;
                double cl;
                core[x, y] = SampleCore(su, sv, Pitch, out cl);
                totalLoss += cl;
            }
        }

        // Remove tiny stray noise specks (<= 2 px) disconnected from main silhouette.
        var comps = Components8(core);
        if (comps.Count > 1) {
            for (int i = 1; i < comps.Count; i++) {
                if (comps[i].Count <= 2) {
                    foreach (int idx in comps[i]) core.Data[idx] = 0;
                } else {
                    totalLoss += comps[i].Count * 80000.0;
                }
            }
        }

        // Wrap crisp 1px external ink outline around core.
        var outPx = new Pixels(w, h);
        Array.Copy(core.Data, outPx.Data, core.Data.Length);
        for (int y = 1; y < h - 1; y++) {
            for (int x = 1; x < w - 1; x++) {
                if (!Solid(core[x, y])) continue;
                if (!Solid(core[x - 1, y])) outPx[x - 1, y] = ink;
                if (!Solid(core[x + 1, y])) outPx[x + 1, y] = ink;
                if (!Solid(core[x, y - 1])) outPx[x, y - 1] = ink;
                if (!Solid(core[x, y + 1])) outPx[x, y + 1] = ink;
            }
        }

        // Snap final placement so Bottom == targetBottom and ground-contact base
        // is horizontally centered on the true Godot Sprite2D center (w - 1) / 2.0.
        var box = outPx.Bounds();
        int bMinX = w, bMaxX = -1;
        int baseTop = Math.Max(box.Top, box.Bottom - 4);
        for (int y = baseTop; y < box.Bottom; y++) {
            for (int x = box.Left; x < box.Right; x++) {
                if (Solid(outPx[x, y])) {
                    if (x < bMinX) bMinX = x;
                    if (x > bMaxX) bMaxX = x;
                }
            }
        }
        double baseMidX = (bMaxX >= bMinX) ? (bMinX + bMaxX) * 0.5 : (box.Left + box.Right - 1) * 0.5;
        int shiftX = Round((w - 1) * 0.5 - baseMidX);
        // Clamp shiftX so sprite keeps >= 1px left/right transparent margin.
        if (box.Left + shiftX < 1) shiftX = 1 - box.Left;
        if (box.Right + shiftX > w - 1) shiftX = (w - 1) - box.Right;
        int shiftY = targetBottom - (box.Bottom - 1);
        var aligned = new Pixels(w, h);
        for (int y = 0; y < h; y++) {
            for (int x = 0; x < w; x++) {
                int c = outPx[x, y];
                if (!Solid(c)) continue;
                int nx = x + shiftX, ny = y + shiftY;
                if (nx >= 0 && nx < w && ny >= 0 && ny < h) aligned[nx, ny] = c;
            }
        }
        // Track effective source origin after integer shift so compare preview aligns 1:1.
        cx = originX - shiftX * Pitch;
        cy = originY - shiftY * Pitch;

        var abox = aligned.Bounds();
        if (abox.Left < 1 || abox.Right > w - 1 || abox.Top < 1 || abox.Bottom - 1 != targetBottom) {
            totalLoss += 1e9;
        }
        if (maxSpanW > 0 && abox.Width > maxSpanW) {
            totalLoss += (abox.Width - maxSpanW) * 5e6;
        }
        return aligned;
    }

    // Read-only accessor for custom preview builders; auto-fits wide sprites uniformly inside each column.
    public static void BuildNb3StripBase(string[] srcPaths, int[] quads, int canvasW, int canvasH, int baseBottomY, string outPath) {
        int n = srcPaths.Length;
        int colW = canvasW / n;
        int maxColW = colW - 44;
        int maxColH = baseBottomY - 120;
        Directory.CreateDirectory(Path.GetDirectoryName(outPath));
        using (var canvas = new Bitmap(canvasW, canvasH, PixelFormat.Format32bppArgb))
        using (var g = Graphics.FromImage(canvas)) {
            g.Clear(Color.Transparent);
            for (int k = 0; k < n; k++) {
                var px = LoadRegion(srcPaths[k], quads[k]);
                var b = px.Bounds();
                double fit = 1.0;
                if (b.Width > maxColW) fit = Math.Min(fit, maxColW / (double)b.Width);
                if (b.Height > maxColH) fit = Math.Min(fit, maxColH / (double)b.Height);
                int dw = Round(b.Width * fit);
                int dh = Round(b.Height * fit);
                int dx = k * colW + (colW - dw) / 2;
                int dy = baseBottomY - dh;
                g.InterpolationMode = fit < 0.999
                    ? System.Drawing.Drawing2D.InterpolationMode.HighQualityBicubic
                    : System.Drawing.Drawing2D.InterpolationMode.NearestNeighbor;
                using (var bmp = px.Image()) {
                    g.DrawImage(bmp, new Rectangle(dx, dy, dw, dh), b, GraphicsUnit.Pixel);
                }
            }
            canvas.Save(outPath, ImageFormat.Png);
        }
    }

    public void MirrorFrom(string name, PropTool baseProp, string outputPath, bool audit) {
        Name = name;
        Category = baseProp.Category;
        w = baseProp.w; h = baseProp.h;
        targetBottom = baseProp.targetBottom;
        TargetBottom = baseProp.TargetBottom;
        foliage = baseProp.foliage;
        ink = baseProp.ink;
        Pitch = baseProp.Pitch;
        PhaseX = baseProp.PhaseX;
        PhaseY = baseProp.PhaseY;
        src = baseProp.src;
        srcBox = baseProp.srcBox;

        var bp = baseProp.staged;
        var outPx = new Pixels(w, h);
        for (int y = 0; y < h; y++)
            for (int x = 0; x < w; x++)
                outPx[w - 1 - x, y] = bp[x, y];

        if (!audit) {
            Directory.CreateDirectory(Path.GetDirectoryName(outputPath));
            using (var bmp = outPx.Image()) bmp.Save(outputPath, ImageFormat.Png);
        }
        staged = new Pixels(outputPath);
        Validate(outputPath);
        BaseDrift = 0;
        ChangedPx = 0;
        for (int y = 0; y < h; y++)
            for (int x = 0; x < w; x++)
                if (staged[x, y] != bp[x, y]) ChangedPx++;
    }

    public void ProcessDiffEx(string name, PropTool baseProp, string nb3BasePath, string nb3EditPath,
                              int colIndex, int totalCols, int baseBottomY, int lockRowsFromBottom,
                              bool lockOuterAlpha, double rgbThresh, string outputPath, bool audit) {
        Name = name;
        Category = baseProp.Category;
        w = baseProp.w; h = baseProp.h;
        targetBottom = baseProp.targetBottom;
        TargetBottom = baseProp.TargetBottom;
        foliage = baseProp.foliage;
        ink = baseProp.ink;
        Pitch = baseProp.Pitch;
        PhaseX = baseProp.PhaseX;
        PhaseY = baseProp.PhaseY;

        var baseCol = LoadColumn(nb3BasePath, colIndex, totalCols);
        var nb3Col = LoadColumn(nb3EditPath, colIndex, totalCols);
        src = nb3Col;
        srcBox = nb3Col.Bounds();

        double scaleX = nb3Col.W / (double)baseCol.W;
        double scaleY = nb3Col.H / (double)baseCol.H;

        var bBounds = baseCol.Bounds();
        double fitX = bBounds.Width / (double)baseProp.srcBox.Width;
        double fitY = bBounds.Height / (double)baseProp.srcBox.Height;
        int regY0 = bBounds.Top + (int)(bBounds.Height * 0.68);
        int regY1 = bBounds.Bottom - 2;
        int bestDx = 0, bestDy = 0;
        double bestErr = double.MaxValue;
        for (int oy = -10; oy <= 10; oy++) {
            for (int ox = -10; ox <= 10; ox++) {
                double err = 0; int samples = 0;
                for (int y = regY0; y < regY1; y += 4) {
                    for (int x = bBounds.Left; x < bBounds.Right; x += 4) {
                        int bc = baseCol[x, y];
                        int nx = Round(x * scaleX) + ox;
                        int ny = Round(y * scaleY) + oy;
                        int nc = nb3Col[nx, ny];
                        bool bs = Solid(bc), ns = Solid(nc);
                        if (bs != ns) { err += 40000; samples++; }
                        else if (bs) {
                            err += Sq(R(bc) - R(nc)) + Sq(G(bc) - G(nc)) + Sq(B(bc) - B(nc));
                            samples++;
                        }
                    }
                }
                if (samples > 0 && err / samples < bestErr) {
                    bestErr = err / samples; bestDx = ox; bestDy = oy;
                }
            }
        }
        regDx = bestDx; regDy = bestDy;

        var baseStaged = baseProp.staged;
        var core = new Pixels(w, h);
        double bpitch = Pitch * fitX;
        double npitch = bpitch * scaleX;
        int hardLockY = targetBottom - lockRowsFromBottom + 1;

        for (int y = 1; y < h - 1; y++) {
            for (int x = 1; x < w - 1; x++) {
                int bpx = baseStaged[x, y];
                bool baseCore = Solid(bpx) && bpx != ink;

                double sx = baseProp.cx + x * Pitch;
                double sy = baseProp.cy + y * Pitch;
                double bu = bBounds.Left + (sx - baseProp.srcBox.Left) * fitX;
                double bv = bBounds.Top + (sy - baseProp.srcBox.Top) * fitY;
                double nu = bu * scaleX + regDx;
                double nv = bv * scaleY + regDy;

                if (y >= hardLockY) {
                    if (baseCore) core[x, y] = bpx;
                    continue;
                }

                double rgbDiff, aDiff;
                bool nb3Solid;
                CellDiff(baseCol, bu, bv, bpitch, nb3Col, nu, nv, npitch, out rgbDiff, out aDiff, out nb3Solid);

                if (baseCore) {
                    if (lockOuterAlpha) {
                        if (nb3Solid && rgbDiff >= rgbThresh) {
                            int sampled = SampleCoreOn(nb3Col, nu, nv, npitch, foliage);
                            core[x, y] = sampled != 0 ? sampled : bpx;
                        } else {
                            core[x, y] = bpx;
                        }
                    } else {
                        if (nb3Solid && aDiff < 0.25 && rgbDiff < rgbThresh) {
                            core[x, y] = bpx;
                        } else if (nb3Solid) {
                            int sampled = SampleCoreOn(nb3Col, nu, nv, npitch, foliage);
                            core[x, y] = sampled != 0 ? sampled : bpx;
                        } else {
                            core[x, y] = 0;
                        }
                    }
                } else if (!lockOuterAlpha) {
                    if (nb3Solid && (aDiff >= 0.20 || rgbDiff >= rgbThresh)) {
                        core[x, y] = SampleCoreOn(nb3Col, nu, nv, npitch, foliage);
                    }
                }
            }
        }

        var comps = Components8(core);
        if (comps.Count > 1) {
            for (int i = 1; i < comps.Count; i++) {
                if (comps[i].Count <= 2) {
                    foreach (int idx in comps[i]) core.Data[idx] = 0;
                }
            }
        }

        var outPx = new Pixels(w, h);
        Array.Copy(core.Data, outPx.Data, core.Data.Length);
        for (int y = 0; y < h; y++) {
            for (int x = 0; x < w; x++) {
                if (!Solid(core[x, y])) continue;
                if (x > 0 && !Solid(core[x - 1, y])) outPx[x - 1, y] = ink;
                if (x + 1 < w && !Solid(core[x + 1, y])) outPx[x + 1, y] = ink;
                if (y > 0 && !Solid(core[x, y - 1])) outPx[x, y - 1] = ink;
                if (y + 1 < h && !Solid(core[x, y + 1])) outPx[x, y + 1] = ink;
            }
        }

        for (int y = hardLockY; y < h; y++)
            for (int x = 0; x < w; x++)
                outPx[x, y] = baseStaged[x, y];

        var keepMask = new bool[w * h];
        for (int y = 0; y < h; y++)
            for (int x = 0; x < w; x++)
                if (outPx[x, y] == baseStaged[x, y]) keepMask[y * w + x] = true;

        var pal = new List<int> { ink };
        for (int i = 0; i < baseStaged.Data.Length; i++) {
            int c = baseStaged.Data[i];
            if (Solid(c) && !pal.Contains(c)) pal.Add(c);
        }
        for (int i = 0; i < outPx.Data.Length; i++) {
            if (keepMask[i]) continue;
            int c = outPx.Data[i];
            if (!Solid(c) || c == ink) continue;
            int best = c, bestD = int.MaxValue;
            foreach (int pcol in pal) {
                if (pcol == ink) continue;
                int d = DistSq(pcol, c);
                if (d < bestD) { bestD = d; best = pcol; }
            }
            if (bestD <= 360) outPx.Data[i] = best;
            else pal.Add(c);
        }

        if (!audit) {
            Directory.CreateDirectory(Path.GetDirectoryName(outputPath));
            using (var bmp = outPx.Image()) bmp.Save(outputPath, ImageFormat.Png);
        }
        staged = new Pixels(outputPath);
        Validate(outputPath);

        BaseDrift = 0; ChangedPx = 0;
        for (int y = 0; y < h; y++) {
            for (int x = 0; x < w; x++) {
                if (staged[x, y] != baseStaged[x, y]) {
                    ChangedPx++;
                    if (y >= hardLockY) BaseDrift++;
                }
            }
        }
        Pass = Pass && BaseDrift == 0 && ChangedPx > 0;
    }

    public void Process(string name, string category, string inputPath, int quad, string outputPath,
                        int width, int height, int spanH, int bottomY, int maxW,
                        double fixedPitch, double px, double py, bool isFoliage, bool search, bool audit) {
        Name = name; Category = category; w = width; h = height;
        targetSpanH = spanH; targetBottom = bottomY; TargetBottom = bottomY;
        maxSpanW = maxW; foliage = isFoliage;
        ink = foliage ? unchecked((int)0xff1e2b2b) : unchecked((int)0xff231c24);

        src = LoadRegion(inputPath, quad);
        srcBox = src.Bounds();

        if (fixedPitch > 0) {
            Pitch = fixedPitch;
        } else {
            // Core height spans (targetSpanH - 2) plus 2px external outline => targetSpanH total.
            double pByH = srcBox.Height / (double)Math.Max(4, targetSpanH - 1.2);
            double pByW = (maxSpanW > 0) ? (srcBox.Width / (double)Math.Max(4, maxSpanW - 1.2)) : 0;
            Pitch = Math.Max(pByH, pByW);
        }

        double bestLoss = double.MaxValue;
        double bestPx = px, bestPy = py;
        Pixels bestImg = null;

        int rad = search ? 2 : 0;
        for (int j = -rad; j <= rad; j++) {
            for (int i = -rad; i <= rad; i++) {
                double tx = Math.Round(px + i * 0.18, 4);
                double ty = Math.Round(py + j * 0.18, 4);
                double loss;
                var candidate = RenderAt(tx, ty, out loss);
                if (loss < bestLoss) {
                    bestLoss = loss; bestPx = tx; bestPy = ty; bestImg = candidate;
                }
            }
        }

        PhaseX = bestPx; PhaseY = bestPy;
        // Re-run at winning phase so cx/cy match winning alignment.
        double dummy;
        bestImg = RenderAt(bestPx, bestPy, out dummy);
        ConsolidatePalette(bestImg, ink, foliage ? 260 : 340);

        if (!audit) {
            Directory.CreateDirectory(Path.GetDirectoryName(outputPath));
            using (var bmp = bestImg.Image()) bmp.Save(outputPath, ImageFormat.Png);
        }
        staged = new Pixels(outputPath);
        Validate(outputPath);
    }

    void Validate(string file) {
        var p = staged;
        var box = p.Bounds();
        Size = p.W + "x" + p.H;
        Format = p.Format.ToString();
        Box = String.Format("{0},{1}..{2},{3} ({4}x{5})", box.Left, box.Top, box.Right - 1, box.Bottom - 1, box.Width, box.Height);
        Bottom = box.Bottom - 1;
        Semi = 0; Dirty = 0; Isolated = 0; InkErrors = 0;
        var uniq = new HashSet<int>();

        for (int y = 0; y < p.H; y++) {
            for (int x = 0; x < p.W; x++) {
                int c = p[x, y];
                int a = A(c);
                if (a > 0 && a < 255) Semi++;
                if (a == 0 && c != 0) Dirty++;
                if (!Solid(c)) continue;
                uniq.Add(c);
                if (p.Alone(x, y)) Isolated++;
                if (p.Edge(x, y) && c != ink) InkErrors++;
            }
        }
        Colors = uniq.Count;
        Components = Components8(p).Count;

        byte[] header = new byte[26];
        using (var f = File.OpenRead(file)) f.Read(header, 0, 26);

        Pass = p.W == w && p.H == h && p.Format == PixelFormat.Format32bppArgb &&
            header[24] == 8 && header[25] == 6 &&
            Semi == 0 && Dirty == 0 && Isolated == 0 && InkErrors == 0 &&
            Components == 1 && Bottom == targetBottom &&
            box.Left >= 1 && box.Right <= w - 1 && box.Top >= 1;
    }

    static Pixels LoadColumn(string path, int colIndex, int totalCols) {
        using (var b = new Bitmap(path)) {
            int cw = b.Width / totalCols;
            int x0 = colIndex * cw;
            int w0 = (colIndex == totalCols - 1) ? (b.Width - x0) : cw;
            return new Pixels(b, new Rectangle(x0, 0, w0, b.Height));
        }
    }

    static int SampleCoreOn(Pixels p, double u, double v, double pitch, bool isFoliage) {
        int solidCount = 0, maxA = 0;
        double sumW = 0, avgR = 0, avgG = 0, avgB = 0;
        for (int j = -3; j <= 3; j++) {
            for (int i = -3; i <= 3; i++) {
                int sx = (int)Math.Floor(u + i * pitch / 7.0);
                int sy = (int)Math.Floor(v + j * pitch / 7.0);
                int c = p[sx, sy];
                if (!Solid(c)) continue;
                solidCount++;
                int a = A(c);
                if (a > maxA) maxA = a;
                double weight = 1.0 / (1.0 + 0.25 * (i * i + j * j));
                sumW += weight;
                avgR += weight * R(c);
                avgG += weight * G(c);
                avgB += weight * B(c);
            }
        }
        if (solidCount < 21 || sumW <= 0) return 0;
        avgR /= sumW; avgG /= sumW; avgB /= sumW;
        int roughLuma = (int)((3 * avgR + 6 * avgG + avgB) / 10.0);
        if (solidCount < 44 && roughLuma < (isFoliage ? 50 : 54)) return 0;

        double sL = 0, sR = 0, sG = 0, sB = 0, sn = 0;
        for (int j = -1; j <= 1; j++) {
            for (int i = -1; i <= 1; i++) {
                int nc = p[Round(u + i * pitch), Round(v + j * pitch)];
                if (Solid(nc)) {
                    sL += Luma(nc); sR += R(nc); sG += G(nc); sB += B(nc); sn++;
                }
            }
        }
        int center = p[Round(u), Round(v)];
        double tr = avgR, tg = avgG, tb = avgB;
        if (Solid(center) && A(center) >= maxA - 4) {
            double mix = isFoliage ? 0.30 : 0.38;
            tr += (R(center) - tr) * mix;
            tg += (G(center) - tg) * mix;
            tb += (B(center) - tb) * mix;
        }
        if (sn > 0) {
            double detail = (3 * tr + 6 * tg + tb) / 10.0 - sL / sn;
            tr += Boost(tr - sR / sn, detail);
            tg += Boost(tg - sG / sn, detail);
            tb += Boost(tb - sB / sn, detail);
        }

        double bestScore = double.MaxValue;
        int pick = 0;
        int minAcceptA = Math.Max(128, maxA - 3);
        int x0 = Round(u - pitch * 0.5), x1 = Round(u + pitch * 0.5);
        int y0 = Round(v - pitch * 0.5), y1 = Round(v + pitch * 0.5);
        for (int j = y0; j <= y1; j++) {
            for (int i = x0; i <= x1; i++) {
                int c = p[i, j];
                if (!Solid(c) || A(c) < minAcceptA) continue;
                int cr = R(c), cg = G(c), cb = B(c);
                double chroma = Math.Max(cr, Math.Max(cg, cb)) - Math.Min(cr, Math.Min(cg, cb));
                double score = -4.5 * chroma + Sq(cr - tr) + 2.0 * Sq(cg - tg) + Sq(cb - tb)
                    + 280.0 * (Sq((i - u) / pitch) + Sq((j - v) / pitch));
                if (score < bestScore) { bestScore = score; pick = c; }
            }
        }
        return pick == 0 ? 0 : (pick | unchecked((int)0xff000000));
    }

    // Measure average RGB & alpha difference between base column and NB3 column at one target cell.
    static void CellDiff(Pixels baseCol, double bu, double bv, double bpitch,
                         Pixels nb3Col, double nu, double nv, double npitch,
                         out double rgbDiff, out double alphaDiff, out bool nb3Solid) {
        int bCnt = 0, nCnt = 0;
        double br = 0, bg = 0, bb = 0, nr = 0, ng = 0, nb = 0;
        for (int j = -2; j <= 2; j++) {
            for (int i = -2; i <= 2; i++) {
                int bc = baseCol[Round(bu + i * bpitch / 5.0), Round(bv + j * bpitch / 5.0)];
                int nc = nb3Col[Round(nu + i * npitch / 5.0), Round(nv + j * npitch / 5.0)];
                if (Solid(bc)) { bCnt++; br += R(bc); bg += G(bc); bb += B(bc); }
                if (Solid(nc)) { nCnt++; nr += R(nc); ng += G(nc); nb += B(nc); }
            }
        }
        alphaDiff = Math.Abs(bCnt - nCnt) / 25.0;
        nb3Solid = nCnt >= 11;
        if (bCnt > 0 && nCnt > 0) {
            br /= bCnt; bg /= bCnt; bb /= bCnt;
            nr /= nCnt; ng /= nCnt; nb /= nCnt;
            rgbDiff = Math.Sqrt(Sq(br - nr) + Sq(bg - ng) + Sq(bb - nb));
        } else {
            rgbDiff = (bCnt == 0 && nCnt == 0) ? 0.0 : 255.0;
        }
    }

    // Lock-base NB3 differential processor: registers the NB3 column directly onto
    // the approved base sprite's exact pixel grid (cx, cy, Pitch) and preserves
    // untouched base pixels 1:1 with zero drift while synthesizing only regions
    // supported by NB3 source-change evidence.
    public void ProcessDiff(string name, PropTool baseProp, string nb3BasePath, string nb3EditPath,
                            int colIndex, int lockRowsFromBottom, string outputPath, bool audit) {
        Name = name;
        Category = baseProp.Category;
        w = baseProp.w; h = baseProp.h;
        targetBottom = baseProp.targetBottom;
        TargetBottom = baseProp.TargetBottom;
        foliage = baseProp.foliage;
        ink = baseProp.ink;
        Pitch = baseProp.Pitch;
        PhaseX = baseProp.PhaseX;
        PhaseY = baseProp.PhaseY;

        var baseCol = LoadColumn(nb3BasePath, colIndex, 3);
        var nb3Col = LoadColumn(nb3EditPath, colIndex, 3);
        src = nb3Col;
        srcBox = nb3Col.Bounds();

        double scaleX = nb3Col.W / (double)baseCol.W;
        double scaleY = nb3Col.H / (double)baseCol.H;

        // Mapping from baseProp's original quadrant source coords -> baseCol coords:
        // In BuildNb3DiffBase, baseProp.srcBox was blitted at (dx, dy) in baseCol.
        int dx = (baseCol.W - baseProp.srcBox.Width) / 2 - baseProp.srcBox.Left;
        int dy = 720 - baseProp.srcBox.Height - baseProp.srcBox.Top;

        // Fine integer registration on the unchanged bottom 32% of baseCol.
        var bBounds = baseCol.Bounds();
        int regY0 = bBounds.Top + (int)(bBounds.Height * 0.68);
        int regY1 = bBounds.Bottom - 2;
        int bestDx = 0, bestDy = 0;
        double bestErr = double.MaxValue;
        for (int oy = -8; oy <= 8; oy++) {
            for (int ox = -8; ox <= 8; ox++) {
                double err = 0; int samples = 0;
                for (int y = regY0; y < regY1; y += 4) {
                    for (int x = bBounds.Left; x < bBounds.Right; x += 4) {
                        int bc = baseCol[x, y];
                        int nx = Round(x * scaleX) + ox;
                        int ny = Round(y * scaleY) + oy;
                        int nc = nb3Col[nx, ny];
                        bool bs = Solid(bc), ns = Solid(nc);
                        if (bs != ns) { err += 40000; samples++; }
                        else if (bs) {
                            err += Sq(R(bc) - R(nc)) + Sq(G(bc) - G(nc)) + Sq(B(bc) - B(nc));
                            samples++;
                        }
                    }
                }
                if (samples > 0 && err / samples < bestErr) {
                    bestErr = err / samples; bestDx = ox; bestDy = oy;
                }
            }
        }
        regDx = bestDx; regDy = bestDy;

        // Extract base interior core (non-ink solid pixels of approved base staged PNG).
        var baseStaged = baseProp.staged;
        var core = new Pixels(w, h);
        double npitch = Pitch * scaleX;
        int hardLockY = targetBottom - lockRowsFromBottom + 1;

        for (int y = 1; y < h - 1; y++) {
            for (int x = 1; x < w - 1; x++) {
                int bpx = baseStaged[x, y];
                bool baseCore = Solid(bpx) && bpx != ink;

                double bu = baseProp.cx + x * Pitch + dx;
                double bv = baseProp.cy + y * Pitch + dy;
                double nu = bu * scaleX + regDx;
                double nv = bv * scaleY + regDy;

                // Hard-locked bottom band: guaranteed 100% identical to approved base.
                if (y >= hardLockY) {
                    if (baseCore) core[x, y] = bpx;
                    continue;
                }

                double rgbDiff, aDiff;
                bool nb3Solid;
                CellDiff(baseCol, bu, bv, Pitch, nb3Col, nu, nv, npitch, out rgbDiff, out aDiff, out nb3Solid);

                if (baseCore) {
                    // Preserve approved base pixel verbatim whenever NB3 did not edit this cell.
                    if (nb3Solid && aDiff < 0.25 && rgbDiff < 26.0) {
                        core[x, y] = bpx;
                    } else if (nb3Solid) {
                        int sampled = SampleCoreOn(nb3Col, nu, nv, npitch, foliage);
                        core[x, y] = sampled != 0 ? sampled : bpx;
                    } else {
                        core[x, y] = 0; // Removed by NB3 (e.g. mined crystals)
                    }
                } else {
                    // Outside base core: add newly appearing NB3 features (e.g. opened lid, newly exposed wood).
                    if (nb3Solid && (aDiff >= 0.20 || rgbDiff >= 24.0)) {
                        core[x, y] = SampleCoreOn(nb3Col, nu, nv, npitch, foliage);
                    }
                }
            }
        }

        // Drop tiny isolated core specks (<= 2 px).
        var comps = Components8(core);
        if (comps.Count > 1) {
            for (int i = 1; i < comps.Count; i++) {
                if (comps[i].Count <= 2) {
                    foreach (int idx in comps[i]) core.Data[idx] = 0;
                }
            }
        }

        // Wrap crisp 1px external ink outline around core.
        var outPx = new Pixels(w, h);
        Array.Copy(core.Data, outPx.Data, core.Data.Length);
        for (int y = 0; y < h; y++) {
            for (int x = 0; x < w; x++) {
                if (!Solid(core[x, y])) continue;
                if (x > 0 && !Solid(core[x - 1, y])) outPx[x - 1, y] = ink;
                if (x + 1 < w && !Solid(core[x + 1, y])) outPx[x + 1, y] = ink;
                if (y > 0 && !Solid(core[x, y - 1])) outPx[x, y - 1] = ink;
                if (y + 1 < h && !Solid(core[x, y + 1])) outPx[x, y + 1] = ink;
            }
        }

        // Preserve exact locked-bottom-band pixels (including outline) verbatim from baseStaged!
        for (int y = hardLockY; y < h; y++) {
            for (int x = 0; x < w; x++) {
                outPx[x, y] = baseStaged[x, y];
            }
        }

        // Gently consolidate only newly added pixels onto a clean ramp (never altering locked base pixels).
        var keepMask = new bool[w * h];
        for (int y = 0; y < h; y++)
            for (int x = 0; x < w; x++)
                if (outPx[x, y] == baseStaged[x, y]) keepMask[y * w + x] = true;

        var pal = new List<int> { ink };
        for (int i = 0; i < baseStaged.Data.Length; i++) {
            int c = baseStaged.Data[i];
            if (Solid(c) && !pal.Contains(c)) pal.Add(c);
        }
        for (int i = 0; i < outPx.Data.Length; i++) {
            if (keepMask[i]) continue;
            int c = outPx.Data[i];
            if (!Solid(c) || c == ink) continue;
            int best = c, bestD = int.MaxValue;
            foreach (int pcol in pal) {
                if (pcol == ink) continue;
                int d = DistSq(pcol, c);
                if (d < bestD) { bestD = d; best = pcol; }
            }
            if (bestD <= 360) outPx.Data[i] = best;
            else pal.Add(c);
        }

        if (!audit) {
            Directory.CreateDirectory(Path.GetDirectoryName(outputPath));
            using (var bmp = outPx.Image()) bmp.Save(outputPath, ImageFormat.Png);
        }
        staged = new Pixels(outputPath);
        Validate(outputPath);

        // Compute drift on hard-locked bottom band & total changed pixels vs base.
        BaseDrift = 0; ChangedPx = 0;
        for (int y = 0; y < h; y++) {
            for (int x = 0; x < w; x++) {
                if (staged[x, y] != baseStaged[x, y]) {
                    ChangedPx++;
                    if (y >= hardLockY) BaseDrift++;
                }
            }
        }
        Pass = Pass && BaseDrift == 0 && ChangedPx > 0;
    }

    // Build side-by-side Base vs Diff review sheet (3 pairs: 3x base, 3x diff,
    // 3x pixel-change overlay showing zero base drift, plus 2x real Godot scene strip).
    public static void BuildDiffReviewSheet(PropTool[] bases, PropTool[] diffs, string outPath) {
        const int cardW = 940, cardH = 196, gap = 14, margin = 16, topTitle = 46, mockH = 164;
        int totalW = cardW + margin * 2;
        int totalH = topTitle + bases.Length * (cardH + gap) + mockH + margin;

        Directory.CreateDirectory(Path.GetDirectoryName(outPath));
        using (var sheet = new Bitmap(totalW, totalH, PixelFormat.Format32bppArgb))
        using (var g = Graphics.FromImage(sheet)) {
            g.Clear(Paper);
            DrawText(g, "NB3 锁底状态差分复核（3 组：普通开箱 / 稀有开箱 / 蓝晶矿簇采空 · 零底座漂移验收）", margin, 12, 17, White);

            for (int i = 0; i < bases.Length; i++) {
                var bp = bases[i];
                var dp = diffs[i];
                int ox = margin, oy = topTitle + i * (cardH + gap);
                using (var br = new SolidBrush(Card)) g.FillRectangle(br, ox, oy, cardW, cardH);

                DrawText(g, bp.Name + "  →  " + dp.Name + "  (" + dp.Size + ")", ox + 12, oy + 8, 14, dp.Pass ? Mint : Gold);
                DrawText(g, String.Format("底 y={0} · BaseDrift={1} · ChangedPx={2} · reg=({3:+0;-0;0},{4:+0;-0;0}) · {5}",
                    dp.Bottom, dp.BaseDrift, dp.ChangedPx, dp.regDx, dp.regDy, dp.Pass ? "PASS" : "CHECK"), ox + 485, oy + 10, 12, White);

                int k = 3;
                int bw = dp.w * k, bh = dp.h * k;
                int boxY = oy + 36, boxH = 148;
                int[] boxX = { ox + 16, ox + 216, ox + 416, ox + 636 };
                string[] labels = { "NB3 原图参考", "基准态 3×", "差分态 3×", "像素变化热图（青=锁底0漂移 / 粉=变更）" };

                // 0: NB3 source crop
                var r0 = new Rectangle(boxX[0], boxY, 180, boxH);
                Checker(g, r0, 8);
                using (var sb = dp.src.Image()) {
                    var b = dp.srcBox;
                    float sc = Math.Min((r0.Width - 10) / (float)b.Width, (r0.Height - 10) / (float)b.Height);
                    int dw = Round(b.Width * sc), dh = Round(b.Height * sc);
                    g.InterpolationMode = System.Drawing.Drawing2D.InterpolationMode.HighQualityBicubic;
                    g.DrawImage(sb, new Rectangle(r0.X + (r0.Width - dw) / 2, r0.Y + (r0.Height - dh) / 2, dw, dh), b, GraphicsUnit.Pixel);
                }
                DrawText(g, labels[0], r0.X + 46, r0.Bottom + 1, 11, White);

                // 1: Base 3x
                var r1 = new Rectangle(boxX[1], boxY, 180, boxH);
                Checker(g, r1, 9);
                int px1 = r1.X + (r1.Width - bw) / 2, py1 = r1.Y + (r1.Height - bh) / 2;
                Blit(g, bp.staged, px1, py1, k);
                using (var pen = new Pen(Aqua, 1)) g.DrawLine(pen, r1.X + 6, py1 + bp.Bottom * k + 2, r1.Right - 6, py1 + bp.Bottom * k + 2);
                DrawText(g, labels[1], r1.X + 58, r1.Bottom + 1, 11, White);

                // 2: Diff 3x
                var r2 = new Rectangle(boxX[2], boxY, 180, boxH);
                Checker(g, r2, 9);
                int px2 = r2.X + (r2.Width - bw) / 2, py2 = r2.Y + (r2.Height - bh) / 2;
                Blit(g, dp.staged, px2, py2, k);
                using (var pen = new Pen(Aqua, 1)) g.DrawLine(pen, r2.X + 6, py2 + dp.Bottom * k + 2, r2.Right - 6, py2 + dp.Bottom * k + 2);
                DrawText(g, labels[2], r2.X + 58, r2.Bottom + 1, 11, Mint);

                // 3: Diff mask 3x (Cyan = unchanged solid, Pink = changed/added, Yellow = removed)
                var r3 = new Rectangle(boxX[3], boxY, 286, boxH);
                using (var br = new SolidBrush(ColorOf(0x16202c))) g.FillRectangle(br, r3);
                var mask = new Pixels(dp.w, dp.h);
                for (int y = 0; y < dp.h; y++) {
                    for (int x = 0; x < dp.w; x++) {
                        int bc = bp.staged[x, y], dc = dp.staged[x, y];
                        if (bc == dc && Solid(bc)) mask[x, y] = unchecked((int)0xff40d8c8); // locked identical
                        else if (bc != dc && Solid(dc)) mask[x, y] = unchecked((int)0xffff5c93); // changed/added
                        else if (bc != dc && Solid(bc)) mask[x, y] = unchecked((int)0x88ffd257); // removed
                    }
                }
                int px3 = r3.X + (r3.Width - bw) / 2, py3 = r3.Y + (r3.Height - bh) / 2;
                Blit(g, mask, px3, py3, k);
                DrawText(g, labels[3], r3.X + 18, r3.Bottom + 1, 11, Gold);
            }

            // Bottom 2x real Godot 1:1 ground-contact mock showing all 3 pairs side by side
            int mockY = topTitle + bases.Length * (cardH + gap);
            int sceneW = cardW / 2, sceneH = (mockH - 28) / 2;
            using (var br = new SolidBrush(Card)) g.FillRectangle(br, margin, mockY, cardW, mockH);
            DrawText(g, "实机 2× 1:1 切换效果模拟（每组左=初始态 · 右=开启/采空态，核对箱体与岩座零跳动）", margin + 12, mockY + 5, 13, Mint);

            using (var scene = new Bitmap(sceneW, sceneH, PixelFormat.Format32bppArgb)) {
                using (var sg = Graphics.FromImage(scene)) {
                    int splitCol = 10;
                    for (int ty = 0; ty <= sceneH / 32; ty++)
                        for (int tx = 0; tx <= sceneW / 32; tx++)
                            using (var tile = tx < splitCol ? MockCobbleTile((tx * 5 + ty * 11) % 3) : MockGrassTile((tx * 7 + ty * 13) % 3))
                                sg.DrawImageUnscaled(tile, tx * 32, ty * 32);

                    int ay = sceneH - 18;
                    DrawGodotProp(sg, bases[0], 54,  ay, -13, 1, 28, 9);
                    DrawGodotProp(sg, diffs[0], 106, ay, -13, 1, 28, 9);
                    DrawGodotProp(sg, bases[1], 196, ay, -13, 1, 28, 9);
                    DrawGodotProp(sg, diffs[1], 248, ay, -13, 1, 28, 9);
                    DrawGodotProp(sg, bases[2], 354, ay, -14, 2, 32, 10);
                    DrawGodotProp(sg, diffs[2], 418, ay, -14, 2, 32, 10);
                }
                var spx = new Pixels(scene, new Rectangle(0, 0, sceneW, sceneH));
                Blit(g, spx, margin + (cardW - sceneW * 2) / 2, mockY + 26, 2);
            }

            sheet.Save(outPath, ImageFormat.Png);
        }
    }

    // Export a clean 16:9 (1536x864) transparent 3-in-1 NB3 editing base containing
    // [chest_common_closed | chest_rare_closed | ore_vein] with generous top headroom
    // for opened chest lids and identical bottom baselines.
    public static void BuildNb3DiffBase(string craftSheet, string natureSheet, string outPath) {
        var c0 = LoadRegion(craftSheet, 2);  // BL: chest_common_closed
        var c1 = LoadRegion(craftSheet, 3);  // BR: chest_rare_closed
        var c2 = LoadRegion(natureSheet, 1); // TR: ore_vein
        Pixels[] items = { c0, c1, c2 };

        const int W = 1536, H = 864, colW = 512, baseBottomY = 720;
        Directory.CreateDirectory(Path.GetDirectoryName(outPath));
        using (var canvas = new Bitmap(W, H, PixelFormat.Format32bppArgb))
        using (var g = Graphics.FromImage(canvas)) {
            g.Clear(Color.Transparent);
            g.InterpolationMode = System.Drawing.Drawing2D.InterpolationMode.NearestNeighbor;
            for (int k = 0; k < 3; k++) {
                var px = items[k];
                var b = px.Bounds();
                int dx = k * colW + (colW - b.Width) / 2;
                int dy = baseBottomY - b.Height;
                using (var bmp = px.Image()) {
                    g.DrawImage(bmp, new Rectangle(dx, dy, b.Width, b.Height), b, GraphicsUnit.Pixel);
                }
            }
            canvas.Save(outPath, ImageFormat.Png);
        }
    }

    // Rendering helpers for combined comparison + in-game mock sheet.
    static readonly Color Paper = ColorOf(0x182332), Card = ColorOf(0x233142), White = ColorOf(0xf4efe3), Mint = ColorOf(0x72ead1), Gold = ColorOf(0xffde59), Aqua = ColorOf(0x42fcff);

    static void DrawText(Graphics g, string s, int x, int y, int size, Color color) {
        using (var font = new Font("Microsoft YaHei UI", size, FontStyle.Regular, GraphicsUnit.Pixel))
        using (var brush = new SolidBrush(color)) g.DrawString(s, font, brush, x, y);
    }

    static void Checker(Graphics g, Rectangle area, int unit) {
        using (var light = new SolidBrush(ColorOf(0xbcc4c6)))
        using (var dark = new SolidBrush(ColorOf(0xa6b0b5))) {
            g.FillRectangle(light, area);
            for (int y = 0; y < area.Height; y += unit)
                for (int x = ((y / unit) % 2) * unit; x < area.Width; x += unit * 2)
                    g.FillRectangle(dark, area.X + x, area.Y + y, Math.Min(unit, area.Width - x), Math.Min(unit, area.Height - y));
        }
    }

    static void Blit(Graphics g, Pixels p, int x, int y, int k) {
        var q = new Pixels(p.W * k, p.H * k);
        for (int j = 0; j < q.H; j++)
            for (int i = 0; i < q.W; i++)
                q[i, j] = p[i / k, j / k];
        using (var b = q.Image()) g.DrawImageUnscaled(b, x, y);
    }

    static Bitmap MockGrassTile(int v) {
        var b = new Bitmap(32, 32, PixelFormat.Format32bppArgb);
        using (var g = Graphics.FromImage(b)) g.Clear(ColorOf(0x74a85a));
        long seed = 1007 + v * 97;
        for (int i = 0; i < 28; i++) {
            seed = (seed * 1103515245 + 12345) & 0x7fffffff;
            int x = (int)(seed % 30);
            seed = (seed * 1103515245 + 12345) & 0x7fffffff;
            int y = (int)(seed % 30);
            Color col = ColorOf(i % 3 == 0 ? 0x88ba66 : i % 3 == 1 ? 0x5f914c : 0x4f7d43);
            b.SetPixel(x, y, col);
            if (i % 4 == 0) b.SetPixel(x + 1, y, col);
        }
        return b;
    }

    static Bitmap MockCobbleTile(int v) {
        var b = new Bitmap(32, 32, PixelFormat.Format32bppArgb);
        using (var g = Graphics.FromImage(b)) g.Clear(ColorOf(0xc4bca9));
        for (int y = 0; y < 32; y++)
            for (int x = 0; x < 32; x++) {
                int row = y / 11, j = y % 11, offset = (row * 7 + v * 5) % 14;
                int u = x - offset + 14, i = u % 14;
                int stone = ((u / 14 - 1 + row + v) & 1) == 0 ? 0xd8d1be : 0xcfc6b0;
                if (j == 9 || (i == 0 && j < 10)) b.SetPixel(x, y, ColorOf(0x918a7b));
                else if (j > 0 && j <= 8 && i <= 12) b.SetPixel(x, y, ColorOf(j <= 2 && i < 12 ? 0xe8e2d1 : stone));
            }
        return b;
    }

    // Exact 1:1 replica of PixelArtFactory.get_shadow_texture(w, h) half-pixel rasterizer.
    static Bitmap GodotShadow(int sw, int sh) {
        var b = new Bitmap(sw, sh, PixelFormat.Format32bppArgb);
        double cx0 = sw * 0.5, cy0 = sh * 0.5, rx = sw * 0.45, ry = sh * 0.42;
        var col = Color.FromArgb(92, 20, 36, 48); // Color(0.08, 0.14, 0.19, 0.36)
        for (int y = 0; y < sh; y++)
            for (int x = 0; x < sw; x++)
                if (Sq((x + 0.5 - cx0) / rx) + Sq((y + 0.5 - cy0) / ry) <= 1.0)
                    b.SetPixel(x, y, col);
        return b;
    }

    // Exact 1:1 replica of PixelArtFactory.get_building_shadow_texture(w, h) for straight benches.
    static Bitmap GodotRectShadow(int sw, int sh) {
        var b = new Bitmap(sw, sh, PixelFormat.Format32bppArgb);
        var shade = Color.FromArgb(61, 36, 46, 64);
        var contact = Color.FromArgb(105, 28, 34, 46);
        for (int y = 0; y < sh; y++) {
            int inset = Math.Max(0, 2 - Math.Min(y, sh - 1 - y));
            bool atWall = y >= sh / 2 - 1 && y < sh / 2 + 2;
            var col = atWall ? contact : shade;
            for (int x = inset; x < sw - inset; x++) b.SetPixel(x, y, col);
        }
        return b;
    }

    static void DrawGodotProp(Graphics sg, PropTool p, int ax, int ay, int sprY, int shY, int shW, int shH, bool rectShadow) {
        if (shW > 0 && shH > 0) {
            using (var sh = rectShadow ? GodotRectShadow(shW, shH) : GodotShadow(shW, shH))
                sg.DrawImageUnscaled(sh, ax - shW / 2, ay + shY - shH / 2);
        }
        using (var im = p.staged.Image())
            sg.DrawImageUnscaled(im, ax - p.w / 2, ay + sprY - p.h / 2);
    }

    static void DrawGodotProp(Graphics sg, PropTool p, int ax, int ay, int sprY, int shY, int shW, int shH) {
        DrawGodotProp(sg, p, ax, ay, sprY, shY, shW, shH, false);
    }

    public static void BuildReviewSheet(PropTool[] jobs, string outPath) {
        const int cols = 4, rows = 2;
        const int cardW = 310, cardH = 266, gap = 14, margin = 16, topTitle = 46;
        const int mockH = 228;
        int totalW = margin * 2 + cols * cardW + (cols - 1) * gap;
        int totalH = topTitle + rows * cardH + (rows - 1) * gap + gap + mockH + margin;

        Directory.CreateDirectory(Path.GetDirectoryName(outPath));
        using (var sheet = new Bitmap(totalW, totalH, PixelFormat.Format32bppArgb))
        using (var g = Graphics.FromImage(sheet)) {
            g.Clear(Paper);
            DrawText(g, "第一批高频场景摆件（8 件静态成品） · 原图裁切 vs 1× / 3× 像素成品 + 2× 实机草地/广场模拟", margin, 12, 18, White);

            for (int i = 0; i < Math.Min(8, jobs.Length); i++) {
                var job = jobs[i];
                int col = i % cols, row = i / cols;
                int ox = margin + col * (cardW + gap);
                int oy = topTitle + row * (cardH + gap);

                using (var br = new SolidBrush(Card)) g.FillRectangle(br, ox, oy, cardW, cardH);
                DrawText(g, job.Name + "  (" + job.Size + ")", ox + 10, oy + 8, 14, job.Pass ? Mint : Gold);
                DrawText(g, "底 y=" + job.Bottom + " · 色=" + job.Colors + (job.Pass ? " · PASS" : " · CHECK"), ox + 10, oy + 27, 11, White);

                // Left box: source crop (scaled to fit 120x120)
                var srcRect = new Rectangle(ox + 12, oy + 48, 116, 156);
                Checker(g, srcRect, 8);
                using (var sb = job.src.Image()) {
                    var b = job.srcBox;
                    float sc = Math.Min((srcRect.Width - 12) / (float)b.Width, (srcRect.Height - 12) / (float)b.Height);
                    int dw = Round(b.Width * sc), dh = Round(b.Height * sc);
                    g.InterpolationMode = System.Drawing.Drawing2D.InterpolationMode.HighQualityBicubic;
                    g.DrawImage(sb, new Rectangle(srcRect.X + (srcRect.Width - dw) / 2, srcRect.Y + (srcRect.Height - dh) / 2, dw, dh), b, GraphicsUnit.Pixel);
                }
                DrawText(g, "原图参考", ox + 42, oy + 210, 11, White);

                // Right top: 3x staged pixel art with baseline marker
                int k = 3;
                int sw = job.w * k, sh = job.h * k;
                var dstBox = new Rectangle(ox + 140, oy + 48, 158, 156);
                Checker(g, dstBox, 9);
                int px0 = dstBox.X + (dstBox.Width - sw) / 2;
                int py0 = dstBox.Y + (dstBox.Height - sh) / 2;
                Blit(g, job.staged, px0, py0, k);
                using (var pen = new Pen(Aqua, 1)) {
                    int by = py0 + job.Bottom * k + 2;
                    g.DrawLine(pen, dstBox.X + 4, by, dstBox.Right - 4, by);
                }
                DrawText(g, "3× 成品 (青线=底边)", ox + 168, oy + 210, 11, Mint);

                // Bottom mini bar: 1x native pixel size on grass/cobble preview swatch
                var oneBox = new Rectangle(ox + 12, oy + 230, 286, 30);
                using (var br = new SolidBrush(ColorOf(job.Category == "nature" || job.Name.StartsWith("bush") || job.Name == "ore_vein" ? 0x6ea055 : 0xbdb5a2)))
                    g.FillRectangle(br, oneBox);
                DrawText(g, "1× 原寸:", ox + 18, oy + 238, 11, ColorOf(0x1c2529));
                int oneY = oneBox.Y + Math.Max(0, (oneBox.Height - job.h) / 2);
                using (var sb1 = job.staged.Image()) {
                    g.InterpolationMode = System.Drawing.Drawing2D.InterpolationMode.NearestNeighbor;
                    if (job.h <= oneBox.Height) g.DrawImageUnscaled(sb1, ox + 84, oneY);
                    else g.DrawImageUnscaled(sb1, ox + 84, oneBox.Bottom - job.h);
                }
                DrawText(g, job.Box, ox + 148, oy + 238, 11, ColorOf(0x1c2529));
            }

            // Bottom strip: 2x real in-game scale mock (grass left + cobble plaza right)
            int mockY = topTitle + rows * cardH + (rows - 1) * gap + gap;
            int mockW = totalW - margin * 2;
            int sceneW = mockW / 2, sceneH = (mockH - 28) / 2; // 1x logical canvas scaled 2x
            using (var br = new SolidBrush(Card)) g.FillRectangle(br, margin, mockY, mockW, mockH);
            DrawText(g, "实机 2× 1:1 坐标贴地模拟（精确复现 Godot Shadow 与 Sprite 偏移 · 左：悬崖/松林草地 · 右：港镇石板广场）", margin + 12, mockY + 5, 13, Mint);

            using (var scene = new Bitmap(sceneW, sceneH, PixelFormat.Format32bppArgb)) {
                using (var sg = Graphics.FromImage(scene)) {
                    int splitCol = (sceneW / 32) / 2;
                    for (int ty = 0; ty <= sceneH / 32; ty++) {
                        for (int tx = 0; tx <= sceneW / 32; tx++) {
                            using (var tile = tx < splitCol ? MockGrassTile((tx * 7 + ty * 13) % 3) : MockCobbleTile((tx * 5 + ty * 11) % 3))
                                sg.DrawImageUnscaled(tile, tx * 32, ty * 32);
                        }
                    }
                    var byName = jobs.ToDictionary(j => j.Name);
                    int ay = sceneH - 22;
                    // Exact Godot scene positions: (name, anchorX, sprY, shY, shW, shH)
                    PropTool p;
                    if (byName.TryGetValue("cliff_rock", out p))     DrawGodotProp(sg, p, 44,  ay, -10, 2, 30, 10);
                    if (byName.TryGetValue("bush_full", out p))      DrawGodotProp(sg, p, 100, ay, -10, 0, 0,  0);
                    if (byName.TryGetValue("bush_cut", out p))       DrawGodotProp(sg, p, 146, ay, -10, 0, 0,  0);
                    if (byName.TryGetValue("ore_vein", out p))       DrawGodotProp(sg, p, 202, ay, -14, 2, 32, 10);
                    if (byName.TryGetValue("training_dummy", out p)) DrawGodotProp(sg, p, 264, ay, -20, 1, 24, 8);

                    if (byName.TryGetValue("bench", out p))               DrawGodotProp(sg, p, splitCol * 32 + 56,  ay, -10, 1, 36, 8, true);
                    if (byName.TryGetValue("chest_common_closed", out p)) DrawGodotProp(sg, p, splitCol * 32 + 132, ay, -13, 1, 28, 9);
                    if (byName.TryGetValue("chest_rare_closed", out p))   DrawGodotProp(sg, p, splitCol * 32 + 196, ay, -13, 1, 28, 9);
                }
                var spx = new Pixels(scene, new Rectangle(0, 0, sceneW, sceneH));
                Blit(g, spx, margin + (mockW - sceneW * 2) / 2, mockY + 26, 2);
            }

            sheet.Save(outPath, ImageFormat.Png);
        }
    }

    static Bitmap MockWaterTile(int v) {
        var b = new Bitmap(32, 32, PixelFormat.Format32bppArgb);
        using (var g = Graphics.FromImage(b)) {
            g.Clear(ColorOf(0x4793c7));
            int off = (v % 3) * 8;
            using (var hi1 = new SolidBrush(ColorOf(0x88d4f2)))
            using (var hi2 = new SolidBrush(ColorOf(0xb9ecff))) {
                g.FillRectangle(hi1, 6, (4 + off) % 26, 4, 6);
                g.FillRectangle(hi2, 18, (14 + off) % 24, 5, 7);
            }
        }
        return b;
    }

    static Bitmap MockWoodFloorTile(int v) {
        var b = new Bitmap(32, 32, PixelFormat.Format32bppArgb);
        using (var g = Graphics.FromImage(b)) {
            g.Clear(ColorOf(v % 2 == 0 ? 0x6b4a35 : 0x634430));
            using (var hi = new SolidBrush(ColorOf(0x7e5940)))
            using (var dk = new SolidBrush(ColorOf(0x4a3122))) {
                for (int y = 0; y < 32; y += 8) {
                    g.FillRectangle(hi, 0, y, 32, 1);
                    g.FillRectangle(dk, 0, y + 7, 32, 1);
                    int j = ((y * 5 + v * 11) % 24) + 4;
                    g.FillRectangle(dk, j, y, 1, 8);
                }
            }
        }
        return b;
    }

    static Bitmap MockInteriorWallTile() {
        var b = new Bitmap(32, 32, PixelFormat.Format32bppArgb);
        using (var g = Graphics.FromImage(b)) {
            g.Clear(ColorOf(0x473d3d));
            using (var top = new SolidBrush(ColorOf(0x634b3b)))
            using (var bot = new SolidBrush(ColorOf(0x594132)))
            using (var st1 = new SolidBrush(ColorOf(0x5c5252)))
            using (var st2 = new SolidBrush(ColorOf(0x544b4b))) {
                g.FillRectangle(top, 0, 0, 32, 5);
                g.FillRectangle(bot, 0, 26, 32, 6);
                g.FillRectangle(st1, 2, 6, 13, 8);
                g.FillRectangle(st2, 17, 6, 13, 8);
                g.FillRectangle(st2, 2, 16, 13, 8);
                g.FillRectangle(st1, 17, 16, 13, 8);
            }
        }
        return b;
    }

    static Bitmap GodotFountainShadow(int sw, int sh) {
        var b = new Bitmap(sw, sh, PixelFormat.Format32bppArgb);
        double cx0 = sw * 0.5, cy0 = sh * 0.5;
        double rxOut = sw * 0.48, ryOut = sh * 0.47;
        double rxIn = sw * 0.43, ryIn = sh * 0.39;
        var shade = Color.FromArgb(61, 36, 46, 64);
        var contact = Color.FromArgb(105, 28, 34, 46);
        for (int y = 0; y < sh; y++) {
            for (int x = 0; x < sw; x++) {
                double dx = x + 0.5 - cx0, dy = y + 0.5 - cy0;
                if (Sq(dx / rxIn) + Sq(dy / ryIn) <= 1.0) b.SetPixel(x, y, contact);
                else if (Sq(dx / rxOut) + Sq(dy / ryOut) <= 1.0) b.SetPixel(x, y, shade);
            }
        }
        return b;
    }

    public static void BuildBatch2ReviewSheet(PropTool[] jobs, string outPath) {
        const int cols = 4, rows = 2;
        const int cardW = 340, cardH = 290, gap = 14, margin = 16, topTitle = 46;
        const int mockH = 276;
        int totalW = margin * 2 + cols * cardW + (cols - 1) * gap;
        int totalH = topTitle + rows * cardH + (rows - 1) * gap + gap + mockH + margin;

        Directory.CreateDirectory(Path.GetDirectoryName(outPath));
        using (var sheet = new Bitmap(totalW, totalH, PixelFormat.Format32bppArgb))
        using (var g = Graphics.FromImage(sheet)) {
            g.Clear(Paper);
            DrawText(g, "第二批摆件（港镇烟火 4 件 + 铁匠铺室内 4 件） · 原图裁切 vs 2×/3× 像素成品 + 2× 港镇广场/室内实机模拟", margin, 12, 18, White);

            for (int i = 0; i < Math.Min(8, jobs.Length); i++) {
                var job = jobs[i];
                int col = i % cols, row = i / cols;
                int ox = margin + col * (cardW + gap);
                int oy = topTitle + row * (cardH + gap);

                using (var br = new SolidBrush(Card)) g.FillRectangle(br, ox, oy, cardW, cardH);
                DrawText(g, job.Name + "  (" + job.Size + ")", ox + 10, oy + 8, 14, job.Pass ? Mint : Gold);
                DrawText(g, "底 y=" + job.Bottom + " · 色=" + job.Colors + " · 框=" + job.Box + (job.Pass ? " · PASS" : " · CHECK"), ox + 10, oy + 27, 11, White);

                var srcRect = new Rectangle(ox + 10, oy + 48, 132, 168);
                Checker(g, srcRect, 8);
                using (var sb = job.src.Image()) {
                    var b = job.srcBox;
                    float sc = Math.Min((srcRect.Width - 10) / (float)b.Width, (srcRect.Height - 10) / (float)b.Height);
                    int dw = Round(b.Width * sc), dh = Round(b.Height * sc);
                    g.InterpolationMode = System.Drawing.Drawing2D.InterpolationMode.HighQualityBicubic;
                    g.DrawImage(sb, new Rectangle(srcRect.X + (srcRect.Width - dw) / 2, srcRect.Y + (srcRect.Height - dh) / 2, dw, dh), b, GraphicsUnit.Pixel);
                }
                DrawText(g, "原图参考", ox + 50, oy + 220, 11, White);

                int k = (job.w > 56 || job.h > 56) ? 2 : 3;
                int sw = job.w * k, sh = job.h * k;
                var dstBox = new Rectangle(ox + 150, oy + 48, 180, 168);
                Checker(g, dstBox, 9);
                int px0 = dstBox.X + (dstBox.Width - sw) / 2;
                int py0 = dstBox.Y + (dstBox.Height - sh) / 2;
                Blit(g, job.staged, px0, py0, k);
                using (var pen = new Pen(Aqua, 1)) {
                    int by = py0 + job.Bottom * k + (k - 1);
                    g.DrawLine(pen, dstBox.X + 4, by, dstBox.Right - 4, by);
                }
                DrawText(g, k + "× 成品 (青线=底边)", ox + 186, oy + 220, 11, Mint);

                var oneBox = new Rectangle(ox + 10, oy + 240, 320, 42);
                int bgHex = job.Name == "harbor_boat" ? 0x4793c7 : (job.Category == "interiors" ? 0x6b4a35 : 0xbdb5a2);
                using (var br = new SolidBrush(ColorOf(bgHex))) g.FillRectangle(br, oneBox);
                DrawText(g, "1×:", ox + 16, oy + 254, 11, job.Category == "interiors" || job.Name == "harbor_boat" ? White : ColorOf(0x1c2529));
                using (var sb1 = job.staged.Image()) {
                    g.InterpolationMode = System.Drawing.Drawing2D.InterpolationMode.NearestNeighbor;
                    if (job.h <= oneBox.Height - 2) {
                        g.DrawImageUnscaled(sb1, ox + 46, oneBox.Y + (oneBox.Height - job.h) / 2);
                    } else {
                        // Show cropped bottom-half + full note if taller than 40px
                        int showH = oneBox.Height - 2;
                        g.DrawImage(sb1, new Rectangle(ox + 46, oneBox.Y + 1, job.w, showH), new Rectangle(0, job.h - showH, job.w, showH), GraphicsUnit.Pixel);
                    }
                }
                DrawText(g, "Pitch=" + job.Pitch.ToString("F2") + " · 相位(" + job.PhaseX.ToString("F2") + "," + job.PhaseY.ToString("F2") + ")", ox + 144, oy + 254, 11, job.Category == "interiors" || job.Name == "harbor_boat" ? White : ColorOf(0x1c2529));
            }

            int mockY = topTitle + rows * cardH + (rows - 1) * gap + gap;
            int mockW = totalW - margin * 2;
            int sceneW = mockW / 2, sceneH = (mockH - 28) / 2;
            using (var br = new SolidBrush(Card)) g.FillRectangle(br, margin, mockY, mockW, mockH);
            DrawText(g, "实机 2× 1:1 坐标模拟（左：月牙港镇石板广场 + 海面渔船 · 右：红炉铁匠铺石墙与木地板）", margin + 12, mockY + 5, 13, Mint);

            using (var scene = new Bitmap(sceneW, sceneH, PixelFormat.Format32bppArgb)) {
                using (var sg = Graphics.FromImage(scene)) {
                    int splitCol = 12; // 384px left harbor, right interior
                    int waterCol = 8;  // harbor water strip
                    for (int ty = 0; ty <= sceneH / 32; ty++) {
                        for (int tx = 0; tx <= sceneW / 32; tx++) {
                            if (tx < waterCol) {
                                using (var t = MockCobbleTile((tx * 5 + ty * 11) % 3)) sg.DrawImageUnscaled(t, tx * 32, ty * 32);
                            } else if (tx < splitCol) {
                                using (var t = MockWaterTile((tx + ty) % 3)) sg.DrawImageUnscaled(t, tx * 32, ty * 32);
                            } else {
                                using (var t = ty == 0 ? MockInteriorWallTile() : MockWoodFloorTile((tx + ty) % 2)) sg.DrawImageUnscaled(t, tx * 32, ty * 32);
                            }
                        }
                    }
                    // Divider line between outdoor & indoor
                    using (var pen = new Pen(ColorOf(0x171214), 4)) sg.DrawLine(pen, splitCol * 32, 0, splitCol * 32, sceneH);

                    var byName = jobs.ToDictionary(j => j.Name);
                    PropTool p;
                    int outdoorAy = sceneH - 20;
                    if (byName.TryGetValue("fountain_0", out p)) {
                        using (var sh = GodotFountainShadow(54, 16))
                            sg.DrawImageUnscaled(sh, 46 + 1 - 54 / 2, outdoorAy + 1 - 16 / 2);
                        using (var im = p.staged.Image())
                            sg.DrawImageUnscaled(im, 46 - p.w / 2, outdoorAy - 22 - p.h / 2);
                    }
                    if (byName.TryGetValue("market_stall_0", out p))    DrawGodotProp(sg, p, 118, outdoorAy, -24, 1, 60, 8, true);
                    if (byName.TryGetValue("market_stall_1", out p))    DrawGodotProp(sg, p, 188, outdoorAy, -24, 1, 60, 8, true);
                    if (byName.TryGetValue("harbor_lamp", out p))       DrawGodotProp(sg, p, 236, outdoorAy, -24, 0, 0, 0);
                    if (byName.TryGetValue("harbor_boat", out p))       DrawGodotProp(sg, p, 318, sceneH / 2 + 8, 0, 0, 0, 0);

                    int inX = splitCol * 32;
                    if (byName.TryGetValue("weapon_rack", out p))       DrawGodotProp(sg, p, inX + 54,  58, -20, 0, 0, 0);
                    if (byName.TryGetValue("red_furnace_lit_0", out p)) DrawGodotProp(sg, p, inX + 146, 68, -30, 0, 0, 0);
                    if (byName.TryGetValue("forge_anvil", out p))       DrawGodotProp(sg, p, inX + 236, 92, -14, 3, 36, 12);
                    if (byName.TryGetValue("door_mat", out p))          DrawGodotProp(sg, p, inX + 146, sceneH - 16, 0, 0, 0, 0);
                }
                var spx = new Pixels(scene, new Rectangle(0, 0, sceneW, sceneH));
                Blit(g, spx, margin + (mockW - sceneW * 2) / 2, mockY + 26, 2);
            }

            sheet.Save(outPath, ImageFormat.Png);
        }
    }

    public static void BuildBatch2DiffReviewSheet(string title, PropTool[] bases, PropTool[] diffs, string outPath) {
        const int cardW = 980, cardH = 204, gap = 14, margin = 16, topTitle = 46;
        int totalW = cardW + margin * 2;
        int totalH = topTitle + bases.Length * (cardH + gap) + margin;

        Directory.CreateDirectory(Path.GetDirectoryName(outPath));
        using (var sheet = new Bitmap(totalW, totalH, PixelFormat.Format32bppArgb))
        using (var g = Graphics.FromImage(sheet)) {
            g.Clear(Paper);
            DrawText(g, title, margin, 12, 17, White);

            for (int i = 0; i < bases.Length; i++) {
                var bp = bases[i];
                var dp = diffs[i];
                int ox = margin, oy = topTitle + i * (cardH + gap);
                using (var br = new SolidBrush(Card)) g.FillRectangle(br, ox, oy, cardW, cardH);

                DrawText(g, bp.Name + "  →  " + dp.Name + "  (" + dp.Size + ")", ox + 12, oy + 8, 14, dp.Pass ? Mint : Gold);
                DrawText(g, String.Format("底 y={0} · BaseDrift={1} · ChangedPx={2} · reg=({3:+0;-0;0},{4:+0;-0;0}) · {5}",
                    dp.Bottom, dp.BaseDrift, dp.ChangedPx, dp.regDx, dp.regDy, dp.Pass ? "PASS" : "CHECK"), ox + 510, oy + 10, 12, White);

                int k = (dp.w > 94 || dp.h > 76) ? 1 : 2;
                int bw = dp.w * k, bh = dp.h * k;
                int boxY = oy + 36, boxH = 154;
                int[] boxX = { ox + 16, ox + 224, ox + 432, ox + 656 };
                string[] labels = { "NB3 原图参考", "基准态 " + k + "×", "差分态 " + k + "×", "像素变化热图（青=锁底0漂移 / 粉=变更）" };

                var r0 = new Rectangle(boxX[0], boxY, 190, boxH);
                Checker(g, r0, 8);
                using (var sb = dp.src.Image()) {
                    var b = dp.srcBox;
                    float sc = Math.Min((r0.Width - 10) / (float)b.Width, (r0.Height - 10) / (float)b.Height);
                    int dw = Round(b.Width * sc), dh = Round(b.Height * sc);
                    g.InterpolationMode = System.Drawing.Drawing2D.InterpolationMode.HighQualityBicubic;
                    g.DrawImage(sb, new Rectangle(r0.X + (r0.Width - dw) / 2, r0.Y + (r0.Height - dh) / 2, dw, dh), b, GraphicsUnit.Pixel);
                }
                DrawText(g, labels[0], r0.X + 48, r0.Bottom + 1, 11, White);

                var r1 = new Rectangle(boxX[1], boxY, 190, boxH);
                Checker(g, r1, 9);
                int px1 = r1.X + (r1.Width - bw) / 2, py1 = r1.Y + (r1.Height - bh) / 2;
                Blit(g, bp.staged, px1, py1, k);
                using (var pen = new Pen(Aqua, 1)) g.DrawLine(pen, r1.X + 6, py1 + bp.Bottom * k + 1, r1.Right - 6, py1 + bp.Bottom * k + 1);
                DrawText(g, labels[1], r1.X + 62, r1.Bottom + 1, 11, White);

                var r2 = new Rectangle(boxX[2], boxY, 190, boxH);
                Checker(g, r2, 9);
                int px2 = r2.X + (r2.Width - bw) / 2, py2 = r2.Y + (r2.Height - bh) / 2;
                Blit(g, dp.staged, px2, py2, k);
                using (var pen = new Pen(Aqua, 1)) g.DrawLine(pen, r2.X + 6, py2 + dp.Bottom * k + 1, r2.Right - 6, py2 + dp.Bottom * k + 1);
                DrawText(g, labels[2], r2.X + 62, r2.Bottom + 1, 11, Mint);

                var r3 = new Rectangle(boxX[3], boxY, 306, boxH);
                using (var br = new SolidBrush(ColorOf(0x16202c))) g.FillRectangle(br, r3);
                var mask = new Pixels(dp.w, dp.h);
                for (int y = 0; y < dp.h; y++) {
                    for (int x = 0; x < dp.w; x++) {
                        int bc = bp.staged[x, y], dc = dp.staged[x, y];
                        if (bc == dc && Solid(bc)) mask[x, y] = unchecked((int)0xff40d8c8);
                        else if (bc != dc && Solid(dc)) mask[x, y] = unchecked((int)0xffff5c93);
                        else if (bc != dc && Solid(bc)) mask[x, y] = unchecked((int)0x88ffd257);
                    }
                }
                int px3 = r3.X + (r3.Width - bw) / 2, py3 = r3.Y + (r3.Height - bh) / 2;
                Blit(g, mask, px3, py3, k);
                DrawText(g, labels[3], r3.X + 26, r3.Bottom + 1, 11, Gold);
            }

            sheet.Save(outPath, ImageFormat.Png);
        }
    }

    public static void BuildBatch3ReviewSheet(PropTool[] jobs, string outPath) {
        const int cols = 3, rows = 2;
        const int cardW = 450, cardH = 312, gap = 14, margin = 16, topTitle = 46;
        const int mockH = 276;
        int totalW = margin * 2 + cols * cardW + (cols - 1) * gap;
        int totalH = topTitle + rows * cardH + (rows - 1) * gap + gap + mockH + margin;

        Directory.CreateDirectory(Path.GetDirectoryName(outPath));
        using (var sheet = new Bitmap(totalW, totalH, PixelFormat.Format32bppArgb))
        using (var g = Graphics.FromImage(sheet)) {
            g.Clear(Paper);
            DrawText(g, "第三批摆件（野外地标与古林祭坛 6 件静态） · 原图裁切 vs 2×/3× 像素成品 + 2× 野外/古林祭坛实机模拟", margin, 12, 18, White);

            for (int i = 0; i < Math.Min(6, jobs.Length); i++) {
                var job = jobs[i];
                int col = i % cols, row = i / cols;
                int ox = margin + col * (cardW + gap);
                int oy = topTitle + row * (cardH + gap);

                using (var br = new SolidBrush(Card)) g.FillRectangle(br, ox, oy, cardW, cardH);
                DrawText(g, job.Name + "  (" + job.Size + ")", ox + 10, oy + 8, 14, job.Pass ? Mint : Gold);
                DrawText(g, "底 y=" + job.Bottom + " · 色=" + job.Colors + " · 框=" + job.Box + (job.Pass ? " · PASS" : " · CHECK"), ox + 10, oy + 27, 11, White);

                var srcRect = new Rectangle(ox + 10, oy + 48, 150, 196);
                Checker(g, srcRect, 8);
                using (var sb = job.src.Image()) {
                    var b = job.srcBox;
                    float sc = Math.Min((srcRect.Width - 10) / (float)b.Width, (srcRect.Height - 10) / (float)b.Height);
                    int dw = Round(b.Width * sc), dh = Round(b.Height * sc);
                    g.InterpolationMode = System.Drawing.Drawing2D.InterpolationMode.HighQualityBicubic;
                    g.DrawImage(sb, new Rectangle(srcRect.X + (srcRect.Width - dw) / 2, srcRect.Y + (srcRect.Height - dh) / 2, dw, dh), b, GraphicsUnit.Pixel);
                }
                DrawText(g, "原图参考", ox + 58, oy + 247, 11, White);

                int k = (job.w > 48 || job.h > 56) ? 2 : 3;
                int sw = job.w * k, sh = job.h * k;
                var dstBox = new Rectangle(ox + 168, oy + 48, 272, 196);
                Checker(g, dstBox, 9);
                int px0 = dstBox.X + (dstBox.Width - sw) / 2;
                int py0 = dstBox.Y + (dstBox.Height - sh) / 2;
                Blit(g, job.staged, px0, py0, k);
                using (var pen = new Pen(Aqua, 1)) {
                    int by = py0 + job.Bottom * k + (k - 1);
                    g.DrawLine(pen, dstBox.X + 4, by, dstBox.Right - 4, by);
                }
                DrawText(g, k + "× 成品 (青线=底边)", ox + 246, oy + 247, 11, Mint);

                var oneBox = new Rectangle(ox + 10, oy + 266, 430, 38);
                using (var br = new SolidBrush(ColorOf(0x6ea055))) g.FillRectangle(br, oneBox);
                DrawText(g, "1×:", ox + 16, oy + 278, 11, ColorOf(0x1c2529));
                using (var sb1 = job.staged.Image()) {
                    g.InterpolationMode = System.Drawing.Drawing2D.InterpolationMode.NearestNeighbor;
                    if (job.h <= oneBox.Height - 2 && job.w <= 140) {
                        g.DrawImageUnscaled(sb1, ox + 46, oneBox.Y + (oneBox.Height - job.h) / 2);
                    } else {
                        int showH = Math.Min(job.h, oneBox.Height - 2);
                        g.DrawImage(sb1, new Rectangle(ox + 46, oneBox.Y + 1, Math.Min(job.w, 130), showH), new Rectangle(0, Math.Max(0, job.h - showH), Math.Min(job.w, 130), showH), GraphicsUnit.Pixel);
                    }
                }
                DrawText(g, "Pitch=" + job.Pitch.ToString("F2") + " · 相位(" + job.PhaseX.ToString("F2") + "," + job.PhaseY.ToString("F2") + ")", ox + 196, oy + 278, 11, ColorOf(0x1c2529));
            }

            int mockY = topTitle + rows * cardH + (rows - 1) * gap + gap;
            int mockW = totalW - margin * 2;
            int sceneW = mockW / 2, sceneH = (mockH - 28) / 2;
            using (var br = new SolidBrush(Card)) g.FillRectangle(br, margin, mockY, mockW, mockH);
            DrawText(g, "实机 2× 1:1 野外草地与古林祭坛布局模拟（左：传送碑/水晶机关/左右路标 · 右：古林祭坛圆石台 + 北沿图腾柱）", margin + 12, mockY + 5, 13, Mint);

            using (var scene = new Bitmap(sceneW, sceneH, PixelFormat.Format32bppArgb)) {
                using (var sg = Graphics.FromImage(scene)) {
                    for (int ty = 0; ty <= sceneH / 32; ty++)
                        for (int tx = 0; tx <= sceneW / 32; tx++)
                            using (var t = MockGrassTile((tx * 7 + ty * 13) % 3)) sg.DrawImageUnscaled(t, tx * 32, ty * 32);

                    var byName = jobs.ToDictionary(j => j.Name);
                    PropTool p;
                    int ay = sceneH - 24;
                    if (byName.TryGetValue("vista_stele", out p))          DrawGodotProp(sg, p, 74,  ay, -26, 1, 32, 8, true);
                    if (byName.TryGetValue("crystal_switch_off", out p))   DrawGodotProp(sg, p, 146, ay, -20, 1, 22, 8);
                    if (byName.TryGetValue("signpost_right", out p))       DrawGodotProp(sg, p, 212, ay, -18, 0, 0,  0);
                    if (byName.TryGetValue("signpost_left", out p))        DrawGodotProp(sg, p, 268, ay, -18, 0, 0,  0);

                    // Right half: Ancient Grove Altar (totem at north + flat dais in center!)
                    int altarCx = sceneW - 150;
                    if (byName.TryGetValue("ancient_altar_dais_dormant", out p)) DrawGodotProp(sg, p, altarCx, sceneH - 40, 0, 0, 0, 0);
                    if (byName.TryGetValue("altar_totem_dormant", out p))        DrawGodotProp(sg, p, altarCx, 54, -26, 2, 36, 12);
                }
                var spx = new Pixels(scene, new Rectangle(0, 0, sceneW, sceneH));
                Blit(g, spx, margin + (mockW - sceneW * 2) / 2, mockY + 26, 2);
            }

            sheet.Save(outPath, ImageFormat.Png);
        }
    }
}
