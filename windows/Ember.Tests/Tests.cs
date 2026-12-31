using System;
using System.Collections.Generic;
using System.Linq;
using Ember;

/// <summary>A pretend PC: processes with a load, a clock that jumps, and how full the memory is. Plus one look at the real one.</summary>
static class Tests
{
    sealed class P { public string Key; public double Cores, Gb, Cpu; }
    static Dictionary<int, P> pc; static double now; static int load; static Sampler s;
    const string Browser = @"C:\Apps\Browser.exe", Notes = @"C:\Apps\Notes.exe", Service = @"C:\Apps\Service.exe";

    static void Setup()
    {
        pc = new Dictionary<int, P> { [1] = new P { Key = Browser }, [2] = new P { Key = Browser }, [3] = new P { Key = Notes }, [4] = new P { Key = Service } }; now = 1000; load = 50;
        s = new Sampler { Threads = 8, Ram = 16e9, Clock = () => now, Load = () => load, Quittable = () => new HashSet<string> { Browser, Notes } };
        s.Read = () => pc.ToDictionary(e => e.Key, e => new Usage { Cpu = e.Value.Cpu, Memory = e.Value.Gb * 1e9, Start = 7, Key = e.Value.Key }); s.Tick();
    }
    static void Run(double seconds) { for (double t = 0; t < seconds; t += 2) { now += 2; foreach (var p in pc.Values) p.Cpu += p.Cores * 2; s.Tick(); } }
    static string Who => string.Join(",", s.Trouble.Select(a => a.Name + (a.ForMemory ? ":memory" : "")));
    static int failed;
    static void Is(object got, object want, string what) { bool ok = Equals(got, want); if (!ok) failed++; Console.WriteLine($"{(ok ? "ok  " : "FAIL")} {what}{(ok ? "" : $": got {got}, want {want}")}"); }

    static int Main()
    {
        Setup(); pc[1].Cores = 6; Run(8); pc[1].Cores = 0; Run(60); Is(Who, "", "a short burst is not heat");
        Setup(); pc[1].Cores = 6; Run(60); Is(Who, "Browser", "long work is heat"); pc[1].Cores = 0; Run(60); Is(Who, "", "and it cools down");
        Setup(); pc[1].Cores = 2; pc[2].Cores = 2; Run(60); Is(s.Apps[Browser].Cores, 4.0, "helpers count together"); Is(Who, "Browser", "and are one app");
        Setup(); pc[4].Cores = 7; Run(120); Is(Who, "", "a service is never blamed"); Is(s.SystemShare > .8, true, "but the menu knows Windows is busy");
        Setup(); pc[1].Gb = 9; load = 80; Run(120); Is(Who, "", "a full memory alone is fine");
        Setup(); pc[1].Gb = 4; pc[2].Gb = 4; pc[3].Gb = 2; load = 94; Run(6); Is(Who, "", "short for a moment is fine"); Run(10); Is(Who, "Browser:memory", "short of memory points at the biggest"); load = 60; Run(40); Is(Who, "", "until there is room again");
        Setup(); pc[1].Gb = .5; pc[3].Gb = .6; load = 95; Run(30); Is(Who, "", "nobody is blamed when no app is big");
        Setup(); pc[1].Gb = 8; pc[3].Gb = 2; load = 95; Run(14); Is(Who, "Browser:memory", "before quitting"); pc.Remove(1); pc.Remove(2); s.Recover(); Run(20); Is(Who, "", "after a quit the next app is left alone"); Run(40); Is(Who, "Notes:memory", "still short after a while: then it does count");
        Setup(); pc[1].Gb = 8; pc[1].Cores = 6; load = 95; Run(60); Is(Who, "Browser", "heat goes before memory");
        Is(Words.Size(4.8 * (1 << 30)).Item1, "4.8", "sizes"); Is(Words.Duration(400), "for 7 minutes", "durations");

        // the real machine: our own process must be there, with a believable amount of memory
        var all = Procs.All(); var me = System.Diagnostics.Process.GetCurrentProcess(); var w = System.Diagnostics.Stopwatch.StartNew(); Procs.All(); w.Stop();
        Is(all.ContainsKey(me.Id), true, "finds itself"); double mine = all[me.Id].Memory; Is(mine > 2e6 && mine < 3e8, true, $"own memory {mine / 1e6:0.0} MB");
        double busy = me.TotalProcessorTime.TotalSeconds; Is(Math.Abs(Procs.All()[me.Id].Cpu - busy) < .5, true, "own processor time agrees with Windows");
        Is(all[me.Id].Start == me.StartTime.ToFileTime(), true, "own start time agrees with Windows"); Is(w.ElapsedMilliseconds < 200, true, $"one look takes {w.ElapsedMilliseconds} ms, {all.Count} processes");
        Console.WriteLine(failed == 0 ? "all fine" : failed + " failed"); return failed;
    }
}
