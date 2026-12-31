using System;
using System.IO;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Imaging;
using System.Runtime.InteropServices;
using System.Collections.Generic;

// Nine-patch pixel UI processor and validator (C# 5 / .NET Framework 4.x).
public sealed class UiTool {
    sealed class Pixels {
        public int W, H;
        public PixelFormat Format;
        public int[] Data;

        public int this[int x, int y] {
            get { return x < 0 || y < 0 || x >= W || y >= H ? 0 : Data[y * W + x]; }
            set { if (x >= 0 && y >= 0 && x < W && y < H) Data[y * W + x] = value; }
        }

        public Pixels(int w, int h) {
            W = w;
            H = h;
            Format = PixelFormat.Format32bppArgb;
            Data = new int[w * h];
        }

        public Pixels(string file) {
            using (var b = new Bitmap(file)) {
                W = b.Width;
                H = b.Height;
                Format = b.PixelFormat;
                Data = new int[W * H];
                Copy(b, false);
            }
        }

        void Copy(Bitmap b, bool write) {
            var bits = b.LockBits(
                new Rectangle(0, 0, W, H),
                write ? ImageLockMode.WriteOnly : ImageLockMode.ReadOnly,
                PixelFormat.Format32bppArgb);
            try {
                for (int y = 0; y < H; y++) {
                    var ptr = IntPtr.Add(bits.Scan0, y * bits.Stride);
                    if (write) Marshal.Copy(Data, y * W, ptr, W);
                    else Marshal.Copy(ptr, Data, y * W, W);
                }
            } finally {
                b.UnlockBits(bits);
            }
        }

        public Bitmap ToBitmap() {
            var b = new Bitmap(W, H, PixelFormat.Format32bppArgb);
            Copy(b, true);
            return b;
        }
    }

    public string Name, Size, Format, Margin;
    public int InteriorAlpha, Dirty, BorderSemi, SymErr, StretchErr;
    public bool Pass;

    static int A(int c) { return (int)((uint)c >> 24); }
    static int R(int c) { return (c >> 16) & 255; }
    static int G(int c) { return (c >> 8) & 255; }
    static int B(int c) { return c & 255; }
    static int Argb(int a, int r, int g, int b) {
        return (a << 24) | (r << 16) | (g << 8) | b;
    }
    static int WithAlpha(int rgb, int a) {
        return (a << 24) | (rgb & 0x00ffffff);
    }
    static int ColorDist(int c1, int c2) {
        int dr = R(c1) - R(c2), dg = G(c1) - G(c2), db = B(c1) - B(c2);
        return dr * dr + dg * dg + db * db;
    }

    static Rectangle FindBBox(Pixels p, int x0, int x1) {
        int minX = x1, minY = p.H, maxX = -1, maxY = -1;
        for (int y = 0; y < p.H; y++) {
            for (int x = x0; x < x1; x++) {
                if (A(p[x, y]) >= 128) {
                    if (x < minX) minX = x;
                    if (y < minY) minY = y;
                    if (x > maxX) maxX = x;
                    if (y > maxY) maxY = y;
                }
            }
        }
        if (maxX < minX) throw new InvalidDataException("No opaque UI box found in region.");
        return Rectangle.FromLTRB(minX, minY, maxX + 1, maxY + 1);
    }

    // Median RGB across a small source window, ignoring transparent/fringe pixels.
    static int SampleMedian(Pixels src, int x0, int y0, int x1, int y1) {
        var rs = new List<int>();
        var gs = new List<int>();
        var bs = new List<int>();
        for (int y = y0; y <= y1; y++) {
            for (int x = x0; x <= x1; x++) {
                int c = src[x, y];
                if (A(c) < 220) continue;
                rs.Add(R(c));
                gs.Add(G(c));
                bs.Add(B(c));
            }
        }
        if (rs.Count == 0) return 0;
        rs.Sort(); gs.Sort(); bs.Sort();
        int m = rs.Count / 2;
        return Argb(255, rs[m], gs[m], bs[m]);
    }

