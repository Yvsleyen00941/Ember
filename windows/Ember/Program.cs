using System;
using System.Collections.Generic;
using System.Drawing;
using System.IO;
using System.Linq;
using System.Threading;
using System.Windows.Threading;
using Forms = System.Windows.Forms;

namespace Ember
{
    public sealed class Program
    {
        static string[] args = new string[0];
        static bool Flag(string f) => args.Contains(f);
        static string Value(string f) => args.FirstOrDefault(a => a.StartsWith(f + "="))?.Substring(f.Length + 1);

        [STAThread]
        public static void Main(string[] a)
        {
            args = a;
            using (var one = new Mutex(true, "Ember.yorben.me", out bool first))
            using (var knock = new EventWaitHandle(false, EventResetMode.AutoReset, "Ember.yorben.me.show"))
            {
                if (!first) { knock.Set(); return; }          // already there: opening it again shows the welcome window
                Forms.Application.EnableVisualStyles();
                var app = new System.Windows.Application { ShutdownMode = System.Windows.ShutdownMode.OnExplicitShutdown };
                app.DispatcherUnhandledException += (s, e) => Log("error " + e.Exception);
                var me = new Program(app);
                ThreadPool.RegisterWaitForSingleObject(knock, (s, t) => app.Dispatcher.BeginInvoke((Action)Welcome.Open), null, -1, false);
                app.Run(); me.tray.Visible = false; me.tray.Dispose();
            }
        }
        static string logFile => Value("--log");
        static void Log(string s) { if (logFile != null) File.AppendAllText(logFile, DateTime.Now.ToString("HH:mm:ss.f ") + s + Environment.NewLine); }

        // ---- state
        readonly System.Windows.Application app; readonly Sampler sampler = new Sampler();
        readonly bool fast = Flag("--fast"), autoOpen = Flag("--open"), autoQuit = Flag("--quit-hot"); readonly string only = Value("--only");   // dev
        readonly Forms.NotifyIcon tray = new Forms.NotifyIcon(); readonly Forms.ContextMenuStrip menu = new Forms.ContextMenuStrip();
        readonly DispatcherTimer beat = new DispatcherTimer(DispatcherPriority.Background), waiter = new DispatcherTimer { Interval = TimeSpan.FromSeconds(.4) }, follower = new DispatcherTimer(DispatcherPriority.Render);
        readonly Dictionary<string, DateTime> told = new Dictionary<string, DateTime>(), leftAlone = new Dictionary<string, DateTime>();
        readonly Dictionary<string, bool> asked = new Dictionary<string, bool>();     // value: still open after we asked
        Card card; string cardKey; bool nearClock; DateTime until; Swell swell; double markLevel = -1; string look = ""; double movedAt;
        static double Now => System.Diagnostics.Stopwatch.GetTimestamp() / (double)System.Diagnostics.Stopwatch.Frequency;

