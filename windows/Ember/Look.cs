using System;
using System.Collections.Generic;
using System.Windows;
using System.Windows.Interop;
using System.Windows.Media;
using System.Windows.Media.Imaging;

namespace Ember
{
    public static class Look
    {
        public static bool Dark { get { try { return (int)(Microsoft.Win32.Registry.GetValue(@"HKEY_CURRENT_USER\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize", "AppsUseLightTheme", 1) ?? 1) == 0; } catch (Exception) { return false; } } }
        public static Color C(double r, double g, double b, double a = 1) => Color.FromArgb((byte)(a * 255), (byte)(r * 255), (byte)(g * 255), (byte)(b * 255));
        public static SolidColorBrush B(Color c) { var b = new SolidColorBrush(c); b.Freeze(); return b; }
        public static Color Paper => Dark ? C(.125, .118, .122) : C(.992, .984, .976);
        public static Color Ink => Dark ? C(.97, .95, .93) : C(.11, .11, .12);
        public static readonly FontFamily Font = new FontFamily("Segoe UI Variable Text, Segoe UI");
        public static readonly Color[] Warm = { C(.84, .25, .27), C(.96, .40, .26), C(1, .59, .36), C(1, .78, .58) };
        public static readonly Color[] Full = { C(.40, .27, .72), C(.55, .40, .89), C(.73, .60, .98), C(.89, .81, 1) };
        public static readonly Color[] Cold = { C(.30, .42, .82), C(.47, .59, .92), C(.70, .78, .96), C(.90, .94, 1) };
        public static readonly Color[] Gauge = { C(.86, .29, .28), C(.97, .47, .29), C(1, .74, .52) }, GaugeFull = { C(.42, .29, .76), C(.58, .43, .92), C(.80, .69, 1) }, GaugeCold = { C(.36, .48, .86), C(.60, .69, .93), C(.84, .89, 1) };
        public static Color Mix(Color a, Color b, double t) => Color.FromArgb((byte)(a.A + (b.A - a.A) * t), (byte)(a.R + (b.R - a.R) * t), (byte)(a.G + (b.G - a.G) * t), (byte)(a.B + (b.B - a.B) * t));
        public static Color Fade(Color c, double a) => Color.FromArgb((byte)(255 * Sampler.Clamp(a)), c.R, c.G, c.B);
        public static double Smooth(double x) { x = Sampler.Clamp(x); return x * x * (3 - 2 * x); }
        public static LinearGradientBrush Line(params Color[] c)
        {
            var b = new LinearGradientBrush { StartPoint = new Point(0, 0), EndPoint = new Point(1, 0) };
            for (int i = 0; i < c.Length; i++) b.GradientStops.Add(new GradientStop(c[i], i / (double)(c.Length - 1)));
            b.Freeze(); return b;
        }
        static readonly Dictionary<string, ImageSource> icons = new Dictionary<string, ImageSource>();
        public static ImageSource Icon(string path)
        {
            if (icons.TryGetValue(path, out var i)) return i;
            try
            {
                using (var big = BigIcon.Of(path) ?? System.Drawing.Icon.ExtractAssociatedIcon(path))
                { i = Imaging.CreateBitmapSourceFromHIcon(big.Handle, Int32Rect.Empty, BitmapSizeOptions.FromEmptyOptions()); i.Freeze(); }
            }
            catch (Exception) { i = Own; }
            return icons[path] = i;
        }
        static ImageSource own;
        public static ImageSource Own { get { if (own == null) { own = new BitmapImage(new Uri("pack://application:,,,/Ember;component/icon.png")); own.Freeze(); } return own; } }
    }