    // Extract contiguous distinct color bands moving inward from left/top edge midpoints.
    static int SampleBandFromEdge(Pixels src, Rectangle box, int dStart, int dEnd) {
        var rs = new List<int>();
        var gs = new List<int>();
        var bs = new List<int>();
        int midX = box.X + box.Width / 2;
        int midY = box.Y + box.Height / 2;
        int span = Math.Min(40, Math.Min(box.Width, box.Height) / 6);
        for (int d = dStart; d <= dEnd; d++) {
            for (int t = -span; t <= span; t += 4) {
                int[] samples = new int[] {
                    src[box.X + d, midY + t],
                    src[midX + t, box.Y + d],
                    src[box.Right - 1 - d, midY + t],
                    src[midX + t, box.Bottom - 1 - d]
                };
                for (int k = 0; k < samples.Length; k++) {
                    int c = samples[k];
                    if (A(c) < 220) continue;
                    rs.Add(R(c)); gs.Add(G(c)); bs.Add(B(c));
                }
            }
        }
        if (rs.Count == 0) throw new InvalidDataException("Empty edge sample band.");
        rs.Sort(); gs.Sort(); bs.Sort();
        int m = rs.Count / 2;
        return Argb(255, rs[m], gs[m], bs[m]);
    }

    static int SampleInterior(Pixels src, Rectangle box) {
        int cx = box.X + box.Width / 2;
        int cy = box.Y + box.Height / 2;
        int r = Math.Min(box.Width, box.Height) / 6;
        return SampleMedian(src, cx - r, cy - r, cx + r, cy + r);
    }

    static void MirrorFourWays(Pixels p) {
        int hw = p.W / 2;
        int hh = p.H / 2;
        for (int y = 0; y < hh; y++) {
            for (int x = 0; x < hw; x++) {
                int c = p[x, y];
                p[p.W - 1 - x, y] = c;
                p[x, p.H - 1 - y] = c;
                p[p.W - 1 - x, p.H - 1 - y] = c;
            }
        }
    }

    // Build 48x48 main/hud nine-patch frame strictly from ui_panel_main_v01.png sampled palette & corner geometry.
    static Pixels BuildMainPanel(Pixels src, Rectangle box, int interiorAlpha, bool includeCornerStar) {
        // Sample exact palette from the approved candidate's native ~8.5px bands:
        // d=2..6 outer warm ink, d=11..16 bright champagne gold, d=19..24 warm mid bronze, d=27..29 inner recessed dark line.
        int ink = Argb(255, 35, 28, 36); // Project canonical #231c24 outer 1px ink
        int goldBright = SampleBandFromEdge(src, box, 11, 16);
        int goldMid = SampleBandFromEdge(src, box, 19, 24);
        int innerSeam = SampleBandFromEdge(src, box, 27, 28);
        int fillRgb = SampleInterior(src, box);
        int fill = WithAlpha(fillRgb, interiorAlpha);

        // Sample the 3x3 hollow corner star's bright tip and soft bronze center directly from source corner.
        int starTip = SampleMedian(src, box.X + 59, box.Y + 51, box.X + 63, box.Y + 55);
        int starCenter = SampleMedian(src, box.X + 59, box.Y + 59, box.X + 63, box.Y + 63);
        if (starTip == 0) starTip = goldBright;
        if (starCenter == 0) starCenter = goldMid;

        // Ensure innerSeam is subtly darker than fill (faithful to source dx=26..28 recessed border groove).
        if (ColorDist(innerSeam, fillRgb) < 120) {
            innerSeam = Argb(255, Math.Max(0, R(fillRgb) - 10), Math.Max(0, G(fillRgb) - 12), Math.Max(0, B(fillRgb) - 14));
        }

        const int N = 48;
        var p = new Pixels(N, N);
        int half = N / 2;

        // Fill top-left quadrant first, then 4-way mirror for mathematically exact symmetry.
        for (int y = 0; y < half; y++) {
            for (int x = 0; x < half; x++) {
                p[x, y] = fill;
            }
        }

        // Straight top & left edges (x >= 4 for top, y >= 4 for left)
        for (int i = 4; i < half; i++) {
            // Top edge
            p[i, 0] = ink;
            p[i, 1] = goldBright;
            p[i, 2] = goldMid;
            p[i, 3] = WithAlpha(innerSeam, Math.Min(255, interiorAlpha + 16));
            // Left edge
            p[0, i] = ink;
            p[1, i] = goldBright;
            p[2, i] = goldMid;
            p[3, i] = WithAlpha(innerSeam, Math.Min(255, interiorAlpha + 16));
        }

        // Exact diagonally symmetric notched corner extracted from MAIN's native 8.5px grid:
        // Row 0: ....#
        // Row 1: ...##G
        // Row 2: ...#GGb
        // Row 3: .###GGb
        // Row 4: ##GGbb.
        // Row 5: #GGb...
        string[] corner = new string[] {
            "....##",
            "...##G",
            "...#GG",
            ".###GG",
            "##GGGb",
            "#GGbb."
        };
        for (int y = 0; y < corner.Length; y++) {
            for (int x = 0; x < corner[y].Length; x++) {
                char ch = corner[y][x];
                if (ch == '.') {
                    if (x + y <= 4) p[x, y] = 0; // Transparent exterior notch
                } else if (ch == '#') {
                    p[x, y] = ink;
                } else if (ch == 'G') {
                    p[x, y] = goldBright;
                } else if (ch == 'b') {
                    p[x, y] = goldMid;
                }
            }
        }
        // Corner diagonal continuity on row/col 2..5
        p[5, 2] = goldBright;
        p[2, 5] = goldBright;
        p[6, 2] = goldMid;
        p[2, 6] = goldMid;
        p[5, 3] = goldMid;
        p[3, 5] = goldMid;
        p[4, 4] = goldMid;
        p[5, 4] = WithAlpha(innerSeam, Math.Min(255, interiorAlpha + 16));
        p[4, 5] = WithAlpha(innerSeam, Math.Min(255, interiorAlpha + 16));
        p[6, 3] = WithAlpha(innerSeam, Math.Min(255, interiorAlpha + 16));
        p[3, 6] = WithAlpha(innerSeam, Math.Min(255, interiorAlpha + 16));

        // 3x3 hollow golden cross star at (6..8, 6..8) faithful to ui_panel_main_v01.png
        if (includeCornerStar) {
            p[7, 6] = starTip;
            p[6, 7] = starTip;
            p[8, 7] = starTip;
            p[7, 8] = starTip;
            p[7, 7] = WithAlpha(starCenter, Math.Min(255, interiorAlpha + 12));
        }

        MirrorFourWays(p);
        return p;
    }

