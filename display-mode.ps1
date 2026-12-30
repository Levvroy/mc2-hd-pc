# Started by run.sh for fullscreen, not by hand.
#
# WSLg copies every frame several times, which is too slow for a stable 60 FPS on
# a large display. This lowers the resolution of the main display while the game
# runs, like many PC games do. Windows restores it when this script ends, also if
# it is killed, because the change isn't saved (CDS_FULLSCREEN).
#
# Output: the new size, for example "1920x1200", or "unchanged". The script ends
# when its standard input is closed.
param([int]$MaxHeight = 1200)
$ErrorActionPreference = 'Stop'
Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;

public static class DisplayMode
{
    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    struct Mode
    {
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)] public string Device;
        public ushort SpecVersion, DriverVersion, Size, DriverExtra;
        public uint Fields;
        public int X, Y;
        public uint Orientation, FixedOutput;
        public short Color, Duplex, YResolution, TTOption, Collate;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)] public string Form;
        public ushort LogPixels;
        public uint Bits, Width, Height, Flags, Frequency;
        public uint IcmMethod, IcmIntent, MediaType, DitherType, Reserved1, Reserved2, PanningWidth, PanningHeight;
    }

    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    static extern bool EnumDisplaySettings(string device, int number, ref Mode mode);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    static extern int ChangeDisplaySettings(ref Mode mode, uint flags);

    static Mode New() { return new Mode { Size = (ushort)Marshal.SizeOf(typeof(Mode)) }; }

    // The largest mode with the display's shape, colors and at least its refresh rate.
    public static string Lower(int maxHeight)
    {
        Mode now = New(), best = New(), mode = New();
        if (!EnumDisplaySettings(null, -1, ref now) || now.Height <= maxHeight) return "unchanged";
        for (int i = 0; EnumDisplaySettings(null, i, ref mode); i++)
        {
            bool fits = mode.Height <= maxHeight && mode.Bits == now.Bits && mode.Frequency >= now.Frequency
                && Math.Abs((double)mode.Width / mode.Height - (double)now.Width / now.Height) < 0.01;
            if (fits && mode.Height > best.Height) best = mode;
        }
        if (best.Height == 0) return "unchanged";
        best.Fields = 0x5C0000; // bits, width, height and frequency
        const uint Test = 2, Fullscreen = 4;
        if (ChangeDisplaySettings(ref best, Test) != 0 || ChangeDisplaySettings(ref best, Fullscreen) != 0)
            return "unchanged";
        return best.Width + "x" + best.Height;
    }
}
'@
[Console]::Out.WriteLine([DisplayMode]::Lower($MaxHeight))
[Console]::Out.Flush()
while ($null -ne [Console]::In.ReadLine()) { }