    static class BigIcon
    {
        [System.Runtime.InteropServices.DllImport("user32.dll", CharSet = System.Runtime.InteropServices.CharSet.Unicode)] static extern int PrivateExtractIcons(string f, int i, int w, int h, IntPtr[] icons, int[] ids, int n, int flags);
        [System.Runtime.InteropServices.DllImport("user32.dll")] static extern bool DestroyIcon(IntPtr h);
        public static System.Drawing.Icon Of(string path)
        {
            var h = new IntPtr[1];
            if (PrivateExtractIcons(path, 0, 128, 128, h, new int[1], 1, 0) < 1 || h[0] == IntPtr.Zero) return null;
            try { using (var i = System.Drawing.Icon.FromHandle(h[0])) return (System.Drawing.Icon)i.Clone(); } finally { DestroyIcon(h[0]); }
        }
    }

    /// <summary>One short swell along the bottom of one window: up, a breath, and gone. It never stays and never covers your work.</summary>
    public sealed class Swell : Window
    {
        public const double Length = 4.4, Margin_ = 60;
        public readonly IntPtr Target;
        readonly bool cooling, memory; readonly double level, seed = new Random().NextDouble() * 50;
        readonly System.Diagnostics.Stopwatch clock = new System.Diagnostics.Stopwatch();
        readonly Canvas_ canvas; double goneAt = -1; Box rect; double scale = 1;
        public IntPtr Handle { get; private set; }
        public event Action Ended;

        public Swell(Box r, IntPtr target, double level, bool memory, bool cooling)
        {
            Target = target; this.level = level; this.memory = memory; this.cooling = cooling;
            WindowStyle = WindowStyle.None; AllowsTransparency = true; Background = null; ShowInTaskbar = false; ShowActivated = false; ResizeMode = ResizeMode.NoResize;
            Focusable = false; IsHitTestVisible = false; WindowStartupLocation = WindowStartupLocation.Manual; Title = "";
            Content = canvas = new Canvas_(this); Left = -5000; Top = -5000; Width = 10; Height = 10;
            SourceInitialized += (s, e) => { Handle = new WindowInteropHelper(this).Handle; Native.AddStyle(Handle, Native.Transparent | Native.ToolWindow | Native.NoActivate); Follow(r); };
            CompositionTarget.Rendering += Step;
        }
        public static double HeightOf(double window, double level) => Math.Min(window * .2, 120) * (.6 + .4 * level);
        public static double Shape(double t) => Look.Smooth(t / .8) * (1 - Look.Smooth((t - 2.4) / 2));
        public void Follow(Box r)
        {
            if (rect.Same(r) || Handle == IntPtr.Zero) return;
            rect = r; scale = Native.Scale(r); int m = (int)(Margin_ * scale), strip = Math.Min(r.Height, (int)(260 * scale));
            var to = new Box { Left = r.Left - m, Right = r.Right + m, Top = r.Bottom - strip, Bottom = r.Bottom + m };
            Native.Place(Handle, to); Native.Place(Handle, to);   // twice: crossing to a screen with another scale makes WPF resize in between
        }
        public void Vanish() { if (goneAt < 0) goneAt = clock.Elapsed.TotalSeconds; }
        double drawn = -1; public int Frames { get; private set; } public string Story => $"{Frames} frames in {clock.Elapsed.TotalSeconds:0.0} s at {rect.Left},{rect.Bottom} {ActualWidth:0}x{ActualHeight:0}";
        void Step(object s, EventArgs e)
        {
            if (!clock.IsRunning) { if (Handle == IntPtr.Zero) return; clock.Start(); }
            double t = clock.Elapsed.TotalSeconds;
            if (t >= Length || goneAt >= 0 && t > goneAt + .2) { End(); return; }
            if (t - drawn < 1 / 45.0) return;                       // calm movement needs no more
            drawn = t; Frames++; canvas.InvalidateVisual();
        }
        public void End() { CompositionTarget.Rendering -= Step; Close(); Ended?.Invoke(); Ended = null; }