    // Build 32x32 normal slot/button nine-patch from ui_slot_pair_v01.png (left half).
    static Pixels BuildSlotNormal(Pixels src, Rectangle box, int interiorAlpha) {
        int ink = Argb(255, 35, 28, 36);
        int bronze = SampleBandFromEdge(src, box, 10, 15);
        int fillRgb = SampleInterior(src, box);
        int fill = WithAlpha(fillRgb, interiorAlpha);

        // Subtle inner edge darkening from source dx=18 (RGB ~39,41,54 vs fill 47,47,54)
        int innerEdge = SampleBandFromEdge(src, box, 18, 18);
        if (ColorDist(innerEdge, fillRgb) < 40) {
            innerEdge = Argb(255, Math.Max(0, R(fillRgb) - 8), Math.Max(0, G(fillRgb) - 7), Math.Max(0, B(fillRgb) - 4));
        }

        const int N = 32;
        var p = new Pixels(N, N);
        int half = N / 2;

        for (int y = 0; y < half; y++) {
            for (int x = 0; x < half; x++) {
                p[x, y] = fill;
            }
        }

        for (int i = 3; i < half; i++) {
            p[i, 0] = ink;
            p[i, 1] = bronze;
            p[i, 2] = WithAlpha(innerEdge, Math.Min(255, interiorAlpha + 12));

            p[0, i] = ink;
            p[1, i] = bronze;
            p[2, i] = WithAlpha(innerEdge, Math.Min(255, interiorAlpha + 12));
        }

        // Crisp uniform 1px outer ink along the 3-step chamfer (no 2px thick black corner clumps)
        string[] corner = new string[] {
            "...###",
            "..#bbb",
            ".#bbs.",
            "#bbs..",
            "#bs...",
            "#bs..."
        };
        int innerCol = WithAlpha(innerEdge, Math.Min(255, interiorAlpha + 12));
        for (int y = 0; y < corner.Length; y++) {
            for (int x = 0; x < corner[y].Length; x++) {
                char ch = corner[y][x];
                if (ch == '.') {
                    if (x + y <= 2) p[x, y] = 0;
                } else if (ch == '#') {
                    p[x, y] = ink;
                } else if (ch == 'b') {
                    p[x, y] = bronze;
                } else if (ch == 's') {
                    p[x, y] = innerCol;
                }
            }
        }

        MirrorFourWays(p);
        return p;
    }

