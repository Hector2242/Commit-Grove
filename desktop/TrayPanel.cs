using System;
using System.Collections.Generic;
using System.Drawing;
using System.Windows.Forms;

namespace CommitGrove
{
    internal sealed class TrayEntry
    {
        internal readonly string Text;
        internal readonly List<TrayEntry> Children = new List<TrayEntry>();
        internal bool Enabled = true, Checked;
        internal Action Run;
        internal Action<int> CustomDay;

        internal TrayEntry(string title) { Text = title; }
    }

    // A regular modeless window. A popup owned by the hidden notification
    // icon can remain in menu mode after Explorer's overflow flyout loses focus.
    internal sealed class TrayPanel : Form
    {
        readonly List<TrayEntry> root;
        readonly int previewDay;
        readonly Panel rows = new Panel { Dock = DockStyle.Fill, AutoScroll = true };
        readonly Point anchor;
        bool closing, inPage;

        internal TrayPanel(Icon icon, List<TrayEntry> entries, int day, Point at)
        {
            root = entries;
            previewDay = day;
            anchor = at;
            Icon = icon;
            ShowInTaskbar = false;
            FormBorderStyle = FormBorderStyle.FixedSingle;
            MaximizeBox = MinimizeBox = false;
            StartPosition = FormStartPosition.Manual;
            AutoScaleMode = AutoScaleMode.None;
            Font = SystemFonts.MessageBoxFont;
            BackColor = SystemColors.Window;
            Controls.Add(rows);
            ShowPage(null);
        }

        void ShowPage(TrayEntry page)
        {
            inPage = page != null;
            Text = page == null ? "Commit Grove" : "Commit Grove - " + page.Text;
            AcceptButton = null;
            rows.SuspendLayout();
            rows.AutoScrollPosition = Point.Empty;
            while (rows.Controls.Count > 0) rows.Controls[0].Dispose();
            var bounds = Screen.FromPoint(anchor).WorkingArea;
            int gap = Math.Max(5, Font.Height / 3);
            int height = Font.Height + gap * 3;
            int width = Math.Min(18 * Font.Height, bounds.Width - 4 * gap - SystemInformation.VerticalScrollBarWidth);
            int y = gap;
            if (page != null)
            {
                AddButton("\u2039   Back", gap, y, width, height, delegate { ShowPage(null); });
                y += height + gap;
            }
            foreach (var item in page == null ? root : page.Children)
            {
                if (item.Text == "-")
                {
                    rows.Controls.Add(new Label { Bounds = new Rectangle(gap * 2, y + gap, width - 2 * gap, 1),
                        BackColor = SystemColors.ControlLight });
                    y += gap * 2 + 1;
                    continue;
                }
                string label = item.Text;
                if (item.Children.Count > 0) label += "   \u203a";
                if (item.Checked) label = "\u2713   " + label;
                var entry = item;
                var button = AddButton(label, gap, y, width, height, delegate {
                    if (entry.Children.Count > 0) ShowPage(entry);
                    else { Hide(); entry.Run(); }
                });
                button.Enabled = item.Enabled;
                if (item.Checked)
                {
                    button.BackColor = SystemColors.Highlight;
                    button.ForeColor = SystemColors.HighlightText;
                }
                y += height;
            }
            if (page != null && page.CustomDay != null)
            {
                y += gap;
                var day = new NumericUpDown { TabIndex = rows.Controls.Count, AccessibleName = "Custom day", Minimum = 0, Maximum = 9999,
                    Value = Math.Max(0, previewDay), Left = 2 * gap, Width = width / 2 - 2 * gap };
                day.Top = y + (height - day.Height) / 2;
                rows.Controls.Add(day);
                day.Enter += delegate { day.Select(0, day.Text.Length); };
                AcceptButton = AddButton("Preview", gap + width / 2, y, width / 2, height, delegate {
                    int value = (int)day.Value;
                    Hide();
                    page.CustomDay(value);
                });
                y += height;
            }
            int border = Height - ClientSize.Height;
            int room = Math.Max(height, bounds.Height - border - 2 * gap);
            ClientSize = new Size(width + 2 * gap + (y + gap > room ? SystemInformation.VerticalScrollBarWidth : 0),
                Math.Min(room, y + gap));
            if (!Visible || bounds.IntersectsWith(Bounds))
                Location = new Point(Math.Max(bounds.Left, Math.Min(anchor.X - Width / 2, bounds.Right - Width)),
                    Math.Max(bounds.Top, Math.Min(anchor.Y - Height, bounds.Bottom - Height)));
            rows.ResumeLayout(true);
            SelectNextControl(null, true, true, true, false);
        }

        Button AddButton(string text, int x, int y, int width, int height, Action action)
        {
            var button = new Button { Text = text, UseMnemonic = false, FlatStyle = FlatStyle.Flat,
                TextAlign = ContentAlignment.MiddleLeft, AutoEllipsis = true, TabIndex = rows.Controls.Count,
                BackColor = SystemColors.Window, ForeColor = SystemColors.WindowText,
                Padding = new Padding(Font.Height / 2, 0, 0, 0), Bounds = new Rectangle(x, y, width, height) };
            button.FlatAppearance.BorderSize = 0;
            button.Click += delegate { action(); };
            rows.Controls.Add(button);
            return button;
        }

        protected override bool ProcessCmdKey(ref Message message, Keys key)
        {
            if (key == Keys.Escape) { Hide(); return true; }
            if ((key == Keys.Left || key == Keys.Back) && inPage && !EditingDay())
            {
                ShowPage(null);
                return true;
            }
            if ((key == Keys.Up || key == Keys.Down) && !EditingDay())
                return SelectNextControl(ActiveControl, key == Keys.Down, true, true, true);
            return base.ProcessCmdKey(ref message, key);
        }

        bool EditingDay()
        {
            foreach (Control control in rows.Controls)
                if (control is NumericUpDown && control.ContainsFocus) return true;
            return false;
        }

        protected override void OnFormClosing(FormClosingEventArgs e)
        {
            closing = true;
            base.OnFormClosing(e);
        }

        protected override void OnDeactivate(EventArgs e)
        {
            base.OnDeactivate(e);
            if (!closing && Visible && !Disposing) Hide();
        }
    }
}
