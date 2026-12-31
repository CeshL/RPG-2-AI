using System;
using System.IO;
using System.Drawing;
using System.Drawing.Imaging;
using System.Runtime.InteropServices;
using System.Linq;
using System.Collections.Generic;

// Compiled in a content-addressed namespace by validate_preview.ps1.
public sealed class PortraitTool {
    const int W = 128, H = 160, ink = unchecked((int)0xff231c24);
    static int R(int c) { return c>>16&255; }
    static int G(int c) { return c>>8&255; }
    static int B(int c) { return c&255; }
    static int A(int c) { return (int)((uint)c>>24); }
    static int RGB(int r, int g, int b) {
        return -16777216|(r<<16)|(g<<8)|b;
    }

    static int L(int c) { return (3*R(c)+6*G(c)+B(c))/10; }
    static int round(double x) { return (int)Math.Round(x); }
    static double sq(double d) { return d*d; }
    class Pic {
        public int w, h;
        public int[] p;
        public int this[int x, int y] {
            get { return x<0 || y<0 || x >= w || y >= h ? 0 : p[y*w+x]; }
            set { p[y*w+x] = value; }
        }
        public Pic(int width, int height) {
            w = width;
            h = height;
            p = new int[w*h];
        }
        public Pic(string path) {
            using (var im = new Bitmap(path)) {
                w = im.Width;
                h = im.Height;
                p = new int[w*h];
                var data = im.LockBits(new Rectangle(0, 0, w, h), ImageLockMode.ReadOnly, PixelFormat.Format32bppArgb);
                try {
                    for (int y = 0; y<h; y++)Marshal.Copy(IntPtr.Add(data.Scan0, y*data.Stride), p, y*w, w);
                } finally {im.UnlockBits(data);}
            }
        }
        public void Save(string name, Action<Graphics> paint = null) {
            using (var im = new Bitmap(w, h, PixelFormat.Format32bppArgb)) {
                var data = im.LockBits(new Rectangle(0, 0, w, h), ImageLockMode.WriteOnly, PixelFormat.Format32bppArgb);
                try {
                    for (int y = 0; y<h; y++)Marshal.Copy(p, y*w, IntPtr.Add(data.Scan0, y*data.Stride), w);
                } finally {im.UnlockBits(data);}
                if (paint != null) using (var g = Graphics.FromImage(im)) paint(g);
                im.Save(name+".png", ImageFormat.Png);
            }
        }
        public Pic Crop(int x, int y, int width, int height) {
            Pic c = new Pic(width, height);
            for (int i = 0; i<width; i++) for (int j = 0; j<height; j++) c[i, j] = this[x+i, y+j];
            return c;
        }
        public void Paste(Pic a, int x, int y, int k) {
            for (int i = 0; i<a.w*k; i++) for (int j = 0; j<a.h*k; j++) if (A(a[i/k, j/k]) >= 128) this[x+i, y+j] = a[i/k, j/k];
        }
    }

    // All mutable state belongs to a single job. Offsets are measured in output pixels.
    Pic[] src;
    string[] names;
    double[] ux, uy, phaseX, phaseY;
    double dx, dy, cx, cy, gridX, gridY;
    int highlight, band;
    Rectangle region, crop;
    bool manualCrop;
    public string SweepExpression = "";
    static int delta(int c, int d) {
        return Math.Max(Math.Abs(R(c)-R(d)), Math.Max(Math.Abs(G(c)-G(d)), Math.Abs(B(c)-B(d))));
    }

    static Rectangle Bounds(Pic a) {
        int l = a.w, r = -1, t = a.h, b = -1;
        for (int y = 0; y<a.h; y++) for (int x = 0; x<a.w; x++) if (A(a[x, y]) >= 128) {
            l = Math.Min(l, x);
            r = Math.Max(r, x);
            t = Math.Min(t, y);
            b = Math.Max(b, y);
        }
        if (r<l) throw new InvalidDataException("Empty portrait.");
        return Rectangle.FromLTRB(l, t, r+1, b+1);
    }

