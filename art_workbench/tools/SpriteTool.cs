using System;
using System.IO;
using System.Linq;
using System.Drawing;
using System.Drawing.Imaging;
using System.Runtime.InteropServices;
using System.Collections.Generic;

// One job per sprite. All coordinates refer to zero-based pixel indices.
public sealed class SpriteTool {
    sealed class Pixels {
        public int W,H;
        public PixelFormat Format;
        public int[] Data;
        public int this[int x,int y] {
            get { return x<0 || y<0 || x>=W || y>=H ? 0 : Data[y*W+x]; }
            set { Data[y*W+x]=value; }
        }
        public Pixels(int w,int h) { W=w; H=h; Data=new int[w*h]; }
        public Pixels(string file) {
            using(var b=new Bitmap(file)) {
                W=b.Width; H=b.Height; Format=b.PixelFormat;
                Data=new int[W*H]; Copy(b,false);
            }
        }
        void Copy(Bitmap b,bool write) {
            var bits=b.LockBits(new Rectangle(0,0,W,H),write ? ImageLockMode.WriteOnly : ImageLockMode.ReadOnly,PixelFormat.Format32bppArgb);
            try {
                for(int y=0;y<H;y++) {
                    var ptr=IntPtr.Add(bits.Scan0,y*bits.Stride);
                    if(write) Marshal.Copy(Data,y*W,ptr,W);
                    else Marshal.Copy(ptr,Data,y*W,W);
                }
            } finally { b.UnlockBits(bits); }
        }
        public Bitmap Image() {
            var b=new Bitmap(W,H,PixelFormat.Format32bppArgb);
            Copy(b,true); return b;
        }
        public bool Edge(int x,int y) {
            return !Solid(this[x-1,y]) || !Solid(this[x+1,y]) || !Solid(this[x,y-1]) || !Solid(this[x,y+1]);
        }
        public bool Alone(int x,int y) {
            for(int i=-1;i<=1;i++) for(int j=-1;j<=1;j++)
                if((i!=0 || j!=0) && Solid(this[x+i,y+j])) return false;
            return true;
        }
        public Rectangle Bounds() {
            int l=W,t=H,r=-1,b=-1;
            for(int y=0;y<H;y++) for(int x=0;x<W;x++) if(Solid(this[x,y])) {
                l=Math.Min(x,l); t=Math.Min(y,t); r=Math.Max(x,r); b=y;
            }
            if(r<0) throw new InvalidDataException("No opaque foreground.");
            return Rectangle.FromLTRB(l,t,r+1,b+1);
        }
        public int Gaps(int y) {
            int left=W,right=-1,count=0;
            for(int x=0;x<W;x++) if(Solid(this[x,y])) {
                left=Math.Min(left,x); right=x; count++;
            }
            return count==0 ? W : right-left+1-count;
        }
        // The longest shared foundation level is the mode of column ends.
        public int Wall(Rectangle box) {
            int[] bins=new int[H];
            for(int x=box.Left;x<box.Right;x++)
                for(int y=box.Bottom-1;y>=box.Top+box.Height*3/4;y--)
                    if(Solid(this[x,y])) { bins[y]++; break; }
            return Array.IndexOf(bins,bins.Max());
        }
        public double Mid(int y) {
            int left=0,right=W-1;
            while(left<W && !Solid(this[left,y])) left++;
            while(right>=0 && !Solid(this[right,y])) right--;
            if(left>right) throw new InvalidDataException("Missing foot.");
            return (left+right)*.5;
        }
    }

    static int Round(double v) { return (int)Math.Floor(v+.5); }
    static int A(int c) { return (int)((uint)c>>24); }
    static int R(int c) { return c>>16&255; }
    static int G(int c) { return c>>8&255; }
    static int B(int c) { return c&255; }
    static bool Solid(int c) { return c<0; } // signed ARGB, alpha >= 128
    static int L(int c) { return (3*R(c)+6*G(c)+B(c))/10; }
    static double Sq(double v) { return v*v; }
    Pixels src,staged;
    int w,h,baseline,end,ink,srcBase;
    bool tree;
    double sx,sy,cx,cy;
    Rectangle bounds;
    public string Name,Size,Format,Box;
    public int Gaps,Semi,Dirty,Isolated,InkErrors,Y,Delta,Bottom,Components;
    public double FootX;
    public bool MirrorHandles;
    public int HandleErrors;
    Rectangle leftGrip;
    int twiceAxis;
    Pixels rawDoor;

