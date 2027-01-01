using System;
using System.IO;
using System.Drawing;
using System.Drawing.Imaging;
using System.Drawing.Drawing2D;
using System.Linq;
using Pixels = PropTool.Pixels;

// Per-frame processor. Baseline is the last ink row, inclusive (idle frame 0).
public sealed class CharacterTool {
    const int Ink = unchecked((int)0xff231c24);
    public string Name, Size, Grid;
    public int Width, Height, AnchorX, Baseline, MinHeight, MaxHeight, TargetHeight;
    public double PitchX, PitchY, PhaseX, PhaseY;
    public int NetHeight, Top, Bottom, FootX, Semi, Isolated, InkErrors, Drift;
    public bool Pass;
    Pixels source, idle;
    Rectangle box;

    static int Round(double n) { return (int)Math.Floor(n + .5); }
    static int Distance(int a, int b) {
        return Math.Abs((a & 255) - (b & 255)) + Math.Abs((a >> 8 & 255) - (b >> 8 & 255))
            + Math.Abs((a >> 16 & 255) - (b >> 16 & 255));
    }
    static int EdgeWeight(int a, int b) {
        if ((a < 0) != (b < 0)) return 180;
        return a >= 0 ? 0 : Math.Min(180, Math.Max(0, Distance(a, b) - 40));
    }

    // Project strong color/alpha transitions. A regular grid has edges at the
    // same phase modulo pitch. Try integer cell counts across the tight extent,
    // preferring the fundamental to its harmonics. Reject diffuse spectra.
    static double Detect(double[] edges) {
        int span = edges.Length - 1;
        double total = edges.Sum(), best = .48, pitch = 0;
        for (int cells = 4; cells <= Math.Min(512, span / 2); cells++) {
            double a = 0, b = 0, omega = 2 * Math.PI * cells / span;
            for (int i = 0; i <= span; i++) {
                if (edges[i] == 0) continue;
                a += edges[i] * Math.Cos(i * omega);
                b += edges[i] * Math.Sin(i * omega);
            }
            double strength = Math.Sqrt(a * a + b * b) / total;
            if (strength > best + .025) {
                best = strength;
                pitch = (double)span / cells;
            }
        }
        return pitch;
    }
    void ChooseGrid() {
        var ex = new double[box.Width + 1];
        var ey = new double[box.Height + 1];
        for (int y = box.Top; y <= box.Bottom; y++)
            for (int x = box.Left; x <= box.Right; x++) {
                int c = source[x,y];
                ex[x-box.Left] += EdgeWeight(c, source[x-1,y]);
                ey[y-box.Top] += EdgeWeight(c, source[x,y-1]);
            }
        double px = Detect(ex), py = Detect(ey);
        int rows = py > 0 ? Round(box.Height / py) : box.Height;
        if (idle != null) {
            if (idle.W != Width || idle.H != Height || idle.Bounds().Bottom != Baseline + 1)
                throw new InvalidDataException("Idle canvas or baseline mismatch.");
            TargetHeight = idle.Bounds().Height;
        }
        int limit = Math.Min(MaxHeight, Baseline + 1);
        // Only contact poses may keep a native one-pixel weight drop.
        bool registeredNative = idle != null && py > 0 && HeightOK(rows) && PitchY == 0;
        if ((TargetHeight > 0 && !registeredNative) || (PitchY == 0 && (rows < MinHeight || rows > limit || py == 0))) {
            int count = TargetHeight > 0 ? TargetHeight : Math.Min(box.Height, limit);
            if (TargetHeight == 0 && MinHeight == 1)
                count = Math.Min(count, (int)(box.Height * (double)Width / box.Width));
            if (count < 1) throw new InvalidDataException("No room for sprite.");
            PitchY = (double)box.Height / count;
            // Correct a short passing pose vertically without widening its head.
            bool shortPass = idle != null && IsPassingPose() && py > 0 && rows == count - 1;
            if (PitchX == 0) PitchX = shortPass && px > 0 ? px : PitchY;
            Grid = count == box.Height ? "1:1" : "Resample";
        } else {
            Grid = PitchX > 0 || PitchY > 0 ? "Manual" : "Native";
            if (PitchY == 0) PitchY = py;
            if (PitchX == 0) PitchX = px > 0 ? px : PitchY;
        }
        if (!(PitchX > 0 && PitchY > 0 && box.Width / PitchX < Width + 2 && box.Height / PitchY < Height + 2))
            throw new InvalidDataException("Grid exceeds canvas. Check pitch / target height.");
    }

