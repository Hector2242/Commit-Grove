using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Drawing;
using System.IO;
using System.Linq;
using System.Runtime.InteropServices;
using System.Threading;
using System.Windows.Forms;

namespace CommitGrove
{
    internal static class WallpaperTests
    {
        static void Check(bool ok, string name)
        {
            if (!ok) throw new InvalidOperationException(name);
            Console.WriteLine("PASS  " + name);
        }

        [DllImport("user32.dll")]
        static extern IntPtr SendMessage(IntPtr window, uint msg, IntPtr w, IntPtr l);

        [DllImport("user32.dll")]
        static extern bool TrackPopupMenuEx(IntPtr menu, uint flags, int x, int y, IntPtr owner, IntPtr parameters);

        // Reproduce the old hidden-owner menu loop in a disposable child.
        // Signal readiness from *inside* TrackPopupMenuEx, after it took over.
        static int RunOldMenu(string directory)
        {
            using (var context = new ApplicationContext())
            using (var menu = new ContextMenu())
            using (var owner = new Form())
            using (var ready = new System.Windows.Forms.Timer { Interval = 60 })
            using (var timeout = new System.Windows.Forms.Timer { Interval = 5000 })
            {
                IntPtr window = owner.Handle;
                var item = menu.MenuItems.Add(" ");
                item.OwnerDraw = true;
                item.MeasureItem += delegate(object sender, MeasureItemEventArgs e) { e.ItemWidth = e.ItemHeight = 1; };
                bool tracking = false, returned = false;
                ready.Tick += delegate {
                    ready.Stop();
                    tracking = true;
                    File.WriteAllText(Path.Combine(directory, "menu-ready"), "ready");
                };
                timeout.Tick += delegate { Environment.Exit(3); };
                timeout.Start();
                owner.BeginInvoke((Action)delegate {
                    ready.Start();
                    TrackPopupMenuEx(menu.Handle, 2, -30000, -30000, window, IntPtr.Zero);
                    ready.Stop();
                    returned = true;
                    if (!tracking) context.ExitThread();
                });
                Application.Run(context);
                return tracking && returned ? 0 : 2;
            }
        }

        static void CheckMenuRestart(string directory)
        {
            if (!Path.GetFileName(directory).StartsWith("GroveCheck-") ||
                !String.Equals(directory, Environment.GetEnvironmentVariable("APPDATA"), StringComparison.OrdinalIgnoreCase))
                throw new InvalidOperationException("Run the tests in the isolated directory created by check.ps1.");
            string host = Path.Combine(directory, "CommitGrove.exe");
            File.Copy(Application.ExecutablePath, host);
            using (var old = Process.Start(new ProcessStartInfo(host, "--test-old-menu") {
                UseShellExecute = false, CreateNoWindow = true, WindowStyle = ProcessWindowStyle.Hidden
            }))
            {
                try
                {
                    var clock = Stopwatch.StartNew();
                    while (!File.Exists(Path.Combine(directory, "menu-ready")) && !old.HasExited &&
                        clock.ElapsedMilliseconds < 3000) Thread.Sleep(15);
                    Check(!old.HasExited && File.Exists(Path.Combine(directory, "menu-ready")),
                        "legacy tray entered its menu loop");
                    Check(RestartHelper.ClosePrevious() && old.WaitForExit(1000) && old.ExitCode == 0,
                        "restart cancels the legacy menu and permits a clean exit");
                }
                finally
                {
                    if (!old.HasExited) { old.Kill(); old.WaitForExit(2000); }
                }
            }
        }

        static void CheckTrayPanel()
        {
            int selected = -1;
            var preview = new TrayEntry("Preview day") { CustomDay = day => selected = day };
            preview.Children.Add(new TrayEntry("Day 200") { Run = delegate { selected = 200; } });
            var entries = new System.Collections.Generic.List<TrayEntry> { preview };
            using (var icon = GroveIcon.Make())
            using (var panel = new TrayPanel(icon, entries, -1, Screen.PrimaryScreen.WorkingArea.Location))
            {
                Check(Screen.PrimaryScreen.WorkingArea.Contains(panel.Bounds) && !panel.TopMost &&
                    panel.ControlBox && !panel.Modal, "tray panel is an ordinary closable window inside the work area");
                panel.Location = new Point(-20000, -20000);
                panel.Show();
                var rows = panel.Controls[0].Controls;
                rows.OfType<Button>().First().PerformClick();
                panel.Location = new Point(-20000, -20000);
                rows.OfType<Button>().First(b => b.Text == "Day 200").PerformClick();
                Check(!panel.Visible && selected == 200, "day selection dismisses panel");
                panel.Show();
                rows.OfType<NumericUpDown>().Single().Value = 165;
                panel.AcceptButton.PerformClick();
                Check(!panel.Visible && selected == 165, "custom day without a second dialog");
                panel.Show();
                SendMessage(panel.Handle, 0x0006, (IntPtr)1, IntPtr.Zero);
                SendMessage(panel.Handle, 0x0006, IntPtr.Zero, IntPtr.Zero); // WM_ACTIVATE / WA_INACTIVE
                Check(!panel.Visible, "panel dismisses when another app takes focus");
                panel.Show();
                var escape = Message.Create(panel.Handle, 0x0100, (IntPtr)Keys.Escape, IntPtr.Zero);
                panel.PreProcessMessage(ref escape);
                Check(!panel.Visible && selected == 165, "Escape dismisses panel without executing a command");
                panel.Show();
                panel.Close();
                Check(panel.IsDisposed, "X closes the panel without leaving a menu open");
            }
        }

