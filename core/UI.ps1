$global:KATK_Author = "DEV BY KATK"

function global:Show-KATKHeader {
    param(
        [string]$Title,
        [string]$Subtitle = $global:KATK_Author
    )

    $minWidth = 47
    $longest = [Math]::Max((Get-KATKDisplayWidth $Title), (Get-KATKDisplayWidth $Subtitle))
    $width = [Math]::Max($minWidth, $longest + 6)

    Write-Host ""
    Write-Host ("╔" + ("═" * $width) + "╗") -ForegroundColor Cyan
    Write-Host "║" -ForegroundColor Cyan -NoNewline
    Write-Host (Get-KATKCenter $Title $width) -ForegroundColor Yellow -NoNewline
    Write-Host "║" -ForegroundColor Cyan
    Write-Host "║" -ForegroundColor Cyan -NoNewline
    Write-Host (Get-KATKCenter $Subtitle $width) -ForegroundColor White -NoNewline
    Write-Host "║" -ForegroundColor Cyan
    Write-Host ("╚" + ("═" * $width) + "╝") -ForegroundColor Cyan
}

function global:Get-KATKDisplayWidth([string]$Text) {
    $w = 0
    for ($i = 0; $i -lt $Text.Length; $i++) {
        $c = [int]$Text[$i]
        if ([char]::IsHighSurrogate($Text[$i])) { $w += 2; $i++; continue }
        if ($c -eq 0xFE0F -or $c -eq 0xFE0E -or $c -eq 0x200D -or ($c -ge 0x0300 -and $c -le 0x036F)) { continue }
        if (($c -ge 0x2600 -and $c -le 0x27BF) -or ($c -ge 0x2B00 -and $c -le 0x2BFF)) {
            if ($i + 1 -lt $Text.Length -and [int]$Text[$i + 1] -eq 0xFE0F) { $w += 2 } elseif ($c -in 0x26A1,0x2705,0x274C,0x26D4,0x2B50,0x23F3) { $w += 2 } else { $w += 1 }
            continue
        }
        $w += 1
    }
    return $w
}

function global:Get-KATKCenter([string]$Text, [int]$Width) {
    $padding = [Math]::Max(0, $Width - (Get-KATKDisplayWidth $Text))
    $left = [math]::Floor($padding / 2)
    return (" " * $left) + $Text + (" " * ($padding - $left))
}

function global:Show-KATKBox {
    param(
        [string]$Text,
        [string]$Color = "Cyan",
        [string]$TextColor = "White"
    )
    $Text = $Text.Trim()
    $width = [Math]::Max(47, (Get-KATKDisplayWidth $Text) + 6)
    Write-Host ""
    Write-Host ("╔" + ("═" * $width) + "╗") -ForegroundColor $Color
    Write-Host "║" -ForegroundColor $Color -NoNewline
    Write-Host (Get-KATKCenter $Text $width) -ForegroundColor $TextColor -NoNewline
    Write-Host "║" -ForegroundColor $Color
    Write-Host ("╚" + ("═" * $width) + "╝") -ForegroundColor $Color
}

function global:Write-KATKLine { Write-Host "────────────────────────────────────────" -ForegroundColor DarkGray }

function global:Show-Step([string]$Text) {
    Write-Host ""
    Write-Host "────────────────────────────────────────" -ForegroundColor Cyan
    Write-Host $Text -ForegroundColor Yellow
    Write-Host "────────────────────────────────────────" -ForegroundColor Cyan
    Write-Host ""
}

function global:Show-Banner([string]$Text) { Show-Step "▶ $Text" }

function global:Write-KATKBackOption([string]$Key = "0") {
    if ($global:KATK_InMenu) { Write-Host "[$Key] Quay lại menu chính" -ForegroundColor Red }
    else { Write-Host "[$Key] Thoát" -ForegroundColor Red }
}

function global:Exit-KATKModule {
    if ($global:KATK_InMenu) { throw "KATK_BACK" }
    exit
}

function global:Wait-KATKBack {
    Write-Host ""
    Write-KATKLine
    if ($global:KATK_InMenu) { Write-Host "Nhấn phím bất kỳ để quay lại menu chính..." -ForegroundColor Gray }
    else { Write-Host "Nhấn phím bất kỳ để thoát..." -ForegroundColor Gray }
    try { $null = $Host.UI.RawUI.ReadKey("NoEcho,IncludeKeyDown") } catch { $null = Read-Host }
}

