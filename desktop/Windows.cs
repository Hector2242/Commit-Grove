using System;
using System.Collections.Generic;
using System.Drawing;
using System.Runtime.InteropServices;
using System.Text;
using System.Windows.Forms;

namespace CommitGrove
{
    internal static class Windows
    {
        const int Style = -16, Extended = -20;
        const int Child = 0x40000000, Disabled = 0x08000000, Caption = 0x00C00000;
        const int Popup = unchecked((int)0x80000000), Resize = 0x00040000;
        const int Layered = 0x80000, NoActivate = 0x08000000, Transparent = 0x20;
        const uint NoFocus = 0x0010, NewFrame = 0x0020, Show = 0x0040;
        const uint NoMove = 2, NoSize = 1;
        internal static readonly IntPtr None = IntPtr.Zero;
        internal delegate bool EnumProc(IntPtr window, IntPtr data);

        [StructLayout(LayoutKind.Sequential)]
        struct Bounds { public int Left, Top, Right, Bottom; }

        [DllImport("user32.dll")] internal static extern IntPtr GetShellWindow();
        [DllImport("user32.dll")] internal static extern IntPtr GetParent(IntPtr window);
        [DllImport("user32.dll")] internal static extern bool IsWindow(IntPtr window);
        [DllImport("user32.dll")] internal static extern bool IsWindowVisible(IntPtr window);
        [DllImport("user32.dll")] internal static extern IntPtr GetForegroundWindow();
        [DllImport("user32.dll")] static extern bool IsIconic(IntPtr window);
        [DllImport("user32.dll")] static extern bool EnumWindows(EnumProc callback, IntPtr data);
        [DllImport("user32.dll", CharSet = CharSet.Unicode)]
        static extern IntPtr FindWindowEx(IntPtr parent, IntPtr after, string cls, string name);
        [DllImport("user32.dll", CharSet = CharSet.Unicode)]
        static extern int GetClassName(IntPtr window, StringBuilder name, int length);
        [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr window, out int pid);
        [DllImport("user32.dll")] static extern int GetWindowLong(IntPtr window, int field);
        [DllImport("user32.dll", SetLastError = true)] static extern int SetWindowLong(IntPtr window, int field, int value);
        [DllImport("user32.dll")] static extern bool GetWindowRect(IntPtr window, out Bounds rect);
        [DllImport("user32.dll")] static extern bool GetClientRect(IntPtr window, out Bounds rect);
        [DllImport("user32.dll")] static extern bool ClientToScreen(IntPtr window, ref Point point);
        [DllImport("user32.dll")] static extern bool ScreenToClient(IntPtr window, ref Point point);
        [DllImport("user32.dll", SetLastError = true)] static extern IntPtr SetParent(IntPtr child, IntPtr parent);
        [DllImport("user32.dll", SetLastError = true)] static extern bool SetWindowPos(IntPtr h, IntPtr after, int x, int y, int w, int height, uint flags);
        [DllImport("user32.dll", SetLastError = true)] static extern bool SetLayeredWindowAttributes(IntPtr h, uint key, byte alpha, uint flags);
        [DllImport("user32.dll")] static extern IntPtr GetWindow(IntPtr window, uint direction);
        [DllImport("user32.dll", SetLastError = true)] static extern IntPtr SendMessageTimeout(IntPtr h, uint msg, IntPtr w, IntPtr l, uint flags, uint ms, out IntPtr result);
        [DllImport("shell32.dll")] static extern int SHQueryUserNotificationState(out int state);
        [DllImport("dwmapi.dll")] static extern int DwmGetWindowAttribute(IntPtr window, int attribute, out int value, int size);

        internal static string Class(IntPtr h)
        {
            var name = new StringBuilder(100);
            GetClassName(h, name, name.Capacity);
            return name.ToString();
        }

        internal static int Owner(IntPtr h)
        {
            int pid;
            GetWindowThreadProcessId(h, out pid);
            return pid;
        }

        internal static Rectangle Area(IntPtr h)
        {
            Bounds r;
            return GetWindowRect(h, out r) ? Rectangle.FromLTRB(r.Left, r.Top, r.Right, r.Bottom) : Rectangle.Empty;
        }

        internal static bool Covers(Rectangle app, Rectangle display)
        {
            return app.Width > 0 && app.Height > 0 && app.Left <= display.Left + 1 &&
                app.Top <= display.Top + 1 && app.Right >= display.Right - 1 && app.Bottom >= display.Bottom - 1;
        }