    // Build 32x32 active/hover slot/button nine-patch from ui_slot_pair_v01.png (right half).
    // Outer silhouette matches BuildSlotNormal 1:1 so state transitions have 0px shift.
    static Pixels BuildSlotActive(Pixels src, Rectangle box, int interiorAlpha) {
        int ink = Argb(255, 35, 28, 36);
        int gold = SampleBandFromEdge(src, box, 10, 15);
        int groove = SampleBandFromEdge(src, box, 19, 20);
        int cyan = SampleBandFromEdge(src, box, 23, 25);
        int fillRgb = SampleInterior(src, box);
        int fill = WithAlpha(fillRgb, interiorAlpha);

        const int N = 32;
        var p = new Pixels(N, N);
        int half = N / 2;

        for (int y = 0; y < half; y++) {
            for (int x = 0; x < half; x++) {
                p[x, y] = fill;
            }
        }

        // Straight edges: ink (0) -> bright warm gold (1) -> dark teal groove (2) -> sea-wind cyan (3) -> fill (4+)
        for (int i = 4; i < half; i++) {
            p[i, 0] = ink;
            p[i, 1] = gold;
            p[i, 2] = groove;
            p[i, 3] = cyan;

            p[0, i] = ink;
            p[1, i] = gold;
            p[2, i] = groove;
            p[3, i] = cyan;
        }

        // Exact 100% diagonally symmetric 3-step chamfer with uniform 1px outer ink + dark groove + crisp 1px cyan
        string[] corner = new string[] {
            "...####",
            "..#GGGG",
            ".#GGggg",
            "#GGgCCC",
            "#GgC...",
            "#GgC...",
            "#GgC..."
        };
        for (int y = 0; y < corner.Length; y++) {
            for (int x = 0; x < corner[y].Length; x++) {
                char ch = corner[y][x];
                if (ch == '.') {
                    if (x + y <= 2) p[x, y] = 0;
                } else if (ch == '#') {
                    p[x, y] = ink;
                } else if (ch == 'G') {
                    p[x, y] = gold;
                } else if (ch == 'g') {
                    p[x, y] = groove;
                } else if (ch == 'C') {
                    p[x, y] = cyan;
                }
            }
        }

        MirrorFourWays(p);
        return p;
    }

    static UiTool ValidateFile(string name, string file, int expectedSize, int expectedAlpha, int margin) {
        var r = new UiTool();
        r.Name = name;
        r.InteriorAlpha = expectedAlpha;
        r.Margin = margin.ToString();
        var p = new Pixels(file);
        r.Size = p.W + "x" + p.H;
        r.Format = p.Format.ToString();

        int dirty = 0, borderSemi = 0, symErr = 0, stretchErr = 0;
        for (int y = 0; y < p.H; y++) {
            for (int x = 0; x < p.W; x++) {
                int c = p[x, y];
                int a = A(c);
                if (a == 0 && (c & 0x00ffffff) != 0) dirty++;
                if (a > 0 && a < 255) {
                    // Interior pixels or inner subtle seam may be semi-transparent; outer silhouette must be 0 or 255.
                    bool onOuterBorder = (x == 0 || y == 0 || x == p.W - 1 || y == p.H - 1);
                    if (onOuterBorder) borderSemi++;
                }
                if (c != p[p.W - 1 - x, y] || c != p[x, p.H - 1 - y] || c != p[y, x]) symErr++;
            }
        }

        // Verify stretchable center columns (margin .. W-1-margin) and rows are 100% uniform for clean 9-slice
        int refCol = margin;
        for (int x = margin + 1; x < p.W - margin; x++) {
            for (int y = 0; y < p.H; y++) {
                if (p[x, y] != p[refCol, y]) stretchErr++;
            }
        }
        int refRow = margin;
        for (int y = margin + 1; y < p.H - margin; y++) {
            for (int x = 0; x < p.W; x++) {
                if (p[x, y] != p[x, refRow]) stretchErr++;
            }
        }

        // Check actual center pixel alpha
        int centerA = A(p[p.W / 2, p.H / 2]);
        r.Dirty = dirty;
        r.BorderSemi = borderSemi;
        r.SymErr = symErr;
        r.StretchErr = stretchErr;
        r.Pass = (p.W == expectedSize && p.H == expectedSize && p.Format == PixelFormat.Format32bppArgb &&
                  dirty == 0 && borderSemi == 0 && symErr == 0 && stretchErr == 0 && centerA == expectedAlpha);
        return r;
    }