    // Estimate a matte from the perimeter. Only remove pixels reachable from the exterior.
    static void Key(Pic a, int tolerance) {
        var rim = new List<int>();
        for (int x = 0; x<a.w; x++) {rim.Add(x); rim.Add(a.w*(a.h-1)+x);}
        for (int y = 1; y<a.h-1; y++) {rim.Add(y*a.w); rim.Add((y+1)*a.w-1);}
        if (rim.Count(i => A(a.p[i])<128)>rim.Count/8) {
            Console.WriteLine("  RGBA");
            return;
        }
        int[] colors = rim.Select(i => a.p[i]).ToArray();
        int mid = colors.Length/2;
        int bg = RGB(colors.Select(R).OrderBy(i => i).ElementAt(mid),
                                                    colors.Select(G).OrderBy(i => i).ElementAt(mid),
                                                    colors.Select(B).OrderBy(i => i).ElementAt(mid));
        if (colors.Count(c => delta(c, bg) <= tolerance)<mid)
            throw new InvalidDataException("No uniform background. Supply RGBA or adjust BackgroundTolerance.");
        Console.WriteLine("  Matte #{0:X6}", bg&0xffffff);
        var queue = new Queue<int>();
        foreach (int i in rim) queue.Enqueue(i);
        bool[] seen = new bool[a.p.Length];
        while (queue.Count>0) {
            int i = queue.Dequeue();
            if (seen[i]) continue;
            seen[i] = true;
            if (A(a.p[i]) >= 128 && delta(a.p[i], bg)>tolerance) continue;
            a.p[i] = 0;
            if (i%a.w>0) queue.Enqueue(i-1);
            if (i%a.w<a.w-1) queue.Enqueue(i+1);
            if (i >= a.w) queue.Enqueue(i-a.w);
            if (i+a.w<a.p.Length) queue.Enqueue(i+a.w);
        }
        // Despill: estimate coverage on the local matte-to-interior colour line, then unmix.
        int[] clean = (int[]) a.p.Clone();
        int[] steps = {-1, 1, -a.w, a.w};
        for (int y = 0; y<a.h; y++) for (int x = 0; x<a.w; x++) {
            int c = a[x, y];
            if (c == 0 || x == 0 || x == a.w-1) continue;
            int inner = c;
            foreach (int step in steps) {
                int i = y*a.w+x;
                if (i+step<0 || i+step >= a.p.Length || a.p[i+step] != 0) continue;
                if (i-step >= 0 && i-step<a.p.Length && A(a.p[i-step]) >= 128 && delta(a.p[i-step], bg)>delta(inner, bg))
                    inner = a.p[i-step];
            }
            if (inner == c) continue;
            double dr = R(inner)-R(bg), dg = G(inner)-G(bg), db = B(inner)-B(bg);
            double fraction = ((R(c)-R(bg))*dr+(G(c)-G(bg))*dg+(B(c)-B(bg))*db)/(dr*dr+dg*dg+db*db);
            if (fraction>0 && fraction<1 && sq(R(c)-R(bg)-fraction*dr)+sq(G(c)-G(bg)-fraction*dg)+sq(B(c)-B(bg)-fraction*db)<3*sq(tolerance))
                clean[y*a.w+x] = (round(fraction*255)<<24)|(inner&0xffffff);
        }
        a.p = clean;
    }

    // Dominant period of the projected interior edge energy. Recurrence avoids trig per pixel.
    static double Period(double[] v, double cell) {
        double best = 0, period = 1, total = v.Sum();
        for (double f = Math.Max(.02, .5/cell); f<.5; f += .0002) {
            double c = Math.Cos(2*Math.PI*f), s = Math.Sin(2*Math.PI*f), u = 1, z = 0, re = 0, im = 0;
            foreach (double d in v) {
                re += d*u;
                im += d*z;
                double old = u;
                u = u*c-z*s;
                z = z*c+old*s;
            }
            double score = re*re+im*im;
            if (score>best) {best = score; period = 1/f;}
        }
        return best>sq(total*.012)?period:1;
    }

    void Layout(int top) {
        Pic a = src[0];
        Rectangle b = Bounds(a);
        dy = b.Height/(double)(H-top);
        dx = Math.Max(dy, b.Width/(W-3.0));
        if (dx>dy*1.05)Console.WriteLine("Wide source: horizontal compression {0:P1}. Inspect proportions.", 1-dy/dx);
        cx = b.Left+(b.Width-1)*.5;
        cy = b.Top-.5+(.5-top)*dy;
        double[] xs = new double[a.w], ys = new double[a.h];
        for (int y = 1; y<a.h; y++) for (int x = 1; x<a.w; x++) {
            int v = a[x, y];
            if (A(v)<128) continue;
            if (A(a[x-1, y])>127) xs[x] += Math.Abs(L(v)-L(a[x-1, y]));
            if (A(a[x, y-1])>127) ys[y] += Math.Abs(L(v)-L(a[x, y-1]));
        }
        gridX = Period(xs, dx);
        gridY = Period(ys, dy);
        Console.WriteLine("Bounds {0} grid {1:F3}x{2:F3} cell {3:F3}x{4:F3}", b, gridX, gridY, dx, dy);
    }