    // Majority alpha and RGB medoid (L1) inside the middle 56% of each cell.
    // Use an actual source color, never an average across two ink/shade bands.
    readonly int[] votes = new int[25];
    int Sample(double cx, double cy) {
        int n = 0;
        for (int j = -2; j <= 2; j++)
            for (int i = -2; i <= 2; i++) {
                int c = source[(int)Math.Floor(cx + i * .14 * PitchX), (int)Math.Floor(cy + j * .14 * PitchY)];
                if (c < 0) votes[n++] = c;
            }
        if (n < 13) return 0;
        int best = int.MaxValue, color = 0;
        for (int i = 0; i < n; i++) {
            int d = 0;
            for (int j = 0; j < n; j++) d += Distance(votes[i], votes[j]);
            if (d < best) { best = d; color = votes[i]; }
        }
        return color | unchecked((int)0xff000000);
    }

    static int Mid(Pixels p, int y) {
        int l = 0, r = p.W - 1;
        while (l <= r && p[l,y] >= 0) l++;
        while (r >= l && p[r,y] >= 0) r--;
        return (l + r + 1) / 2;
    }
    // Minimize head drift against idle, independent of changing leg positions.
    int Register(Pixels p, Rectangle bounds, int dy) {
        int best = int.MaxValue, offset = 0;
        for (int dx = -bounds.Left; dx <= Width - bounds.Right; dx++) {
            int err = 0;
            for (int y = bounds.Top; y < bounds.Top + Math.Max(1, bounds.Height / 3); y++)
                for (int x = 0; x < Width; x++) {
                    int a = p[x-dx,y], b = idle[x,y+dy];
                    if ((a < 0) != (b < 0)) err += 512;
                    else if (a < 0) err += Distance(a, b);
                }
            if (err < best) { best = err; offset = dx; }
        }
        return offset;
    }
    Pixels Extract(double fx, double fy) {
        var p = new Pixels((int)Math.Ceiling(box.Width / PitchX) + 4, (int)Math.Ceiling(box.Height / PitchY) + 4);
        for (int y = 0; y < p.H; y++)
            for (int x = 0; x < p.W; x++)
                p[x,y] = Sample(box.Left + (x - 1.5 + fx) * PitchX, box.Top + (y - 1.5 + fy) * PitchY);
        for (int y = 0; y < p.H; y++)
            for (int x = 0; x < p.W; x++)
                if (p[x,y] < 0 && p.Alone(x,y)) p[x,y] = 0;
        var b = p.Bounds();
        int dy = Baseline + 1 - b.Bottom;
        if (b.Top + dy < 0 || b.Width > Width) throw new InvalidDataException("Sprite does not fit.");
        int dx = idle == null ? AnchorX - Mid(p, b.Bottom - 1) : Register(p, b, idle.Bounds().Top - b.Top);
        if (b.Left + dx < 0 || b.Right + dx > Width) throw new InvalidDataException("Anchor would clip sprite.");
        var result = new Pixels(Width, Height);
        for (int y = b.Top; y < b.Bottom; y++)
            for (int x = b.Left; x < b.Right; x++)
                if (p[x,y] < 0)
                    result[x+dx,y+dy] = p.Edge(x,y) ? Ink : p[x,y];
        return result;
    }