    static void DrawNinePatch(Graphics g, Bitmap tex, Rectangle dst, int m) {
        int sw = tex.Width, sh = tex.Height;
        int smw = sw - 2 * m, smh = sh - 2 * m;
        int dmw = Math.Max(0, dst.Width - 2 * m);
        int dmh = Math.Max(0, dst.Height - 2 * m);
        int x0 = dst.X, x1 = dst.X + m, x2 = dst.Right - m;
        int y0 = dst.Y, y1 = dst.Y + m, y2 = dst.Bottom - m;

        // 4 corners (1:1 crisp)
        g.DrawImage(tex, new Rectangle(x0, y0, m, m), new Rectangle(0, 0, m, m), GraphicsUnit.Pixel);
        g.DrawImage(tex, new Rectangle(x2, y0, m, m), new Rectangle(sw - m, 0, m, m), GraphicsUnit.Pixel);
        g.DrawImage(tex, new Rectangle(x0, y2, m, m), new Rectangle(0, sh - m, m, m), GraphicsUnit.Pixel);
        g.DrawImage(tex, new Rectangle(x2, y2, m, m), new Rectangle(sw - m, sh - m, m, m), GraphicsUnit.Pixel);

        // 4 edges + center
        if (dmw > 0) {
            g.DrawImage(tex, new Rectangle(x1, y0, dmw, m), new Rectangle(m, 0, smw, m), GraphicsUnit.Pixel);
            g.DrawImage(tex, new Rectangle(x1, y2, dmw, m), new Rectangle(m, sh - m, smw, m), GraphicsUnit.Pixel);
        }
        if (dmh > 0) {
            g.DrawImage(tex, new Rectangle(x0, y1, m, dmh), new Rectangle(0, m, m, smh), GraphicsUnit.Pixel);
            g.DrawImage(tex, new Rectangle(x2, y1, m, dmh), new Rectangle(sw - m, m, m, smh), GraphicsUnit.Pixel);
        }
        if (dmw > 0 && dmh > 0) {
            g.DrawImage(tex, new Rectangle(x1, y1, dmw, dmh), new Rectangle(m, m, smw, smh), GraphicsUnit.Pixel);
        }
    }

    static void FillChecker(Graphics g, int w, int h, int cell) {
        using (var b1 = new SolidBrush(Color.FromArgb(255, 42, 54, 62)))
        using (var b2 = new SolidBrush(Color.FromArgb(255, 58, 72, 82))) {
            g.FillRectangle(b1, 0, 0, w, h);
            for (int y = 0; y < h; y += cell) {
                for (int x = 0; x < w; x += cell) {
                    if (((x / cell + y / cell) & 1) == 0) g.FillRectangle(b2, x, y, cell, cell);
                }
            }
        }
    }

    static void BuildCompareSheet(
        string outFile,
        Bitmap srcMain, Rectangle mBox,
        Bitmap srcPair, Rectangle lBox, Rectangle rBox,
        string mainFile, string hudFile, string normalFile, string activeFile) {

        using (var bMain = new Bitmap(mainFile))
        using (var bHud = new Bitmap(hudFile))
        using (var bNorm = new Bitmap(normalFile))
        using (var bAct = new Bitmap(activeFile))
        using (var canvas = new Bitmap(960, 560, PixelFormat.Format32bppArgb))
        using (var g = Graphics.FromImage(canvas))
        using (var font = new Font("Microsoft YaHei", 10, FontStyle.Bold))
        using (var txtBrush = new SolidBrush(Color.FromArgb(255, 245, 232, 196))) {
            FillChecker(g, canvas.Width, canvas.Height, 12);
            g.PixelOffsetMode = PixelOffsetMode.Half;

            // 4 columns: main (48), hud (48), slot_normal (32), slot_active (32)
            string[] labels = new string[] {
                "ui_panel_main (48x48, 93%)",
                "ui_panel_hud (48x48, 82%)",
                "ui_slot_normal (32x32, 88%)",
                "ui_slot_active (32x32, 92%)"
            };
            Bitmap[] staged = new Bitmap[] { bMain, bHud, bNorm, bAct };
            Bitmap[] srcs = new Bitmap[] { srcMain, srcMain, srcPair, srcPair };
            Rectangle[] sBoxes = new Rectangle[] { mBox, mBox, lBox, rBox };
            int[] cornerSrcSpan = new int[] { 120, 120, 96, 96 };
            int[] cornerDstCells = new int[] { 14, 14, 12, 12 };

            for (int i = 0; i < 4; i++) {
                int colX = 16 + i * 236;
                g.DrawString(labels[i], font, txtBrush, colX, 12);

                // Row 1: 4x full staged PNG + 1x actual size alongside
                g.InterpolationMode = InterpolationMode.NearestNeighbor;
                int sz = staged[i].Width;
                int draw4 = (sz == 48) ? 192 : 128;
                int offX = colX + (216 - draw4) / 2;
                int offY = 40 + (192 - draw4) / 2;
                g.DrawImage(staged[i], new Rectangle(offX, offY, draw4, draw4), new Rectangle(0, 0, sz, sz), GraphicsUnit.Pixel);

                // 1x stamp bottom-right of cell
                g.DrawImage(staged[i], new Rectangle(colX + 4, 240, sz, sz), new Rectangle(0, 0, sz, sz), GraphicsUnit.Pixel);

                // Row 2: Source corner zoom vs Staged corner zoom (side by side, 100x100 each)
                int zY = 308;
                g.DrawString("原图左上角      成品 8x 左上角", font, txtBrush, colX, zY - 22);
                g.InterpolationMode = InterpolationMode.HighQualityBicubic;
                int cSpan = cornerSrcSpan[i];
                g.DrawImage(srcs[i], new Rectangle(colX, zY, 104, 104), new Rectangle(sBoxes[i].X, sBoxes[i].Y, cSpan, cSpan), GraphicsUnit.Pixel);
                g.InterpolationMode = InterpolationMode.NearestNeighbor;
                int cells = cornerDstCells[i];
                g.DrawImage(staged[i], new Rectangle(colX + 112, zY, 104, 104), new Rectangle(0, 0, cells, cells), GraphicsUnit.Pixel);

                // Row 3: Horizontal stretch bar sample (216x34) to confirm zero stretch artifacts
                g.DrawString("九宫格拉宽条测试 (216x36)", font, txtBrush, colX, 434);
                int m = (sz == 48) ? 10 : 6;
                DrawNinePatch(g, staged[i], new Rectangle(colX, 460, 216, 36), m);
            }
            canvas.Save(outFile, ImageFormat.Png);
        }
    }