    // Producer-approved v01 only. Include the two end caps, never the door seam.
    void PrepareHandles() {
        if(Name=="blacksmith_shop" && w==168 && h==148 && sx==7.54 && sy==7.41 && PhaseX==0 && PhaseY==-.27 && baseline==140 && end==144) {
            leftGrip=new Rectangle(109,117,2,7);
            twiceAxis=225; // seam between 112 and 113
        } else if(Name=="sea_breeze_tavern" && w==156 && h==140 && sx==8.18 && sy==7.91 && PhaseX==-.11 && PhaseY==-.16 && baseline==134 && end==137) {
            leftGrip=new Rectangle(75,112,2,6);
            twiceAxis=156; // seam at 78
        } else throw new InvalidDataException("Unreviewed handle grid: "+Name);
        rawDoor=Render();
    }
    void Handles(Pixels p,bool write) {
        for(int y=leftGrip.Top;y<leftGrip.Bottom;y++) for(int x=leftGrip.Left;x<leftGrip.Right;x++) {
            int right=twiceAxis-x;
            if(A(p[x,y])!=255 || A(p[right,y])!=255 || p.Edge(x,y) || p.Edge(right,y))
                throw new InvalidDataException("Handle outside the solid door.");
            if(write) p[right,y]=p[x,y];
            else if(p[right,y]!=p[x,y] || p[x,y]!=rawDoor[x,y]) HandleErrors++;
        }
    }
    public bool Pass;
    public double PhaseX,PhaseY;

    static double Boost(double delta,double luma) {
        return Math.Max(-37,Math.Min(37,.6*delta+.14*luma));
    }
    // Area statistics select a real source colour, never a bilinear mixture.
    // A small local contrast boost compensates for fine seams sharing a cell.
    int Sample(double u,double v,double pitchY) {
        if(!Solid(src[Round(u),Round(v)])) return 0;
        int x0=Round(u-sx*.5),x1=Round(u+sx*.5);
        int y0=Round(v-pitchY*.5),y1=Round(v+pitchY*.5);
        double sum=0,r=0,g=0,b=0;
        int maxA=0;
        for(int j=y0;j<y1;j++) for(int i=x0;i<x1;i++) {
            int c=src[i,j]; if(!Solid(c)) continue;
            double weight=1/(1+5*(Sq((i-u)/sx)+Sq((j-v)/pitchY)));
            maxA=Math.Max(maxA,A(c));
            sum+=weight; r+=weight*R(c); g+=weight*G(c); b+=weight*B(c);
        }
        if(sum==0) return 0;
        r/=sum; g/=sum; b/=sum;
        double surround=0,n=0,sr=0,sg=0,sb=0;
        for(int j=-1;j<=1;j++) for(int i=-1;i<=1;i++) {
            int c=src[Round(u+i*sx),Round(v+j*pitchY)];
            if(Solid(c)) { surround+=L(c); sr+=R(c); sg+=G(c); sb+=B(c); n++; }
        }
        int center=src[Round(u),Round(v)];
        double mix=tree ? .18 : .36;
        r+=(R(center)-r)*mix; g+=(G(center)-g)*mix; b+=(B(center)-b)*mix;
        double detail=(3*r+6*g+b)/10-surround/n;
        r+=Boost(r-sr/n,detail);
        g+=Boost(g-sg/n,detail);
        b+=Boost(b-sb/n,detail);
        double best=double.MaxValue;
        int pick=0;
        for(int j=y0;j<y1;j++) for(int i=x0;i<x1;i++) {
            int c=src[i,j];
            if(A(c)<maxA) continue; // despill: prefer uncontaminated interior
            // Prefer distinct colours over neutral mixtures when equally close.
            double chroma=Math.Max(R(c),Math.Max(G(c),B(c)))-Math.Min(R(c),Math.Min(G(c),B(c)));
            double score=-6*chroma+Sq(R(c)-r)+2*Sq(G(c)-g)+Sq(B(c)-b)
                +360*(Sq((i-u)/sx)+Sq((j-v)/pitchY));
            if(score<best) { best=score; pick=c; }
        }
        return pick | unchecked((int)0xff000000);
    }

    // The narrow projection below the wall has its own uniform grid. No
    // horizontal feature masks: the source alpha alone defines its shape.
    double StepPitch { get { return (bounds.Bottom-1-srcBase)/(double)Math.Max(1,end-baseline); } }
    double SourceY(double y) {
        if(y>baseline && end>baseline) return srcBase+(y-baseline-.5)*StepPitch;
        return cy+y*sy;
    }
    Pixels Render() {
        var p=new Pixels(w,h);
        for(int y=0;y<=end;y++) for(int x=0;x<w;x++)
            p[x,y]=Sample(cx+x*sx,SourceY(y),y>baseline ? StepPitch : sy);
        for(int y=0;y<h;y++) for(int x=0;x<w;x++) if(Solid(p[x,y])) {
            if(p.Alone(x,y)) p[x,y]=0;
            else if(p.Edge(x,y)) p[x,y]=ink;
        }
        return p;
    }

