using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Drawing;
using System.IO;
using System.Threading;
using System.Windows.Forms;
using Microsoft.Win32;

namespace CommitGrove
{
    // Keep the Windows lifecycle here. The game remains a standalone Godot
    // project and never needs a second process to edit or test the scene.
    internal sealed class Tray : ApplicationContext
    {
        readonly string game, godot;
        readonly Preferences options;
        readonly NotifyIcon icon = new NotifyIcon();
        readonly EventWaitHandle restartRequest = RestartHelper.Listen();
        TrayPanel panel;
        readonly System.Windows.Forms.Timer timer = new System.Windows.Forms.Timer { Interval = 500 };
        readonly Control dispatcher = new Control();
        Renderer renderer;
        Process controls;
        bool manual, locked, sleeping, fullscreen, stopped, busy, disposed;
        int attempts;
        // Session only. The next launch always shows the saved grove.
        int previewDay = -1;
        long nextAttempt, stableAt;
        readonly Stopwatch clock = Stopwatch.StartNew();

        [STAThread]
        static void Main(string[] args)
        {
            Application.EnableVisualStyles();
            if (args.Length == 1 && args[0] == "--close-for-restart")
            {
                Environment.ExitCode = RestartHelper.ClosePrevious() ? 0 : 1;
                return;
            }
            bool first;
            using (var mutex = new Mutex(true, @"Local\CommitGrove.Wallpaper", out first))
            {
                if (!first)
                {
                    if (args.Length == 0) MessageBox.Show("Commit Grove is running. Use its icon in the notification area.", "Commit Grove");
                    return;
                }
                try
                {
                    string project = Path.GetFullPath(Path.Combine(AppDomain.CurrentDomain.BaseDirectory, @"..\.."));
                    string game = Path.Combine(project, "game");
                    if (!File.Exists(Path.Combine(game, "desktop.tscn")))
                        throw new FileNotFoundException("Keep the launcher in the project's desktop\\bin folder.");
                    string godot = Preferences.FindGodot(project);
                    if (!Directory.Exists(Path.Combine(game, ".godot", "imported")))
                        Import(godot, game);
                    using (var tray = new Tray(game, godot, args.Length == 0)) Application.Run(tray);
                }
                catch (Exception e) { MessageBox.Show(e.Message, "Commit Grove", MessageBoxButtons.OK, MessageBoxIcon.Error); }
                finally { mutex.ReleaseMutex(); }
            }
        }

        static void Import(string godot, string game)
        {
            var start = new ProcessStartInfo(godot, "--headless --path \"" + game + "\" --import");
            start.UseShellExecute = false;
            start.CreateNoWindow = true;
            start.WindowStyle = ProcessWindowStyle.Hidden;
            using (var process = Process.Start(start))
            {
                process.WaitForExit();
                if (process.ExitCode != 0) throw new InvalidOperationException("Import failed. Open game/project.godot in Godot first.");
            }
        }

        bool reportStart;

