using System;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Interop;
using System.Windows.Media;
using System.Windows.Media.Animation;
using System.Windows.Media.Effects;

namespace Ember
{
    public static class Ui
    {
        public static TextBlock Text(string s, double size, FontWeight weight, Color c, double alpha = 1) =>
            new TextBlock { Text = s, FontSize = size, FontWeight = weight, Foreground = Look.B(Look.Fade(c, alpha)), FontFamily = Look.Font, TextWrapping = TextWrapping.Wrap };
        /// <summary>A real button (so screen readers see one) that looks like whatever is inside it.</summary>
        public static Button Plain(UIElement inside, Action click, string name = null)
        {
            var t = new ControlTemplate(typeof(Button)); var c = new FrameworkElementFactory(typeof(ContentPresenter)); t.VisualTree = c;
            var b = new Button { Template = t, Content = inside, Cursor = Cursors.Hand, Focusable = true, HorizontalContentAlignment = HorizontalAlignment.Stretch };
            if (name != null) System.Windows.Automation.AutomationProperties.SetName(b, name);
            b.Click += (s, e) => click(); return b;
        }
        public static Button Pill(string text, Color back, Color ink, double side, Action click)
        {
            var label = Text(text, 13, FontWeights.SemiBold, ink); label.TextWrapping = TextWrapping.NoWrap; label.TextTrimming = TextTrimming.CharacterEllipsis;
            label.HorizontalAlignment = HorizontalAlignment.Center; label.VerticalAlignment = VerticalAlignment.Center;
            return Plain(new Border { Height = 36, CornerRadius = new CornerRadius(18), Background = Look.B(back), Padding = new Thickness(side, 0, side, 1), Child = label }, click, text);
        }
    }

    /// <summary>The label on the edge of the window; click it and it becomes the card.</summary>
    public sealed class Card : Window
    {
        public string AppName, Heading = "", Body = "", Number = "", Unit = ""; public double Level; public bool ForMemory, Busy, Opened;
        public Action Quit = () => { }, Leave = () => { };
        public IntPtr Handle { get; private set; }
        readonly ImageSource icon; string look; TextBlock number, body; Border fill; const double Bar = 284;