        Program(System.Windows.Application app)
        {
            this.app = app;
            if (fast) { sampler.Rise = 5; sampler.Fall = 3; sampler.PatienceOn = 2; sampler.PatienceOff = 3; }
            if (Value("--load") is string f) sampler.Load = () => { try { return int.Parse(File.ReadAllText(f).Trim()); } catch (Exception) { return 50; } };   // dev: pretend how full the memory is
            sampler.Quittable = () => new HashSet<string>(Native.Windows(true).Select(w => sampler.KeyOf(w.Pid)).Where(k => k != null && (only == null || Names.Of(k) == only)), StringComparer.OrdinalIgnoreCase);
            menu.ShowImageMargin = true; menu.Font = new Font("Segoe UI", 9.5f); menu.Opening += (s, e) => { e.Cancel = false; BuildMenu(); }; BuildMenu();
            tray.ContextMenuStrip = menu; tray.Text = "Ember"; Mark(0); tray.Visible = true;
            tray.MouseClick += (s, e) => { if (e.Button == Forms.MouseButtons.Left) typeof(Forms.NotifyIcon).GetMethod("ShowContextMenu", System.Reflection.BindingFlags.Instance | System.Reflection.BindingFlags.NonPublic)?.Invoke(tray, null); };
            beat.Tick += (s, e) => Beat(); waiter.Tick += (s, e) => TryNow(); follower.Tick += (s, e) => Follow();
#if !STORE
            if (Login.On) Login.On = true;                          // the file may have moved
#endif
            // This PC may be very busy when Ember has something to say: be ready before that, and don't stand at the back of the queue.
            try { using (var p = System.Diagnostics.Process.GetCurrentProcess()) p.PriorityClass = System.Diagnostics.ProcessPriorityClass.AboveNormal; } catch (Exception) { }
            WarmUp();
            Beat(); beat.Start();
            if (!Flag("--login") && only == null && !Welcomed) { Welcomed = true; Welcome.Open(); }
            if (Flag("--welcome")) Welcome.Open();
            if (Flag("--menu")) { var t = new DispatcherTimer { Interval = TimeSpan.FromSeconds(9) }; t.Tick += (s, e) => { t.Stop(); BuildMenu(); foreach (Forms.ToolStripItem i in menu.Items) Log("menu " + (i is Forms.ToolStripMenuItem m ? m.Text + "  " + m.ShortcutKeyDisplayString : i is Forms.ToolStripSeparator ? "---" : i.Text)); }; t.Start(); }
        }
        /// <summary>Opens both windows once, out of sight. The first time costs Windows a lot of work; now that is behind us.</summary>
        void WarmUp()
        {
            var c = new Card(Look.Own) { AppName = "Ember", Opened = true, Number = "0", Unit = "%", Heading = " ", Body = " ", Opacity = 0 }; c.Fill(); c.Show();
            var s = new Swell(new Box { Left = -9000, Top = -9000, Right = -8600, Bottom = -8700 }, IntPtr.Zero, .5, false, false); s.Show();
            After(.6, () => { c.Close(); s.End(); Log("ready"); });
        }
        static bool Welcomed
        {
            get { using (var k = Microsoft.Win32.Registry.CurrentUser.OpenSubKey(@"Software\Ember")) return k?.GetValue("Welcomed") != null; }
            set { using (var k = Microsoft.Win32.Registry.CurrentUser.CreateSubKey(@"Software\Ember")) k.SetValue("Welcomed", 1); }
        }

        // ---- heartbeat
        void Beat()
        {
            sampler.Tick();
            var trouble = sampler.Trouble;
            if (logFile != null) Log($"load {sampler.Load()} system {sampler.SystemShare:0.00} | " + string.Join(" | ", sampler.Apps.Values.OrderByDescending(a => a.Cores).Take(3).Select(a => $"{a.Name} {a.Cores:0.00}c {a.Memory / 1e6:0}MB heat {a.Heat:0.00}{(a.Hot ? " HOT" : "")}{(a.Heavy ? " HEAVY" : "")}")));
            double level = Math.Round((trouble.FirstOrDefault()?.Level ?? 0) * 8) / 8;
            if (level != markLevel) Mark(level);
            Consider(); FillCard();
            // Calm: look every 5 seconds. Getting warm: every 2.
            beat.Interval = TimeSpan.FromSeconds(fast ? 1 : sampler.Apps.Values.Any(a => a.Heat > .02 && sampler.IsApp(a.Key) || a.Heavy) ? 2 : 5);
        }
        List<App> Burning => sampler.Trouble.Where(a => !(leftAlone.TryGetValue(a.Key, out var t) && t > DateTime.Now)).Take(3).ToList();
        bool Fresh(App a) => !told.TryGetValue(a.Key, out var t) || (DateTime.Now - t).TotalSeconds > (fast ? 20 : a.ForMemory ? 7200 : 1200);