        [STAThread]
        static int Main(string[] args)
        {
            try
            {
                Application.EnableVisualStyles();
                string sandbox = Path.GetDirectoryName(Application.ExecutablePath);
                if (args.Length == 1 && args[0] == "--test-old-menu") return RunOldMenu(sandbox);
                CheckMenuRestart(sandbox);
                CheckTrayPanel();
                var prefs = new Preferences(sandbox, sandbox);
                Check(!prefs.AtLogin && prefs.PauseFullscreen && prefs.Fps == Preferences.MatchDisplay, "opt-in startup, matched to the display");
                Check(prefs.Limit(false, true, false) == 0 && prefs.Limit(false, false, true) == 30, "fullscreen and battery");
                Check(prefs.Quality == "sharp", "default image quality");
                File.WriteAllLines(Path.Combine(sandbox, "wallpaper.ini"), new[] { "primary", "15", "off" });
                prefs = new Preferences(sandbox, sandbox);
                Check(prefs.Quality == "sharp" && prefs.Fps == Preferences.MatchDisplay && !prefs.PauseFullscreen &&
                    prefs.Display == "primary", "legacy caps migrate to the display rate while preserving display and pause preferences");
                Check(prefs.Lighting == "local", "existing users default to local time");
                Check(!prefs.ChickCalls, "chick audio is opt-in");
                Check(prefs.Weather == "auto", "older settings default to changing weather");
                foreach (string condition in Preferences.WeatherModes)
                {
                    prefs.Weather = condition;
                    prefs.Save();
                    prefs = new Preferences(sandbox, sandbox);
                    Check(prefs.Weather == condition, "weather preference " + condition);
                }
                prefs.ChickCalls = true;
                foreach (string mode in Preferences.LightingModes)
                {
                    prefs.Lighting = mode;
                    prefs.Save();
                    prefs = new Preferences(sandbox, sandbox);
                    Check(prefs.Lighting == mode, "lighting preference " + mode);
                }
                Check(prefs.ChickCalls, "chick audio survives lighting changes");
                prefs.Quality = "native";
                prefs.PauseFullscreen = false;
                foreach (int cap in Preferences.FrameRates.Reverse())
                {
                    prefs.Fps = cap;
                    prefs.Save();
                    prefs = new Preferences(sandbox, sandbox);
                    Check(prefs.Limit(false, false, false) == cap && prefs.Limit(false, false, true) == 30,
                        "saved frame cap and battery saver " + cap);
                }
                prefs.Fps = 120;
                prefs.BatterySaver = false;
                prefs.Display = "span";
                prefs.Save();
                prefs = new Preferences(sandbox, sandbox);
                Check(prefs.Quality == "native" && prefs.Display == "span" && prefs.Limit(false, true, true) == 120 && prefs.Limit(true, false, false) == 0,
                    "persisted settings, manual pause and fullscreen opt-out");
                prefs.SetAtLogin(true);
                Check(prefs.AtLogin, "created a test shortcut outside Startup");
                prefs.SetAtLogin(false);
                Check(!prefs.AtLogin, "removed test shortcut");
                using (var icon = GroveIcon.Make()) Check(icon.Width == 16, "notification icon");

                var left = new Rectangle(-1920, 0, 1920, 1080);
                var above = new Rectangle(0, -800, 1440, 2560);
                var screens = new[] { left, above };
                var repeat = new Layout(screens, false);
                var span = new Layout(screens, true);
                Check(repeat.Area == new Rectangle(-1920, -800, 3360, 2560) &&
                    repeat.Screens[0].SequenceEqual(new[] { 0, 800, 1920, 1080 }) &&
                    repeat.Screens[1].SequenceEqual(new[] { 1920, 0, 1440, 2560 }), "mixed monitors left and above primary");
                Check(span.Screens.Length == 1 && span.Screens[0].SequenceEqual(new[] { 0, 0, 3360, 2560 }), "span bounds");
                Check(Layout.Current("missing").Area == Screen.PrimaryScreen.Bounds, "fallback for disconnected screen");
                Check(Windows.Covers(left, left) && Windows.Covers(span.Area, above) &&
                    !Windows.Covers(new Rectangle(-1920, 0, 1920, 1040), left), "fullscreen and taskbar-sized exclusion");
                var open = new List<Rectangle> { new Rectangle(0, 0, 1920, 1040), new Rectangle(1920, 0, 1440, 2560) };
                Windows.Bury(open, new Rectangle(-8, -8, 1936, 1056));
                Check(open.Count == 1, "a maximized window hides the wallpaper on its own screen only");
                Windows.Bury(open, new Rectangle(1920, 0, 1440, 1200));
                Check(open.Count == 1, "a window over half a screen leaves the rest in sight");
                Windows.Bury(open, new Rectangle(1912, -8, 1456, 2576));
                Check(open.Count == 0, "nothing left to see with every screen covered");
                using (var app = new Form { StartPosition = FormStartPosition.Manual, ShowInTaskbar = false,
                    FormBorderStyle = FormBorderStyle.None, Bounds = Screen.PrimaryScreen.Bounds })
                {
                    Check(Windows.ClientCoversDisplay(app.Handle, Screen.AllScreens), "borderless fullscreen client area");
                    app.Height -= 48;
                    Check(!Windows.ClientCoversDisplay(app.Handle, Screen.AllScreens), "normal window resumes desktop");
                }
                if (args.Length > 0)
                {
                    var actual = new Layout(new[] { Screen.PrimaryScreen.Bounds }, false);
                    var mixed = new Layout(new[] { new Rectangle(0, 0, 960, 540), new Rectangle(960, 0, 960, 540),
                        new Rectangle(1920, 0, 540, 960) }, false);
                    RunRenderer(args[0], actual, true);
                    RunRenderer(args[0], mixed, false);
                    CheckComposition(args[0]);
                }
                return 0;
            }
            catch (Exception error)
            {
                Console.Error.WriteLine("FAIL  " + error);
                return 1;
            }
        }