        sealed class Canvas_ : FrameworkElement
        {
            readonly Swell o; public Canvas_(Swell o) { this.o = o; }
            protected override void OnRender(DrawingContext g)
            {
                double t = o.clock.Elapsed.TotalSeconds, e = Shape(t), W = ActualWidth - 2 * Margin_, foot = ActualHeight - Margin_, x0 = Margin_;
                if (W < 40 || e <= 0) return;
                double lift = HeightOf(o.rect.Height / o.scale, o.level) * e, fade = Math.Min(1, e * 1.6) * (o.goneAt >= 0 ? Math.Max(0, 1 - (t - o.goneAt) / .2) : 1);
                double ice = o.cooling ? Sampler.Clamp((t - .35) / 1) * 1.26 : 0;
                var tone = o.memory ? Look.Full : Look.Warm;
                double Ice(double x) => o.cooling ? Look.Smooth((ice - Math.Abs(x - .5) * 2) / .24) : 0;
                Color At(Color hot, Color cold, double x) => Look.Mix(hot, cold, Ice(x));
                g.PushOpacity(fade);

                // what spills onto the desktop: a wide, quiet glow
                var glow = At(tone[1], Look.Cold[1], .5);
                for (int i = 0; i < 9; i++)
                {
                    double k = 4 + i * 5.2;
                    var ring = new CombinedGeometry(GeometryCombineMode.Exclude, new RectangleGeometry(new Rect(x0 - k, foot - lift * 1.1 - 10, W + 2 * k, lift * 1.1 + 10 + k), 8 + k, 8 + k), new RectangleGeometry(new Rect(x0, -10, W, foot + 10)));
                    var down = new LinearGradientBrush(Look.Fade(glow, 0), Look.Fade(glow, .055), 90); down.Freeze();
                    g.DrawGeometry(down, null, ring);
                }

                var inside = new RectangleGeometry(new Rect(x0, foot - 400, W, 400), 8, 8); inside.Freeze();
                g.PushClip(inside);
                double time = 5 + t * 2.2;
                for (int i = 0; i < 4; i++)
                {
                    var crest = new List<Point>(); double amp = Math.Min(lift * .17, 34), top = double.MaxValue;
                    for (double px = -4; ; px = Math.Min(px + 9, W + 4))
                    {
                        double x = px / (250 + 85 * i), wave = .62 * Math.Sin(x + time * (.34 + .05 * i) + o.seed + i * 2.1) + .38 * Math.Sin(x * 2.17 - time * (.27 - .03 * i) + o.seed * 1.7 + i * 4.3) + .5 * Math.Sin(x * .41 + time * .11 + i);
                        double y = foot - lift * (1 - .235 * i) - wave * amp; crest.Add(new Point(x0 + px, y)); top = Math.Min(top, y);
                        if (px >= W + 4) break;
                    }
                    var line = new StreamGeometry(); using (var c = line.Open()) { c.BeginFigure(crest[0], false, false); c.PolyLineTo(crest, true, true); } line.Freeze();
                    var body = new StreamGeometry(); using (var c = body.Open()) { c.BeginFigure(new Point(x0 - 4, foot + 2), true, true); c.PolyLineTo(crest, false, false); c.LineTo(new Point(x0 + W + 4, foot + 2), false, false); } body.Freeze();
                    double h = Math.Max(1, foot - top), soft = 22 + lift * .16 + amp;
                    // the sheet in front dims what is just behind it
                    var shade = o.memory ? Look.C(.13, .08, .30) : Look.C(.30, .07, .06);
                    for (int k = 3; k > 0; k--) { g.PushTransform(new TranslateTransform(0, -k * 1.6)); g.DrawGeometry(null, new Pen(Look.B(Look.Fade(shade, .035 * (1 - Ice(.5)))), 3 + k * 2.4), line); g.Pop(); }
                    var deep = tone[Math.Max(i - 1, 0)]; var deepCold = Look.Cold[Math.Max(i - 1, 0)];
                    if (!o.cooling)
                    {
                        var b = new LinearGradientBrush { StartPoint = new Point(0, 0), EndPoint = new Point(0, 1) };
                        for (int k = 0; k <= 6; k++) { double s = k / 6.0 * h; b.GradientStops.Add(new GradientStop(Look.Fade(Look.Mix(deep, tone[i], Math.Exp(-s / 90)), .13 + .40 * Math.Exp(-s / soft)), k / 6.0)); }
                        b.Freeze(); g.DrawGeometry(b, null, body);
                    }
                    else
                    {   // cooling spreads from the middle, where the label sits
                        var mask = new LinearGradientBrush { StartPoint = new Point(0, top), EndPoint = new Point(0, foot), MappingMode = BrushMappingMode.Absolute };
                        for (int k = 0; k <= 6; k++) mask.GradientStops.Add(new GradientStop(Look.Fade(Colors.Black, .13 + .40 * Math.Exp(-k / 6.0 * h / soft)), k / 6.0));
                        mask.Freeze();
                        var b = new LinearGradientBrush { StartPoint = new Point(0, 0), EndPoint = new Point(1, 0) };
                        for (int k = 0; k <= 16; k++) b.GradientStops.Add(new GradientStop(At(Look.Mix(deep, tone[i], .6), Look.Mix(deepCold, Look.Cold[i], .6), k / 16.0), k / 16.0));
                        b.Freeze(); g.PushOpacityMask(mask); g.DrawGeometry(b, null, body); g.Pop();
                    }
                    // light caught by the crest, stronger where it faces up
                    var lit = new LinearGradientBrush { StartPoint = new Point(0, 0), EndPoint = new Point(1, 0) };
                    var white = o.memory ? Look.C(.97, .94, 1) : Look.C(1, .95, .88);
                    for (int k = 0; k <= 12; k++) lit.GradientStops.Add(new GradientStop(Look.Fade(white, .30 + .55 * Look.Smooth((Math.Sin(k / 12.0 * W / (250 + 85 * i) * 1.3 + time * .3 + i * 1.9 + o.seed) + .6) / 1.6)), k / 12.0));
                    lit.Freeze(); g.DrawGeometry(null, new Pen(lit, 1.4), line);
                }
                // the source: light pooling along the bottom edge
                double pool = (5 + lift * .2) * 3; var src = At(o.memory ? Look.C(.95, .89, 1) : Look.C(1, .87, .70), Look.C(.95, .98, 1), .5);
                var pb = new LinearGradientBrush { StartPoint = new Point(0, 1), EndPoint = new Point(0, 0) };
                for (int k = 0; k <= 5; k++) pb.GradientStops.Add(new GradientStop(Look.Fade(src, .75 * Math.Exp(-k * .6) * (1 - k / 5.0)), k / 5.0));
                pb.Freeze(); g.DrawRectangle(pb, null, new Rect(x0, foot - pool, W, pool));
                // a thin lit rim, brightest at the bottom
                var rim = new LinearGradientBrush { StartPoint = new Point(0, foot), EndPoint = new Point(0, foot - lift * 1.6 - 30), MappingMode = BrushMappingMode.Absolute };
                rim.GradientStops.Add(new GradientStop(Look.Fade(src, .85), 0)); rim.GradientStops.Add(new GradientStop(Look.Fade(glow, 0), 1)); rim.Freeze();
                g.DrawRoundedRectangle(null, new Pen(rim, 1.6), new Rect(x0 + .8, foot - 399, W - 1.6, 398.2), 8, 8);
                g.Pop(); g.Pop();
            }
        }
    }