    double X(double x) { return cx+(x-(W-1)*.5)*dx; }
    double Y(double y) { return cy+y*dy; }
    double SX(int t) { return (double) src[t].w/src[0].w; }
    double SY(int t) { return (double) src[t].h/src[0].h; }
    int sample(int t, double x, double y) {
        return src[t][round((x+.5)*SX(t)-.5+ux[t]), round((y+.5)*SY(t)-.5+uy[t])];
    }

    // Normalise resolution, then refine translation on stable, opaque samples.
    void Register(int t) {
        Rectangle b = Bounds(src[t]), basis = Bounds(src[0]);
        double ox = (b.Left+b.Right-(basis.Left+basis.Right)*SX(t))*.5;
        double oy = (b.Top+b.Bottom-(basis.Top+basis.Bottom)*SY(t))*.5;
        for (int step = Math.Max(1, round(dx*SX(t)*.5)); step>0; step /= 2) {
            double best = double.MaxValue, bx = ox, by = oy;
            for (int i = -2; i <= 2; i++) for (int j = -2; j <= 2; j++) {
                ux[t] = round(ox)+i*step;
                uy[t] = round(oy)+j*step;
                double e = (sq(ux[t])+sq(uy[t]))*.001;
                for (int y = 1; y<H; y++) for (int x = 1; x<W; x++) {
                    if (region.Contains(x, y)) continue;
                    double u = X(x), v = Y(y);
                    int c = sample(0, u, v);
                    if (A(c)<250) continue;
                    int d = sample(t, u, v);
                    e += A(d)<128?65:Math.Min(65, Math.Abs(L(c)-L(d)));
                }
                if (e<best) {best = e; bx = ux[t]; by = uy[t];}
            }
            ox = bx;
            oy = by;
        }
        ux[t] = ox;
        uy[t] = oy;
        Console.WriteLine("Register {0} ({1},{2})", names[t], ox, oy);
    }

    // Compact, bright specular peaks with dark surroundings. Detect on source, not on the sprite.
    class Glint {public double x, y, s; public int color;}
    List<Glint>[] spots;
    void Detect(int t) {
        spots[t] = new List<Glint>();
        if (highlight == 0) return;
        double scale = Math.Max(.25, Math.Sqrt(dx*dy)*SX(t));
        var hits = new List<Glint>();
        var a = src[t];
        for (int y = 0; y<a.h; y++) for (int x = 0; x<a.w; x++) {
            int c = a[x, y];
            if (A(c)<245 || L(c)<highlight || B(c)<145) continue;
            int rad = Math.Max(1, round(.58*scale));
            if (L(a[x+rad, y])+L(a[x-rad, y])>230) continue;
            int total = 0, hi = 0;
            for (int k = 0; k<16; k++) {
                double theta = k*Math.PI/8;
                int q = L(a[x+round(rad*Math.Cos(theta)), y+round(rad*Math.Sin(theta))]);
                if (q>145)hi++;
                total += q;
            }
            if (hi>3 || total>16*90) continue;
            double mass = 0; for (int i = -rad/2; i <= rad/2; i++) for (int j = -rad/2; j <= rad/2; j++)mass += Math.Max(0, L(a[x+i, y+j])-130);
            hits.Add(new Glint{x = (x+.5-ux[t])/SX(t)-.5, y = (y+.5-uy[t])/SY(t)-.5, s = (L(c)-total/16.0)*Math.Sqrt(mass), color = c});
        }
        foreach (var h in hits.OrderByDescending(q => q.s)) {
            if (h.s/scale<600) continue;
            if (spots[t].Any(q => sq(q.x-h.x)+sq(q.y-h.y)<sq(1.8*dx))) continue;
            // Select a representative warm glint colour from the peak's own support.
            double error = Double.MaxValue;
            int color = h.color;
            for (int y = -3; y <= 3; y++) for (int x = -3; x <= 3; x++) {
                int d = sample(t, h.x+x/SX(t), h.y+y/SY(t));
                if (A(d)<245) continue;
                double e = Math.Abs(L(d)-221)+2*(x*x+y*y)/sq(SX(t));
                if (e<error) {error = e; color = d;}
            }
            h.color = color;
            spots[t].Add(h);
        }
    }

