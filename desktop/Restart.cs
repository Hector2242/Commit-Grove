using System;
using System.Diagnostics;
using System.IO;
using System.Runtime.InteropServices;
using System.Threading;

namespace CommitGrove
{
    internal static class RestartHelper
    {
        const string Signal = @"Local\CommitGrove.Restart.";
        const uint CancelMode = 0x001F, Quit = 0x0012;

        internal static EventWaitHandle Listen()
        {
            using (var self = Process.GetCurrentProcess())
                return new EventWaitHandle(false, EventResetMode.AutoReset, Signal + self.Id);
        }

        // Old builds have no shutdown signal. Cancel the active menu first,
        // then ask the UI thread to exit its WinForms message loop normally.
        [StructLayout(LayoutKind.Sequential)]
        struct GuiInfo
        {
            public int Size, Flags;
            public IntPtr Active, Focus, Capture, MenuOwner, MoveSize, Caret;
            public int Left, Top, Right, Bottom;
        }

        [DllImport("user32.dll")] static extern bool GetGUIThreadInfo(int thread, ref GuiInfo info);
        [DllImport("user32.dll")] static extern bool PostMessage(IntPtr window, uint msg, IntPtr w, IntPtr l);
        [DllImport("user32.dll")] static extern bool PostThreadMessage(int id, uint msg, IntPtr w, IntPtr l);
        [DllImport("user32.dll")] static extern int GetWindowThreadProcessId(IntPtr window, out int pid);
        [DllImport("user32.dll")] static extern bool EnumWindows(Windows.EnumProc callback, IntPtr data);

        static void RequestExit(Process app)
        {
            EventWaitHandle signal;
            if (EventWaitHandle.TryOpenExisting(Signal + app.Id, out signal))
            {
                using (signal) signal.Set();
                return;
            }

            int ui = 0;
            EnumWindows(delegate(IntPtr window, IntPtr unused) {
                int pid;
                int thread = GetWindowThreadProcessId(window, out pid);
                if (pid != app.Id) return true;
                var info = new GuiInfo { Size = Marshal.SizeOf(typeof(GuiInfo)) };
                if (GetGUIThreadInfo(thread, ref info) && info.MenuOwner != IntPtr.Zero &&
                    Windows.Owner(info.MenuOwner) == app.Id)
                {
                    PostMessage(info.MenuOwner, CancelMode, IntPtr.Zero, IntPtr.Zero);
                    ui = thread;
                    return false;
                }
                if (Windows.Class(window).StartsWith("WindowsForms10.")) ui = thread;
                return true;
            }, IntPtr.Zero);
            if (ui != 0 && !app.HasExited) PostThreadMessage(ui, Quit, IntPtr.Zero, IntPtr.Zero);
        }

        internal static bool ClosePrevious()
        {
            var path = Path.Combine(AppDomain.CurrentDomain.BaseDirectory, "CommitGrove.exe");
            using (var self = Process.GetCurrentProcess())
            foreach (var app in Process.GetProcessesByName("CommitGrove"))
            using (app)
            {
                try
                {
                    if (app.Id == self.Id || app.SessionId != self.SessionId || app.HasExited ||
                        !String.Equals(app.MainModule.FileName, path, StringComparison.OrdinalIgnoreCase)) continue;

                    RequestExit(app);
                    if (app.WaitForExit(8500)) continue;

                    // Only --restart can reach this fallback. The renderer
                    // watches its owner's file lock and exits when it is released.
                    if (!app.HasExited) app.Kill();
                    if (!app.WaitForExit(3000)) return false;
                }
                catch (InvalidOperationException) { if (!app.HasExited) return false; }
                catch (System.ComponentModel.Win32Exception) { return false; }
                catch (UnauthorizedAccessException) { return false; }
            }
            return true;
        }
    }
}
