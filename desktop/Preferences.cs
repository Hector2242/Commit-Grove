using System;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Runtime.InteropServices;
using System.Windows.Forms;

namespace CommitGrove
{
    internal sealed class Preferences
    {
        // The renderer draws on every refresh of the screen when it gets this value.
        internal const int MatchDisplay = 1000;
        internal static readonly int[] FrameRates = { MatchDisplay, 120, 90, 60, 30 };
        internal static readonly string[] LightingModes = { "local", "dawn", "morning", "day", "golden", "sunset", "night", "fast" };
        internal string Lighting = "local";
        internal static readonly string[] WeatherModes = { "auto", "clear", "wind", "rain", "storm", "snow" };
        internal string Weather = "auto";
        internal int Fps = MatchDisplay;
        internal bool BatterySaver = true;
        internal bool ChickCalls;
        internal string Display = "repeat";
        internal string Quality = "sharp";
        internal bool PauseFullscreen = true;
        readonly string path;
        readonly string shortcut;
        internal Preferences(string directory, string startup)
        {
            path = Path.Combine(directory, "wallpaper.ini");
            shortcut = Path.Combine(startup, "Commit Grove Wallpaper.lnk");
            if (!File.Exists(path)) return;
            string[] values = File.ReadAllLines(path);
            int cap;
            if (values.Length < 3 || !Int32.TryParse(values[1], out cap)) return;
            if (FrameRates.Contains(cap)) Fps = cap;
            if (values.Length >= 5) BatterySaver = values[4] != "off";
            if (values.Length >= 6 && LightingModes.Contains(values[5])) Lighting = values[5];
            ChickCalls = values.Length >= 7 && values[6] == "on";
            if (values.Length >= 8 && WeatherModes.Contains(values[7])) Weather = values[7];
            Display = values[0];
            PauseFullscreen = values[2] != "off";
            if (values.Length >= 4 && (values[3] == "classic" || values[3] == "native"))
                Quality = values[3];
        }

        internal void Save()
        {
            Directory.CreateDirectory(Path.GetDirectoryName(path));
            File.WriteAllLines(path, new[] { Display, Fps.ToString(), PauseFullscreen ? "on" : "off", Quality, BatterySaver ? "on" : "off", Lighting, ChickCalls ? "on" : "off", Weather });
        }

        internal int Limit(bool paused, bool fullscreen, bool battery)
        {
            if (paused || (PauseFullscreen && fullscreen)) return 0;
            return battery && BatterySaver ? Math.Min(Fps, 30) : Fps;
        }

        // A normal shortcut in the current user's Startup folder, only after
        // they select the tray option. Leave unrelated shortcuts alone.
        internal bool AtLogin { get { return File.Exists(shortcut); } }

        internal void SetAtLogin(bool enabled)
        {
            if (AtLogin == enabled) return;
            if (!enabled) { File.Delete(shortcut); return; }
            var type = Type.GetTypeFromProgID("WScript.Shell", true);
            dynamic shell = Activator.CreateInstance(type);
            dynamic link = shell.CreateShortcut(shortcut);
            try
            {
                link.TargetPath = Application.ExecutablePath;
                link.WorkingDirectory = Path.GetDirectoryName(Application.ExecutablePath);
                link.Arguments = "--startup";
                link.Description = "Start the Commit Grove wallpaper at sign-in";
                link.Save();
            }
            finally
            {
                Marshal.FinalReleaseComObject(link);
                Marshal.FinalReleaseComObject(shell);
            }
        }

        internal static string FindGodot(string project)
        {
            string configured = Environment.GetEnvironmentVariable("GODOT_EXE");
            if (File.Exists(configured)) return Path.GetFullPath(configured);
            string desktop = Environment.GetFolderPath(Environment.SpecialFolder.DesktopDirectory);
            foreach (string dir in new [] { project, desktop })
            {
                if (File.Exists(Path.Combine(dir, "Godot.exe"))) return Path.Combine(dir, "Godot.exe");
                if (!Directory.Exists(dir)) continue;
                string match = Directory.GetFiles(dir, "Godot_v4.*_win64.exe")
                    .OrderByDescending(name => FileVersionInfo.GetVersionInfo(name).FileMinorPart)
                    .ThenByDescending(name => name).FirstOrDefault();
                if (match != null) return match;
            }
            foreach (string dir in (Environment.GetEnvironmentVariable("PATH") ?? "").Split(';'))
                if (Path.IsPathRooted(dir) && File.Exists(Path.Combine(dir, "godot.exe")))
                    return Path.Combine(dir, "godot.exe");
            throw new FileNotFoundException("Set GODOT_EXE to the full path of Godot 4.7 or place Godot.exe next to the launcher.");
        }
    }
}