    static void BuildGameMockup(
        string outFile, string projectRoot,
        string mainFile, string hudFile, string normalFile, string activeFile) {

        const int VW = 640, VH = 360;
        using (var bMain = new Bitmap(mainFile))
        using (var bHud = new Bitmap(hudFile))
        using (var bNorm = new Bitmap(normalFile))
        using (var bAct = new Bitmap(activeFile))
        using (var vCanvas = new Bitmap(VW, VH, PixelFormat.Format32bppArgb))
        using (var g = Graphics.FromImage(vCanvas)) {
            g.InterpolationMode = InterpolationMode.NearestNeighbor;
            g.PixelOffsetMode = PixelOffsetMode.Half;
            g.TextRenderingHint = System.Drawing.Text.TextRenderingHint.SingleBitPerPixelGridFit;

            // Background: use pure scenery from concept_cliff_vista.jpg (no baked-in old UI boxes!)
            string bgPath = Path.Combine(projectRoot, @"docs\concept\concept_cliff_vista.jpg");
            if (File.Exists(bgPath)) {
                using (var bg = new Bitmap(bgPath)) {
                    g.InterpolationMode = InterpolationMode.HighQualityBicubic;
                    g.DrawImage(bg, new Rectangle(0, 0, VW, VH), new Rectangle(0, 0, bg.Width, bg.Height), GraphicsUnit.Pixel);
                    g.InterpolationMode = InterpolationMode.NearestNeighbor;
                }
            } else {
                g.Clear(Color.FromArgb(255, 74, 118, 86));
            }

            // 1) Top-left HUD panel (ui_panel_hud.png, margin 10)
            DrawNinePatch(g, bHud, new Rectangle(10, 10, 148, 62), 10);
            using (var f8 = new Font("Microsoft YaHei", 7, FontStyle.Regular))
            using (var f9 = new Font("Microsoft YaHei", 8, FontStyle.Bold))
            using (var f10 = new Font("Microsoft YaHei", 9, FontStyle.Bold))
            using (var brGold = new SolidBrush(Color.FromArgb(255, 255, 224, 130)))
            using (var brWhite = new SolidBrush(Color.FromArgb(255, 244, 246, 240)))
            using (var brCyan = new SolidBrush(Color.FromArgb(255, 138, 212, 232)))
            using (var brHpLbl = new SolidBrush(Color.FromArgb(255, 245, 184, 173)))
            using (var brBgBar = new SolidBrush(Color.FromArgb(245, 24, 27, 34)))
            using (var brHp = new SolidBrush(Color.FromArgb(255, 214, 79, 79)))
            using (var brStam = new SolidBrush(Color.FromArgb(255, 89, 209, 189))) {
                g.DrawString("HP", f8, brHpLbl, 18, 17);
                g.DrawString("100 / 100", f8, brWhite, 98, 17);
                g.FillRectangle(brBgBar, 19, 30, 130, 7);
                g.FillRectangle(brHp, 20, 31, 128, 5);
                g.FillRectangle(brBgBar, 19, 40, 130, 6);
                g.FillRectangle(brStam, 20, 41, 108, 4);
                g.DrawString("状态：待机", f8, brWhite, 18, 51);

                // Potion badge (ui_panel_hud or ui_slot_normal - use ui_panel_hud at 118x28 so it matches HUD family)
                DrawNinePatch(g, bHud, new Rectangle(10, 76, 122, 28), 10);
                string potPath = Path.Combine(projectRoot, @"assets\icons\healing_potion.png");
                if (File.Exists(potPath)) {
                    using (var ic = new Bitmap(potPath)) {
                        g.DrawImage(ic, new Rectangle(18, 81, 18, 18), new Rectangle(0, 0, ic.Width, ic.Height), GraphicsUnit.Pixel);
                    }
                }
                g.DrawString("[F] 回春药 ×3", f8, brWhite, 40, 84);

                // 2) Top-right Area Badge + Quest Tracker (ui_panel_hud.png)
                DrawNinePatch(g, bHud, new Rectangle(456, 10, 174, 38), 10);
                g.DrawString("风鸣悬崖 · 观景高坡", f9, brGold, 496, 16);
                g.DrawString("午后暖阳 | 东行 → 松林溪谷", f8, brCyan, 476, 30);

                DrawNinePatch(g, bHud, new Rectangle(456, 52, 174, 34), 10);
                g.DrawString("支线：寻找发光蓝晶矿", f8, brGold, 492, 57);
                g.DrawString("蓝晶矿 2/3  ·  回红炉铁匠铺", f8, brWhite, 474, 70);

                // 3) Mid-screen floating mini Inventory card (ui_panel_main + ui_slot_normal + ui_slot_active)
                DrawNinePatch(g, bMain, new Rectangle(178, 58, 256, 152), 10);
                g.DrawString("旅人行囊 · 装备槽实机模拟", f9, brGold, 192, 68);

                // Row 1: Active/Equipped slot (ui_slot_active.png, margin 6)
                DrawNinePatch(g, bAct, new Rectangle(190, 90, 232, 34), 6);
                string bladePath = Path.Combine(projectRoot, @"assets\icons\gale_cleaver_blade.png");
                if (File.Exists(bladePath)) {
                    using (var ic = new Bitmap(bladePath)) {
                        g.DrawImage(ic, new Rectangle(198, 95, 24, 24), new Rectangle(0, 0, ic.Width, ic.Height), GraphicsUnit.Pixel);
                    }
                }
                g.DrawString("风鸣裂空剑 [主武器] ★已穿戴", f8, brGold, 228, 95);
                g.DrawString("满蓄重斩射出穿透青白风刃波", f8, brCyan, 228, 107);

                // Row 2: Normal slot (ui_slot_normal.png, margin 6)
                DrawNinePatch(g, bNorm, new Rectangle(190, 128, 232, 34), 6);
                string bowPath = Path.Combine(projectRoot, @"assets\icons\tide_triple_bow.png");
                if (File.Exists(bowPath)) {
                    using (var ic = new Bitmap(bowPath)) {
                        g.DrawImage(ic, new Rectangle(198, 133, 24, 24), new Rectangle(0, 0, ic.Width, ic.Height), GraphicsUnit.Pixel);
                    }
                }
                g.DrawString("潮汐三连猎弓 [副手弓] (点击穿戴)", f8, brWhite, 228, 133);
                g.DrawString("满弓齐射扇形三箭 · 伤害 +6", f8, brCyan, 228, 145);

                // Row 3: Two compact buttons (normal vs hover/active)
                DrawNinePatch(g, bNorm, new Rectangle(190, 168, 110, 28), 6);
                g.DrawString("常态按钮 [Esc]", f8, brWhite, 208, 176);
                DrawNinePatch(g, bAct, new Rectangle(312, 168, 110, 28), 6);
                g.DrawString("高亮选中按钮 ▶", f8, brGold, 328, 176);

                // 4) Bottom JRPG Dialogue Box (572x114) with real Blacksmith breakout portrait!
                DrawNinePatch(g, bMain, new Rectangle(34, 234, 572, 114), 10);
                string portPath = Path.Combine(projectRoot, @"assets\portraits\blacksmith.png");
                if (File.Exists(portPath)) {
                    using (var pt = new Bitmap(portPath)) {
                        // Matches dialogue_overlay.gd: left=40, bottom=346 -> top=186, size 128x160
                        g.DrawImage(pt, new Rectangle(40, 186, 128, 160), new Rectangle(0, 0, pt.Width, pt.Height), GraphicsUnit.Pixel);
                    }
                }
                g.DrawString("红炉铁匠 · 巴尔多", f10, brGold, 180, 246);
                g.DrawString("哈哈！换上这副金边海风木石框，咱们红炉铁匠铺的体面可全出来了！\n来看看选项按钮在对话框里的常态与高亮效果吧：", f8, brWhite, 180, 266);

                // Dialogue choice buttons inside panel
                DrawNinePatch(g, bAct, new Rectangle(180, 298, 210, 20), 6);
                g.DrawString("▶ 打开红炉打造台（选中高亮态）", f8, brGold, 190, 302);
                DrawNinePatch(g, bNorm, new Rectangle(180, 321, 210, 20), 6);
                g.DrawString("   先四处逛逛（常态暗框）", f8, brWhite, 190, 325);
            }

            // Upscale 2x nearest-neighbor to 1280x720 for crisp inspection
            using (var big = new Bitmap(VW * 2, VH * 2, PixelFormat.Format32bppArgb))
            using (var g2 = Graphics.FromImage(big)) {
                g2.InterpolationMode = InterpolationMode.NearestNeighbor;
                g2.PixelOffsetMode = PixelOffsetMode.Half;
                g2.DrawImage(vCanvas, new Rectangle(0, 0, VW * 2, VH * 2), new Rectangle(0, 0, VW, VH), GraphicsUnit.Pixel);
                big.Save(outFile, ImageFormat.Png);
            }
        }
    }