    // NB3 differences on the original canvas retain the idle sampling lattice
    // even when an arm, weapon or foot changes the leftmost occupied column.
    public void Process(string input, string output, string preview, string reference,
                        CharacterTool idleFrame, bool audit, bool search) {
        source = new Pixels(input);
        // Remove stray single source pixels before measuring the grid extent.
        for (int y = 0; y < source.H; y++)
            for (int x = 0; x < source.W; x++)
                if (source[x,y] < 0 && source.Alone(x,y)) source[x,y] = 0;
        box = source.Bounds();
        if (!String.IsNullOrEmpty(reference)) idle = new Pixels(reference);
        ChooseGrid();
        if (idleFrame != null && idleFrame.source.W == source.W && idleFrame.source.H == source.H
                && Math.Abs(box.Height - idleFrame.box.Height) < idleFrame.PitchY * .4) {
            PitchX = idleFrame.PitchX;
            PitchY = idleFrame.PitchY;
            double fx = idleFrame.PhaseX + (idleFrame.box.Left - box.Left) / PitchX;
            double fy = idleFrame.PhaseY + (idleFrame.box.Top - box.Top) / PitchY;
            PhaseX = fx - Round(fx);
            PhaseY = fy - Round(fy);
            Grid = "Idle";
        }
        var expected = Extract(PhaseX, PhaseY);
        if (!audit) {
            if (!HeightOK(expected.Bounds().Height))
                throw new InvalidDataException("Net height outside profile. Check pitch or specify TargetHeight.");
            Directory.CreateDirectory(Path.GetDirectoryName(output));
            Directory.CreateDirectory(preview);
            if (search) Sweep(Path.Combine(preview, Name + "_search.png"));
            using (var im = expected.Image()) im.Save(output, ImageFormat.Png);
        }
        var actual = new Pixels(output);
        Audit(actual, expected, output);
        if (!audit) Compare(actual, Path.Combine(preview, Name + "_compare.png"));
    }

    bool IsContactPose() {
        return Name.EndsWith("_walk_0", StringComparison.Ordinal)
            || Name.EndsWith("_walk_2", StringComparison.Ordinal);
    }
    bool IsPassingPose() {
        return Name.EndsWith("_walk_1", StringComparison.Ordinal)
            || Name.EndsWith("_walk_3", StringComparison.Ordinal);
    }
    bool HeightOK(int value) {
        if (idle != null && IsContactPose() && value == TargetHeight - 1) return true;
        return TargetHeight > 0 ? value == TargetHeight : value >= MinHeight && value <= MaxHeight;
    }

    void Audit(Pixels p, Pixels expected, string file) {
        byte[] header = new byte[26];
        using (var f = File.OpenRead(file)) f.Read(header, 0, header.Length);
        Size = p.W + "x" + p.H;
        var b = p.Bounds();
        Top = b.Top; Bottom = b.Bottom - 1; NetHeight = b.Height; FootX = Mid(p, Bottom);
        for (int y = 0; y < p.H; y++)
            for (int x = 0; x < p.W; x++) {
                int c = p[x,y];
                if ((uint)c >> 24 != 0 && (uint)c >> 24 != 255) Semi++;
                if (c < 0 && p.Alone(x,y)) Isolated++;
                if (c < 0 && p.Edge(x,y) && c != Ink) InkErrors++;
                if (c != expected[x,y]) Drift++;
            }
        int idleTop = idle == null ? 0 : idle.Bounds().Top;
        bool aligned = idle == null ? FootX == AnchorX :
            Top == idleTop || (IsContactPose() && Top == idleTop + 1);
        Pass = header[0] == 137 && header[24] == 8 && header[25] == 6 && Width == p.W && Height == p.H
            && Bottom == Baseline && aligned
            && HeightOK(NetHeight)
            && Semi + Isolated + InkErrors + Drift == 0;
    }