        // ---- the menu near the clock: always an answer to "what is using my PC?"
        void BuildMenu()
        {
            bool dark = Look.Dark; menu.Renderer = new Flat(dark); menu.BackColor = dark ? Color.FromArgb(43, 43, 46) : Color.FromArgb(249, 249, 250); menu.ForeColor = dark ? Color.FromArgb(242, 240, 238) : Color.FromArgb(28, 28, 30);
            foreach (var old in menu.Items.Cast<Forms.ToolStripItem>().ToList()) { menu.Items.Remove(old); old.Dispose(); }
            var trouble = sampler.Trouble; var hot = trouble.Where(a => a.Hot).ToList(); var full = trouble.FirstOrDefault(a => a.ForMemory);
            var parts = new List<string>(); if (hot.Count > 0) parts.Add("Running hot: " + string.Join(", ", hot.Select(a => a.Name))); if (full != null) parts.Add("Filling your memory: " + full.Name);
            var state = new Forms.ToolStripMenuItem(parts.Count > 0 ? string.Join(" · ", parts) : sampler.Short ? "Short of memory, spread over many apps" : sampler.SystemShare > .3 ? "Busy, but it is Windows itself, not an app" : "Your PC is doing fine") { Enabled = trouble.Count > 0 };
            state.Click += (s, e) => ShowNow(); menu.Items.Add(state); menu.Items.Add(new Forms.ToolStripSeparator());
            var apps = sampler.Apps.Values.Where(a => sampler.IsApp(a.Key)).ToList();
            void Add(string title, IEnumerable<App> list, Func<App, string> value)
            {
                var l = list.Take(3).ToList(); if (l.Count == 0) return;
                menu.Items.Add(new Forms.ToolStripMenuItem(title) { Enabled = false, Font = new Font("Segoe UI Semibold", 8.5f) });
                foreach (var a in l)
                {
                    var i = new Forms.ToolStripMenuItem(a.Name.Length > 26 ? a.Name.Substring(0, 25) + "…" : a.Name) { ShortcutKeyDisplayString = "     " + value(a) }; var key = a.Key;
                    try { using (var ic = Icon.ExtractAssociatedIcon(key)) i.Image = ic.ToBitmap(); } catch (Exception) { }
                    i.Click += (s, e) => { var w = Native.Windows(true).FirstOrDefault(x => sampler.KeyOf(x.Pid) == key); if (w != null) { if (Native.IsMinimized(w.Handle)) Native.ShowWindow(w.Handle, 9); Native.SetForegroundWindow(w.Handle); } };
                    menu.Items.Add(i);
                }
                menu.Items.Add(new Forms.ToolStripSeparator());
            }
            Add("Most memory", apps.OrderByDescending(a => a.Memory), a => { var (n, u) = Words.Size(a.Memory); return n + " " + u; });
            Add("Most processor", apps.Where(a => a.Cores / sampler.Threads >= .005).OrderByDescending(a => a.Cores), a => Percent(a) + "%");
            var login = new Forms.ToolStripMenuItem("Open when Windows starts") { Checked = Login.On }; login.Click += (s, e) => Login.On = !Login.On; menu.Items.Add(login);
            menu.Items.Add("Welcome to Ember…", null, (s, e) => Welcome.Open());
            menu.Items.Add("Buy me a coffee…", null, (s, e) => System.Diagnostics.Process.Start("https://yorben.me/coffee/"));
            menu.Items.Add(new Forms.ToolStripSeparator());
            menu.Items.Add("Quit Ember", null, (s, e) => app.Shutdown());
        }
        string Percent(App a) => Math.Round(Sampler.Clamp(a.Cores / sampler.Threads) * 100).ToString("0");
        sealed class Flat : Forms.ToolStripProfessionalRenderer
        {
            readonly bool dark; public Flat(bool dark) : base(new Colors(dark)) { this.dark = dark; RoundedEdges = false; }
            protected override void OnRenderItemText(Forms.ToolStripItemTextRenderEventArgs e) { e.TextColor = e.Item.Enabled && e.Text == e.Item.Text ? e.ToolStrip.ForeColor : dark ? Color.FromArgb(165, 163, 168) : Color.FromArgb(110, 110, 118); base.OnRenderItemText(e); }
            sealed class Colors : Forms.ProfessionalColorTable
            {
                readonly Color back, over, line; public Colors(bool d) { UseSystemColors = false; back = d ? Color.FromArgb(43, 43, 46) : Color.FromArgb(249, 249, 250); over = d ? Color.FromArgb(62, 62, 66) : Color.FromArgb(234, 234, 238); line = d ? Color.FromArgb(70, 70, 74) : Color.FromArgb(222, 222, 228); }
                public override Color ToolStripDropDownBackground => back; public override Color ImageMarginGradientBegin => back; public override Color ImageMarginGradientMiddle => back; public override Color ImageMarginGradientEnd => back;
                public override Color MenuItemSelected => over; public override Color MenuItemBorder => over; public override Color MenuBorder => line; public override Color SeparatorDark => line; public override Color SeparatorLight => back; public override Color CheckBackground => over; public override Color ButtonSelectedBorder => over;
            }
        }
        /// <summary>The icon near the clock: a little window, filled as high as the trouble is.</summary>
        [System.Runtime.InteropServices.DllImport("user32.dll")] static extern bool DestroyIcon(IntPtr h);
        void Mark(double level)
        {
            markLevel = level; bool light = false; try { light = (int)(Microsoft.Win32.Registry.GetValue(@"HKEY_CURRENT_USER\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize", "SystemUsesLightTheme", 0) ?? 0) == 1; } catch (Exception) { }
            int n = Math.Max(16, Forms.SystemInformation.SmallIconSize.Width); float k = n / 16f; var c = light ? Color.FromArgb(28, 28, 30) : Color.White;
            using (var b = new Bitmap(n, n)) using (var g = Graphics.FromImage(b)) using (var p = new Pen(c, 1.4f * k)) using (var shape = new System.Drawing.Drawing2D.GraphicsPath())
            {
                g.SmoothingMode = System.Drawing.Drawing2D.SmoothingMode.AntiAlias; var r = new RectangleF(1.2f * k, 2.2f * k, 13.6f * k, 11.6f * k); float d = 5.6f * k;
                shape.AddArc(r.X, r.Y, d, d, 180, 90); shape.AddArc(r.Right - d, r.Y, d, d, 270, 90); shape.AddArc(r.Right - d, r.Bottom - d, d, d, 0, 90); shape.AddArc(r.X, r.Bottom - d, d, d, 90, 90); shape.CloseFigure();
                float h = (float)(r.Height * (.22 + .7 * level)); g.SetClip(shape); using (var f = new SolidBrush(c)) g.FillRectangle(f, r.X, r.Bottom - h, r.Width, h); g.ResetClip(); g.DrawPath(p, shape);
                var handle = b.GetHicon(); var old = tray.Icon; using (var i = Icon.FromHandle(handle)) tray.Icon = (Icon)i.Clone(); DestroyIcon(handle); old?.Dispose();
            }
        }