    // A trimmed sample of the dominant local tone. Every chosen colour is from the source.
    int Pick(int t, int x, int y) {
        // Convert fractional output pixels to reference-source sample centres.
        double u = X(x+phaseX[t]), v = Y(y+phaseY[t]);
        int c = sample(t, u, v);
        if (t != 0 && A(c)<128) return 0;
        foreach (var h in spots[t]) if (Math.Abs(h.x-u)<dx*.8 && Math.Abs(h.y-v)<dy*.5) {
            // At a cell boundary favour the darker support, avoiding merging a peak into a white patch.
            int near = round((h.x-cx)/dx+(W-1)*.5-phaseX[t]), win = near;
            double bestCost = double.MaxValue;
            for (int i = near-1; i <= near+1; i++) {
                double offset = (X(i+phaseX[t])-h.x)/dx;
                if (Math.Abs(offset)>.8) continue;
                double cost = sq(offset)*75;
                for (int k = -1; k <= 1; k++)cost += L(sample(t, X(i+k+phaseX[t]), h.y+dy*.75));
                if (cost<bestCost) {bestCost = cost; win = i;}
            }
            if (x == win && A(c) >= 128) return h.color|-16777216;
        }
        double spanX = Span(gridX, dx), spanY = Span(gridY, dy);
        int[] colors = new int[25];
        int n = 0, coverage = 0;
        for (int j = -2; j <= 2; j++) for (int i = -2; i <= 2; i++) {
            int d = sample(t, u+i*spanX/2, v+j*spanY/2);
            coverage += A(d);
            if (A(d) >= 128) colors[n++] = d;
        }
        if (n == 0 || coverage<128*25) return 0;
        if (A(c)<128) c = colors[n/2];
        int mid = L(c);
        int[] levels = new int[n]; for (int i = 0; i<n; i++) levels[i] = L(colors[i]);
        Array.Sort(levels);
        double goal = levels[n/2]*.85+mid*.15;
        if (goal<125 && levels[n/4]<45) goal = levels[n/4];
        int result = c;
        double dist = Math.Abs(mid-goal);
        for (int i = 0; i<n; i++) {
            double d = Math.Abs(L(colors[i])-goal);
            if (d<dist) {dist = d; result = colors[i];}
        }

        // Preserve thin horizontal bands that would disappear between grid centres.
        int best = result;
        double high = band;
        for (int k = -3; k <= 3; k++) {
            double z = v+k*dy*.116;
            int val = sample(t, u, z);
            if (A(val)<128) continue;
            double top = 0, bot = 0, middle = 0;
            for (int m = -1; m <= 1; m++) {
                double s = u+dx*.22*m;
                middle += L(sample(t, s, z));
                top += L(sample(t, s, z-dy*.56));
                bot += L(sample(t, s, z+dy*.56));
            }
            double rise = (middle-Math.Max(top, bot))/3, fall = (Math.Min(top, bot)-middle)/3;
            double score = Math.Max(rise, fall*.85)-Math.Abs(k)*6;
            if (goal<30 && rise>0) continue;
            if (goal>120 && middle/3<65 && Math.Abs(k)>1) continue;
            if (goal<105 && middle/3>goal+40 && levels[n/4]<50) continue;
            if (middle/3>goal && Math.Abs(k)>1 && middle/3<Math.Max(L(sample(t, u, v-dy)), L(sample(t, u, v+dy)))+24) continue;
            if ((goal>135 || (middle/3<145 && L(val)<140)) && (goal>42 || middle/3<62 || (rise>60 && middle/3>95)) && score>high && Math.Abs(L(val)-middle/3)<40) {
                high = score;
                best = val;
            }
        }
        return best|-16777216;
    }

    static Pic Sheet(int w, int h) {
        var a = new Pic(w, h); for (int i = 0; i<w*h; i++) a.p[i] = RGB(43, 47, 59); return a;
    }

    // Align the support of the trimmed sampler to whole source-grid periods.
    static double Span(double grid, double cell) {
        return Math.Min(cell*.5, Math.Max(1, round(.4*cell/grid))*grid);
    }

    // Generate a single shared palette from all images. Weight unique expression colours once.
    static int Diff(int a, int b) {
        int r = R(a)-R(b), g = G(a)-G(b), bl = B(a)-B(b);
        return 3*r*r+4*g*g+2*bl*bl;
    }