    /// <summary>The app's own icon, alight: drops of light rise from behind it and melt together into one soft flame.</summary>
    public sealed class BurningIcon : FrameworkElement
    {
        public ImageSource Icon; public double Size = 26; public bool Memory, Out;
        WriteableBitmap flame; byte[] pixels; double outAt = -1, lastDraw = -1;
        readonly System.Diagnostics.Stopwatch clock = System.Diagnostics.Stopwatch.StartNew();
        public BurningIcon() { IsHitTestVisible = false; Loaded += (s, e) => CompositionTarget.Rendering += Tick; Unloaded += (s, e) => CompositionTarget.Rendering -= Tick; }
        protected override Size MeasureOverride(Size a) => new Size(Size, Size);
        void Tick(object s, EventArgs e) { double t = clock.Elapsed.TotalSeconds; if (t - lastDraw < 1 / 24.0 || outAt >= 0 && t > outAt + .9) return; lastDraw = t; InvalidateVisual(); }
        protected override void OnRender(DrawingContext g)
        {
            double t = clock.Elapsed.TotalSeconds, alive = 1;
            if (Out) { if (outAt < 0) outAt = t; alive = 1 - Look.Smooth((t - outAt) / .8); }
            if (alive > 0 && SystemParameters.ClientAreaAnimation)
            {
                double k = VisualTreeHelper.GetDpi(this).DpiScaleX; int w = (int)(Size * 1.8 * k), h = (int)(Size * 1.9 * k);
                if (flame == null || flame.PixelWidth != w || flame.PixelHeight != h) { flame = new WriteableBitmap(w, h, 96, 96, PixelFormats.Pbgra32, null); pixels = new byte[w * h * 4]; }
                Paint(pixels, w, h, Size * k, 20 + t, Memory ? Full : Hot, alive); flame.WritePixels(new Int32Rect(0, 0, w, h), pixels, w * 4, 0);
                g.DrawImage(flame, new Rect(-Size * .4, -Size * .9, Size * 1.8, Size * 1.9));
            }
            if (Icon != null) g.DrawImage(Icon, new Rect(0, 0, Size, Size));
        }
        static readonly Color[] Hot = { Look.C(.95, .36, .27), Look.C(1, .58, .30), Look.C(1, .84, .56) }, Full = { Look.C(.46, .32, .84), Look.C(.63, .49, .97), Look.C(.87, .79, 1) };
        const int N = 15;
        static void Paint(byte[] px, int w, int h, double size, double t, Color[] tone, double alive)
        {
            var d = new double[3 * N * 3]; var weight = new double[3 * N]; double[] k3 = { 1, .8, .6 };
            for (int s = 0; s < 3; s++) for (int i = 0; i < N; i++)
            {
                double side = i / (double)(N - 1) * 2 - 1, v = t * (.62 + .13 * Math.Sin(i * 2.4)) + i * .618, life = v - Math.Floor(v), k = k3[s] * (.4 + .6 * alive);
                d[(s * N + i) * 3] = w / 2.0 + size * (.40 * side * (1 - .45 * life) + .055 * Math.Sin(t * 3.2 + i + life * 4) * life);
                double r = size * .27 * Math.Pow(1 - life, .75) * (.65 + .35 * k); weight[s * N + i] = Math.Min(1, r / size / .12);   // small drops dissolve instead of becoming specks
                d[(s * N + i) * 3 + 2] = Math.Max(.01, r * r);
                d[(s * N + i) * 3 + 1] = h - size * .42 - life * size * (1.28 - .62 * side * side) * k;
            }
            double edge = 5.0 / Math.Max(8, size * .25);
            for (int y = 0; y < h; y++) for (int x = 0; x < w; x++)
            {
                double R = 0, G = 0, Bl = 0, A = 0, near = 0;
                for (int s = 0; s < 3; s++)
                {
                    double f = 0;
                    for (int i = s * N; i < (s + 1) * N; i++) { double dx = x + .5 - d[i * 3], dy = (y + .5 - d[i * 3 + 1]) / 1.25, q = (dx * dx + dy * dy) / d[i * 3 + 2]; if (q < 4) f += (1 - q / 4) * (1 - q / 4) * (1 - q / 4) * weight[i]; }
                    if (s == 0) near = f;
                    double a = Look.Smooth((f - .55) / edge + .5); var c = tone[s];
                    R = R * (1 - a) + c.R * a; G = G * (1 - a) + c.G * a; Bl = Bl * (1 - a) + c.B * a; A = A * (1 - a) + a;
                }
                double g = Math.Min(1, near) * .30 * (1 - A); R += tone[1].R * g; G += tone[1].G * g; Bl += tone[1].B * g; A += g;
                int o = (y * w + x) * 4; px[o] = (byte)Math.Min(255, Bl * alive); px[o + 1] = (byte)Math.Min(255, G * alive); px[o + 2] = (byte)Math.Min(255, R * alive); px[o + 3] = (byte)Math.Min(255, 255 * A * alive);
            }
        }
    }
}