        internal static bool Fullscreen(IntPtr wallpaper, Screen[] screens)
        {
            int state;
            if (SHQueryUserNotificationState(out state) == 0 && state == 3) return true;
            IntPtr app = GetForegroundWindow();
            if (app == None || app == wallpaper || !IsWindowVisible(app) || IsIconic(app)) return false;
            return !Shell(app) && ClientCoversDisplay(app, screens);
        }

        static bool Shell(IntPtr h)
        {
            switch (Class(h))
            {
                case "Progman": case "WorkerW": case "Shell_TrayWnd":
                case "Shell_SecondaryTrayWnd": case "SHELLDLL_DefView": return true;
            }
            return false;
        }

        // True when maximized windows leave nothing of the wallpaper but the strip under the
        // taskbar. Nobody can see it then, so there is no reason to draw it.
        internal static bool OutOfSight(IntPtr wallpaper, Rectangle area, Screen[] screens)
        {
            var open = new List<Rectangle>();
            foreach (Screen screen in screens)
                if (screen.Bounds.IntersectsWith(area)) open.Add(screen.WorkingArea);
            if (open.Count == 0) return false;
            EnumWindows(delegate(IntPtr h, IntPtr data)
            {
                if (h == wallpaper || !IsWindowVisible(h) || IsIconic(h) || Hollow(h) || Shell(h)) return true;
                Bury(open, Area(h));
                return open.Count > 0;
            }, None);
            return open.Count == 0;
        }

        // Takes away every working area this window lies over.
        internal static void Bury(List<Rectangle> open, Rectangle window)
        {
            for (int i = open.Count - 1; i >= 0; i--)
                if (Covers(window, open[i])) open.RemoveAt(i);
        }

        // Overlays that let the desktop show through, and windows on another virtual desktop.
        static bool Hollow(IntPtr h)
        {
            if ((GetWindowLong(h, Extended) & (Layered | Transparent)) != 0) return true;
            int cloaked;
            try { return DwmGetWindowAttribute(h, 14, out cloaked, 4) == 0 && cloaked != 0; }
            catch (DllNotFoundException) { return false; }
        }

        internal static bool ClientCoversDisplay(IntPtr app, Screen[] screens)
        {
            // The invisible resize frame on a maximized app can cover the monitor.
            Bounds client;
            Point p = Point.Empty;
            if (!GetClientRect(app, out client) || !ClientToScreen(app, ref p)) return false;
            Rectangle rect = new Rectangle(p.X, p.Y, client.Right, client.Bottom);
            foreach (Screen screen in screens)
                if (Covers(rect, screen.Bounds)) return true;
            return false;
        }

        internal sealed class Layer
        {
            internal IntPtr Parent, Icons, Background;
            internal bool Raised;
            internal bool Alive
            {
                get { return IsWindow(Parent) && IsWindow(Icons) &&
                    (Background == None || GetParent(Background) == Parent); }
            }
        }

        // Explorer creates the wallpaper layer on demand. The private message
        // may change between releases. Fail closed if no safe layer appears.
        internal static Layer FindLayer(bool request)
        {
            IntPtr shell = GetShellWindow();
            if (shell == None || Class(shell) != "Progman") return null;
            int explorer = Owner(shell);
            if (request)
            {
                RequestBackground(shell, 13, 0);
                RequestBackground(shell, 13, 1);
                if (FindWindowEx(shell, None, "WorkerW", null) == None &&
                    FindWindowEx(shell, None, "SHELLDLL_DefView", null) != None)
                    RequestBackground(shell, 0, 0);
            }
            IntPtr icons = FindWindowEx(shell, None, "SHELLDLL_DefView", null);
            // A layered icon view alone can still paint the static wallpaper.
            // Wait for Explorer to separate that background before attaching.
            if (icons != None && (GetWindowLong(icons, Extended) & Layered) != 0 &&
                (GetWindowLong(shell, Extended) & 0x00200000) != 0)
            {
                IntPtr background = FindWindowEx(shell, None, "WorkerW", null);
                if (background == None || Owner(background) != explorer) return null;
                return new Layer { Parent = shell, Icons = icons, Raised = true, Background = background };
            }

            // Earlier Explorer versions use two top-level siblings. Skip
            // unrelated WorkerW windows created by other applications.
            Layer found = null;
            EnumWindows(delegate(IntPtr top, IntPtr data) {
                if (Owner(top) != explorer) return true;
                IntPtr view = FindWindowEx(top, None, "SHELLDLL_DefView", null);
                if (view == None) return true;
                IntPtr behind = top;
                while ((behind = FindWindowEx(None, behind, "WorkerW", null)) != None)
                {
                    if (Owner(behind) == explorer && IsWindowVisible(behind) &&
                        FindWindowEx(behind, None, "SHELLDLL_DefView", null) == None &&
                        Covers(Area(behind), Screen.PrimaryScreen.Bounds))
                    {
                        found = new Layer { Parent = behind, Icons = view };
                        return false;
                    }
                }
                return true;
            }, None);
            return found;
        }