        public Card(ImageSource icon)
        {
            this.icon = icon; WindowStyle = WindowStyle.None; AllowsTransparency = true; Background = null; ShowInTaskbar = false; ShowActivated = false; Title = "Ember";
            ResizeMode = ResizeMode.NoResize; SizeToContent = SizeToContent.WidthAndHeight; WindowStartupLocation = WindowStartupLocation.Manual; Left = -5000; Top = -5000;
            UseLayoutRounding = true; Opacity = 1;
            SourceInitialized += (s, e) => { Handle = new WindowInteropHelper(this).Handle; Native.AddStyle(Handle, Native.ToolWindow | Native.NoActivate); };
        }
        /// <summary>Draws again only when something other than a number changed.</summary>
        public void Fill()
        {
            var now = $"{AppName}|{Heading}|{Busy}|{Opened}|{ForMemory}|{Look.Dark}";
            if (now != look) { look = now; Build(); }
            if (number != null) number.Text = Number; if (body != null) body.Text = Body;
            if (fill != null) fill.BeginAnimation(WidthProperty, new DoubleAnimation(Math.Max(26, Bar * (Busy ? .06 : Level)), TimeSpan.FromSeconds(1.2)) { EasingFunction = new CubicEase { EasingMode = EasingMode.EaseOut } });
        }
        BurningIcon burning;
        void Build()
        {
            Color ink = Look.Ink, paper = Look.Paper; bool open = Opened; number = body = null; fill = null;
            var stack = new StackPanel();
            var row = new DockPanel { LastChildFill = true, Background = Brushes.Transparent, Margin = open ? new Thickness(18, 20, 18, 14) : new Thickness(14, 9, 16, 7) };
            if (burning?.Parent is Panel old) old.Children.Remove(burning);
            if (burning == null) burning = new BurningIcon { Icon = icon };
            burning.Size = open ? 38 : 26; burning.Memory = ForMemory; burning.Out = Busy; burning.VerticalAlignment = VerticalAlignment.Center; burning.InvalidateMeasure();
            DockPanel.SetDock(burning, Dock.Left); row.Children.Add(burning);
            if (!Busy)
            {
                var figure = new StackPanel { Orientation = Orientation.Horizontal, VerticalAlignment = VerticalAlignment.Center, Margin = new Thickness(open ? 10 : 8, 0, 0, 0) };
                number = Ui.Text(Number, open ? 24 : 13, open ? FontWeights.Medium : FontWeights.Normal, ink, open ? 1 : .75); number.VerticalAlignment = VerticalAlignment.Bottom;
                var unit = Ui.Text(Unit, open ? 13 : 12, FontWeights.Normal, ink, .5); unit.VerticalAlignment = VerticalAlignment.Bottom; unit.Margin = new Thickness(3, 0, 0, open ? 3.5 : .5);
                figure.Children.Add(number); figure.Children.Add(unit); DockPanel.SetDock(figure, Dock.Right); row.Children.Add(figure);
            }
            else if (!open) { var s = Ui.Text(Heading, 13, FontWeights.Normal, ink, .6); s.Margin = new Thickness(8, 0, 0, 0); s.VerticalAlignment = VerticalAlignment.Center; DockPanel.SetDock(s, Dock.Right); row.Children.Add(s); }
            var names = new StackPanel { VerticalAlignment = VerticalAlignment.Center, Margin = new Thickness(open ? 13 : 10, 0, 0, 0) };
            var name = Ui.Text(AppName, open ? 16 : 13, FontWeights.SemiBold, ink); name.TextWrapping = TextWrapping.NoWrap; name.TextTrimming = TextTrimming.CharacterEllipsis; names.Children.Add(name);
            if (open) names.Children.Add(Ui.Text(Heading, 12.5, FontWeights.Normal, ink, .6));
            row.Children.Add(names);
            stack.Children.Add(Ui.Plain(row, () => { Opened = !Opened; Fill(); }, $"{AppName}, {Heading}, {Number} {Unit}"));
            if (open)
            {
                var inside = new StackPanel { Margin = new Thickness(16, 0, 16, 16) };
                var bar = new Grid { Height = 26, Width = Bar, Margin = new Thickness(0, 0, 0, 14) };
                bar.Children.Add(new Border { CornerRadius = new CornerRadius(13), Background = Look.B(Look.Fade(ink, .07)) });
                fill = new Border { CornerRadius = new CornerRadius(13), Width = Math.Max(26, Bar * Level), HorizontalAlignment = HorizontalAlignment.Left, Background = Look.Line(Busy ? Look.GaugeCold : ForMemory ? Look.GaugeFull : Look.Gauge),
                    Child = new Border { Width = 20, Height = 20, CornerRadius = new CornerRadius(10), Background = Brushes.White, HorizontalAlignment = HorizontalAlignment.Right, Margin = new Thickness(3), Effect = new DropShadowEffect { BlurRadius = 4, ShadowDepth = 1, Opacity = .18, Direction = 270 } } };
                bar.Children.Add(fill); inside.Children.Add(bar);
                body = Ui.Text(Body, 13, FontWeights.Normal, ink, .72); body.LineHeight = 19; body.Width = Bar; inside.Children.Add(body);
                if (!Busy)
                {
                    var buttons = new DockPanel { Margin = new Thickness(0, 14, 0, 0) };
                    var not = Ui.Pill("Not now", Look.Fade(ink, .08), ink, 18, () => Leave()); not.Margin = new Thickness(8, 0, 0, 0); not.ToolTip = $"Leave {AppName} alone for an hour"; DockPanel.SetDock(not, Dock.Right);
                    buttons.Children.Add(not); buttons.Children.Add(Ui.Pill($"Quit {AppName}", ink, paper, 14, () => Quit())); inside.Children.Add(buttons);
                }
                stack.Children.Add(inside);
            }
            double round = open ? 24 : 21; bool dark = Look.Dark;
            var g = new Grid { Margin = new Thickness(28, 22, 28, 32) };
            // the shadow has its own shape, so the flames don't make Windows draw it again
            g.Children.Add(new Border { CornerRadius = new CornerRadius(round), Background = Look.B(paper), Effect = new DropShadowEffect { BlurRadius = 24, ShadowDepth = 6, Direction = 270, Color = Look.C(.25, .08, .04), Opacity = dark ? .5 : .24 } });
            var rim = new LinearGradientBrush(Look.Fade(Colors.White, dark ? .16 : .9), Look.Fade(Colors.White, dark ? .05 : .3), 90);
            g.Children.Add(new Border { CornerRadius = new CornerRadius(round), Background = Look.B(paper), BorderThickness = new Thickness(1), BorderBrush = rim, Child = stack });
            if (open) g.Width = 316 + 2; else g.MaxWidth = 320;
            Content = g;
        }
        public void Appear() { BeginAnimation(OpacityProperty, new DoubleAnimation(0, 1, TimeSpan.FromSeconds(.35))); }
        public void Leave_() { var a = new DoubleAnimation(0, TimeSpan.FromSeconds(.3)); a.Completed += (s, e) => Close(); BeginAnimation(OpacityProperty, a); }
    }