    static int Match(int c, List<int> pal) {
        int d = int.MaxValue, index = 0;
        for (int i = 0; i<pal.Count; i++) {int err = Diff(c, pal[i]); if (err<d) {index = i; d = err;}}
        return index;
    }

    static List<int> Palette(Pic[] all, int count) {
        var colors = new List<int>();
        for (int i = 0; i<all.Length; i++) for (int j = 0; j<all[i].p.Length; j++) {
            int c = all[i].p[j];
            if (c != 0 && (i == 0 || all[0].p[j] != c)) colors.Add(c);
        }
        var pal = new List<int>{ink};
        int[] errors = Enumerable.Repeat(int.MaxValue, colors.Count).ToArray();
        while (pal.Count<count) {
            int worst = 0;
            for (int i = 0; i<colors.Count; i++) {
                errors[i] = Math.Min(errors[i], Diff(colors[i], pal.Last()));
                if (errors[i]>errors[worst]) worst = i;
            }
            if (errors[worst] == 0) break;
            pal.Add(colors[worst]);
        }
        for (int k = 0; k<12; k++) {
            var groups = colors.GroupBy(c => Match(c, pal)).ToArray();
            foreach (var g in groups) if (g.Key != 0) {
                int avg = RGB(round(g.Average(c => R(c))), round(g.Average(c => G(c))), round(g.Average(c => B(c))));
                pal[g.Key] = g.OrderBy(c => Diff(c, avg)).First();
            }
        }
        foreach (var b in all) Quantize(b, pal);
        return pal;
    }

    static void Quantize(Pic b, List<int> pal) {
        for (int i = 0; i<b.p.Length; i++) if (b.p[i] != 0) b.p[i] = pal[Match(b.p[i], pal)];
    }

    // Four-connected inside contour, retaining the original shape.
    static bool edge(Pic a, int x, int y) {
        return A(a[x+1, y]) == 0 || A(a[x-1, y]) == 0 || A(a[x, y-1]) == 0 || (y<H-1 && A(a[x, y+1]) == 0);
    }

    static Rectangle Box(int[] box, Rectangle fallback) {
        if (box == null || box.Length == 0) return fallback;
        if (box.Length != 4 || box[2] <= 0 || box[3] <= 0 || box[0]<0 || box[1]<0 || box[2]>W || box[3]>H ||
                    box[0]+box[2]>W || box[1]+box[3]>H) throw new ArgumentException("Expected x,y,w,h within 128x160.");
        return new Rectangle(box[0], box[1], box[2], box[3]);
    }

    // Estimate the head from the median of the longest upper silhouette runs.
    // The audit derives the same mask independently from the finished default sprite.
    void Locate(Pic a, int[] face, int[] preview) {
        Rectangle b = Bounds(a);
        var widths = new List<int>();
        var centres = new List<int>();
        for (int y = b.Top+b.Height/8; y <= b.Top+b.Height/4; y++) {
            int best = 0, mid = 0;
            for (int x = 0; x<W; ) {
                if (A(a[x, y])<128) {x++; continue;}
                int l = x;
                while (x<W && A(a[x, y]) >= 128)x++;
                if (x-l>best) {best = x-l; mid = (l+x)/2;}
            }
            if (best>0) {widths.Add(best); centres.Add(mid);}
        }
        widths.Sort();
        centres.Sort();
        int head = Math.Max(16, Math.Min(round(b.Height*.55), widths.Count == 0?b.Width/2:widths[widths.Count/2]));
        int center = centres.Count == 0?b.Left+b.Width/2:centres[centres.Count/2];
        int eye = b.Top+round(Math.Min(.26*b.Height, .57*head));
        Rectangle canvas = new Rectangle(0, 0, W, H);
        region = Box(face, Rectangle.Intersect(canvas, new Rectangle(center-round(head*.35), eye-round(head*.27), (int)Math.Ceiling(head*.72), (int)Math.Ceiling(head*.90))));
        int side = Math.Min(W, Math.Max(region.Width, round(region.Height*1.08)));
        manualCrop = preview != null && preview.Length>0;
        crop = Box(preview, new Rectangle(Math.Max(0, Math.Min(W-side, region.Left+(region.Width-side)/2)),
            Math.Max(0, Math.Min(H-side, region.Top+(region.Height-side)/2)), side, side));
        Console.WriteLine("Face {0} crop {1}", region, crop);
    }

