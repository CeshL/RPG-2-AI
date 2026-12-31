using System;
using System.IO;
using System.Drawing;
using System.Drawing.Imaging;
using System.Collections.Generic;
using System.Linq;

public sealed class IconTool {
    const int N=32;
    static readonly int Ink=Color.FromArgb(35,28,36).ToArgb();
    static readonly int[] Cross={-1,1,-N,N};
    public string Name, Size, Box, Margin, Format;
    public int Semi, Dirty, Isolated, Components, InkErrors, Holes, LargestHole;
    public double PitchX,PitchY,PhaseX,PhaseY;
    public bool Pass;
    int[] source, pixels;
    int w,h,cell;

    // Traverse the whole sheet before assigning components to grid cells.
    static IEnumerable<List<int>> Regions(int[] a,int width,bool foreground,bool diagonal) {
        var seen=new bool[a.Length];
        for(int i=0;i<a.Length;i++) {
            if(seen[i] || (a[i]!=0)!=foreground) continue;
            var part=new List<int>{i};
            seen[i]=true;
            for(int j=0;j<part.Count;j++) {
                int p=part[j], x=p%width;
                for(int dy=-1;dy<=1;dy++) for(int dx=-1;dx<=1;dx++) {
                    if(!diagonal && dx*dy!=0) continue;
                    int q=p+dy*width+dx;
                    if(x+dx<0 || x+dx>=width || q<0 || q>=a.Length || seen[q] || (a[q]!=0)!=foreground) continue;
                    part.Add(q); seen[q]=true;
                }
            }
            yield return part;
        }
    }
    static Rectangle Bounds(IEnumerable<int> part,int width) {
        int l=width,r=-1,t=int.MaxValue,b=-1;
        foreach(int i in part) {
            l=Math.Min(l,i%width); r=Math.Max(r,i%width);
            t=Math.Min(t,i/width); b=Math.Max(b,i/width);
        }
        if(r<0) return Rectangle.Empty;
        return Rectangle.FromLTRB(l,t,r+1,b+1);
    }
    public static IconTool[] Split(string path) {
        var jobs=new IconTool[9];
        using(var sheet=new Bitmap(path)) {
            int W=sheet.Width,H=sheet.Height;
            var a=new int[W*H];
            for(int i=0;i<a.Length;i++) {
                Color c=sheet.GetPixel(i%W,i/W);
                if(c.A>=128) a[i]=c.ToArgb();
            }
            foreach(var part in Regions(a,W,true,true)) {
                if(part.Count<W*H/1000) continue;
                var b=Bounds(part,W);
                int k=(b.X+b.Width/2)*3/W+3*((b.Y+b.Height/2)*3/H);
                if(jobs[k]!=null) throw new InvalidDataException("Ambiguous sheet cell "+k);
                var job=jobs[k]=new IconTool();
                job.cell=k; job.w=b.Width; job.h=b.Height;
                job.source=new int[job.w*job.h];
                foreach(int p in part) job.source[(p/W-b.Y)*job.w+p%W-b.X]=a[p];
                Console.WriteLine("Cell {0}  {1}  area {2}",k+1,b,part.Count);
            }
        }
        if(jobs.Contains(null)) throw new InvalidDataException("Missing sheet component.");
        return jobs;
    }

    static int Luma(int p) { return (3*((p>>16)&255)+6*((p>>8)&255)+(p&255))/10; }
    static int Distance(int a,int b) {
        int r=((a>>16)&255)-((b>>16)&255), g=((a>>8)&255)-((b>>8)&255), v=(a&255)-(b&255);
        return r*r+g*g+v*v;
    }