    public static UiTool[] RunBatch(
        string projectRoot, string candDir, string outDir, string prevDir,
        bool audit, int mainAlpha, int hudAlpha, int slotNormAlpha, int slotActAlpha) {

        string mainSrcPath = Path.Combine(candDir, "ui_panel_main_v01.png");
        string pairSrcPath = Path.Combine(candDir, "ui_slot_pair_v01.png");

        string mainOut = Path.Combine(outDir, "ui_panel_main.png");
        string hudOut = Path.Combine(outDir, "ui_panel_hud.png");
        string normOut = Path.Combine(outDir, "ui_slot_normal.png");
        string actOut = Path.Combine(outDir, "ui_slot_active.png");

        var srcMainPx = new Pixels(mainSrcPath);
        var srcPairPx = new Pixels(pairSrcPath);

        Rectangle mBox = FindBBox(srcMainPx, 0, srcMainPx.W);
        int mid = srcPairPx.W / 2;
        Rectangle lBox = FindBBox(srcPairPx, 0, mid);
        Rectangle rBox = FindBBox(srcPairPx, mid, srcPairPx.W);

        if (!audit) {
            Directory.CreateDirectory(outDir);
            using (var bm = BuildMainPanel(srcMainPx, mBox, mainAlpha, true).ToBitmap()) bm.Save(mainOut, ImageFormat.Png);
            using (var bh = BuildMainPanel(srcMainPx, mBox, hudAlpha, true).ToBitmap()) bh.Save(hudOut, ImageFormat.Png);
            using (var bn = BuildSlotNormal(srcPairPx, lBox, slotNormAlpha).ToBitmap()) bn.Save(normOut, ImageFormat.Png);
            using (var ba = BuildSlotActive(srcPairPx, rBox, slotActAlpha).ToBitmap()) ba.Save(actOut, ImageFormat.Png);
        }

        var results = new UiTool[] {
            ValidateFile("ui_panel_main", mainOut, 48, mainAlpha, 10),
            ValidateFile("ui_panel_hud", hudOut, 48, hudAlpha, 10),
            ValidateFile("ui_slot_normal", normOut, 32, slotNormAlpha, 6),
            ValidateFile("ui_slot_active", actOut, 32, slotActAlpha, 6)
        };

        Directory.CreateDirectory(prevDir);
        using (var bSrcMain = new Bitmap(mainSrcPath))
        using (var bSrcPair = new Bitmap(pairSrcPath)) {
            BuildCompareSheet(
                Path.Combine(prevDir, "ui_staged_compare.png"),
                bSrcMain, mBox, bSrcPair, lBox, rBox,
                mainOut, hudOut, normOut, actOut);
        }
        BuildGameMockup(
            Path.Combine(prevDir, "ui_ninepatch_preview.png"),
            projectRoot, mainOut, hudOut, normOut, actOut);

        return results;
    }
}