    Pic Base(bool neutralOnly = false) {
        // Keep coverage and outline invariant while moving the colour sampling lattice.
        var a = new Pic(W, H);
        double px = phaseX[0], py = phaseY[0];
        phaseX[0] = phaseY[0] = 0;
        for (int y = 0; y<H; y++) for (int x = 0; x<W; x++) a[x, y] = Pick(0, x, y);
        phaseX[0] = px;
        phaseY[0] = py;
        for (int y = 0; y<H; y++) for (int x = 0; x<W; x++) if (a[x, y] != 0) {
            if (edge(a, x, y)) a[x, y] = ink;
            else if (!neutralOnly && (px != 0 || py != 0)) {
                int c = Pick(0, x, y);
                if (c != 0) a[x, y] = c;
            }
        }
        return a;
    }

    Pic Fuse(Pic a, int t) {
        var b = a.Crop(0, 0, W, H);
        for (int y = 0; y<H; y++) for (int x = 0; x<W; x++) {
            if (!region.Contains(x, y) || a[x, y] == 0 || edge(a, x, y)) continue;
            int c = Pick(t, x, y);
            if (c == 0 || delta(c, a[x, y]) <= 19) continue;
            // Require evidence in the aligned input patch, even when the chosen samples disagree.
            int sum = 0;
            for (int j = -1; j <= 1; j++) for (int i = -1; i <= 1; i++) {
                double u = X(x)+i*Span(gridX, dx), v = Y(y)+j*Span(gridY, dy);
                sum += Math.Min(90, delta(sample(0, u, v), sample(t, u, v)));
            }
            if (sum >= 9*16) b[x, y] = c;
        }
        // Discard isolated changes with no support on the surrounding eight cells.
        var locked = b.Crop(0, 0, W, H);
        for (int y = 1; y<H-1; y++) for (int x = 1; x<W-1; x++) {
            if (a[x, y] == b[x, y]) continue;
            int neighbours = 0;
            for (int j = -1; j <= 1; j++) for (int i = -1; i <= 1; i++) if (a[x+i, y+j] != b[x+i, y+j])neighbours++;
            if (neighbours == 1 && delta(a[x, y], b[x, y])<100) locked[x, y] = a[x, y];
        }
        return locked;
    }

    public void Load(string[] labels, string[] paths, int top, int tolerance, int peak, int thin, double[] px, double[] py) {
        names = labels;
        int n = names.Length;
        phaseX = px;
        phaseY = py;
        highlight = peak;
        band = thin;
        src = new Pic[n];
        ux = new double[n];
        uy = new double[n];
        spots = new List<Glint>[n];
        for (int i = 0; i<n; i++) {
            if (String.IsNullOrEmpty(paths[i])) continue;
            src[i] = new Pic(paths[i]);
            Key(src[i], tolerance);
        }
        if (src[0] != null) Layout(top);
    }

    void Align() {
        for (int t = 1; t<src.Length; t++) if (src[t] != null) Register(t);
    }

    public void Produce(string dir, int colors, int[] face, int[] preview, string sweepPath) {
        Directory.CreateDirectory(dir);
        Detect(0);
        Pic[] all = new Pic[src.Length];
        all[0] = Base();
        Locate(all[0], face, preview);
        Align();
        for (int i = 1; i<src.Length; i++) {
            Detect(i);
            all[i] = Fuse(all[0], i);
        }
        var pal = Palette(all, colors);
        Console.WriteLine("Palette {0}, peaks [{1}]", pal.Count, String.Join(",", spots.Select(s => s.Count)));
        if (!String.IsNullOrEmpty(sweepPath)) Sweep(sweepPath, pal);
        for (int i = 0; i<all.Length; i++) all[i].Save(Path.Combine(dir, names[i]));
    }

    static void Label(Graphics g, string text, int x, int y, int size, Color color) {
        using (var font = new Font("Segoe UI", size, FontStyle.Bold, GraphicsUnit.Pixel))
        using (var brush = new SolidBrush(color)) g.DrawString(text, font, brush, x, y);
    }

