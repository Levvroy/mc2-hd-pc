# Started by touchHLE in WSL (--pc-helper=), not by hand.
#
# WSLg can't capture the mouse and doesn't pass on controllers. This script reads
# both on Windows and sends them to the game through its standard output.
#
# To the game:   r                            ready
#                m dx dy                      mouse movement
#                p buttons lx ly rx ry lt rt  controller state (XInput)
# From the game: 1 / 0                        capture / release the mouse
#
# The mouse is only read and captured while the game's window is active and the
# game asks for it. The script ends when its standard input is closed.
$ErrorActionPreference = 'Stop'
Add-Type -ReferencedAssemblies System.Windows.Forms -TypeDefinition @'
using System;
using System.Diagnostics;
using System.Runtime.InteropServices;
using System.Text;
using System.Threading;
using System.Windows.Forms;

public class PcHelper : NativeWindow
{
    [StructLayout(LayoutKind.Sequential)] struct Rect { public int Left, Top, Right, Bottom; }
    [StructLayout(LayoutKind.Sequential)] struct Device { public ushort Page, Usage; public uint Flags; public IntPtr Target; }
    [StructLayout(LayoutKind.Sequential)] struct Header { public uint Type, Size; public IntPtr Device, WParam; }
    [StructLayout(LayoutKind.Sequential)] struct Mouse { public ushort Flags; public uint Buttons, RawButtons; public int X, Y; public uint Extra; }
    [StructLayout(LayoutKind.Sequential)] struct Input { public Header Header; public Mouse Mouse; }
    [StructLayout(LayoutKind.Sequential)] struct Pad { public uint Packet; public ushort Buttons; public byte LT, RT; public short LX, LY, RX, RY; }

    [DllImport("user32.dll", SetLastError = true)] static extern bool RegisterRawInputDevices(Device[] devices, uint count, uint size);
    [DllImport("user32.dll")] static extern uint GetRawInputData(IntPtr input, uint command, out Input data, ref uint size, uint headerSize);
    [DllImport("user32.dll")] static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int GetWindowText(IntPtr window, StringBuilder text, int max);
    [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr window, out uint process);
    [DllImport("user32.dll")] static extern bool GetWindowRect(IntPtr window, out Rect rect);
    [DllImport("user32.dll")] static extern bool ClipCursor(ref Rect rect);
    [DllImport("user32.dll")] static extern bool ClipCursor(IntPtr none);
    [DllImport("winmm.dll")] static extern uint timeBeginPeriod(uint ms);
    [DllImport("xinput1_4.dll")] static extern uint XInputGetState(uint index, out Pad pad);

    static volatile bool wanted, active, stop;
    static int dx, dy;
    // Not a local variable: the garbage collector would close the window after a
    // while, and then no mouse movement arrives anymore.
    static PcHelper window;

    protected override void WndProc(ref Message m)
    {
        if (m.Msg == 0xFF) // WM_INPUT
        {
            Input input;
            uint size = (uint)Marshal.SizeOf(typeof(Input));
            uint got = GetRawInputData(m.LParam, 0x10000003, out input, ref size, (uint)Marshal.SizeOf(typeof(Header)));
            // Type 0 is a mouse, flag 1 is an absolute position.
            if (got != uint.MaxValue && input.Header.Type == 0 && (input.Mouse.Flags & 1) == 0 && active)
            {
                Interlocked.Add(ref dx, input.Mouse.X);
                Interlocked.Add(ref dy, input.Mouse.Y);
            }
        }
        base.WndProc(ref m);
    }

    static IntPtr lastWindow;
    static bool lastWindowIsGame;

    static bool IsGame(IntPtr window)
    {
        if (window == IntPtr.Zero) return false;
        if (window == lastWindow) return lastWindowIsGame;
        lastWindow = window;
        lastWindowIsGame = false;
        var title = new StringBuilder(256);
        GetWindowText(window, title, 256);
        uint id;
        GetWindowThreadProcessId(window, out id);
        try
        {
            using (var process = Process.GetProcessById((int)id))
                lastWindowIsGame = title.ToString().Contains("touchHLE") && process.ProcessName == "msrdc";
        }
        catch (ArgumentException) { }
        return lastWindowIsGame;
    }

    static void Send()
    {
        var output = Console.Out;
        uint packet = 0, padIndex = 4;
        bool padActive = false;
        int sinceSearch = 1000;
        try
        {
            while (!stop)
            {
                Thread.Sleep(4);
                IntPtr window = GetForegroundWindow();
                bool focused = IsGame(window);
                bool now = focused && wanted;
                if (now)
                {
                    // Windows drops this by itself now and then, so keep setting it.
                    Rect r;
                    GetWindowRect(window, out r);
                    int x = (r.Left + r.Right) / 2, y = (r.Top + r.Bottom) / 2;
                    r.Left = x; r.Top = y; r.Right = x + 1; r.Bottom = y + 1;
                    ClipCursor(ref r);
                }
                else if (active) ClipCursor(IntPtr.Zero);
                active = now;
                int mx = Interlocked.Exchange(ref dx, 0), my = Interlocked.Exchange(ref dy, 0);
                if (now && (mx != 0 || my != 0)) output.Write("m " + mx + " " + my + "\n");

                // Asking for missing controllers is slow, so don't do it often.
                Pad pad = new Pad();
                bool found = padIndex < 4 && XInputGetState(padIndex, out pad) == 0;
                sinceSearch += 4;
                if (!found && sinceSearch >= 1000)
                {
                    sinceSearch = 0;
                    for (padIndex = 0; padIndex < 4; padIndex++)
                        if (XInputGetState(padIndex, out pad) == 0) { found = true; packet = pad.Packet - 1; break; }
                }
                if (found && focused)
                {
                    if (!padActive || pad.Packet != packet)
                        output.Write("p " + pad.Buttons + " " + pad.LX + " " + pad.LY + " " + pad.RX + " " + pad.RY + " " + pad.LT + " " + pad.RT + "\n");
                    packet = pad.Packet;
                    padActive = true;
                }
                else if (padActive)
                {
                    output.Write("p 0 0 0 0 0 0 0\n");
                    padActive = false;
                }
                output.Flush();
            }
        }
        catch (System.IO.IOException) { }
        ClipCursor(IntPtr.Zero);
        Environment.Exit(0);
    }

    static void Receive()
    {
        string line;
        while ((line = Console.In.ReadLine()) != null) wanted = line.Trim() == "1";
        stop = true;
    }

    public static void Run()
    {
        timeBeginPeriod(1);
        window = new PcHelper();
        window.CreateHandle(new CreateParams { Parent = new IntPtr(-3) }); // message-only
        var mouse = new Device { Page = 1, Usage = 2, Flags = 0x100, Target = window.Handle }; // RIDEV_INPUTSINK
        if (!RegisterRawInputDevices(new[] { mouse }, 1, (uint)Marshal.SizeOf(typeof(Device))))
            throw new System.ComponentModel.Win32Exception();
        new Thread(Receive) { IsBackground = true }.Start();
        Console.Out.Write("r\n");
        Console.Out.Flush();
        new Thread(Send) { IsBackground = true }.Start();
        Application.Run();
    }
}
'@
[PcHelper]::Run()