        // ---- pointing at an app, once and briefly
        void Consider() { if (cardKey == null && !waiter.IsEnabled && Burning.Any(Fresh)) { waiter.Start(); TryNow(); } }
        void TryNow()
        {
            var a = cardKey == null ? Burning.FirstOrDefault(Fresh) : null;
            if (a == null) { waiter.Stop(); return; }
            // Not while your hands are busy, and not over a film, a game or a presentation.
            if (!fast && Native.IdleSeconds() < 2.5 || Native.FullScreen()) return;
            waiter.Stop(); told[a.Key] = DateTime.Now; Present(a.Key, 11, true, false);
        }
        /// <summary>Your own click in the menu: always answers at once, with the whole card, without the light.</summary>
        void ShowNow() { var a = sampler.Trouble.FirstOrDefault(); if (a == null) return; DropCard(); told[a.Key] = DateTime.Now; Present(a.Key, 30, false, true); }

        void Present(string key, double seconds, bool light, bool clock)
        {
            if (!sampler.Apps.TryGetValue(key, out var a)) return;
            cardKey = key; nearClock = clock; until = DateTime.Now.AddSeconds(seconds); look = "";
            card = new Card(Look.Icon(key)) { Opened = autoOpen || clock }; card.Quit = () => Ask(key); card.Leave = () => { leftAlone[key] = DateTime.Now.AddHours(1); DropCard(); };
            var mine = card; card.SizeChanged += (s, e) => { if (card == mine) MoveCard(); };
            FillCard(); card.Show(); card.Appear(); until = DateTime.Now.AddSeconds(seconds); Log($"shown {a.Name} {(a.ForMemory ? "memory" : "heat")} home {Home(key) != null}");
            if (light) Rise(a, false);
            Follow();
            if (autoQuit) After(5, () => Ask(key));
        }
        /// <summary>The front window of the app, if the spot where the label goes is really in sight.</summary>
        Win Home(string key)
        {
            if (nearClock) return null;
            var list = Native.Windows(); int i = list.FindIndex(w => string.Equals(sampler.KeyOf(w.Pid), key, StringComparison.OrdinalIgnoreCase)); if (i < 0) return null;
            var r = list[i].Rect; double k = Native.Scale(r); int mid = (r.Left + r.Right) / 2;
            var spot = new Box { Left = mid - (int)(90 * k), Right = mid + (int)(90 * k), Top = r.Bottom - (int)(40 * k), Bottom = r.Bottom - (int)(4 * k) };
            return list.Take(i).Any(w => w.Rect.Touches(spot)) ? null : list[i];
        }
        void Rise(App a, bool cooling)
        {
            var w = Home(a.Key); if (w == null || !System.Windows.SystemParameters.ClientAreaAnimation || swell != null && !cooling) return;
            swell?.End();
            var s = swell = new Swell(w.Rect, w.Handle, a.Level, a.ForMemory, cooling); s.Ended += () => { Log("light: " + s.Story); if (swell == s) swell = null; look = ""; };
            s.Show(); look = "";
        }