    // Vote for coverage, then select a real source sample near the cell centre.
    // Avoid sampling the old antialiased ink twice when rebuilding the contour.
    int Sample(double cx,double cy,ref double loss) {
        int count=0, best=0, weight=0, peak=0,gold=0,goldSample=0;
        int[] samples=new int[49];
        for(int j=-3;j<=3;j++) for(int i=-3;i<=3;i++) {
            int x=(int)Math.Floor(cx+i*PitchX/7), y=(int)Math.Floor(cy+j*PitchY/7);
            if(x<0 || y<0 || x>=w || y>=h) continue;
            int c=source[x+y*w];
            if(c==0) continue;
            int l=Luma(c);
            int v=24-i*i-j*j;
            if(l<43) v-=2;
            int cool=(c&255)-((c>>16)&255);
            // Reward chromatic, high-contrast strokes only within this source cell.
            if(Name=="tide_triple_bow") {
                int r=(c>>16)&255, g=(c>>8)&255, b=c&255;
                if(cool>60) v+=8+g/16+(cool>120 && b>175 ? 9 : 0);
                else if(r>216 && g>147 && g-b>38) { gold++; if(g-b>((goldSample>>8)&255)-(goldSample&255)) goldSample=c; v+=4+(g-148)/16; }
                else if(r>220 && b>176) v+=4;
                else if(r-b>32) v+=l/26;
                if(l<70) v-=6;
            }
            if(Name=="gale_cleaver_blade" && cool>85) v+=6;
            if(Name=="ancient_tree_charm") {
                if(((c>>8)&255)-((c>>16)&255)>24) v+=4;
                if(l<60) v-=1;
                if(l>230) v+=4;
            }
            if(v>weight) { weight=v; best=c; }
            if(l>Luma(peak)) peak=c;
            samples[count++]=c;
        }
        // A partially covered cell on a gold bezel must not inherit a fleck of
        // cyan from the inset. Only use gold supported by the source footprint.
        if(gold>=2 && count<48 && (best&255)-((best>>16)&255)>60) best=goldSample;
        bool thread=Name=="tide_triple_bow" && (best&255)-((best>>16)&255)>60;
        if(count<(gold>=2 ? 9 : thread ? 16 : 23) || (count<44 && Luma(best)<42) || (Name=="tide_triple_bow" && Luma(best)<48)) { loss+=count*2000; return 0; }
        if(Name=="healing_potion" && Luma(peak)>244 && Luma(best)>180 && Luma(peak)-Luma(best)>45) best=peak;
        loss+=(49-count)*2000;
        for(int i=0;i<count;i++) loss+=Math.Min(18000,Distance(best,samples[i]));
        return best | unchecked((int)0xff000000);
    }
    static Rectangle BoxOf(int[] a) {
        return Bounds(Enumerable.Range(0,a.Length).Where(i=>a[i]!=0),N);
    }
    bool Uniform { get { return Name=="ancient_tree_charm" || Name=="tide_triple_bow"; } }
    bool Sized(Rectangle b) {
        if(Uniform) {
            // Allow one pixel of rounding at the extremities of the sampled silhouette.
            return b.Height==28 && b.Width>=20 && b.Width<=22;
        }
        return b.Width>=26 && b.Width<=28 && b.Height>=26 && b.Height<=28;
    }
    // Detect a fan of narrow wood-coloured strokes in one sampling column.
    // A band split across cells votes for one row only. Preserve a shared
    // one-pixel divider between neighbouring shafts, without moving their tips.
    void SampleShafts(int[] core,int col,double cx,double py) {
        var rows=new List<int>();
        var colors=new List<int>();
        int radius=(int)(PitchX*.45), mid=(int)cx;
        if(mid<radius || mid+radius>=w) return;
        int start=-1,peak=0;
        for(int y=0;y<h;y++) {
            int votes=0,bright=0;
            for(int x=mid-radius;x<=mid+radius;x++) {
                int p=source[y*w+x],r=(p>>16)&255,g=(p>>8)&255,b=p&255;
                if(r<104 || r>225 || g>154 || r-g<25 || r-b<39) continue;
                votes++;
                if(Luma(p)>Luma(bright)) bright=p;
            }
            if(votes>=radius) {
                if(start<0) start=y;
                if(Luma(bright)>Luma(peak)) peak=bright;
            } else if(start>=0) {
                int length=y-start;
                if(length>=3 && length<=PitchY*1.15) {
                    rows.Add(start+y); colors.Add(peak);
                }
                start=-1; peak=0;
            }
        }
        for(int k=1;k+1<rows.Count;k++) {
            double above=(rows[k]-rows[k-1])/(2*PitchY), below=(rows[k+1]-rows[k])/(2*PitchY);
            if(above<1.05 || below<1.05 || above>3.3 || below>3.3 || Math.Abs(above-below)>.65) continue;
            double centerY=15.5+(rows[k]-h)/(2*PitchY)-py;
            int center=(int)Math.Round(centerY);
            int top=Math.Min(center-2,(int)Math.Round(centerY-above));
            int bottom=Math.Max(center+2,(int)Math.Round(centerY+below));
            if(top<1 || bottom>=N-1) continue;
            for(int yy=top;yy<=bottom;yy++) {
                int index=yy*N+col, p=core[index];
                if(yy==top || yy==center || yy==bottom) {
                    core[index]=colors[k+Math.Sign(yy-center)] | unchecked((int)0xff000000);
                } else if((p&255)-((p>>16)&255)<60) core[index]=0;
            }
            break;
        }
    }
    int[] Render(double px,double py,out double loss) {
        loss=0;
        int[] core=new int[N*N];
        for(int y=1;y<N-1;y++) {
            double cy=h*.5+(y-15.5+py)*PitchY;
            for(int x=1;x<N-1;x++) core[x+y*N]=Sample(w*.5+(x-15.5+px)*PitchX,cy,ref loss);
        }
        if(Name=="tide_triple_bow") for(int x=1;x<N-1;x++)
            SampleShafts(core,x,w*.5+(x-15.5+px)*PitchX,py);
        var parts=Regions(core,N,true,true).OrderByDescending(p=>p.Count).ToList();
        foreach(var part in parts.Skip(1)) {
            loss+=part.Count*500000;
            if(part.Count<=2) foreach(int p in part) core[p]=0;
        }
        int[] a=(int[])core.Clone();
        for(int i=N;i<a.Length-N;i++) if(core[i]!=0)
            foreach(int d in Cross) if(core[i+d]==0) a[i+d]=Ink;
        var b=BoxOf(a);
        if(!Sized(b)) loss+=1e10;
        int shift=(N-b.Width)/2-b.X+N*((N-b.Height)/2-b.Y);
        var output=new int[N*N];
        for(int i=0;i<a.Length;i++) if(a[i]!=0) output[i+shift]=a[i];
        return output;
    }
    // Merge close colours into actual representatives, starting with frequent tones.
    static void Palette(int[] a) {
        var palette=new List<int>{Ink};
        foreach(var group in a.Where(p=>p!=0).GroupBy(p=>p>>19&31 | (p>>11&31)<<5 | (p>>3&31)<<10).OrderByDescending(g=>g.Count())) {
            int p=group.First();
            if(palette.All(c=>Distance(c,p)>760)) palette.Add(p);
        }
        for(int i=0;i<a.Length;i++) if(a[i]!=0) {
            int best=int.MaxValue;
            int p=a[i];
            foreach(int c in palette) {
                int d=Distance(c,p);
                if(d<best) { a[i]=c; best=d; }
            }
        }
    }
    public void Generate(string name,int width,int height,double px,double py,bool search,string sweep) {
        Name=name;
        // A fractional pitch adjustment accounts for thin, rounded bow tips.
        // Apply it on both axes; only the final contour is rounded to pixels.
        if(Uniform!=(width==0)) throw new ArgumentException("Unexpected icon aspect mode.");
        double span=height-2+(Name=="tide_triple_bow" ? .15 : 0);
        PitchY=h/span;
        PitchX=Uniform ? PitchY : (double)w/(width-2);
        double min=double.MaxValue;
        int radius=search ? 2 : 0;
        bool show=!String.IsNullOrEmpty(sweep);
        using(var grid=new Bitmap(show?5*176:1,show?5*192:1))
        using(var g=Graphics.FromImage(grid)) {
            g.Clear(Hex(0x405165));
            for(int j=-radius;j<=radius;j++) for(int i=-radius;i<=radius;i++) {
                double x=Math.Round(px+i*.2,8),y=Math.Round(py+j*.2,8),loss;
                int[] result=Render(x,y,out loss);
                if(loss<min) { min=loss; pixels=result; PhaseX=x; PhaseY=y; }
                if(show) {
                    int u=(i+2)*176,v=(j+2)*192;
                    result=(int[])result.Clone();
                    Palette(result);
                    using(var icon=BitmapOf(result,N)) Draw(g,icon,u+8,v+2,160);
                    Label(g,String.Format("{0:0.00}   {1:0.00}   {2}",x,y,Sized(BoxOf(result))?"OK":"--"),u+18,v+164,13,0xffdc90);
                }
            }
            if(show) grid.Save(sweep,ImageFormat.Png);
        }
        Palette(pixels);
    }
    static Bitmap BitmapOf(int[] data,int width) {
        var b=new Bitmap(width,data.Length/width,PixelFormat.Format32bppArgb);
        for(int i=0;i<data.Length;i++) if(data[i]!=0) b.SetPixel(i%width,i/width,Color.FromArgb(data[i]));
        return b;
    }
    public bool Ready() {
        if(!Sized(BoxOf(pixels)) || Regions(pixels,N,true,true).Count()!=1) return false;
        var holes=Regions(pixels,N,false,false).Where(p=>p[0]!=0);
        if(Name=="healing_potion") return !holes.Any();
        if(Name=="treant_heart_ring") return holes.Any(p=>p.Count>=20);
        return true;
    }
    public void Save(string path) {
        using(var b=BitmapOf(pixels,N)) b.Save(path,ImageFormat.Png);
    }
    public void Audit(string name,string path) {
        Name=name;
        byte[] header=File.ReadAllBytes(path);
        using(var b=new Bitmap(path)) {
            Size=b.Width+"x"+b.Height;
            Format=b.RawFormat.Guid==ImageFormat.Png.Guid && header[24]==8 && header[25]==6 ? "RGBA8":"INVALID";
            if(b.Width!=N || b.Height!=N) return;
            pixels=new int[N*N];
            for(int i=0;i<pixels.Length;i++) {
                Color c=b.GetPixel(i%N,i/N);
                if(c.A==0) { if(c.ToArgb()!=0) Dirty++; continue; }
                if(c.A!=255) Semi++;
                pixels[i]=c.ToArgb();
            }
        }
        var box=BoxOf(pixels);
        Box=String.Format("{0},{1}..{2},{3}",box.X,box.Y,box.Right-1,box.Bottom-1);
        Margin=String.Format("{0}/{1}/{2}/{3}",box.X,box.Y,N-box.Right,N-box.Bottom);
        foreach(var region in Regions(pixels,N,true,true)) {
            Components++;
            if(region.Count==1) Isolated++;
            foreach(int p in region)
                if(pixels[p]!=Ink && (p%N==0 || p%N==N-1 || p<N || p>=N*(N-1) || Cross.Any(d=>pixels[p+d]==0))) InkErrors++;
        }
        foreach(var part in Regions(pixels,N,false,false)) {
            if(part.Any(p=>p%N==0 || p%N==N-1 || p<N || p>=N*(N-1))) continue;
            Holes++; LargestHole=Math.Max(part.Count,LargestHole);
        }
        Pass=Format=="RGBA8" && Semi+Dirty+Isolated+InkErrors==0 && Components==1 && Sized(box)
            && box.X==(N-box.Width)/2 && box.Y==(N-box.Height)/2
            && (Name!="healing_potion" || Holes==0) && (Name!="treant_heart_ring" || LargestHole>=20);
    }
    static Color Hex(int c) { return Color.FromArgb(255,Color.FromArgb(c)); }
    static void Fill(Graphics g,int x,int y,int w,int h,int color) {
        using(var b=new SolidBrush(Hex(color))) g.FillRectangle(b,x,y,w,h);
    }
    static void Label(Graphics g,string text,int x,int y,int size,int color) {
        using(var font=new Font("Microsoft YaHei UI",size,FontStyle.Regular,GraphicsUnit.Pixel))
        using(var brush=new SolidBrush(Hex(color))) g.DrawString(text,font,brush,x,y);
    }
    static void Draw(Graphics g,Bitmap b,int x,int y,int width) {
        g.InterpolationMode=System.Drawing.Drawing2D.InterpolationMode.NearestNeighbor;
        g.PixelOffsetMode=System.Drawing.Drawing2D.PixelOffsetMode.Half;
        g.DrawImage(b,new Rectangle(x,y,width,(int)Math.Round((double)width*b.Height/b.Width)),0,0,b.Width,b.Height,GraphicsUnit.Pixel);
    }
    static void Compare(Graphics g,IconTool a,int x,int y) {
        Fill(g,x,y,480,258,0x263444);
        Label(g,String.Format("{0:00}   {1}",a.cell+1,a.Name),x+12,y+7,16,0xffd478);
        Fill(g,x+8,y+38,464,194,0x617082);
        using(var src=BitmapOf(a.source,a.w)) {
            int width=(int)Math.Round(150.0*a.w/Math.Max(a.w,a.h));
            Draw(g,src,x+87-width/2,y+135-width*a.h/a.w/2,width);
        }
        using(var b=BitmapOf(a.pixels,N)) {
            Draw(g,b,x+201,y+52,32);
            Draw(g,b,x+169,y+125,96);
            Draw(g,b,x+276,y+39,192);
        }
        Label(g,"原图裁切",x+57,y+234,13,0xc4d8e7);
        Label(g,"1×",x+207,y+87,13,0xffffff);
        Label(g,"3×",x+207,y+234,13,0xc4d8e7);
        Label(g,"6×",x+363,y+234,13,0xc4d8e7);
    }
    static Bitmap Slots(IconTool[] jobs,bool forge) {
        var canvas=new Bitmap(156,156);
        using(var g=Graphics.FromImage(canvas)) {
            g.Clear(Hex(forge?0x1a1c26:0x171c29));
            for(int k=0;k<jobs.Length;k++) {
                int x=2+k%3*52,y=2+k/3*52;
                Fill(g,x,y,48,48,forge?0xd59d53:0xffd478);
                Fill(g,x+1,y+1,46,46,forge?0x0f141f:0x263847);
                using(var b=BitmapOf(jobs[k].pixels,N)) Draw(g,b,x+8,y+8,N);
            }
        }
        return canvas;
    }
    public static void Preview(IconTool[] jobs,string folder) {
        bool single=jobs.Length==1;
        using(var canvas=new Bitmap(single?496:1472,single?274:806))
        using(var g=Graphics.FromImage(canvas)) {
            g.Clear(Hex(0x101722));
            for(int i=0;i<jobs.Length;i++) Compare(g,jobs[i],8+488*(i%3),8+266*(i/3));
            canvas.Save(Path.Combine(folder,single?jobs[0].Name+"_compare.png":"t1_4_icons_compare.png"),ImageFormat.Png);
        }
        if(single) return;
        using(var canvas=new Bitmap(1220,696))
        using(var g=Graphics.FromImage(canvas))
        using(var bag=Slots(jobs,false))
        using(var forge=Slots(jobs,true))
        using(var badge=new Bitmap(118,26)) {
            g.Clear(Hex(0x101620));
            const int gold=0xffd478, blue=0x99d8e9;
            Label(g,"风鸣海屿    /    装备与素材",25,17,21,gold);
            Label(g,"T1–4     ·     32 × 32",1012,19,18,gold);
            Fill(g,28,62,1164,1,0x5f5340);
            Label(g,"背包    1×",35,91,16,blue);
            Draw(g,bag,32,124,156);
            Label(g,"打造台    1×",35,303,16,gold);
            Draw(g,forge,32,336,156);
            Label(g,"背包    3×",233,91,16,blue);
            Draw(g,bag,231,124,468);
            Label(g,"打造台    3×",730,91,16,gold);
            Draw(g,forge,728,124,468);
            using(var bg=Graphics.FromImage(badge))
            using(var icon=BitmapOf(jobs[2].pixels,N)) {
                bg.TextRenderingHint=System.Drawing.Text.TextRenderingHint.AntiAliasGridFit; bg.Clear(Hex(0xa95856)); Fill(bg,1,1,116,24,0x171f29);
                Draw(bg,icon,6,4,18);
                Label(bg,"[F] 回春药 ×3",29,5,11,0xffece6);
            }
            Label(g,"HUD    18 px",35,530,15,0xffc6ae);
            Draw(g,badge,35,564,118);
            Draw(g,badge,35,598,354);
            Label(g,"药瓶角标   3×",402,621,14,0xffc6ae);
            Label(g,"打造详情    40 px",612,621,15,blue);
            for(int i=6;i<9;i++) {
                int x=750+54*(i-6);
                Fill(g,x,611,48,48,0x6be0f5);
                Fill(g,x+1,612,46,46,0x0f141f);
                using(var icon=BitmapOf(jobs[i].pixels,N)) Draw(g,icon,x+4,615,40);
            }
            Label(g,"48 px 槽位模拟    ·    最近邻显示",958,621,15,0xb3c8dc);
            canvas.Save(Path.Combine(folder,"t1_4_icons_ui_mock.png"),ImageFormat.Png);
        }
    }
}