    /// <summary>The first opening. Ember is silent most of the day, so this is where you see what it does: on this very window.</summary>
    public sealed class Welcome : Window
    {
        static Welcome shared; Swell swell;
        public static void Open() { if (shared == null) shared = new Welcome(); shared.Show(); if (shared.WindowState == WindowState.Minimized) shared.WindowState = WindowState.Normal; shared.Activate(); }
        Welcome()
        {
            Title = "Welcome to Ember"; Width = 496; SizeToContent = SizeToContent.Height; ResizeMode = ResizeMode.CanMinimize; WindowStartupLocation = WindowStartupLocation.CenterScreen; Icon = Look.Own; UseLayoutRounding = true;
            bool dark = Look.Dark; Color ink = Look.Ink;
            Background = dark ? new LinearGradientBrush(new GradientStopCollection { new GradientStop(Look.C(.20, .14, .15), 0), new GradientStop(Look.C(.11, .11, .15), .5), new GradientStop(Look.C(.10, .12, .20), 1) }, 45)
                              : new LinearGradientBrush(new GradientStopCollection { new GradientStop(Look.C(.99, .92, .87), 0), new GradientStop(Look.C(.95, .94, .97), .5), new GradientStop(Look.C(.86, .90, .99), 1) }, 45);
            var s = new StackPanel { Margin = new Thickness(34, 26, 34, 28) };
            TextBlock Mid(TextBlock t, double top) { t.HorizontalAlignment = HorizontalAlignment.Center; t.TextAlignment = TextAlignment.Center; t.Margin = new Thickness(0, top, 0, 0); return t; }
            var pic = new Image { Source = Look.Own, Width = 104, Height = 104 }; RenderOptions.SetBitmapScalingMode(pic, BitmapScalingMode.HighQuality); s.Children.Add(pic);
            s.Children.Add(Mid(Ui.Text("Ember", 38, FontWeights.Medium, ink), 2));
            s.Children.Add(Mid(Ui.Text("Shows which app is giving your PC a hard time.", 15, FontWeights.Normal, ink, .65), 2));
            var tiles = new Grid { Margin = new Thickness(0, 24, 0, 0) }; tiles.ColumnDefinitions.Add(new ColumnDefinition()); tiles.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(12) }); tiles.ColumnDefinitions.Add(new ColumnDefinition());
            tiles.Children.Add(Tile("Heat", "An app works your processor hard, and your PC gets warm.", false, 0, dark, ink)); tiles.Children.Add(Tile("Memory", "Your PC runs short of memory, and one app holds the most.", true, 2, dark, ink));
            s.Children.Add(tiles);
            var line = Mid(Ui.Text("Click one to see it on this window. The rest of the day Ember is quiet: it waits until your hands are still, shows up for a few seconds, and leaves. You find it near the clock.", 13, FontWeights.Normal, ink, .65), 20); line.LineHeight = 19; s.Children.Add(line);
            var foot = new DockPanel { Margin = new Thickness(0, 34, 0, 0), LastChildFill = false };
            var got = Ui.Pill("Got it", ink, Look.Dark ? Colors.Black : Colors.White, 24, Close); got.IsDefault = true; DockPanel.SetDock(got, Dock.Right); foot.Children.Add(got);
            var login = new CheckBox { Content = Ui.Text("Open when Windows starts", 13, FontWeights.Normal, ink), VerticalContentAlignment = VerticalAlignment.Center, VerticalAlignment = VerticalAlignment.Center, IsChecked = Login.On };
            login.Click += (a, b) => { Login.On = login.IsChecked == true; login.IsChecked = Login.On; }; foot.Children.Add(login);
            s.Children.Add(foot); Content = s;
            LocationChanged += (a, b) => Follow(); SizeChanged += (a, b) => Follow();
            Closed += (a, b) => { swell?.Vanish(); shared = null; };
            ContentRendered += (a, b) => Play(false);
        }
        IntPtr Handle => new WindowInteropHelper(this).Handle;
        Box Edges { get { var r = Native.Seen(Handle); return r; } }
        void Follow() { if (swell != null && IsLoaded) swell.Follow(Edges); }
        void Play(bool memory)
        {
            if (!SystemParameters.ClientAreaAnimation) return;
            swell?.End();
            var w = swell = new Swell(Edges, Handle, .8, memory, false) { Owner = this }; w.Ended += () => { if (swell == w) swell = null; }; w.Show();
        }
        Button Tile(string title, string text, bool memory, int column, bool dark, Color ink)
        {
            var s = new StackPanel();
            s.Children.Add(new Border { Width = 54, Height = 12, CornerRadius = new CornerRadius(6), HorizontalAlignment = HorizontalAlignment.Left, Margin = new Thickness(0, 0, 0, 10), Background = Look.Line(memory ? Look.GaugeFull : Look.Gauge) });
            s.Children.Add(Ui.Text(title, 15, FontWeights.SemiBold, ink)); var t = Ui.Text(text, 12.5, FontWeights.Normal, ink, .65); t.LineHeight = 17.5; t.Margin = new Thickness(0, 5, 0, 0); s.Children.Add(t);
            var b = Ui.Plain(new Border { Padding = new Thickness(16), MinHeight = 132, CornerRadius = new CornerRadius(20), Child = s, Background = Look.B(Look.Fade(Colors.White, dark ? .07 : .75)), BorderThickness = new Thickness(1), BorderBrush = Look.B(Look.Fade(Colors.White, dark ? .1 : .9)) }, () => Play(memory), $"{title}: show it on this window");
            Grid.SetColumn(b, column); return b;
        }
    }