        /// <summary>While the label is up: keep it on its window, and take it away in time.</summary>
        void Follow()
        {
            follower.Stop(); if (cardKey == null || card == null) return;
            var key = cardKey; bool alive = sampler.Apps.ContainsKey(key) && (!asked.ContainsKey(key) || Native.Windows(true).Any(w => string.Equals(sampler.KeyOf(w.Pid), key, StringComparison.OrdinalIgnoreCase)));
            Native.GetCursorPos(out var p); var c = Native.Rect(card.Handle); double k = System.Windows.Media.VisualTreeHelper.GetDpi(card).DpiScaleX; int m = (int)(28 * k);
            if (card.Opened || p.X > c.Left + m && p.X < c.Right - m && p.Y > c.Top + m && p.Y < c.Bottom - m) { var t = DateTime.Now.AddSeconds(3); if (t > until) until = t; }     // you are reading it
            if (!alive || DateTime.Now > until && !asked.ContainsKey(key)) { if (!alive) swell?.Vanish(); DropCard(); return; }

            var home = Home(key); home_ = home;
            if (swell != null) { if (home != null && home.Handle == swell.Target) swell.Follow(home.Rect); else { Log("window gone from sight"); swell.Vanish(); } }
            MoveCard();
            var now = home == null ? "clock" : $"{home.Handle} {home.Rect.Left} {home.Rect.Top} {home.Rect.Right} {home.Rect.Bottom} {Native.GetWindow(home.Handle, 3)}";
            if (now != look)
            {
                look = now; movedAt = Now;
                if (home == null) Native.Topmost(card.Handle, true);
                else
                {
                    Native.Topmost(card.Handle, false);
                    var mine = new HashSet<IntPtr> { card.Handle }; if (swell != null && swell.Handle != IntPtr.Zero) mine.Add(swell.Handle);
                    Native.PutAbove(card.Handle, home.Handle, mine);
                    if (swell != null && swell.Handle != IntPtr.Zero) Native.Under(swell.Handle, card.Handle);
                    look = $"{home.Handle} {home.Rect.Left} {home.Rect.Top} {home.Rect.Right} {home.Rect.Bottom} {Native.GetWindow(home.Handle, 3)}";
                }
            }
            follower.Interval = TimeSpan.FromMilliseconds(Now - movedAt < .5 ? 8 : 120); follower.Start();
        }
        Win home_;
        /// <summary>On the bottom edge of the window, half out when there is room; else just inside. Without a window: above the clock.</summary>
        void MoveCard()
        {
            if (card == null || card.Handle == IntPtr.Zero) return;
            var c = Native.Rect(card.Handle); int x, y;
            if (home_ != null)
            {
                var r = home_.Rect; double k = Native.Scale(r); var work = Forms.Screen.FromRectangle(new Rectangle(r.Left, r.Top, r.Width, r.Height)).WorkingArea;
                x = (r.Left + r.Right) / 2 - c.Width / 2; y = Math.Min(r.Bottom + (int)(21 * k), work.Bottom - (int)(14 * k)) + (int)(32 * k) - c.Height;
            }
            else { var s = Forms.Screen.PrimaryScreen; double k = Native.Scale(new Box { Left = s.Bounds.Left, Top = s.Bounds.Top, Right = s.Bounds.Right, Bottom = s.Bounds.Bottom }); x = s.WorkingArea.Right - c.Width + (int)(12 * k); y = s.WorkingArea.Bottom - c.Height + (int)(16 * k); }
            if (c.Left != x || c.Top != y) Native.Move(card.Handle, x, y);
        }
        void DropCard() { follower.Stop(); cardKey = null; home_ = null; if (card != null) { Log("gone"); card.Leave_(); } card = null; }
        void FillCard()
        {
            if (card == null || cardKey == null || !sampler.Apps.TryGetValue(cardKey, out var a)) return;
            card.AppName = a.Name; card.ForMemory = a.ForMemory || card.Busy && card.ForMemory; card.Level = a.Level;
            if (asked.TryGetValue(a.Key, out bool still)) { card.Busy = true; card.Heading = still ? "Still open" : card.ForMemory ? "Making room" : "Cooling down"; card.Body = still ? "It may be asking you to save something, or it keeps running near the clock." : "Asking it to quit."; }
            else { card.Busy = false; card.Heading = a.ForMemory ? "Filling your memory" : "Running hot"; card.Body = Words.Text(a, sampler.Threads, sampler.Ram); }
            if (a.ForMemory) (card.Number, card.Unit) = Words.Size(a.Memory); else { card.Number = Percent(a); card.Unit = "%"; }
            card.Fill();
        }

        // ---- quitting: the same as closing its windows yourself. Never forced: the app may want to save.
        void Ask(string key)
        {
            if (asked.ContainsKey(key)) return;
            asked[key] = false; FillCard(); if (sampler.Apps.TryGetValue(key, out var a)) Rise(a, true); Follow();
            After(2.4, () =>
            {
                var mine = Native.Windows(true).Where(w => string.Equals(sampler.KeyOf(w.Pid), key, StringComparison.OrdinalIgnoreCase)).ToList();
                foreach (var w in mine) Native.PostMessage(w.Handle, Native.WM_CLOSE, IntPtr.Zero, IntPtr.Zero);
                sampler.Recover(); Log($"asked to quit, {mine.Count} windows");
            });
            After(6, () => { if (asked.ContainsKey(key)) { asked[key] = true; FillCard(); var t = DateTime.Now.AddSeconds(14); if (t > until) until = t; } });
            After(20, () => { asked.Remove(key); FillCard(); });
        }
        static void After(double seconds, Action f) { var t = new DispatcherTimer { Interval = TimeSpan.FromSeconds(seconds) }; t.Tick += (s, e) => { t.Stop(); f(); }; t.Start(); }
    }
}
