using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Runtime.InteropServices;

namespace Ember
{
    public struct Usage { public double Cpu, Memory; public long Start; public string Key; }

    /// <summary>Processor time and memory per process, in one question to Windows. The numbers are the ones Task Manager shows.</summary>
    public static class Procs
    {
        struct Raw { public int Parent; public double Cpu, Memory; public long Start; public string Path; }
        static readonly Dictionary<(int, long), string> paths = new Dictionary<(int, long), string>();
        static readonly HashSet<string> shells = new HashSet<string>(StringComparer.OrdinalIgnoreCase) {
            "explorer.exe", "svchost.exe", "services.exe", "wininit.exe", "winlogon.exe", "userinit.exe", "sihost.exe", "taskhostw.exe", "dllhost.exe", "RuntimeBroker.exe", "ApplicationFrameHost.exe", "ShellExperienceHost.exe", "StartMenuExperienceHost.exe", "SearchHost.exe", "dwm.exe", "csrss.exe", "smss.exe", "lsass.exe", "Ember.exe" };
        public static bool IsShell(string path) => path == null || shells.Contains(System.IO.Path.GetFileName(path));

        public static unsafe Dictionary<int, Usage> All()
        {
            int size = 1 << 20; IntPtr buffer;
            while (true)
            {
                buffer = Marshal.AllocHGlobal(size);
                int status = Native.NtQuerySystemInformation(5, buffer, size, out int needed);
                if (status == 0) break;
                Marshal.FreeHGlobal(buffer);
                if (status != unchecked((int)0xC0000004)) return new Dictionary<int, Usage>();
                size = needed + (1 << 16);
            }
            var raw = new Dictionary<int, Raw>();
            try
            {
                // SYSTEM_PROCESS_INFORMATION: the offsets differ between 32 and 64 bit only after the name
                int w = IntPtr.Size, name = 56, id = name + (w == 8 ? 24 : 12), parent = id + w;
                for (byte* p = (byte*)buffer; ; p += *(int*)p)
                {
                    int pid = (int)*(IntPtr*)(p + id);
                    if (pid > 4)
                    {
                        long start = *(long*)(p + 32);
                        if (!paths.TryGetValue((pid, start), out var path)) paths[(pid, start)] = path = Native.Path(pid);
                        raw[pid] = new Raw { Parent = (int)*(IntPtr*)(p + parent), Memory = *(long*)(p + 8), Start = start, Cpu = (*(long*)(p + 40) + *(long*)(p + 48)) / 1e7, Path = path };
                    }
                    if (*(int*)p == 0) break;
                }
            }
            finally { Marshal.FreeHGlobal(buffer); }
            foreach (var k in paths.Keys.Where(k => !raw.TryGetValue(k.Item1, out var r) || r.Start != k.Item2).ToList()) paths.Remove(k);

            var windowed = new HashSet<int>(Native.Windows().Select(x => x.Pid));
            var all = new Dictionary<int, Usage>();
            foreach (var e in raw) all[e.Key] = new Usage { Cpu = e.Value.Cpu, Memory = e.Value.Memory, Start = e.Value.Start, Key = Owner(e.Key, raw, windowed) };
            return all;
        }
        /// <summary>A helper counts with the app that started it. A process with its own window is an app itself, like a game started by a launcher.</summary>
        static string Owner(int pid, Dictionary<int, Raw> raw, HashSet<int> windowed)
        {
            var me = raw[pid];
            for (int i = 0; i < 12; i++)
            {
                if (IsShell(me.Path)) return null;
                if (windowed.Contains(pid)) return me.Path;
                if (!raw.TryGetValue(me.Parent, out var up) || up.Start > me.Start || IsShell(up.Path)) return me.Path;
                pid = me.Parent; me = up;
            }
            return me.Path;
        }
    }

    public sealed class App
    {
        public string Key, Name;
        public double Heat, Cores, Memory, Weight;
        public bool Hot, Heavy;
        public double BusyFor;                                   // seconds
        /// <summary>Heat wins when an app is both: that is what you feel and hear.</summary>
        public bool ForMemory => Heavy && !Hot;
        public double Level => ForMemory ? Weight : Heat;
    }

    /// <summary>Turns raw counters into "which app is giving this PC a hard time, and since when".</summary>
    public sealed class Sampler
    {
        // Part of the whole processor at which an app starts to count, and at which it is blazing.
        const double Cold = 0.10, Blazing = 0.60, On = 0.12, Off = 0.05;
        public double Rise = 90, Fall = 12, PatienceOn = 10, PatienceOff = 30;
        public int Threads = Environment.ProcessorCount;
        public double Ram = Native.Memory().Total;

        // Where the numbers come from; the tests put their own PC here.
        public Func<Dictionary<int, Usage>> Read = Procs.All;
        public Func<int> Load = () => Native.Memory().Load;      // percent of the memory in use
        public Func<HashSet<string>> Quittable = () => new HashSet<string>();
        public Func<double> Clock = () => System.Diagnostics.Stopwatch.GetTimestamp() / (double)System.Diagnostics.Stopwatch.Frequency;

        public readonly Dictionary<string, App> Apps = new Dictionary<string, App>(StringComparer.OrdinalIgnoreCase);
        public bool Short { get; private set; }
        /// <summary>Part of the processor that goes to Windows itself and to services: nothing you can quit.</summary>
        public double SystemShare { get; private set; }
        Dictionary<int, Usage> last = new Dictionary<int, Usage>();
        HashSet<string> can = new HashSet<string>();
        /// <summary>Something with a window, that you could quit yourself.</summary>
        public bool IsApp(string key) => can.Contains(key);
        double lastTime = -1, shortFor, calmFor;