    static readonly Color Paper = Color.FromArgb(22,32,44), Mint = Color.FromArgb(110,226,195),
        White = Color.FromArgb(245,240,224), Gold = Color.FromArgb(255,202,109);
    static void Label(Graphics g, string s, int x, int y, int size, Color c) {
        using (var font = new Font("Microsoft YaHei UI", size, FontStyle.Regular, GraphicsUnit.Pixel))
        using (var brush = new SolidBrush(c)) g.DrawString(s, font, brush, x, y);
    }
    static void Panel(Graphics g, int x, int y, int w, int h, int tile, Color bg) {
        using (var fill = new SolidBrush(bg)) g.FillRectangle(fill,x,y,w,h);
        if (tile == 0) return;
        using (var alt = new SolidBrush(Color.FromArgb(30,15,28,38)))
            for (int j = 0; j < h; j += tile)
                for (int i = j / tile % 2 * tile; i < w; i += tile * 2)
                    g.FillRectangle(alt,x+i,y+j,Math.Min(tile,w-i),Math.Min(tile,h-j));
    }
    static void Blit(Graphics g, Bitmap im, int x, int y, int k) {
        g.InterpolationMode = InterpolationMode.NearestNeighbor;
        g.PixelOffsetMode = PixelOffsetMode.Half;
        g.DrawImage(im, new Rectangle(x,y,im.Width*k,im.Height*k), 0,0,im.Width,im.Height,GraphicsUnit.Pixel);
        g.PixelOffsetMode = PixelOffsetMode.Default;
    }
    void Compare(Pixels p, string file) {
        int w = p.W, h = p.H, s = Math.Max(320, Math.Max(w,h)*5);
        int left = 24, grid = left+s+24, right = grid+w*6+24, y = 96;
        int end = right+w*8+12, foot = y+Math.Max(s, h*6)+24;
        using (var sheet = new Bitmap(end+24,foot+52))
        using (var g = Graphics.FromImage(sheet))
        using (var src = source.Image())
        using (var sprite = p.Image()) {
            g.Clear(Paper);
            Label(g,Name + "    /    " + Size + "    ·    " + NetHeight + " px",20,14,22,White);
            Label(g,"原稿   /   " + src.Width + " × " + src.Height,left-2,61,16,Mint);
            Panel(g,left,y,s,s,16,White);
            double scale = s/(double)Math.Max(src.Width,src.Height);
            int sw = Round(src.Width*scale), sh = Round(src.Height*scale);
            g.InterpolationMode = InterpolationMode.HighQualityBicubic;
            g.DrawImage(src,left+(s-sw)/2,y+(s-sh)/2,sw,sh);
            Label(g,"6×   /   x = " + AnchorX + "     y = " + Baseline,grid-2,61,16,Mint);
            Panel(g,grid,y,w*6,h*6,24,White);
            Blit(g,sprite,grid,y,6);
            using (var mesh = new Pen(Color.FromArgb(38,34,46,51)))
            using (var axis = new Pen(Color.FromArgb(140,Mint)))
            using (var baseLine = new Pen(Color.FromArgb(218,230,70,55))) {
                for (int i = 0; i <= w; i++) g.DrawLine(mesh,grid+i*6,y,grid+i*6,y+h*6);
                for (int j = 0; j <= h; j++) g.DrawLine(mesh,grid,y+j*6,grid+w*6,y+j*6);
                axis.DashStyle = DashStyle.Dash;
                g.DrawLine(axis,grid+AnchorX*6,y,grid+AnchorX*6,y+h*6);
                g.DrawLine(baseLine,grid-6,y+Baseline*6,grid+w*6+6,y+Baseline*6);
            }
            Label(g,"4×   /   亮底",right-2,61,16,Mint);
            Label(g,"4×   /   暗底",right+w*4+10,61,16,Mint);
            for (int i = 0; i < 2; i++) {
                int x = right+i*(w*4+12);
                Panel(g,x,y,w*4,h*4,0,i == 0 ? White : Color.FromArgb(52,68,88));
                Blit(g,sprite,x,y,4);
            }
            int small = y+h*4+12;
            for (int i = 0; i < 3; i++) {
                int x = right+i*(w+8);
                Panel(g,x,small,w,h, i == 0 ? 8 : 0,i == 2 ? Color.FromArgb(52,68,88) : White);
                Blit(g,sprite,x,small,1);
            }
            Label(g,"1×",right+3*w+24,small,14,White);
            Panel(g,right+4*w+12,small,w*4,h*2-12,16,White);
            var state = g.Save();
            g.SetClip(new Rectangle(right+4*w+12,small,w*4,h*2-12));
            Blit(g,sprite,right+w*4+12,small-Top*4,4);
            g.Restore(state);
            Label(g,String.Format("Pitch  {0:F3} × {1:F3}       Phase  {2:+0.00;-0.00;0} / {3:+0.00;-0.00;0}",PitchX,PitchY,PhaseX,PhaseY),20,foot,16,Gold);
            Label(g,String.Format("y  {0} – {1}      Semi  {2}      Isolated  {3}      Ink errors  {4}",Top,Bottom,Semi,Isolated,InkErrors),grid+128,foot,16,White);
            sheet.Save(file,ImageFormat.Png);
        }
    }
    void Sweep(string file) {
        int k = 4, w = Math.Max(164, Width*k)+12, h = Height*k+38;
        using (var sheet = new Bitmap(w*5+12,h*5+12))
        using (var g = Graphics.FromImage(sheet)) {
            g.Clear(Paper);
            for (int j = 0; j < 5; j++)
                for (int i = 0; i < 5; i++) {
                    double fx = PhaseX + .16*(i-2), fy = PhaseY + .16*(j-2);
                    int x = 12+i*w, y = 12+j*h;
                    Label(g,String.Format("X {0:F2}    Y {1:F2}",fx,fy),x,y,15,i==2 && j==2 ? Gold : Mint);
                    Panel(g,x,y+24,Width*k,Height*k,16,White);
                    try {
                        using (var im = Extract(fx,fy).Image()) Blit(g,im,x,y+24,k);
                    } catch (InvalidDataException) { Label(g,"OUT OF RANGE",x,y+24,14,Paper); }
                }
            sheet.Save(file,ImageFormat.Png);
        }
    }