    // Evaluate independent grid phases using internal horizontal and vertical
    // gradients. Exclude alpha transitions so fringe noise cannot win.
    double Sharpness() {
        double energy=0,count=0;
        for(int y=1;y<baseline;y++) for(int x=1;x<w;x++) {
            int i=Round(cx+x*sx),j=Round(cy+y*sy);
            int c=src[i,j],a=src[Round(i-sx),j],b=src[i,Round(j-sy)];
            if(!Solid(c)||!Solid(a)||!Solid(b)) continue;
            energy+=Math.Abs(L(c)-L(a))+Math.Abs(L(c)-L(b)); count++;
        }
        return energy/Math.Max(1,count);
    }
    void Grid(double px,double py) {
        PhaseX=px; PhaseY=py;
        cx=(tree ? src.Mid(srcBase) : (bounds.Left+bounds.Right-1)*.5) - (w/2-px)*sx;
        cy=srcBase-(baseline+.36-py)*sy;
    }
    public void Process(string id,string input,string output,bool audit,bool pine,int width,int height,
                        int line,int last,double dx,double dy,double px,double py,bool search) {
        Name=id; w=width; h=height; tree=pine; baseline=line; end=last;
        ink=tree ? unchecked((int)0xff1e2b2b) : unchecked((int)0xff231c24);
        src=new Pixels(input); bounds=src.Bounds();
        srcBase=tree ? bounds.Bottom-1 : src.Wall(bounds);
        sx=dx>0 ? dx : bounds.Width/(double)(w-6);
        sy=dy>0 ? dy : (srcBase-bounds.Top+1)/(double)(baseline-3);
        if(!tree && end==baseline && bounds.Bottom-1-srcBase>=sy)
            throw new ArgumentException("Specify Bottom to preserve the step.");
        if(w<10||h<10||baseline<5||end>=h||end<baseline||sx<1||sy<1||
           (tree && end!=baseline)||(end>baseline && StepPitch<1))
            throw new ArgumentException("Invalid canvas, baseline, end or grid.");
        if(search) {
            double best=-1,bx=px,by=py;
            for(int i=-2;i<=2;i++) for(int j=-2;j<=2;j++) {
                Grid(px+i*.16,py+j*.14);
                double score=Sharpness();
                if(score<=best) continue;
                var test=Render();
                if(test.Gaps(baseline)!=0 || (tree && test.Mid(baseline)!=w/2)) continue;
                best=score; bx=PhaseX; by=PhaseY;
            }
            Grid(bx,by);
        } else Grid(px,py);
        if(cx-sx*.5>bounds.Left || cx+(w-.5)*sx<bounds.Right-1 || cy-sy*.5>bounds.Top)
            throw new ArgumentException("Grid would crop "+id);
        if(MirrorHandles) PrepareHandles();
        if(!audit) {
            var p=MirrorHandles ? new Pixels(w,h) : Render();
            if(MirrorHandles) {
                rawDoor.Data.CopyTo(p.Data,0);
                Handles(p,true);
            }
            using(var im=p.Image()) im.Save(output,ImageFormat.Png);
        }
        staged=new Pixels(output);
        Validate(output);
    }
    void Validate(string file) {
        var p=staged;
        if(MirrorHandles) Handles(p,false);
        var box=p.Bounds();
        Size=p.W+"x"+p.H; Format=p.Format.ToString();
        Box=String.Format("{0},{1}..{2},{3}",box.Left,box.Top,box.Right-1,box.Bottom-1);
        Bottom=box.Bottom-1;
        Y=tree ? Bottom : p.Wall(box);
        Delta=Y-baseline;
        FootX=p.Mid(Bottom);
        Gaps=p.Gaps(Y);
        for(int j=Y+1;j<=Bottom;j++) Gaps+=p.Gaps(j);
        var seen=new bool[p.Data.Length];
        var pending=new Stack<int>();
        for(int y=0;y<p.H;y++) for(int x=0;x<p.W;x++) {
            int c=p[x,y];
            if(A(c)>0 && A(c)<255) Semi++;
            if(A(c)==0 && c!=0) Dirty++;
            if(!Solid(c)) continue;
            if(p.Alone(x,y)) Isolated++;
            if(p.Edge(x,y) && c!=ink) InkErrors++;
            if(seen[y*p.W+x]) continue;
            Components++;
            pending.Push(y*p.W+x);
            while(pending.Count>0) {
                int pos=pending.Pop();
                if(seen[pos]) continue;
                seen[pos]=true;
                for(int j=-1;j<=1;j++) for(int i=-1;i<=1;i++) {
                    int u=pos%p.W+i,v=pos/p.W+j;
                    if(Solid(p[u,v]) && !seen[v*p.W+u]) pending.Push(v*p.W+u);
                }
            }
        }
        byte[] header=new byte[26];
        using(var f=File.OpenRead(file)) f.Read(header,0,26);
        Pass=p.W==w && p.H==h && p.Format==PixelFormat.Format32bppArgb &&
            header[24]==8 && header[25]==6 && Semi+Dirty+Isolated+InkErrors+Gaps==0 &&
            HandleErrors==0 && Components==1 && Delta==0 && Bottom==end && (!tree || FootX==w/2) &&
            box.Left>0 && box.Right<w && box.Top>0;
    }

