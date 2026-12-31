using System;
using System.Collections.Generic;
using System.Linq;
using System.Threading;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Media;

/// <summary>A made-up browser that is busy or big on purpose, to try Ember on. Browser.exe [threads] [megabytes]</summary>
static class Toaster
{
    static readonly List<byte[]> held = new List<byte[]>();
    [STAThread] static void Main(string[] a)
    {
        for (int i = 0; i < int.Parse(a.ElementAtOrDefault(0) ?? "0"); i++) new Thread(() => { while (true) { } }) { IsBackground = true, Priority = ThreadPriority.BelowNormal }.Start();
        for (int i = 0; i < int.Parse(a.ElementAtOrDefault(1) ?? "0") / 64; i++) { var b = new byte[64 << 20]; for (int k = 0; k < b.Length; k += 4096) b[k] = 1; held.Add(b); }
        TextBlock T(string s, double size, double top, double alpha = 1) => new TextBlock { Text = s, FontSize = size, Margin = new Thickness(0, top, 0, 0), TextWrapping = TextWrapping.Wrap, FontFamily = new FontFamily("Segoe UI"), Opacity = alpha, LineHeight = size * 1.6 };
        var page = new StackPanel { Margin = new Thickness(200, 34, 200, 0) };
        page.Children.Add(new Border { CornerRadius = new CornerRadius(9), Background = new SolidColorBrush(Color.FromRgb(233, 236, 244)), Width = 420, Padding = new Thickness(14, 5, 14, 6), Child = new TextBlock { Text = "journal.example/deep-water", Opacity = .6, HorizontalAlignment = HorizontalAlignment.Center } });
        page.Children.Add(T("How deep water moves", 32, 22));
        page.Children.Add(T("Cold water sinks near the poles and creeps along the sea floor for a thousand years before it sees the light again. No wind drives it. It moves because it is a little heavier than the water beside it.", 15, 8, .7));
        page.Children.Add(T("Most of what we know comes from a few hundred bottles, lowered on a wire and hauled back by hand. Each one holds water from a single depth, and each depth has its own age.", 15, 12, .7));
        new Application().Run(new Window { Title = "How deep water moves", Width = 1180, Height = 720, Left = 370, Top = 110, WindowStartupLocation = WindowStartupLocation.Manual, Background = Brushes.White, Content = page });
    }
}
