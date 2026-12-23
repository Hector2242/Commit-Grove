using System;
using System.Drawing;
using System.Runtime.InteropServices;

namespace CommitGrove
{
    internal static class GroveIcon
    {
        [DllImport("user32.dll")] static extern bool DestroyIcon(IntPtr handle);

        internal static Icon Make()
        {
            using (var image = new Bitmap(16, 16))
            using (var g = Graphics.FromImage(image))
            using (var bark = new SolidBrush(Color.FromArgb(246, 186, 96)))
            using (var light = new SolidBrush(Color.FromArgb(157, 231, 139)))
            using (var shadow = new SolidBrush(Color.FromArgb(52, 165, 117)))
            {
                g.Clear(Color.FromArgb(22, 47, 48));
                g.FillRectangle(bark, 7, 12, 2, 3);
                for (int tier = 0; tier < 3; tier++)
                {
                    for (int row = 0; row < 4; row++)
                    {
                        int width = tier + row + 1;
                        int y = 2 + tier * 3 + row;
                        g.FillRectangle(light, 8 - width, y, width, 1);
                        g.FillRectangle(shadow, 8, y, width, 1);
                    }
                }
                g.FillRectangle(bark, 12, 2, 2, 2);
                IntPtr handle = image.GetHicon();
                try { return (Icon)Icon.FromHandle(handle).Clone(); }
                finally { DestroyIcon(handle); }
            }
        }
    }
}