    void Sweep(string path, List<int> pal) {
        int t = String.IsNullOrEmpty(SweepExpression)?0:Array.IndexOf(names, names[0]+"_"+SweepExpression);
        if (t<0) throw new ArgumentException("Unknown SweepExpression.");
        Rectangle focus = crop;
        if (!manualCrop) focus.Height = Math.Max(1, round(focus.Height*.57));
        int w = Math.Max(166, focus.Width*6), h = focus.Height*6;
        double px = phaseX[t], py = phaseY[t];
        Pic grid = Sheet(3*(w+8)+8, 5*(h+30)+8);
        // Sweep the crop alone. Reuse neutral coverage and edge colours for all cells.
        Pic basis = Base(t == 0);
        for (int j = 0; j<5; j++) for (int i = 0; i<3; i++) {
            phaseX[t] = px+(i-1)*.25;
            phaseY[t] = py+(j-2)*.20;
            Pic a = t == 0 ? basis : Fuse(basis, t);
            Pic cell = a.Crop(focus.X, focus.Y, focus.Width, focus.Height);
            if (t == 0) {
                for (int y = 0; y < cell.h; y++) for (int x = 0; x < cell.w; x++) {
                    int u = x + focus.X, v = y + focus.Y;
                    if (cell[x, y] == 0 || edge(a, u, v)) continue;
                    int c = Pick(0, u, v);
                    if (c != 0) cell[x, y] = c;
                }
            }
            Quantize(cell, pal);
            grid.Paste(cell, 8+i*(w+8)+(w-focus.Width*6)/2, 30+j*(h+30), 6);
        }
        phaseX[t] = px;
        phaseY[t] = py;
        grid.Save(path, delegate(Graphics g) {
            for (int j = 0; j<5; j++) for (int i = 0; i<3; i++) {
                string label = String.Format(System.Globalization.CultureInfo.InvariantCulture, "X {0:+0.00;-0.00;0.00}    Y {1:+0.00;-0.00;0.00}", px+(i-1)*.25, py+(j-2)*.20);
                Label(g, label, 8+i*(w+8), 6+j*(h+30), 14, (i == 1 && j == 2)?Color.Gold:Color.White);
            }
        });
    }

    // The UI panel spans [34,606) x [234,348). Portrait slot is centred at 104.
    static void Dialogue(Pic a, string id, string path) {
        Pic stage = Sheet(640, 360);
        for (int x = 0; x<640; x++) {
            int hills = 119+round(13*Math.Sin(x*.023)+8*Math.Sin(x*.057));
            for (int y = 0; y<360; y++) {
                int c = y<70?0x56829b:y<144?0x76a2ad:y<200?0x33657a:0x35575a;
                if (y >= hills && y<144) c = 0x476e77;
                if (y >= 144 && y<200 && ((x/13+y*23)%29 == 0)) c = 0x679297;
                if (y >= 200 && y%16 == 0) c = 0x29484c;
                if (x >= 34 && x<606 && y >= 234 && y<348) {
                    c = x<36 || x >= 604 || y<236 || y >= 346?0xc8b582:0x191e28;
                }
                stage[x, y] = c|-16777216;
            }
        }
        stage.Paste(a, 40, 186, 1);
        stage.Save(path, delegate(Graphics g) {
            Label(g, id, 182, 244, 11, Color.FromArgb(255, 224, 130));
            Label(g, "Good to see you. Heading to the harbour?", 182, 266, 10, Color.WhiteSmoke);
            Label(g, "[ E ]", 565, 325, 9, Color.FromArgb(138, 212, 232));
        });
    }

    void Preview(string dir, Pic[] all) {
        string prefix = Path.Combine(dir, names[0]);
        int n = all.Length, w = crop.Width*6, h = crop.Height*6;
        bool compare = src[0] != null;
        Pic small = Sheet(W*n, H), big = Sheet(W*n*3, H*3), eyes = Sheet(w*n+(n-1)*6, compare?h*2+8:h);
        for (int t = 0; t<n; t++) {
            small.Paste(all[t], t*W, 0, 1);
            big.Paste(all[t], t*W*3, 0, 3);
            int left = t*(w+6);
            if (compare && src[t] != null) {
                for (int y = 0; y<h; y++) for (int x = 0; x<w; x++) {
                    double u = X(crop.X+(x+.5)/6-.5+phaseX[t]), v = Y(crop.Y+(y+.5)/6-.5+phaseY[t]);
                    int c = sample(t, u, v);
                    if (A(c) >= 128) eyes[left+x, y] = c|-16777216;
                }
            }
            eyes.Paste(all[t].Crop(crop.X, crop.Y, crop.Width, crop.Height), left, compare?h+8:0, 6);
        }
        small.Save(prefix+"_1x");
        big.Save(prefix+"_3x");
        eyes.Save(prefix+"_eyes_6x");
        Dialogue(all[0], names[0], prefix+"_dialogue_mock");
    }