    static Color ColorOf(int rgb) { return Color.FromArgb(rgb | unchecked((int)0xff000000)); }
    static readonly Color Paper=ColorOf(0x182332), White=ColorOf(0xf4efe3), Mint=ColorOf(0x72ead1);
    static void Text(Graphics g,string s,int x,int y,int size,Color color) {
        using(var font=new Font("Microsoft YaHei UI",size,FontStyle.Regular,GraphicsUnit.Pixel))
        using(var brush=new SolidBrush(color)) g.DrawString(s,font,brush,x,y);
    }
    static void Board(Graphics g,Rectangle area,int unit) {
        using(var light=new SolidBrush(ColorOf(0xc2c8c8)))
        using(var dark=new SolidBrush(ColorOf(0xadb7ba))) {
            g.FillRectangle(light,area);
            for(int y=0;y<area.Height;y+=unit)
                for(int x=(y/unit%2)*unit;x<area.Width;x+=unit*2)
                    g.FillRectangle(dark,area.X+x,area.Y+y,Math.Min(unit,area.Width-x),Math.Min(unit,area.Height-y));
        }
    }
    // Replicate integer pixels explicitly, including the outermost row/column.
    static void Blit(Graphics g,Pixels p,int x,int y,int k,Rectangle crop) {
        var q=new Pixels(k*crop.Width,k*crop.Height);
        for(int j=0;j<q.H;j++) for(int i=0;i<q.W;i++) q[i,j]=p[crop.X+i/k,crop.Y+j/k];
        using(var b=q.Image()) g.DrawImageUnscaled(b,x,y);
    }
    public void Compare(string folder,int[] detail) {
        var full=new Rectangle(0,0,w,h);
        var crop=detail.Length==4 ? new Rectangle(detail[0],detail[1],detail[2],detail[3]) : full;
        int col=Math.Max(264,Math.Max(3*w,crop.Width*6))+24;
        int height=60+h*4+6*crop.Height+112;
        using(var sheet=new Bitmap(2*col+24,height))
        using(var g=Graphics.FromImage(sheet))
        using(var original=src.Image()) {
            g.Clear(Paper);
            Text(g,Name+"   /   "+Size,18,10,18,White);
            Text(g,"原图裁切",18,41,14,White);
            Text(g,"磁盘成品",col+18,41,14,Mint);
            int top=68;
            foreach(int k in new[]{1,3,6}) {
                var part=k==6 ? crop : full;
                int width=part.Width*k,hh=part.Height*k,left=12+(col-width)/2;
                Text(g,k+"×",14,top-1,16,Mint);
                top+=22;
                Board(g,new Rectangle(left,top,width,hh),k*6);
                Board(g,new Rectangle(left+col,top,width,hh),k*6);
                // Reference only: continuous source crop, bottom aligned to the original step.
                float tx=(float)(cx+(part.X-.5)*sx), ty=(float)SourceY(part.Y-.5);
                float bottom=part.Bottom>end ? (float)(bounds.Bottom+(part.Bottom-end-1)*sy) : (float)SourceY(part.Bottom-.5);
                g.InterpolationMode=System.Drawing.Drawing2D.InterpolationMode.HighQualityBicubic;
                g.DrawImage(original,new Rectangle(left,top,width,hh),tx,ty,(float)(part.Width*sx),bottom-ty,GraphicsUnit.Pixel);
                Blit(g,staged,left+col,top,k,part);
                top+=hh+9;
            }
            sheet.Save(Path.Combine(folder,Name+"_compare.png"),ImageFormat.Png);
        }
    }
    // T1-3 review annotations only. Project landmarks measured on the v01
    // sources into the same grid. Nothing here touches the staged pixels.
    Point Project(int u,int v) { return new Point(Round((u-cx)/sx),Round((v-cy)/sy)); }
    Point Bright(Rectangle region) {
        int n=0,ax=0,ay=0;
        for(int y=region.Top;y<region.Bottom;y++) for(int x=region.Left;x<region.Right;x++) {
            int c=staged[x,y];
            if(R(c)>=248 && G(c)>=203 && B(c)<196) { n++; ax+=x; ay+=y; }
        }
        if(n==0) throw new InvalidDataException("Check lamp/fire in "+Name);
        return new Point(Round((double)ax/n),Round((double)ay/n));
    }
    static string XY(Point p) { return "("+p.X+", "+p.Y+")"; }
    static string Offset(Point p,int x,int y) {
        return String.Format("Δ ({0:+0;-0;0}, {1:+0;-0;0})",p.X-x,p.Y-y);
    }
    const int K=3;
    static readonly Color Coral=ColorOf(0xff5086), Aqua=ColorOf(0x42fcff), Gold=ColorOf(0xffde59);
    static void Mark(Graphics g,int x,int y,Color color,bool ring) {
        int u=K*x+1,v=K*y+1;
        for(int i=0;i<2;i++) using(var p=new Pen(i==0 ? Paper : color,i==0 ? 4 : 2)) {
            if(ring) g.DrawEllipse(p,u-6,v-6,12,12);
            else { g.DrawLine(p,u-9,v,u+9,v); g.DrawLine(p,u,v-9,u,v+9); }
        }
    }
    static void Ring(Graphics g,Point p) { Mark(g,p.X,p.Y,Gold,true); }
    static void Glow(Graphics g,Point p) {
        using(var pen=new Pen(Mint,2)) g.DrawEllipse(pen,p.X*K-2,p.Y*K-2,6,6);
    }
    static void Axis(Graphics g,int x,int y1,int y2) {
        using(var pen=new Pen(Aqua,1)) {
            pen.DashStyle=System.Drawing.Drawing2D.DashStyle.Dash;
            g.DrawLine(pen,x*K+1,y1*K,x*K+1,y2*K);
        }
    }
    void Panel(Graphics g,int index,int left,int top) {
        var state=g.Save();
        g.TranslateTransform(left,top);
        using(var bg=new SolidBrush(ColorOf(0x253446))) g.FillRectangle(bg,0,0,562,596);
        string[] names={"红炉铁匠铺","海风酒馆","港湾红瓦民居","松林大树"};
        Text(g,names[index]+"     "+Size,18,9,18,White);
        Text(g,(tree ? "干底" : "墙基")+"  y = "+baseline+(tree ? "" : "    阶底  "+Bottom),348,11,15,Mint);
        g.TranslateTransform((562-w*K)/2,46+(148-h)*K/2);
        using(var bg=new SolidBrush(ColorOf(0x465567))) g.FillRectangle(bg,0,0,w*K,h*K);
        Blit(g,staged,0,0,K,new Rectangle(0,0,w,h));
        using(var pen=new Pen(Aqua,1)) g.DrawLine(pen,-12,baseline*K+1,w*K+12,baseline*K+1);
        string one,two,three;
        if(index==0) {
            var window=Project(434,817); var mouth=Project(1024,123); var door=Project(879,884);
            var fire=Bright(new Rectangle(45,104,12,15));
            Axis(g,112,91,154);
            Mark(g,112,154,Coral,false); Mark(g,112,120,Coral,false);
            Mark(g,53,107,Coral,false); Mark(g,130,11,Coral,false);
            Ring(g,window); Ring(g,mouth); Ring(g,door); Glow(g,fire);
            one="炉窗 "+XY(window)+"   夜光 (53, 107)   "+Offset(window,53,107)+"     炉火 "+XY(fire);
            two="门心 "+XY(door)+"     夜光 (112, 120)     门毯 (112, 154)";
            three="烟口 "+XY(mouth)+"     粒子起点 (130, 11)   "+Offset(mouth,130,11);
        } else if(index==1) {
            var a=Project(351,872); var b=Project(970,872);
            var la=Bright(new Rectangle(37,96,8,8)); var lb=Bright(new Rectangle(112,96,9,8));
            Axis(g,78,68,142); Mark(g,41,100,Coral,false); Mark(g,116,100,Coral,false);
            Ring(g,a); Ring(g,b); Ring(g,Project(660,941)); Ring(g,Project(660,676));
            Glow(g,la); Glow(g,lb);
            one="左窗 "+XY(a)+"     灯芯 "+XY(la)+"   "+Offset(la,41,100);
            two="右窗 "+XY(b)+"     灯芯 "+XY(lb)+"   "+Offset(lb,116,100);
            three="门与篷中轴  x = 78     夜光 (41, 100) / (116, 100)";
        } else if(index==2) {
            var a=Project(830,771); var lamp=Bright(new Rectangle(76,80,5,7));
            Axis(g,43,65,119); Ring(g,Project(410,863));
            Mark(g,77,83,Coral,false); Ring(g,a); Glow(g,lamp);
            one="花窗 "+XY(a)+"     夜光 (77, 83)     油灯 "+Offset(lamp,77,83);
            two="窗心世界坐标 "+XY(new Point(874+a.X,64+a.Y))+"     油灯世界坐标 "+XY(new Point(874+lamp.X,64+lamp.Y));
            three="木拱门  x = "+Project(410,863).X+"     目标轴  x = 43";
        } else {
            Axis(g,32,-5,87);
            using(var p=new Pen(Coral,2)) g.DrawEllipse(p,23*K+1,61*K+1,18*K,18*K);
            using(var p=new Pen(Mint,1)) {
                g.DrawEllipse(p,11*K,67*K,42*K,12*K);
                g.DrawEllipse(p,17*K,69*K,30*K,8*K);
                g.DrawEllipse(p,25*K,71.5f*K,14*K,5*K);
            }
            Ring(g,new Point(Round(FootX),Bottom));
            one="树干底端 ("+FootX+", "+Bottom+")     排序原点 (32, 74)";
            two="碰撞圆 (32, 70)    r = 9     阴影挂点 (32, 73)";
            three="树影 C   外层 42 × 12     中层 30 × 8     接触影中心 (32, 74)";
        }
        g.Restore(state);
        Text(g,one,left+16,top+516,15,White);
        Text(g,two,left+16,top+541,15,White);
        Text(g,three,left+16,top+566,15,White);
    }
    public static void Suite(SpriteTool[] jobs,string folder) {
        using(var sheet=new Bitmap(1172,1280))
        using(var g=Graphics.FromImage(sheet)) {
            g.Clear(Paper);
            Text(g,"月牙港   /   T1-3    锚点复核    3×",18,15,21,White);
            Text(g,"＋ 代码点 / 碰撞",415,20,16,Coral);
            Text(g,"○ 图中位置",602,20,16,Gold);
            Text(g,"○ 亮芯 / 阴影",750,20,16,Mint);
            Text(g,"— 目标基线与中轴",930,20,16,Aqua);
            for(int i=0;i<4;i++) jobs[i].Panel(g,i,16+(i%2)*578,56+i/2*612);
            sheet.Save(Path.Combine(folder,"t1_3_anchors_3x.png"),ImageFormat.Png);
        }
        Town(jobs,folder);
        ShadowSheet(jobs[3],folder);
        if(jobs[0].MirrorHandles && jobs[1].MirrorHandles) DoorSheet(jobs,folder);
    }
    // 32 px mock tiles based on the placeholder palette and brick courses.
    // The plaza is condensed to fit the three facades on a single screen.
    static Bitmap Tile(bool paved,int v) {
        var b=new Bitmap(32,32);
        using(var g=Graphics.FromImage(b)) g.Clear(ColorOf(paved ? 0xc4bca9 : 0x74a85a));
        if(paved) {
            for(int y=0;y<32;y++) for(int x=0;x<32;x++) {
                int row=y/11,j=y%11,offset=(row*7+v*5)%14;
                int u=x-offset+14,i=u%14;
                int stone=((u/14-1+row+v)&1)==0 ? 0xd8d1be : 0xcfc6b0;
                if(j==9 || i==0 && j<10) b.SetPixel(x,y,ColorOf(0x918a7b));
                else if(j>0 && j<=8 && i<=12) b.SetPixel(x,y,ColorOf(j<=2 && i<12 ? 0xe8e2d1 : stone));
            }
        } else {
            long seed=1007+v*97;
            for(int i=0;i<28;i++) {
                seed=(seed*1103515245+12345)&0x7fffffff;
                int x=(int)(seed%30);
                seed=(seed*1103515245+12345)&0x7fffffff;
                int y=(int)(seed%30);
                Color color=ColorOf(i%3==0 ? 0x88ba66 : i%3==1 ? 0x5f914c : 0x4f7d43);
                b.SetPixel(x,y,color);
                if(i%4==0) b.SetPixel(x+1,y,color);
                if(i%5==0) b.SetPixel(x,y+1,ColorOf(0x5f914c));
            }
            if(v>=2) {
                b.SetPixel(8,12,ColorOf(v==2 ? 0xf7f4dc : 0xd48ec9));
                b.SetPixel(9,12,ColorOf(0xf2c75c));
            }
        }
        return b;
    }
    // Same half-pixel test and set_pixel overwrite as PixelArtFactory._ellipse.
    // C matches PixelArtFactory.get_pine_shadow_texture() at offset (0,-1).
    static void Ellipse(Bitmap b,double cx,double cy,double rx,double ry,Color color) {
        for(int y=0;y<b.Height;y++) for(int x=0;x<b.Width;x++)
            if(Sq((x+.5-cx)/rx)+Sq((y+.5-cy)/ry)<=1) b.SetPixel(x,y,color);
    }
    enum Shade { A, B, C }
    static Bitmap PineShadow(Shade mode) {
        if(mode==Shade.A) {
            var a=new Bitmap(38,10);
            Ellipse(a,19,5,19,5,Color.FromArgb(70,15,36,28));
            Ellipse(a,19,5.5,7,2.5,Color.FromArgb(124,10,24,18));
            return a;
        }
        if(mode==Shade.B) {
            var b=new Bitmap(40,11);
            Ellipse(b,20,5.5,20,5.5,Color.FromArgb(70,15,36,28));
            Ellipse(b,20,6.5,8,2.5,Color.FromArgb(124,10,24,18));
            return b;
        }
        var c=new Bitmap(42,12);
        Ellipse(c,21,6,21,6,Color.FromArgb(44,15,36,28));
        Ellipse(c,21,6,15,4,Color.FromArgb(78,13,31,24));
        Ellipse(c,21,7,7,2.5,Color.FromArgb(122,10,24,18));
        return c;
    }
    void Pine(Graphics g,int x,int y,Shade mode) {
        using(var b=PineShadow(mode))
            g.DrawImageUnscaled(b,x-b.Width/2,y-b.Height/2-(mode==Shade.A ? 0 : 1));
        Blit(g,staged,x-w/2,y-74,1,new Rectangle(0,0,w,h));
    }
    static void ShadowSheet(SpriteTool pine,string folder) {
        using(var sheet=new Bitmap(1224,672))
        using(var g=Graphics.FromImage(sheet)) {
            g.Clear(Paper);
            Text(g,"松林大树    /    居中树影",16,12,21,White);
            Text(g,"相同草地与脚底坐标     ·     4× 全景    /    8× 树根",834,16,15,Mint);
            for(int i=0;i<3;i++) {
                int left=18+i*402;
                Text(g,i==2 ? "C   实装" : ((Shade)i).ToString(),left+(i==2 ? 150 : 182),52,22,i==2 ? Mint : White);
                using(var tile=Tile(false,1))
                using(var mock=new Bitmap(96,96)) {
                    using(var m=Graphics.FromImage(mock)) {
                        for(int y=0;y<96;y+=32) for(int x=0;x<96;x+=32) m.DrawImageUnscaled(tile,x,y);
                        pine.Pine(m,48,78,(Shade)i);
                    }
                    var p=new Pixels(96,96);
                    for(int y=0;y<96;y++) for(int x=0;x<96;x++) p[x,y]=mock.GetPixel(x,y).ToArgb();
                    Blit(g,p,left,92,4,new Rectangle(0,0,96,96));
                    Blit(g,p,left,492,8,new Rectangle(24,68,48,20));
                }
            }
            sheet.Save(Path.Combine(folder,"pine_shadow_compare.png"),ImageFormat.Png);
        }
    }
    static void DoorSheet(SpriteTool[] jobs,string folder) {
        using(var sheet=new Bitmap(816,492))
        using(var g=Graphics.FromImage(sheet)) {
            g.Clear(Paper);
            Text(g,"双开门铜把手    /    12×",18,12,19,White);
            Text(g,"首轮采样",148,52,16,White);
            Text(g,"镜像后 · 磁盘回读",480,52,16,Mint);
            for(int i=0;i<2;i++) {
                var job=jobs[i];
                var box=new Rectangle(job.twiceAxis/2-13,job.leftGrip.Y-5,26,16);
                int y=82+i*202;
                Text(g,i==0 ? "红炉铁匠铺" : "海风酒馆",12,y+78,16,White);
                Blit(g,job.rawDoor,148,y,12,box);
                Blit(g,job.staged,480,y,12,box);
            }
            sheet.Save(Path.Combine(folder,"door_handles_12x.png"),ImageFormat.Png);
        }
    }
    // Same footprint and straight contact strip as get_building_shadow_texture.
    static Bitmap BuildingShadow(int width,int height) {
        var b=new Bitmap(width,height);
        for(int row=0;row<height;row++) {
            int inset=Math.Max(0,2-Math.Min(row,height-1-row));
            bool atWall=row>=height/2-1 && row<height/2+2;
            var color=atWall ? Color.FromArgb(105,28,34,46) : Color.FromArgb(61,36,46,64);
            for(int i=inset;i<width-inset;i++) b.SetPixel(i,row,color);
        }
        return b;
    }
    void Place(Graphics g,int x,int y,int anchor) {
        int left=0,right=w-1;
        while(left<w && !Solid(staged[left,Y])) left++;
        while(right>=0 && !Solid(staged[right,Y])) right--;
        using(var shade=BuildingShadow(right-left+1,10))
            g.DrawImageUnscaled(shade,x-w/2+left,y-anchor+Y+1-shade.Height/2);
        Blit(g,staged,x-w/2,y-anchor,1,new Rectangle(0,0,w,h));
    }
    // North street: the eastern tiles and the tavern/cottage gap are 1:1.
    static Bitmap NorthTile(int col,int row) {
        if(row>=6 && col>=30) {
            var deck=new Bitmap(32,32);
            for(int y=0;y<32;y++) for(int x=0;x<32;x++) {
                int color=y%8==0 ? 0xbf9269 : y%8>=6 ? 0x63422b : y%16<8 ? 0xa87b53 : 0x9a6e48;
                if(y%8==3 && (x==4 || x==27)) color=0x4a3324;
                deck.SetPixel(x,y,ColorOf(color));
            }
            return deck;
        }
        if(col>=33) {
            var water=new Bitmap(32,32);
            using(var g=Graphics.FromImage(water)) {
                g.Clear(ColorOf(0x3a78a8));
                using(var sea=new SolidBrush(ColorOf(0x4793c7))) g.FillRectangle(sea,3,0,26,32);
                int off=(row+col)%3*8;
                using(var wave=new SolidBrush(ColorOf(0x88d4f2))) g.FillRectangle(wave,6,(4+off)%28,3,7);
                using(var wave=new SolidBrush(ColorOf(0xb9ecff))) g.FillRectangle(wave,17,(14+off)%28,4,8);
                using(var wave=new SolidBrush(ColorOf(0x7ec9eb))) g.FillRectangle(wave,23,(2+off)%28,2,6);
            }
            return water;
        }
        if(row>=4 && col<=31) return Tile(true,(col*7+row*13)%3);
        int v=(col*17+row*29)%9;
        return Tile(false,v==2 ? 2 : v==7 ? 3 : v==4 ? 1 : 0);
    }
    static void Town(SpriteTool[] jobs,string folder) {
        using(var scene=new Bitmap(640,360)) {
            using(var g=Graphics.FromImage(scene)) {
                const int origin=448;
                for(int y=0;y<12;y++) for(int x=0;x<20;x++) {
                    using(var tile=NorthTile(x+origin/32,y)) g.DrawImageUnscaled(tile,x*32,y*32);
                }
                foreach(var pos in new[]{new Point(198,91),new Point(389,98),new Point(575,96)})
                    jobs[3].Pine(g,pos.X,pos.Y,Shade.C);
                jobs[0].Place(g,100,174,142); // condense only the western gap
                jobs[1].Place(g,746-origin,174,134);
                jobs[2].Place(g,936-origin,174,110);
                using(var badge=new SolidBrush(ColorOf(0x213930))) g.FillRectangle(badge,12,327,252,23);
                Text(g,"北街 1B   /   西侧间距压缩示意   /   树影 C",17,330,12,White);
            }
            string file=Path.Combine(folder,"t1_3_harbor_1x.png");
            scene.Save(file,ImageFormat.Png);
            using(var large=new Bitmap(1280,720))
            using(var g=Graphics.FromImage(large)) {
                Blit(g,new Pixels(file),0,0,2,new Rectangle(0,0,640,360));
                large.Save(Path.Combine(folder,"t1_3_harbor_2x.png"),ImageFormat.Png);
            }
        }
    }
}