        public string KeyOf(int pid) => last.TryGetValue(pid, out var u) ? u.Key : null;
        /// <summary>After something quits, Windows needs a moment to recover. Don't point at the next app meanwhile.</summary>
        public void Recover() { Short = false; shortFor = -30; }

        public void Tick()
        {
            double now = Clock(), dt = now - lastTime; bool first = lastTime < 0; lastTime = now;
            var fresh = Read();
            var seen = new Dictionary<string, (double Cores, double Memory)>(StringComparer.OrdinalIgnoreCase);
            can = Quittable(); double system = 0;
            foreach (var e in fresh)
            {
                double cores = last.TryGetValue(e.Key, out var old) && old.Start == e.Value.Start && dt > 0 ? Math.Max(0, e.Value.Cpu - old.Cpu) / dt : 0;
                if (e.Value.Key == null || !can.Contains(e.Value.Key)) system += cores;
                if (e.Value.Key == null) continue;
                seen.TryGetValue(e.Value.Key, out var a);
                seen[e.Value.Key] = (a.Cores + cores, a.Memory + e.Value.Memory);
            }
            last = fresh; SystemShare = system / Threads;
            if (first) return;

            int load = Load();
            if (load >= 90) { shortFor += dt; calmFor = 0; }
            else { shortFor = Math.Min(0, shortFor + dt); if (load < 86) calmFor += dt; }
            if (shortFor >= PatienceOn) Short = true; else if (calmFor >= PatienceOff) Short = false;
            // One app at most: the biggest you can quit. It keeps its place unless another is clearly bigger.
            string heaviest = null;
            if (Short)
            {
                double least = Math.Max(1e9, Ram * 0.08), most = 0;
                foreach (var s in seen.Where(s => s.Value.Memory >= least && can.Contains(s.Key)))
                {
                    double size = s.Value.Memory * (Apps.TryGetValue(s.Key, out var a) && a.Heavy ? 1.15 : 1);
                    if (size > most) { most = size; heaviest = s.Key; }
                }
            }
            foreach (var gone in Apps.Keys.Where(k => !seen.ContainsKey(k)).ToList()) Apps.Remove(gone);
            foreach (var s in seen)
            {
                if (!Apps.TryGetValue(s.Key, out var a)) Apps[s.Key] = a = new App { Key = s.Key, Name = Names.Of(s.Key) };
                a.Cores = s.Value.Cores; a.Memory = s.Value.Memory;
                double target = Clamp((a.Cores / Threads - Cold) / (Blazing - Cold));
                a.Heat += (target - a.Heat) * (1 - Math.Exp(-dt / (target > a.Heat ? Rise : Fall)));
                if (target > 0) a.BusyFor += dt; else if (a.Heat < Off) a.BusyFor = 0;
                if (!can.Contains(a.Key)) a.Hot = false; else if (a.Heat > On) a.Hot = true; else if (a.Heat < Off) a.Hot = false;
                a.Heavy = string.Equals(a.Key, heaviest, StringComparison.OrdinalIgnoreCase);
                a.Weight += ((a.Heavy ? Clamp(0.25 + a.Memory / Ram) : 0) - a.Weight) * (1 - Math.Exp(-dt / 8));
            }
        }
        public static double Clamp(double v) => Math.Max(0, Math.Min(1, v));
        /// <summary>Everything worth showing: hot apps first, then the one that fills the memory.</summary>
        public List<App> Trouble => Apps.Values.Where(a => a.Hot).OrderByDescending(a => a.Heat).Concat(Apps.Values.Where(a => a.ForMemory)).ToList();
    }

    public static class Names
    {
        static readonly Dictionary<string, string> known = new Dictionary<string, string>();
        public static string Of(string path)
        {
            if (known.TryGetValue(path, out var n)) return n;
            try { n = System.Diagnostics.FileVersionInfo.GetVersionInfo(path).FileDescription; } catch (Exception) { }
            if (string.IsNullOrWhiteSpace(n) || n.Length > 32) n = Path.GetFileNameWithoutExtension(path);
            return known[path] = n.Trim();
        }
    }

    /// <summary>Plain language for what was measured. Never claims more than the numbers say.</summary>
    public static class Words
    {
        static readonly System.Globalization.CultureInfo En = System.Globalization.CultureInfo.InvariantCulture;
        public static string Duration(double s) { int m = (int)Math.Round(s / 60); return m < 1 ? "for less than a minute" : m == 1 ? "for a minute" : m < 90 ? $"for {m} minutes" : $"for {Math.Round(m / 60.0)} hours"; }
        public static string Share(double s) => s >= .85 ? "nearly all of your processor" : s >= .6 ? "most of your processor" : s >= .42 ? "about half of your processor" : s >= .28 ? "about a third of your processor" : s >= .2 ? "about a quarter of your processor" : $"{Math.Max(1, Math.Round(s * 100))}% of your processor";
        public static (string, string) Size(double b) { double gb = b / (1 << 30); return gb >= 1 ? (gb.ToString("0.0", En), "GB") : ((b / (1 << 20)).ToString("0", En), "MB"); }
        public static string Text(App a, int threads, double ram)
        {
            var (n, u) = Size(a.Memory);
            if (a.ForMemory) return $"Your PC is short of memory and this app holds the most: {n} of {Math.Round(ram / (1 << 30))} GB. Closing windows in it, or quitting it, makes room.";
            var t = $"It has been using {Share(a.Cores / threads)} {Duration(a.BusyFor)}. If your PC gets warm or loud, this is the likely reason.";
            return a.Heavy ? t + $" It also holds {n} {u} of memory, while your PC is short of it." : t;
        }
    }
}