    // Integer-scale contact sheet. The guides sit just outside the active idle top row and ground row 54.
    public static void PlayerSheet(string current, string previous, string output) {
        bool compare = !String.IsNullOrEmpty(previous);
        int columns = compare ? 2 : 1, width = 780 * columns + 20;
        string[] poses = { "idle", "walk_0", "walk_1", "walk_2", "walk_3" };
        using (var sheet = new Bitmap(width, 1064))
        using (var g = Graphics.FromImage(sheet))
        using (var top = new Pen(Color.FromArgb(82,154,166)))
        using (var floor = new Pen(Color.FromArgb(239,184,98)))
        using (var mesh = new Pen(Color.FromArgb(18,220,236,245)))
        using (var moss = new SolidBrush(Color.FromArgb(118,160,86)))
        using (var shade = new SolidBrush(Color.FromArgb(92,20,36,48))) {
            g.Clear(Paper);
            for (int col = 0; col < columns; col++) {
                bool old = compare && col == 0;
                string folder = old ? previous : current;
                int topRow = new Pixels(Path.Combine(folder, "player_down_idle.png")).Bounds().Top;
                int topGuideOffset = Math.Max(0, (topRow - 3) * 4 - 1);
                int x = 20 + 780 * col;
                string title = !compare ? "CURRENT" : old ? "BEFORE    /    V2" : "CURRENT    /    V3 Base";
                Label(g,title,x,10,20,old ? Gold : Mint);
                Label(g,"4×     TOP  y = " + topRow, x+416,12,16,Mint);
                Label(g,"GROUND  y = 54", x+594,12,16,Gold);
                int y = 46;
                foreach (string dir in new[]{"down","up","side"}) {
                    var rng = new Random(82);
                    int grass = y+262;
                    Panel(g,x,grass,756,64,0,Color.FromArgb(134,175,93));
                    for (int k = 0; k < 455; k++) {
                        int u = x+rng.Next(752), v = grass+1+rng.Next(63);
                        g.FillRectangle(moss,u,v,3,1);
                        g.FillRectangle(moss,u+1,v-1,1,1);
                    }
                    Label(g,dir.ToUpperInvariant()+"    /    1×", x+14,grass+19,18,Paper);
                    for (int i=0; i<5; i++) {
                        int u = x+i*152, v = y+28;
                        string path = Path.Combine(folder,"player_"+dir+"_"+poses[i]+".png");
                        using (var im = new Bitmap(path)) {
                            Label(g,(i==0 ? dir.ToUpperInvariant()+"   " : "")+poses[i],u+4,y,15,i==0 ? Mint : White);
                            Panel(g,u,v,148,228,16,Color.FromArgb(73,89,105));
                            for(int j=0;j<148;j+=4) g.DrawLine(mesh,u+j,v,u+j,v+227);
                            for(int j=0;j<228;j+=4) g.DrawLine(mesh,u,v+j,u+147,v+j);
                            g.DrawLine(top,u,v+topGuideOffset,u+147,v+topGuideOffset);
                            g.DrawLine(floor,u,v+208,u+147,v+208);
                            var state = g.Save();
                            g.SetClip(new Rectangle(u,v,148,228));
                            Blit(g,im,u-56,v-12,4);
                            g.Restore(state);
                            int sx = x+186+i*87;
                            g.FillEllipse(shade,sx+20,grass+51,24,8);
                            g.DrawImageUnscaled(im,sx,grass);
                        }
                    }
                    y+=338;
                }
            }
            sheet.Save(output,ImageFormat.Png);
        }
    }