function global:Set-KATKConsoleFont {
    # Cửa sổ PowerShell cũ dùng phông Lucida Console, thiếu chữ tiếng Việt: đổi sang Consolas cho cửa sổ này
    if ($env:WT_SESSION) { return }
    try {
        if (-not ('KATKUI.Font' -as [type])) {
            Add-Type -ErrorAction Stop -TypeDefinition @"
using System;using System.Runtime.InteropServices;
namespace KATKUI{public static class Font{
[StructLayout(LayoutKind.Sequential,CharSet=CharSet.Unicode)]struct F{public uint cb;public uint n;public short x;public short y;public int fam;public int w;[MarshalAs(UnmanagedType.ByValTStr,SizeConst=32)]public string face;}
[DllImport("kernel32.dll")]static extern IntPtr GetStdHandle(int n);
[DllImport("kernel32.dll",CharSet=CharSet.Unicode)]static extern bool GetCurrentConsoleFontEx(IntPtr h,bool m,ref F f);
[DllImport("kernel32.dll",CharSet=CharSet.Unicode)]static extern bool SetCurrentConsoleFontEx(IntPtr h,bool m,ref F f);
public static void Fix(){IntPtr h=GetStdHandle(-11);F f=new F();f.cb=(uint)Marshal.SizeOf(typeof(F));
if(!GetCurrentConsoleFontEx(h,false,ref f))return;if(f.face!="Lucida Console"&&f.face!="Terminal")return;
f.face="Consolas";f.fam=54;f.w=400;f.n=0;f.x=0;if(f.y<16)f.y=16;SetCurrentConsoleFontEx(h,false,ref f);}}}
"@
        }
        [KATKUI.Font]::Fix()
    }
    catch { }
}

function global:Test-KATKAdmin {
    $p = New-Object Security.Principal.WindowsPrincipal([Security.Principal.WindowsIdentity]::GetCurrent())
    return $p.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

function global:Assert-KATKAdmin {
    if (Test-KATKAdmin) { return }
    [void](Start-KATKElevated)
    Exit-KATKModule
}

function global:Get-KATKElevateCommand {
    param([string]$Branch, [string]$Label)
    if ($Branch -notmatch '^[\w.\-]+$') { $Branch = 'stable' }
    if ($Label -notmatch '^\w*$') { $Label = '' }
    $url = "https://raw.githubusercontent.com/katk410/KATK-Tools/$Branch/KATK.ps1"
    return "[Net.ServicePointManager]::SecurityProtocol='Tls12';`$global:KATK_NextBranch='$Branch';`$global:KATK_NextLabel='$Label';try{irm '$url' -ErrorAction Stop|iex}catch{`$_;Read-Host 'Enter'}"
}

function global:Start-KATKElevated {
    # Mở lại KATK Tools với quyền Administrator (hộp thoại UAC). Trả về $true nếu đã mở.
    $branch = if ($global:KATK_Branch) { $global:KATK_Branch } else { 'stable' }
    $cmd = Get-KATKElevateCommand $branch "$($global:KATK_Label)"
    $ps = "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe"
    $psArgs = "-NoProfile -ExecutionPolicy Bypass -Command `"$cmd`""

    # Tài khoản thường phải nhập mật khẩu của tài khoản khác: tài khoản đó có thể chưa có Windows Terminal -> dùng PowerShell
    $isAdminUser = [bool](& "$env:SystemRoot\System32\whoami.exe" /groups 2>$null | Select-String 'S-1-5-32-544' -SimpleMatch)
    $wt = if ($isAdminUser) { Get-Command wt.exe -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1 }
    $tries = @()
    if ($wt) { $tries += , @('wt.exe', ("-w -1 nt --title `"KATK Tools`" `"$ps`" " + ($psArgs -replace ';', '\;'))) }
    $tries += , @($ps, $psArgs)

    while ($true) {
        Show-KATKBox "🛡️ KATK Tools cần quyền Administrator" -Color Yellow -TextColor White
        Write-Host "Chọn Yes ở hộp thoại của Windows để tiếp tục..." -ForegroundColor Cyan
        $denied = $false; $err = $null
        foreach ($t in $tries) {
            try {
                Start-Process -FilePath $t[0] -ArgumentList $t[1] -Verb RunAs -ErrorAction Stop
                Write-Host ""
                Write-Host "✅ Đã mở cửa sổ KATK Tools mới với quyền Administrator" -ForegroundColor Green
                Write-Host "   Cửa sổ này đóng được rồi." -ForegroundColor Gray
                return $true
            }
            catch {
                $err = $_.Exception
                $in = $err; while ($in.InnerException) { $in = $in.InnerException }
                if ($in -is [ComponentModel.Win32Exception] -and $in.NativeErrorCode -eq 1223 -or "$($err.Message)" -match 'cancel') { $denied = $true; break }
            }
        }
        Write-Host ""
        if ($denied) { Write-Host "⛔ Bạn chưa cho phép nên KATK Tools không chạy được." -ForegroundColor Red }
        else {
            Write-Host "⛔ Không xin được quyền Administrator: $($err.Message)" -ForegroundColor Red
            Write-Host "   Hãy bấm chuột phải nút Start > Terminal (Admin) rồi chạy lại lệnh." -ForegroundColor Gray
        }
        if ((Read-Host "Enter = hỏi lại, 0 = thoát") -eq '0') { return $false }
    }
}
