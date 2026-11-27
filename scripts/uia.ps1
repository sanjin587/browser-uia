param(
    [string]$Action = "title",
    [string]$Target = "",
    [string]$Out = "",
    [int]$Wait = 3000
)

# Drives the user's OWN Chrome window via UI Automation.
# Never launches, restarts or closes Chrome.

Add-Type -AssemblyName UIAutomationClient
Add-Type -AssemblyName UIAutomationTypes

Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
public class UiaNative {
    [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h, out RECT r);
    [DllImport("user32.dll")] public static extern bool PrintWindow(IntPtr h, IntPtr hdc, uint flags);
    [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
    [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr h, int n);
    public struct RECT { public int Left; public int Top; public int Right; public int Bottom; }
}
"@

function Get-ChromeWindow {
    $root = [System.Windows.Automation.AutomationElement]::RootElement
    $all = $root.FindAll([System.Windows.Automation.TreeScope]::Children, [System.Windows.Automation.Condition]::TrueCondition)
    foreach ($w in $all) {
        try {
            if ($w.Current.ClassName -eq "Chrome_WidgetWin_1" -and $w.Current.Name -like "*- Google Chrome") { return $w }
        } catch { }
    }
    return $null
}

$win = Get-ChromeWindow
if (-not $win) { Write-Error "Chrome window not found. Do NOT start a new browser."; exit 2 }

switch ($Action) {
    "title" {
        Write-Output ("TITLE: " + $win.Current.Name)
    }

    "read" {
        $lines = New-Object System.Collections.Generic.List[string]
        $doc = $win.FindFirst([System.Windows.Automation.TreeScope]::Descendants,
            (New-Object System.Windows.Automation.PropertyCondition([System.Windows.Automation.AutomationElement]::ControlTypeProperty, [System.Windows.Automation.ControlType]::Document)))
        $scope = if ($doc) { $doc } else { $win }
        foreach ($n in $scope.FindAll([System.Windows.Automation.TreeScope]::Descendants, [System.Windows.Automation.Condition]::TrueCondition)) {
            try {
                $nm = $n.Current.Name
                if ($nm) {
                    $r = $n.Current.BoundingRectangle
                    $lines.Add(("{0}`t{1}`t{2}`t{3}" -f $n.Current.ControlType.ProgrammaticName.Replace("ControlType.", ""), [int]$r.X, [int]$r.Y, $nm))
                }
            } catch { }
        }
        if (-not $doc) { $lines.Insert(0, "WARN`t0`t0`tno Document node (page may be blank or address bar focused)") }
        if ($Out) {
            $lines | Out-File -FilePath $Out -Encoding UTF8
            Write-Output ("WROTE " + $Out + " lines=" + $lines.Count)
        } else {
            $lines | ForEach-Object { Write-Output $_ }
        }
    }

    "invoke" {
        if (-not $Target) { Write-Error "-Target required for invoke"; exit 3 }
        $hit = $null
        foreach ($n in $win.FindAll([System.Windows.Automation.TreeScope]::Descendants, [System.Windows.Automation.Condition]::TrueCondition)) {
            try { if ($n.Current.Name -eq $Target) { $hit = $n; break } } catch { }
        }
        if (-not $hit) { Write-Error ("target not found: " + $Target); exit 4 }
        $cur = $hit
        for ($i = 0; $i -lt 6; $i++) {
            try {
                $inv = $cur.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern)
                $inv.Invoke()
                Write-Output ("INVOKED level=" + $i + " type=" + $cur.Current.ControlType.ProgrammaticName)
                Start-Sleep -Milliseconds $Wait
                exit 0
            } catch { }
            try {
                $cur = [System.Windows.Automation.TreeWalker]::ControlViewWalker.GetParent($cur)
                if (-not $cur) { break }
            } catch { break }
        }
        Write-Error "no InvokePattern ancestor found"
        exit 5
    }

    "capture" {
        Add-Type -AssemblyName System.Drawing
        if (-not $Out) { $Out = "E:\DPH\_staging\chrome_shot.png" }
        $h = [IntPtr]$win.Current.NativeWindowHandle
        [UiaNative]::SetForegroundWindow($h) | Out-Null
        Start-Sleep -Milliseconds 400
        $r = New-Object UiaNative+RECT
        [UiaNative]::GetWindowRect($h, [ref]$r) | Out-Null
        $w = $r.Right - $r.Left
        $hh = $r.Bottom - $r.Top
        if ($w -le 0 -or $hh -le 0) { Write-Error "bad window rect"; exit 6 }
        $bmp = New-Object System.Drawing.Bitmap($w, $hh)
        $g = [System.Drawing.Graphics]::FromImage($bmp)
        $hdc = $g.GetHdc()
        [UiaNative]::PrintWindow($h, $hdc, 2) | Out-Null
        $g.ReleaseHdc($hdc)
        $bmp.Save($Out, [System.Drawing.Imaging.ImageFormat]::Png)
        $g.Dispose(); $bmp.Dispose()
        Write-Output ("SAVED " + $Out + " " + $w + "x" + $hh)
    }

    default {
        Write-Error ("unknown action: " + $Action)
        exit 7
    }
}
