using System;
using System.Collections.Generic;
using System.Runtime.InteropServices;
using System.Text;

namespace Ember
{
    [StructLayout(LayoutKind.Sequential)]
    public struct Box
    {
        public int Left, Top, Right, Bottom;
        public int Width => Right - Left;
        public int Height => Bottom - Top;
        public bool Same(Box o) => Left == o.Left && Top == o.Top && Right == o.Right && Bottom == o.Bottom;
        public bool Touches(Box o) => Left < o.Right && o.Left < Right && Top < o.Bottom && o.Top < Bottom;
    }

    public sealed class Win { public IntPtr Handle; public int Pid; public Box Rect; }

    /// <summary>The few things only Windows itself can tell. No administrator rights, no hooks.</summary>
    public static class Native
    {
        public delegate bool EnumProc(IntPtr h, IntPtr l);
        [DllImport("user32.dll")] static extern bool EnumWindows(EnumProc f, IntPtr l);
        [DllImport("user32.dll")] static extern bool EnumChildWindows(IntPtr p, EnumProc f, IntPtr l);
        [DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr h);
        [DllImport("user32.dll")] static extern bool IsIconic(IntPtr h);
        [DllImport("user32.dll")] static extern int GetWindowThreadProcessId(IntPtr h, out int pid);
        [DllImport("user32.dll")] static extern bool GetWindowRect(IntPtr h, out Box r);
        [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int GetClassName(IntPtr h, StringBuilder s, int n);
        [DllImport("user32.dll")] static extern int GetWindowTextLength(IntPtr h);
        [DllImport("user32.dll")] public static extern IntPtr GetWindow(IntPtr h, int cmd);
        [DllImport("user32.dll")] public static extern int GetWindowLong(IntPtr h, int i);
        [DllImport("user32.dll")] public static extern int SetWindowLong(IntPtr h, int i, int v);
        [DllImport("user32.dll")] public static extern bool SetWindowPos(IntPtr h, IntPtr after, int x, int y, int w, int hh, uint flags);
        [DllImport("user32.dll")] public static extern bool PostMessage(IntPtr h, int m, IntPtr w, IntPtr l);
        [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
        [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr h, int cmd);
        [DllImport("user32.dll")] public static extern bool GetCursorPos(out System.Drawing.Point p);
        [DllImport("user32.dll")] static extern IntPtr MonitorFromRect(ref Box r, int f);
        [DllImport("shcore.dll")] static extern int GetDpiForMonitor(IntPtr m, int kind, out uint x, out uint y);
        [DllImport("dwmapi.dll")] static extern int DwmGetWindowAttribute(IntPtr h, int a, out int v, int n);
        [DllImport("dwmapi.dll")] static extern int DwmGetWindowAttribute(IntPtr h, int a, out Box v, int n);
        [StructLayout(LayoutKind.Sequential)] struct LastInput { public int Size, Time; }
        [DllImport("user32.dll")] static extern bool GetLastInputInfo(ref LastInput i);
        [DllImport("shell32.dll")] static extern int SHQueryUserNotificationState(out int s);
        [StructLayout(LayoutKind.Sequential)] struct MemoryStatus { public int Length, Load; public ulong Total, Free, a, b, c, d, e; }
        [DllImport("kernel32.dll")] static extern bool GlobalMemoryStatusEx(ref MemoryStatus m);
        [DllImport("kernel32.dll")] static extern IntPtr OpenProcess(int access, bool inherit, int pid);
        [DllImport("kernel32.dll")] static extern bool CloseHandle(IntPtr h);
        [DllImport("kernel32.dll", CharSet = CharSet.Unicode)] static extern bool QueryFullProcessImageName(IntPtr h, int f, StringBuilder s, ref int n);
        [DllImport("ntdll.dll")] public static extern int NtQuerySystemInformation(int c, IntPtr b, int n, out int needed);

        public const int ExStyle = -20, Transparent = 0x20, ToolWindow = 0x80, NoActivate = 0x08000000, WM_CLOSE = 0x10;
        const int NoSizeMoveActivate = 0x0001 | 0x0002 | 0x0010;

        /// <summary>Visible windows of apps, front to back, with the edges you see (not the invisible border around them).</summary>
        public static List<Win> Windows(bool hidden = false)
        {
            int me = System.Diagnostics.Process.GetCurrentProcess().Id;
            var list = new List<Win>();
            EnumWindows((h, _) =>
            {
                if (!IsWindowVisible(h) || !hidden && IsIconic(h) || (GetWindowLong(h, ExStyle) & ToolWindow) != 0 || GetWindowTextLength(h) == 0) return true;
                if (DwmGetWindowAttribute(h, 14, out int cloaked, 4) == 0 && (hidden ? cloaked == 1 : cloaked != 0)) return true;   // another desktop, or a sleeping Store app
                var name = new StringBuilder(80); GetClassName(h, name, 80); var cls = name.ToString();
                if (cls == "Progman" || cls == "WorkerW" || cls == "Shell_TrayWnd") return true;
                if (DwmGetWindowAttribute(h, 9, out Box r, 16) != 0) GetWindowRect(h, out r);
                if (!hidden && (r.Width < 120 || r.Height < 60)) return true;
                GetWindowThreadProcessId(h, out int pid);
                if (cls == "ApplicationFrameWindow")   // a Store app: its frame belongs to Windows, the inside to the app
                    EnumChildWindows(h, (c, __) => { GetWindowThreadProcessId(c, out int p); if (p != pid) { pid = p; return false; } return true; }, IntPtr.Zero);
                if (pid != me) list.Add(new Win { Handle = h, Pid = pid, Rect = r });
                return true;
            }, IntPtr.Zero);
            return list;
        }

        public static Box Rect(IntPtr h) { GetWindowRect(h, out Box r); return r; }
        /// <summary>The edges you see, without the invisible border Windows puts around a window.</summary>
        public static Box Seen(IntPtr h) => DwmGetWindowAttribute(h, 9, out Box r, 16) == 0 ? r : Rect(h);
        public static double Scale(Box r) => GetDpiForMonitor(MonitorFromRect(ref r, 2), 0, out uint x, out _) == 0 ? x / 96.0 : 1;
        public static double IdleSeconds() { var i = new LastInput { Size = 8 }; return GetLastInputInfo(ref i) ? unchecked((uint)(Environment.TickCount - i.Time)) / 1000.0 : 99; }
        /// <summary>A game, a film or a presentation fills the screen.</summary>
        public static bool FullScreen() => SHQueryUserNotificationState(out int s) == 0 && (s == 2 || s == 3 || s == 4);
        public static (int Load, double Total) Memory() { var m = new MemoryStatus { Length = Marshal.SizeOf(typeof(MemoryStatus)) }; GlobalMemoryStatusEx(ref m); return (m.Load, m.Total); }
        public static string Path(int pid)
        {
            var h = OpenProcess(0x1000, false, pid);
            if (h == IntPtr.Zero) return null;
            try { var s = new StringBuilder(1024); int n = 1024; return QueryFullProcessImageName(h, 0, s, ref n) ? s.ToString() : null; }
            finally { CloseHandle(h); }
        }
        /// <summary>Puts our window right in front of another one, and nothing else.</summary>
        public static void PutAbove(IntPtr ours, IntPtr target, ICollection<IntPtr> mine)
        {
            var above = GetWindow(target, 3);
            while (above != IntPtr.Zero && (mine.Contains(above) || !IsWindowVisible(above))) { if (above == ours) return; above = GetWindow(above, 3); }
            bool top = above == IntPtr.Zero || (GetWindowLong(above, ExStyle) & 8) != 0;
            SetWindowPos(ours, top ? IntPtr.Zero : above, 0, 0, 0, 0, NoSizeMoveActivate);
        }
        /// <summary>Puts one of our windows directly under another of ours.</summary>
        public static void Under(IntPtr h, IntPtr upper) => SetWindowPos(h, upper, 0, 0, 0, 0, NoSizeMoveActivate);
        public static bool IsMinimized(IntPtr h) => IsIconic(h);
        public static void Topmost(IntPtr h, bool on) => SetWindowPos(h, new IntPtr(on ? -1 : -2), 0, 0, 0, 0, NoSizeMoveActivate);
        public static void Move(IntPtr h, int x, int y) => SetWindowPos(h, IntPtr.Zero, x, y, 0, 0, 0x0001 | 0x0004 | 0x0010);
        public static void Place(IntPtr h, Box r) => SetWindowPos(h, IntPtr.Zero, r.Left, r.Top, r.Width, r.Height, 0x0004 | 0x0010);
        public static void AddStyle(IntPtr h, int style) => SetWindowLong(h, ExStyle, GetWindowLong(h, ExStyle) | style);
    }
}