        static void RequestBackground(IntPtr shell, int w, int l)
        {
            IntPtr result;
            if (SendMessageTimeout(shell, 0x052C, new IntPtr(w), new IntPtr(l), 2, 500, out result) == None &&
                Marshal.GetLastWin32Error() == 5)
                throw new System.ComponentModel.Win32Exception(5, "Windows denied the request to separate the desktop background (error 5).");
        }

        // Godot's OpenGL window uses CS_OWNDC, which is incompatible with
        // WS_EX_LAYERED. Give Explorer a regular layered host and keep the
        // OpenGL window as its unlayered child.
        internal sealed class Surface : NativeWindow, IDisposable
        {
            internal Surface(Layer layer, Rectangle area)
            {
                Point origin = area.Location;
                if (!ScreenToClient(layer.Parent, ref origin))
                    throw new InvalidOperationException("The desktop changed during setup.");
                CreateHandle(new CreateParams {
                    Caption = "Commit Grove Wallpaper", Parent = layer.Parent,
                    X = origin.X, Y = origin.Y, Width = area.Width, Height = area.Height,
                    Style = Child | Disabled | 0x02000000,
                    ExStyle = Layered | NoActivate | Transparent | 0x80
                });
                if (!SetLayeredWindowAttributes(Handle, 0, 255, 2))
                {
                    Dispose();
                    throw new InvalidOperationException("Windows could not prepare the wallpaper surface.");
                }
            }

            internal bool ShowBelowIcons(Layer layer)
            {
                return SetWindowPos(Handle, layer.Icons, 0, 0, 0, 0, NoFocus | NoMove | NoSize | Show)
                    && CheckOrder(Handle, layer);
            }

            public void Dispose()
            {
                if (Handle != None) DestroyHandle();
            }
        }

        internal static bool Attach(IntPtr window, int processId, Layer layer, Rectangle area)
        {
            if (!layer.Alive || window == None || Owner(window) != processId) {
                Console.WriteLine("Renderer window mismatch. Expected {0}, got {1}", processId, Owner(window));
                return false;
            }
            // Change only our renderer. Never hide, reparent or restyle Explorer.
            int style = (GetWindowLong(window, Style) & ~(Popup | Caption | Resize)) | Child | Disabled;
            if (SetWindowLong(window, Style, style) == 0)
                Console.WriteLine("Style error " + Marshal.GetLastWin32Error());
            int extra = (GetWindowLong(window, Extended) & ~0x40000) | NoActivate | Transparent | 0x80;
            extra &= ~Layered;
            if (SetWindowLong(window, Extended, extra) == 0)
                Console.WriteLine("Extended style result " + Marshal.GetLastWin32Error());
            if (SetParent(window, layer.Parent) == None && Marshal.GetLastWin32Error() == 5 && !Attached(window, layer))
                throw new System.ComponentModel.Win32Exception(5, "Windows denied access to the desktop (error 5). Use a normal desktop session and retry from the tray.");
            if (!Attached(window, layer)) return false;
            Point origin = area.Location;
            if (!ScreenToClient(layer.Parent, ref origin)) return false;
            return SetWindowPos(window, None, origin.X, origin.Y,
                area.Width, area.Height, NoFocus | NewFrame | Show);
        }

        internal static bool Attached(IntPtr window, Layer layer)
        {
            return layer.Alive && GetParent(window) == layer.Parent &&
                (GetWindowLong(window, Style) & (Child | Disabled)) == (Child | Disabled);
        }

        internal static bool CheckOrder(IntPtr window, Layer layer)
        {
            if (!Attached(window, layer)) return false;
            if (!layer.Raised) return true;
            if (GetWindow(window, 3) != layer.Icons &&
                !SetWindowPos(window, layer.Icons, 0, 0, 0, 0, NoMove | NoSize | NoFocus)) return false;
            if (layer.Background == None) return true;
            for (IntPtr next = GetWindow(window, 2); next != None; next = GetWindow(next, 2))
                if (next == layer.Background) return true;
            return false;
        }
    }
}
