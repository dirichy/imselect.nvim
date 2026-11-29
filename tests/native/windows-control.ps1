param(
    [ValidateSet('im_select', 'winime', 'wsl_winime')][string]$Driver,
    [ValidateSet('prepare', 'get')][string]$Action
)
$ErrorActionPreference = 'Stop'
[Console]::Error.WriteLine("observer: $(Get-Date -Format o) pid=$PID session=$((Get-Process -Id $PID).SessionId) driver=$Driver action=$Action started")
Add-Type -AssemblyName System.Windows.Forms
Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
using System.Text;
using System.Diagnostics;
public static class NativeInput {
    [StructLayout(LayoutKind.Sequential)]
    struct GUIINFO {
        public uint size, flags;
        public IntPtr active, focus, capture, menu, move, caret;
        public int left, top, right, bottom;
    }
    [DllImport("user32.dll")] static extern bool GetGUIThreadInfo(uint thread, ref GUIINFO info);
    [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr window, IntPtr process);
    [DllImport("user32.dll")] static extern IntPtr GetKeyboardLayout(uint thread);
    [DllImport("imm32.dll")] static extern IntPtr ImmGetDefaultIMEWnd(IntPtr window);
    [DllImport("user32.dll", SetLastError = true)] static extern IntPtr SendMessageTimeoutW(IntPtr window,
        uint message, UIntPtr command, IntPtr value, uint flags, uint timeout, out UIntPtr result);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int GetWindowTextW(IntPtr window, StringBuilder text, int count);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int GetClassNameW(IntPtr window, StringBuilder text, int count);
    [DllImport("user32.dll", EntryPoint = "GetWindowThreadProcessId")] static extern uint WindowProcess(IntPtr window, out uint process);
    public static string Describe(IntPtr window) {
        uint process;
        uint thread = WindowProcess(window, out process);
        var title = new StringBuilder(256);
        var name = new StringBuilder(256);
        GetWindowTextW(window, title, title.Capacity);
        GetClassNameW(window, name, name.Capacity);
        return "hwnd=" + window + " pid=" + process + " thread=" + thread + " class=" + name + " title=" + title;
    }
    public static IntPtr Focus() {
        GUIINFO info = new GUIINFO();
        info.size = (uint)Marshal.SizeOf(info);
        if (!GetGUIThreadInfo(0, ref info)) throw new Exception("No interactive foreground session");
        IntPtr window = info.focus != IntPtr.Zero ? info.focus : info.active;
        if (window == IntPtr.Zero) throw new Exception("No foreground input window");
        return window;
    }
    public static long Message(IntPtr window, uint message, uint command, IntPtr value) {
        UIntPtr result;
        var started = Stopwatch.StartNew();
        IntPtr status = SendMessageTimeoutW(window, message, new UIntPtr(command), value, 0x22, 500, out result);
        int error = status == IntPtr.Zero ? Marshal.GetLastWin32Error() : 0;
        Console.Error.WriteLine("observer: message window=" + window + " message=" + message + " command=" + command +
            " value=" + value + " status=" + status + " result=" + result + " error=" + error + " ms=" + started.Elapsed.TotalMilliseconds);
        if (status == IntPtr.Zero)
            throw new Exception("Windows input message failed (Windows error " + error + ")");
        return unchecked((long)result.ToUInt64());
    }
    public static IntPtr IME(IntPtr window) {
        IntPtr ime = ImmGetDefaultIMEWnd(window);
        if (ime == IntPtr.Zero) throw new Exception("Foreground terminal has no IME window");
        return ime;
    }
    public static int Layout(IntPtr window) {
        return (int)(GetKeyboardLayout(GetWindowThreadProcessId(window, IntPtr.Zero)).ToInt64() & 0xffff);
    }
}
'@
[Console]::Error.WriteLine('observer: Windows input APIs loaded')
$window = [NativeInput]::Focus()
[Console]::Error.WriteLine("observer: foreground " + [NativeInput]::Describe([NativeInput]::GetForegroundWindow()))
[Console]::Error.WriteLine("observer: focus " + [NativeInput]::Describe($window))
[Console]::Error.WriteLine("observer: foreground=$([NativeInput]::GetForegroundWindow()) focus=$window layout=$([NativeInput]::Layout($window))")
if ($Action -eq 'prepare') {
    if ($env:IMSELECT_TEST_TIP) {
        # A Chinese language entry may also contain the US keyboard; filter by the TIP's LANGID.
        $tips = @(Get-WinUserLanguageList | ForEach-Object { $_.InputMethodTips } | Where-Object { $_ -like '0804:*' } | Sort-Object -Unique)
        [Console]::Error.WriteLine("observer: configured Chinese profiles=$($tips -join ',') expected=$env:IMSELECT_TEST_TIP")
        if ($tips.Count -ne 1 -or $tips[0] -ne $env:IMSELECT_TEST_TIP) { throw 'The fixture must enable only the expected Chinese input profile' }
        $defaultTip = (Get-WinDefaultInputMethodOverride).InputMethodTip
        [Console]::Error.WriteLine("observer: default profile=$defaultTip")
        if ($defaultTip -ne $env:IMSELECT_TEST_TIP) { throw 'The expected Chinese input profile is not the default' }
    }
    $chinese = [System.Windows.Forms.InputLanguage]::InstalledInputLanguages |
        Where-Object { $_.Culture.Name -eq 'zh-CN' } | Select-Object -First 1
    if (-not $chinese) { throw 'Install the Simplified Chinese keyboard before running native driver tests' }
    [void][NativeInput]::Message($window, 0x0050, 0, $chinese.Handle)
    if ([NativeInput]::Layout($window) -ne 2052) { throw 'Foreground terminal did not select the Chinese keyboard' }
    if ($Driver -ne 'im_select') {
        $ime = [NativeInput]::IME($window)
        [void][NativeInput]::Message($ime, 0x0283, 6, [IntPtr]1)
        [void][NativeInput]::Message($ime, 0x0283, 2, [IntPtr]1)
        if ([NativeInput]::Message($ime, 0x0283, 5, [IntPtr]::Zero) -eq 0 -or
            ([NativeInput]::Message($ime, 0x0283, 1, [IntPtr]::Zero) -band 1) -eq 0) {
            throw 'The real terminal IME did not enter Chinese input mode'
        }
    }
}
if ($Driver -eq 'im_select') {
    [Console]::WriteLine([NativeInput]::Layout($window))
} else {
    $ime = [NativeInput]::IME($window)
    [Console]::Error.WriteLine("observer: IME " + [NativeInput]::Describe($ime))
    $open = [NativeInput]::Message($ime, 0x0283, 5, [IntPtr]::Zero)
    $conversion = [NativeInput]::Message($ime, 0x0283, 1, [IntPtr]::Zero)
    [Console]::Error.WriteLine("observer: ime=$ime open=$open conversion=$conversion")
    if ($Driver -eq 'winime') {
        [Console]::WriteLine(($open -ne 0).ToString().ToLowerInvariant())
    } else {
        [Console]::WriteLine("${open}:${conversion}")
    }
}