    // Logical crop of the overworld, rendered at 2x with integer placement.
    public void World(string assets, string file, string output) {
        using (var pine = new Bitmap(Path.Combine(assets,"nature/pine_tree.png")))
        using (var shop = new Bitmap(Path.Combine(assets,"buildings/blacksmith_shop.png")))
        using (var bench = new Bitmap(Path.Combine(assets,"props/bench.png")))
        using (var sprite = new Bitmap(file))
        using (var scene = new Bitmap(448,244))
        using (var sheet = new Bitmap(896,548))
        using (var g = Graphics.FromImage(sheet)) {
            using (var sg = Graphics.FromImage(scene))
            using (var shade = new SolidBrush(Color.FromArgb(74,24,42,41)))
            using (var stone = new SolidBrush(Color.FromArgb(204,188,157)))
            using (var moss = new SolidBrush(Color.FromArgb(117,162,87))) {
                sg.Clear(Color.FromArgb(134,175,93));
                var rng = new Random(72);
                for (int i = 0; i < 1250; i++) {
                    int x = rng.Next(448), y = rng.Next(244);
                    sg.FillRectangle(moss,x,y,3,1);
                    sg.FillRectangle(moss,x+1,y-1,1,1);
                }
                for (int j = 0; j < 23; j++)
                    for (int i = -1; i < 26; i++) {
                        int x = i*18 + j%2*9, y = j*11;
                        if (y<166 && (x<142 || x>284) || y>208 && (x<188 || x>252)) continue;
                        sg.FillRectangle(stone,x,y,18,11);
                        using (var light = new SolidBrush(Color.FromArgb(222+rng.Next(13),211,185)))
                            sg.FillRectangle(light,x+1,y,17,10);
                    }
                sg.FillEllipse(shade,130,156,183,13);
                sg.DrawImageUnscaled(shop,136,20);
                foreach (var pos in new[]{new Point(50,95),new Point(376,104),new Point(100,158),new Point(407,201)}) {
                    sg.FillEllipse(shade,pos.X-21,pos.Y-6,42,12);
                    sg.DrawImageUnscaled(pine,pos.X-32,pos.Y-74);
                }
                sg.FillEllipse(shade,318,155,48,9);
                sg.DrawImageUnscaled(bench,318,134);
                const int ax = 222, ay = 193;
                using (var shadow = new SolidBrush(Color.FromArgb(92,20,36,48)))
                    for (int j = 0; j < 9; j++)
                        for (int i = 0; i < 26; i++)
                            if (Math.Pow((i+.5-13)/11.7,2) + Math.Pow((j-4)/3.78,2) <= 1)
                                sg.FillRectangle(shadow,ax-13+i,ay+1-4+j,1,1);
                sg.DrawImageUnscaled(sprite,ax-AnchorX,ay-Baseline);
            }
            g.Clear(Paper);
            Blit(g,scene,0,0,2);
            Label(g,"铁匠铺门前    /    448 × 244 局部    ·    2×",20,504,18,White);
            Label(g,"主角   " + NetHeight + " px     /     靴底   (" + AnchorX + ", " + Baseline + ")",585,504,17,Mint);
            sheet.Save(output,ImageFormat.Png);
        }
    }
}