        // Only create local windows. Never touch Explorer or the user's login folder.
        static void RunRenderer(string godot, Layout layout, bool raised)
        {
            using (var host = new Form { StartPosition = FormStartPosition.Manual, FormBorderStyle = FormBorderStyle.None,
                Bounds = layout.Area, ShowInTaskbar = false })
            using (var icons = new Panel { Dock = DockStyle.Fill })
            {
                host.Controls.Add(icons);
                var layer = new Windows.Layer { Parent = host.Handle, Icons = icons.Handle, Raised = raised };
                using (var r = new Renderer(godot, Path.GetFullPath("game"), layer, layout))
                {
                    var timeout = Stopwatch.StartNew();
                    while (r.Window == IntPtr.Zero && timeout.Elapsed.TotalSeconds < 32)
                    {
                        Pump();
                        if (!r.Check()) throw new Exception("Renderer did not attach");
                    }
                    Check(r.Window != IntPtr.Zero && Windows.Attached(r.Window, r.Target), "attached to isolated parent, raised=" + raised);
                    Check(raised ? r.Surface != null && Windows.CheckOrder(r.Surface.Handle, layer) &&
                        Windows.GetParent(r.Window) == r.Surface.Handle : r.Surface == null,
                        "separate layered host only on raised desktop");
                    Console.WriteLine("Renderer PID " + r.Child.Id);
                    foreach (int fps in new[] { 60, 0, 15, 90, 1000 })
                    {
                        r.SetLimit(fps);
                        WaitFor(r, 1300);
                        Check(Windows.Area(r.Window) == layout.Area, "renderer rectangle " + layout.Area);
                        r.Child.Refresh();
                        TimeSpan cpu = r.Child.TotalProcessorTime;
                        Stopwatch watch = Stopwatch.StartNew();
                        WaitFor(r, raised ? 3500 : 1300);
                        r.Child.Refresh();
                        double core = 100 * (r.Child.TotalProcessorTime - cpu).TotalSeconds / watch.Elapsed.TotalSeconds;
                        Console.WriteLine("MEASURE cap={0} core={1:F2}% machine={2:F3}% memory={3} MiB", fps,
                            core, core / Environment.ProcessorCount, r.Child.WorkingSet64 >> 20);
                    }
                }
            }
        }