        internal Tray(string game, string godot, bool interactive = false)
        {
            reportStart = interactive;
            this.game = game;
            this.godot = godot;
            options = new Preferences(Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),
                "Commit Grove"), Environment.GetFolderPath(Environment.SpecialFolder.Startup));
            dispatcher.CreateControl();
            icon.Text = "Commit Grove - starting";
            icon.Icon = GroveIcon.Make();
            icon.MouseUp += delegate(object sender, MouseEventArgs e) {
                if (e.Button == MouseButtons.Right) ShowPanel(Cursor.Position);
            };
            icon.MouseDoubleClick += delegate(object sender, MouseEventArgs e) {
                if (e.Button == MouseButtons.Left) Post(OpenControls);
            };
            icon.Visible = true;
            SystemEvents.DisplaySettingsChanged += DisplayChanged;
            SystemEvents.SessionSwitch += SessionChanged;
            SystemEvents.PowerModeChanged += PowerChanged;
            timer.Tick += delegate { Tick(); };
            timer.Start();
        }

        void ShowPanel(Point at)
        {
            if (disposed || busy) return;
            if (panel != null) panel.Dispose();
            panel = new TrayPanel(icon.Icon, BuildMenu(), previewDay, at);
            panel.Show();
            panel.Activate();
        }

        void Post(Action action)
        {
            if (!disposed && dispatcher.IsHandleCreated && !dispatcher.IsDisposed)
                dispatcher.BeginInvoke(action);
        }

        void DisplayChanged(object source, EventArgs args)
        {
            Post(delegate { Restart(1000); });
        }

        void SessionChanged(object source, SessionSwitchEventArgs args)
        {
            Post(delegate {
                if (args.Reason == SessionSwitchReason.SessionLock || args.Reason == SessionSwitchReason.RemoteDisconnect)
                    locked = true;
                else if (args.Reason == SessionSwitchReason.SessionUnlock || args.Reason == SessionSwitchReason.RemoteConnect)
                    locked = false;
            });
        }

        void PowerChanged(object source, PowerModeChangedEventArgs args)
        {
            Post(delegate {
                if (args.Mode == PowerModes.Suspend) sleeping = true;
                if (args.Mode == PowerModes.Resume) sleeping = false;
            });
        }

        TrayEntry Item(string title, bool check, Action action)
        {
            return new TrayEntry(title) { Checked = check, Run = delegate { Post(action); } };
        }

        void SelectDisplay(TrayEntry parent, string title, string mode)
        {
            parent.Children.Add(Item(title, options.Display == mode, delegate {
                options.Display = mode;
                Save();
                Restart(0);
            }));
        }

        void AddQuality(TrayEntry parent, string title, string quality)
        {
            parent.Children.Add(Item(title, options.Quality == quality, delegate {
                options.Quality = quality;
                Save();
            }));
        }

        TrayEntry PreviewMenu()
        {
            var preview = new TrayEntry("Preview day") { Enabled = controls == null };
            preview.Children.Add(Item("Saved grove", previewDay == -1, delegate { previewDay = -1; }));
            preview.Children.Add(new TrayEntry("-"));
            foreach (int day in new[] { 0, 1, 7, 14, 20, 24, 28, 30, 32, 34, 38, 45, 60, 70, 90, 110, 130, 145, 150, 160, 180, 200, 220, 240, 260, 280, 300, 320, 340, 365, 370, 385, 400 })
            {
                int value = day;
                string title = "Day " + value;
                if (value == 0) title += " - Dry land";
                if (value == 1) title += " - First grass";
                if (value == 7) title += " - Sprouts";
                if (value == 14) title += " - Wildflowers";
                if (value == 20) title += " - Bluebird arrives";
                if (value == 24) title += " - Nest building";
                if (value == 28) title += " - Eggs";
                if (value == 30) title += " - Glade and eggshells";
                if (value == 32) title += " - Hatching";
                if (value == 34) title += " - Chicks";
                if (value == 38) title += " - First flight";
                if (value == 45) title += " - Meadow pollinators";
                if (value == 60) title += " - Ridge birds";
                if (value == 70) title += " - Frogs";
                if (value == 90) title += " - Meadow foragers";
                if (value == 110) title += " - Fish schools";
                if (value == 130) title += " - Ducks and lilies";
                if (value == 145) title += " - Salmon run";
                if (value == 180) title += " - Mountain goats";
                if (value == 260) title += " - Eagle";
                if (value == 300) title += " - Elk";
                if (value == 160) title += " - Bear";
                if (value == 200) title += " - Deer";
                if (value == 220) title += " - Owl at night";
                if (value == 240) title += " - Raccoon and bats";
                if (value == 280) title += " - Wolf";
                if (value == 320) title += " - Wildlife families";
                if (value == 340) title += " - Seasonal flocks";
                if (value == 365) title += " - Ancient Grove";
                if (value == 370) title += " - Brook irises";
                if (value == 385) title += " - Woodland daisies";
                if (value == 400) title += " - Clover glade";
                preview.Children.Add(Item(title, previewDay == value, delegate { previewDay = value; }));
            }
            preview.Children.Add(new TrayEntry("-"));
            preview.CustomDay = delegate(int value) { previewDay = value; };
            return preview;
        }

        List<TrayEntry> BuildMenu()
        {
            var menu = new List<TrayEntry>();
            var open = Item("Open grove settings", false, OpenControls);
            open.Enabled = controls == null;
            menu.Add(open);
            var journal = Item("Wildlife journal", false, delegate { OpenControls(true); });
            journal.Enabled = controls == null;
            menu.Add(journal);
            menu.Add(PreviewMenu());
            if (stopped) menu.Add(Item("Retry desktop attachment", false, delegate { Restart(0); }));
            menu.Add(Item("Pause wallpaper", manual, delegate { manual = !manual; }));
            menu.Add(Item("Pause for fullscreen apps", options.PauseFullscreen, delegate {
                options.PauseFullscreen = !options.PauseFullscreen;
                Save();
            }));
            var layout = new TrayEntry("Displays");
            SelectDisplay(layout, "Repeat on each display", "repeat");
            SelectDisplay(layout, "Span all displays", "span");
            SelectDisplay(layout, "Primary display only", "primary");
            foreach (var screen in Screen.AllScreens)
                SelectDisplay(layout, screen.DeviceName.Replace(@"\\.\", "") + "   " + screen.Bounds.Width + " x " +
                    screen.Bounds.Height, screen.DeviceName);
            menu.Add(layout);
            var rates = new TrayEntry("Frame rate");
            foreach (int rate in Preferences.FrameRates)
            {
                int value = rate;
                rates.Children.Add(Item(RateName(rate), options.Fps == rate, delegate { options.Fps = value; Save(); }));
            }
            rates.Children.Add(new TrayEntry("-"));
            rates.Children.Add(Item("Limit to 30 FPS on battery", options.BatterySaver, delegate {
                options.BatterySaver = !options.BatterySaver;
                Save();
            }));
            menu.Add(rates);
            var clock = new TrayEntry("Lighting");
            var labels = new[] { "Local time", "Sunrise   5-7 AM", "Morning   7-11 AM", "Midday   11 AM-4 PM",
                "Golden hour   4-7 PM", "Sunset   7-9 PM", "Night   9 PM-5 AM", "Full cycle in 2 minutes" };
            for (int i = 0; i < Preferences.LightingModes.Length; i++)
            {
                string mode = Preferences.LightingModes[i];
                clock.Children.Add(Item(labels[i], options.Lighting == mode, delegate {
                    options.Lighting = mode;
                    Save();
                }));
            }
            menu.Add(clock);
            var weather = new TrayEntry("Weather");
            var conditions = new[] { "Changing weather", "Clear", "Gusts", "Rain", "Thunderstorm", "Snow" };
            for (int i = 0; i < Preferences.WeatherModes.Length; i++)
            {
                string mode = Preferences.WeatherModes[i];
                weather.Children.Add(Item(conditions[i], options.Weather == mode, delegate {
                    options.Weather = mode;
                    Save();
                }));
            }
            menu.Add(weather);
            var quality = new TrayEntry("Image quality");
            AddQuality(quality, "Classic - large pixels", "classic");
            AddQuality(quality, "Sharp - fine pixels", "sharp");
            AddQuality(quality, "Native resolution", "native");
            menu.Add(quality);
            menu.Add(Item("Chick calls", options.ChickCalls, delegate {
                options.ChickCalls = !options.ChickCalls;
                Save();
                // Start an audio device only when the user opts in.
                Restart(0);
            }));
            menu.Add(Item("Start with Windows", options.AtLogin, delegate {
                try { options.SetAtLogin(!options.AtLogin); }
                catch (Exception e) { Warn(e.Message); }
            }));
            menu.Add(new TrayEntry("-"));
            menu.Add(Item("Quit wallpaper", false, ExitThread));
            return menu;
        }

        static string RateName(int rate)
        {
            return rate == Preferences.MatchDisplay ? "Match the display (smoothest)" : "About " + rate + " FPS";
        }

        void Save()
        {
            try { options.Save(); }
            catch (Exception e) { Warn(e.Message); }
        }

        void Warn(string message)
        {
            icon.ShowBalloonTip(6000, "Commit Grove", message, ToolTipIcon.Warning);
        }

        void OpenControls()
        {
            OpenControls(false);
        }

        void OpenControls(bool journal)
        {
            if (controls != null || busy) return;
            try
            {
                StopRenderer();
                previewDay = -1;
                controls = Process.Start(new ProcessStartInfo(godot, "--path \"" + game + "\" -- --lighting=" + options.Lighting +
                    (journal ? " --wildlife-journal" : "") + (options.ChickCalls ? " --chick-calls" : "")) {
                    UseShellExecute = false, WorkingDirectory = game
                });
                icon.Text = "Commit Grove - close the settings window to resume";
            }
            catch (Exception e) { Warn(e.Message); }
        }

        void StopRenderer()
        {
            var old = renderer;
            renderer = null;
            if (old != null) old.Dispose();
        }

        void Restart(int delay)
        {
            StopRenderer();
            attempts = 0;
            stopped = false;
            nextAttempt = clock.ElapsedMilliseconds + delay;
        }

        void Retry(string reason, bool denied = false)
        {
            StopRenderer();
            timer.Interval = 500;
            attempts++;
            if (denied || attempts >= 5)
            {
                stopped = true;
                icon.Text = denied ? "Commit Grove - desktop access denied (5), right-click to retry"
                    : "Commit Grove - desktop unavailable, right-click to retry";
                if (reportStart)
                {
                    reportStart = false;
                    MessageBox.Show(reason + "\n\nThe wallpaper did not start. Your regular background is unchanged.",
                        "Commit Grove", MessageBoxButtons.OK, MessageBoxIcon.Warning);
                }
                else Warn(reason);
            }
            nextAttempt = clock.ElapsedMilliseconds + Math.Min(8000, attempts * 1500);
        }

        void Tick()
        {
            if (busy || disposed) return;
            if (restartRequest.WaitOne(0))
            {
                timer.Stop();
                ExitThread();
                return;
            }
            busy = true;
            try
            {
                if (controls != null)
                {
                    if (!controls.HasExited) return;
                    controls.Dispose();
                    controls = null;
                    Restart(0);
                }
                if (stopped || clock.ElapsedMilliseconds < nextAttempt) return;
                IntPtr own = renderer == null ? IntPtr.Zero : renderer.Window;
                fullscreen = options.PauseFullscreen && (Windows.Fullscreen(own, Screen.AllScreens) ||
                    own != IntPtr.Zero && Windows.OutOfSight(own, Layout.Current(options.Display).Area, Screen.AllScreens));
                int fps = options.Limit(manual || locked || sleeping, fullscreen,
                    SystemInformation.PowerStatus.PowerLineStatus == PowerLineStatus.Offline);
                if (renderer == null)
                {
                    if (fps == 0)
                    {
                        icon.Text = fullscreen ? "Commit Grove - waiting for fullscreen app" : "Commit Grove - paused";
                        return;
                    }
                    var layer = Windows.FindLayer(false) ?? Windows.FindLayer(true);
                    if (layer == null) { Retry("Explorer did not separate the background from the icon layer."); return; }
                    renderer = new Renderer(godot, game, layer, Layout.Current(options.Display), options.Quality, options.Lighting, options.ChickCalls);
                    stableAt = clock.ElapsedMilliseconds + 15000;
                    timer.Interval = 75;
                }
                if (!renderer.Check())
                {
                    Retry("Could not attach the wallpaper. Use the tray menu to retry when Explorer is available.");
                    return;
                }
                if (renderer.Window == IntPtr.Zero) return;
                // Hidden, it looks more often, so that the valley moves again as soon as it can be seen.
                timer.Interval = fps == 0 ? 100 : 500;
                if (clock.ElapsedMilliseconds >= stableAt) attempts = 0;
                renderer.SetLimit(fps, options.Quality, previewDay, options.Lighting, options.Weather);
                if (reportStart)
                {
                    reportStart = false;
                    icon.ShowBalloonTip(4000, "Commit Grove", "Press Win+D to view your grove. The pine tree in the notification area opens settings.", ToolTipIcon.Info);
                }
                string status = fps > 0 ? (fps == Preferences.MatchDisplay ? "matching the display" : "about " + fps + " FPS") : (manual ? "paused" : (fullscreen ? "hidden by apps" : "sleeping"));
                string text = "Commit Grove - " + (previewDay < 0 ? "" : "Preview day " + previewDay + " - ") + status;
                if (icon.Text != text) icon.Text = text;
            }
            catch (System.ComponentModel.Win32Exception e)
            {
                Retry(e.Message, e.NativeErrorCode == 5);
            }
            catch (Exception e) { Retry(e.Message); }
            finally { busy = false; }
        }

        protected override void Dispose(bool disposing)
        {
            if (disposing && !disposed)
            {
                disposed = true;
                timer.Stop();
                SystemEvents.DisplaySettingsChanged -= DisplayChanged;
                SystemEvents.SessionSwitch -= SessionChanged;
                SystemEvents.PowerModeChanged -= PowerChanged;
                StopRenderer();
                if (controls != null) controls.Dispose();
                if (panel != null) panel.Dispose();
                icon.Visible = false;
                icon.Icon.Dispose();
                icon.Dispose();
                restartRequest.Dispose();
                timer.Dispose();
                dispatcher.Dispose();
            }
            base.Dispose(disposing);
        }
    }
}
