using System;
using System.Diagnostics;
using System.Drawing;
using System.IO;
using System.Linq;
using System.Web.Script.Serialization;
using System.Windows.Forms;

namespace CommitGrove
{
    internal sealed class Layout
    {
        internal Rectangle Area;
        internal int[][] Screens;

        internal Layout(Rectangle[] screens, bool span)
        {
            Area = screens.Aggregate(Rectangle.Union);
            Screens = (span ? new[] { Area } : screens).Select(r =>
                new[] { r.X - Area.X, r.Y - Area.Y, r.Width, r.Height }).ToArray();
        }

        internal static Layout Current(string choice)
        {
            var screens = Screen.AllScreens;
            if (choice == "primary") screens = new [] { Screen.PrimaryScreen };
            else if (choice != "repeat" && choice != "span")
                screens = new[] { screens.FirstOrDefault(s => s.DeviceName == choice) ?? Screen.PrimaryScreen };
            return new Layout(screens.Select(s => s.Bounds).ToArray(), choice == "span");
        }
    }

    internal sealed class Renderer : IDisposable
    {
        internal readonly Process Child = new Process();
        internal readonly Layout Layout;
        internal readonly Windows.Layer Layer;
        internal IntPtr Window;
        internal Windows.Surface Surface;
        internal Windows.Layer Target;
        internal int Limit = -1;
        string lastQuality, lastLighting, lastWeather;
        int lastPreview = -1;
        readonly string channel;
        readonly FileStream lease;
        readonly Stopwatch startup = Stopwatch.StartNew();
        readonly Form owner = new Form { ShowInTaskbar = false, FormBorderStyle = FormBorderStyle.None };
        bool started;

        internal Renderer(string godot, string game, Windows.Layer layer, Layout layout, string quality = "sharp", string lighting = "local", bool chickCalls = false)
        {
            Layer = layer;
            Layout = layout;
            channel = Path.Combine(Path.GetTempPath(), "CommitGrove-" + Guid.NewGuid().ToString("N"));
            Directory.CreateDirectory(channel);
            lease = File.Open(Path.Combine(channel, "owner"), FileMode.CreateNew, FileAccess.Write, FileShare.None);
            try
            {
                var start = new ProcessStartInfo(godot, "--path \"" + game + "\"" + (chickCalls ? "" : " --audio-driver Dummy") +
                    " --disable-vsync --wid " + owner.Handle + " res://desktop.tscn");
                start.WorkingDirectory = game;
                start.UseShellExecute = false;
                start.CreateNoWindow = true;
                start.WindowStyle = ProcessWindowStyle.Hidden;
                start.RedirectStandardOutput = true;
                start.RedirectStandardError = true;
                start.EnvironmentVariables["COMMIT_GROVE_DESKTOP"] =
                    new JavaScriptSerializer().Serialize(new { channel, screens = layout.Screens, quality, lighting, chickCalls });
                Child.StartInfo = start;
                Child.OutputDataReceived += Log;
                Child.ErrorDataReceived += Log;
                started = Child.Start();
                Child.BeginOutputReadLine();
                Child.BeginErrorReadLine();
            }
            catch { Dispose(); throw; }
        }

        static void Log(object sender, DataReceivedEventArgs e)
        {
            if (!String.IsNullOrEmpty(e.Data)) Console.WriteLine(e.Data);
        }

        internal void SetLimit(int fps, string quality = "sharp", int previewDay = -1, string lighting = "local", string weather = "auto")
        {
            if (fps == Limit && quality == lastQuality && previewDay == lastPreview && lighting == lastLighting && weather == lastWeather) return;
            // A concurrent read can briefly lock the file. Retry on the next tick.
            try { File.WriteAllText(Path.Combine(channel, "state"), fps + " " + quality + " " + previewDay + " " + lighting + " " + weather); }
            catch (IOException) { return; }
            Limit = fps;
            lastLighting = lighting;
            lastWeather = weather;
            lastQuality = quality;
            lastPreview = previewDay;
        }

        internal bool Check()
        {
            if (Child.HasExited || !Layer.Alive) return false;
            if (Window != IntPtr.Zero)
                return Windows.Owner(Window) == Child.Id && Windows.Attached(Window, Target) &&
                    (Surface == null || Windows.CheckOrder(Surface.Handle, Layer));
            if (startup.Elapsed.TotalSeconds > 30) return false;
            string path = Path.Combine(channel, "window");
            if (!File.Exists(path)) return true;
            long native;
            try { if (!Int64.TryParse(File.ReadAllText(path), out native)) return true; }
            catch (IOException) { return true; }
            Window = new IntPtr(native);
            Target = Layer;
            if (Layer.Raised)
            {
                Surface = new Windows.Surface(Layer, Layout.Area);
                Target = new Windows.Layer { Parent = Surface.Handle, Icons = Layer.Icons };
            }
            return Windows.Attach(Window, Child.Id, Target, Layout.Area) &&
                (Surface == null || Surface.ShowBelowIcons(Layer));
        }

        public void Dispose()
        {
            try
            {
                if (started && !Child.HasExited)
                {
                    try { File.WriteAllText(Path.Combine(channel, "state"), "quit"); }
                    catch (IOException) { lease.Dispose(); }
                    if (!Child.WaitForExit(3500))
                    {
                        // Never terminate another Godot process or an editor.
                        if (!Child.HasExited) Child.Kill();
                        Child.WaitForExit(1500);
                    }
                }
            }
            finally
            {
                lease.Dispose();
                Child.Dispose();
                if (Surface != null) Surface.Dispose();
                owner.Dispose();
                try
                {
                    foreach (var name in new[] { "owner", "window", "state" })
                        File.Delete(Path.Combine(channel, name));
                    Directory.Delete(channel);
                }
                catch (IOException) { }
            }
        }
    }
}