        [DllImport("user32.dll")] static extern bool PrintWindow(IntPtr window, IntPtr destination, uint flags);

        sealed class TestDesktop : Form
        {
            protected override bool ShowWithoutActivation { get { return true; } }
        }

        // A running renderer can still be behind a solid desktop. Sample the
        // composite of our own offscreen form with a red background sibling.
        static void CheckComposition(string godot)
        {
            var bounds = new Rectangle(SystemInformation.VirtualScreen.Left - 600, 0, 480, 270);
            using (var host = new TestDesktop { StartPosition = FormStartPosition.Manual,
                FormBorderStyle = FormBorderStyle.None, Bounds = bounds, ShowInTaskbar = false })
            using (var icons = new Panel { Size = new Size(1, 1) })
            using (var background = new Panel { Dock = DockStyle.Fill, BackColor = Color.Red })
            {
                host.Controls.Add(icons);
                host.Controls.Add(background);
                host.Show();
                Pump();
                var layer = new Windows.Layer { Parent = host.Handle, Icons = icons.Handle, Raised = true,
                    Background = background.Handle };
                var layout = new Layout(new[] { Windows.Area(host.Handle) }, false);
                using (var renderer = new Renderer(godot, Path.GetFullPath("game"), layer, layout))
                {
                    var timeout = Stopwatch.StartNew();
                    while (renderer.Window == IntPtr.Zero && timeout.Elapsed.TotalSeconds < 32)
                    {
                        Pump();
                        if (!renderer.Check()) throw new Exception("Wallpaper surface did not attach");
                    }
                    Check(renderer.Window != IntPtr.Zero, "offscreen renderer started");
                    CheckPreview(renderer, "classic", 150, "day");
                    CheckPreview(renderer, "native", 200, "night");
                    foreach (string mode in new[] { "dawn", "morning", "golden", "sunset" })
                        CheckPreview(renderer, "native", 200, mode, true);
                    foreach (string weather in new[] { "rain", "wind", "snow", "storm", "clear", "auto" })
                        CheckPreview(renderer, "native", 200, "fast", false, weather);
                    CheckPreview(renderer, "sharp", 0, "fast");
                    CheckPreview(renderer, "sharp", -1, "local");
                    using (var bitmap = new Bitmap(bounds.Width, bounds.Height))
                    using (var graphics = Graphics.FromImage(bitmap))
                    {
                        IntPtr dc = graphics.GetHdc();
                        try { Check(PrintWindow(host.Handle, dc, 2), "captured the isolated desktop"); }
                        finally { graphics.ReleaseHdc(dc); }
                        var colors = new System.Collections.Generic.HashSet<int>();
                        for (int y = 1; y < bitmap.Height; y += 5)
                            for (int x = 1; x < bitmap.Width; x += 5)
                                colors.Add(bitmap.GetPixel(x, y).ToArgb());
                        Check(colors.Count > 100, "grove visible above a solid background");
                    }
                }
            }
        }

        // Loading a species for the first time can take longer than a fixed
        // delay. Wait for the scene to acknowledge each day before advancing.
        static void CheckPreview(Renderer renderer, string quality, int day, string lighting, bool lightingOnly = false, string weather = null)
        {
            string expected = weather != null ? "Wallpaper weather=" + weather : lightingOnly ? "Wallpaper lighting=" + lighting : "Wallpaper preview=" + day + " saved_day=0";
            int received = 0;
            DataReceivedEventHandler onOutput = delegate(object sender, DataReceivedEventArgs args) {
                if (args.Data == expected) Interlocked.Exchange(ref received, 1);
            };
            renderer.Child.OutputDataReceived += onOutput;
            try
            {
                var timeout = Stopwatch.StartNew();
                while (Volatile.Read(ref received) == 0 && timeout.Elapsed.TotalSeconds < 15)
                {
                    renderer.SetLimit(60, quality, day, lighting, weather ?? "auto");
                    WaitFor(renderer, 150);
                }
                Check(Volatile.Read(ref received) == 1, weather != null ? "live weather " + weather : lightingOnly ? "live lighting " + lighting : "preview " + day + " leaves save at zero");
                WaitFor(renderer, 350);
            }
            finally { renderer.Child.OutputDataReceived -= onOutput; }
        }

        static void Pump()
        {
            Thread.Sleep(50);
            Application.DoEvents();
        }

        static void WaitFor(Renderer r, int ms)
        {
            Stopwatch clock = Stopwatch.StartNew();
            while (clock.ElapsedMilliseconds < ms)
            {
                Pump();
                if (!r.Check()) throw new Exception("Renderer exited or lost its desktop parent");
            }
        }
    }
}