#if STORE
    /// <summary>In the Store package Windows keeps the list itself, under Settings > Apps > Startup. Off until you switch it on.</summary>
    public static class Login
    {
        static T Wait<T>(Func<System.Threading.Tasks.Task<T>> f) => System.Threading.Tasks.Task.Run(f).GetAwaiter().GetResult();
        static Windows.ApplicationModel.StartupTask Task_ => Wait(() => Windows.ApplicationModel.StartupTask.GetAsync("EmberStartup").AsTask());
        static bool Yes(Windows.ApplicationModel.StartupTaskState s) => s == Windows.ApplicationModel.StartupTaskState.Enabled || s == Windows.ApplicationModel.StartupTaskState.EnabledByPolicy;
        public static bool On
        {
            get { try { return Yes(Task_.State); } catch (Exception) { return false; } }
            set
            {
                try
                {
                    var t = Task_; if (!value) { t.Disable(); return; }
                    // Switched off in Settings or Task Manager: then only you can switch it on again, there.
                    if (!Yes(Wait(() => t.RequestEnableAsync().AsTask()))) System.Diagnostics.Process.Start("ms-settings:startupapps");
                }
                catch (Exception) { }
            }
        }
    }
#else
    public static class Login
    {
        const string Key = @"Software\Microsoft\Windows\CurrentVersion\Run";
        static string Me => "\"" + System.Reflection.Assembly.GetExecutingAssembly().Location + "\" --login";
        public static bool On
        {
            get { using (var k = Microsoft.Win32.Registry.CurrentUser.OpenSubKey(Key)) return k?.GetValue("Ember") != null; }
            set { using (var k = Microsoft.Win32.Registry.CurrentUser.CreateSubKey(Key)) if (value) k.SetValue("Ember", Me); else k.DeleteValue("Ember", false); }
        }
    }
#endif
}