    public sealed class Result {
        public string Name, Size, ChangesBox;
        public bool RGBA8, Pass;
        public int Semi, Dirty, Top, Bottom, Left, Right, InkErrors, FG, BG, AlphaDiff, Changes, Outside;
    }

    static bool IsRgba8(string file) {
        using (var fs = File.OpenRead(file)) {
            byte[] h = new byte[26];
            return fs.Read(h, 0, h.Length) == 26 && BitConverter.ToString(h, 0, 8) == "89-50-4E-47-0D-0A-1A-0A" &&
                BitConverter.ToString(h, 8, 8) == "00-00-00-0D-49-48-44-52" && h[24] == 8 && h[25] == 6;
        }
    }

    static string Bounds(List<int> points) {
        if (points.Count == 0) return "-";
        return String.Format("[{0},{1}..{2},{3}]", points.Min(j => j%W), points.Min()/W, points.Max(j => j%W), points.Max()/W);
    }

    static int Components(Pic b, bool solid) {
        bool[] seen = new bool[W*H];
        int count = 0;
        for (int j = 0; j<W*H; j++) {
            if (seen[j] || (A(b.p[j]) != 0) != solid) continue;
            var q = new Queue<int>();
            q.Enqueue(j);
            seen[j] = true;
            count++;
            while (q.Count>0) {
                int i = q.Dequeue();
                for (int y = Math.Max(0, i/W-1); y <= Math.Min(H-1, i/W+1); y++)
                for (int x = Math.Max(0, i%W-1); x <= Math.Min(W-1, i%W+1); x++) {
                    int id = y*W+x;
                    if (!seen[id] && (A(b.p[id]) != 0) == solid) {
                        seen[id] = true;
                        q.Enqueue(id);
                    }
                }
            }
        }
        return count;
    }

    public Result[] Validate(string dir, string previews, int[] face, int[] preview, bool standalone) {
        Directory.CreateDirectory(previews);
        var rows = new Result[names.Length];
        var all = new Pic[names.Length];
        for (int t = 0; t<names.Length; t++) {
            string path = Path.Combine(dir, names[t]+".png");
            Pic raw = new Pic(path);
            Result r = rows[t] = new Result{Name = names[t], RGBA8 = IsRgba8(path), Size = raw.w+"x"+raw.h};
            // Pad/crop invalid sizes for diagnostics only. Never accept a mismatched canvas.
            Pic a = all[t] = raw.w == W && raw.h == H?raw:raw.Crop(0, 0, W, H);
            if (t == 0) {
                if (a.p.Any(c => A(c) >= 128)) Locate(a, face, preview);
                else crop = new Rectangle(0, 0, W, H);
                if (standalone && src[0] != null) Align();
            }
            r.Top = r.Bottom = H;
            r.Left = r.Right = W;
            List<int> changes = new List<int>();
            foreach (int c in raw.p) {
                if (A(c)>0 && A(c)<255) r.Semi++;
                if (A(c) == 0 && c != 0) r.Dirty++;
            }
            for (int j = 0; j<W*H; j++) {
                int x = j%W, y = j/W, c = a.p[j], d = all[0].p[j];
                if (A(c)>0) {
                    r.Left = Math.Min(x, r.Left);
                    r.Right = Math.Min(W-x-1, r.Right);
                    r.Top = Math.Min(y, r.Top);
                    r.Bottom = Math.Min(H-y-1, r.Bottom);
                    if (edge(a, x, y) && c != ink) r.InkErrors++;
                }
                if (A(c) != A(d)) r.AlphaDiff++;
                if (c != d) {
                    changes.Add(j);
                    if (!region.Contains(x, y)) r.Outside++;
                }
            }
            r.Changes = changes.Count;
            r.ChangesBox = Bounds(changes);
            r.FG = Components(a, true);
            r.BG = Components(a, false);
            r.Pass = raw.w == W && raw.h == H && r.RGBA8 && r.Semi == 0 && r.Dirty == 0 && r.Top >= 6 && r.Top <= 10 &&
                r.Bottom == 0 && r.Left>0 && r.Right>0 && r.InkErrors == 0 && r.FG == 1 && r.BG == 1 && r.AlphaDiff == 0 && r.Outside == 0;
        }
        Preview(previews, all);
        return rows;
    }
}
