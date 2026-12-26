$global:KATK_Author = "DEV BY KATK"

function global:Read-Host {
    param([Parameter(Position = 0)][object]$Prompt, [switch]$AsSecureString)
    if ($AsSecureString) {
        if ($PSBoundParameters.ContainsKey('Prompt')) { return Microsoft.PowerShell.Utility\Read-Host -Prompt $Prompt -AsSecureString }
        return Microsoft.PowerShell.Utility\Read-Host -AsSecureString
    }
    $r = if ($PSBoundParameters.ContainsKey('Prompt')) { Microsoft.PowerShell.Utility\Read-Host -Prompt $Prompt } else { Microsoft.PowerShell.Utility\Read-Host }
    if ($r -is [string]) { return $r.Trim() }
    return $r
}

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
    if ($global:KATK_InMenu) { Write-Host "Nhấn phím bất kỳ để quay lại..." -ForegroundColor Gray }
    else { Write-Host "Nhấn phím bất kỳ để thoát..." -ForegroundColor Gray }
    try { $null = $Host.UI.RawUI.ReadKey("NoEcho,IncludeKeyDown") } catch { $null = Read-Host }
}

function global:Set-KATKConsoleFont {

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

    $branch = if ($global:KATK_Branch) { $global:KATK_Branch } else { 'stable' }
    $cmd = Get-KATKElevateCommand $branch "$($global:KATK_Label)"
    $ps = "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe"
    $psArgs = "-NoProfile -ExecutionPolicy Bypass -Command `"$cmd`""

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

$global:KATK_Dir = 'C:\KATK-Tools'
$global:KATK_LogDir = 'C:\KATK-Tools\Logs'

function global:Register-KATKCleanup {
    try {
        $svc = New-Object -ComObject Schedule.Service
        $svc.Connect()
        $folder = $svc.GetFolder('\')
        $have = $null
        try { $have = $folder.GetTask('KATK_Cleanup') } catch { }
        try { $folder.DeleteTask('RemoveKATKTools', 0) } catch { }
        if ($have -and $have.Xml -match 'Driver Tools') { return }
        $xml = @"
<?xml version="1.0" encoding="UTF-16"?>
<Task version="1.2" xmlns="http://schemas.microsoft.com/windows/2004/02/mit/task">
  <RegistrationInfo><Description>KATK Tools: xoa thu muc tam C:\KATK-Tools khi khoi dong lai, giu Driver Tools</Description></RegistrationInfo>
  <Triggers><BootTrigger><Enabled>true</Enabled></BootTrigger></Triggers>
  <Principals><Principal id="Author"><UserId>S-1-5-18</UserId><RunLevel>HighestAvailable</RunLevel></Principal></Principals>
  <Settings><DisallowStartIfOnBatteries>false</DisallowStartIfOnBatteries><StopIfGoingOnBatteries>false</StopIfGoingOnBatteries><ExecutionTimeLimit>PT10M</ExecutionTimeLimit></Settings>
  <Actions Context="Author"><Exec><Command>cmd.exe</Command><Arguments>/c (for /d %i in (C:\KATK-Tools\*) do if /i not "%~nxi"=="Driver Tools" rmdir /s /q "%i") &amp; del /f /q "C:\KATK-Tools\*" &amp; rmdir "C:\KATK-Tools"</Arguments></Exec></Actions>
</Task>
"@

        [void]$folder.RegisterTask('KATK_Cleanup', $xml, 6, 'SYSTEM', $null, 5)
    } catch { }
}

function global:Write-KATKLog([string]$Text) {
    try {
        if (-not (Test-Path $global:KATK_LogDir)) { New-Item -ItemType Directory -Force $global:KATK_LogDir | Out-Null }
        Add-Content -LiteralPath (Join-Path $global:KATK_LogDir 'su-kien.log') -Encoding UTF8 -Value ((Get-Date -Format 'yyyy-MM-dd HH:mm:ss') + "  [$PID] " + $Text)
    } catch { }
}

function global:Start-KATKLog {
    if ($global:KATK_LogFile) { return }
    try {
        if (-not (Test-Path $global:KATK_LogDir)) { New-Item -ItemType Directory -Force $global:KATK_LogDir -ErrorAction Stop | Out-Null }
        Register-KATKCleanup
        $f = Join-Path $global:KATK_LogDir ('KATK-Tools_' + (Get-Date -Format 'yyyyMMdd-HHmmss') + '_' + $PID + '.log')
        Start-Transcript -Path $f -Append -ErrorAction Stop | Out-Null
        $global:KATK_LogFile = $f
        Write-KATKLog ('Mở KATK Tools ' + "$global:KATK_Version" + ', nhánh ' + "$global:KATK_Branch" + ', ' + (Split-Path -Leaf $f))
    } catch { $global:KATK_LogFile = $null }
}

function global:Get-KATKDeviceId {

    $sha = [Security.Cryptography.SHA1]::Create()
    $h = $sha.ComputeHash([Text.Encoding]::UTF8.GetBytes('KATK|' + $env:COMPUTERNAME))
    return 'KT' + (-join ($h[0..2] | ForEach-Object { $_.ToString('X2') }))
}

function global:Protect-KATKText([string]$Text) {

    if (-not $Text) { return $Text }
    $t = [regex]::Replace($Text, '(?<![A-Z0-9])(?:[A-Z0-9]{5}-){4}([A-Z0-9]{5})(?![A-Z0-9])', 'XXXXX-XXXXX-XXXXX-XXXXX-$1')
    $t = [regex]::Replace($t, '(?im)^(Username|RunAs User|Machine|Host Application):.*$', '$1: (đã ẩn)')
    $t = [regex]::Replace($t, '(?i)(\\Users\\)[^\\\r\n"'']+', '$1<user>')

    foreach ($dom in @($env:USERDOMAIN, $env:COMPUTERNAME) | Where-Object { $_ } | Select-Object -Unique) {
        if ("$env:USERNAME") { $t = [regex]::Replace($t, '(?i)' + [regex]::Escape($dom) + '\\' + [regex]::Escape($env:USERNAME) + '(?![\w])', '<may>\<user>') }
    }
    $pc = "$env:COMPUTERNAME"
    if ($pc.Length -ge 4 -and $pc -notmatch '^(?i)(KATK|ADMIN|USER|PC|WINDOWS)$') {
        $t = [regex]::Replace($t, '(?i)(?<![\w-])' + [regex]::Escape($pc) + '(?![\w-])', '<may>')
    }

    $lines = $t -split "`n"; $mask = $false
    for ($i = 0; $i -lt $lines.Count; $i++) {
        $hit = $lines[$i] -match '(?i)mã kết nối|mã mới \('
        if ($hit -or $mask) { $lines[$i] = [regex]::Replace($lines[$i], '(?<![\d-])\d{4,12}(?![\d-])', '****') }
        $mask = $hit
    }
    return ($lines -join "`n")
}

function global:Read-KATKTail([string]$Path, [int]$MaxBytes) {

    try {
        $fs = New-Object IO.FileStream($Path, [IO.FileMode]::Open, [IO.FileAccess]::Read, ([IO.FileShare]::ReadWrite -bor [IO.FileShare]::Delete))
        try {
            $take = [Math]::Min($fs.Length, [long]$MaxBytes)
            if ($fs.Length -gt $take) { [void]$fs.Seek($fs.Length - $take, [IO.SeekOrigin]::Begin) }
            $buf = New-Object byte[] $take; $read = 0
            while ($read -lt $take) { $n = $fs.Read($buf, $read, $take - $read); if ($n -le 0) { break }; $read += $n }
        } finally { $fs.Dispose() }
        $enc = if ($buf.Length -ge 2 -and $buf[0] -eq 0xFF -and $buf[1] -eq 0xFE) { [Text.Encoding]::Unicode } else { [Text.Encoding]::UTF8 }
        return $enc.GetString($buf, 0, $read)
    } catch { return $null }
}

function global:Get-KATKSystemInfo {
    $o = New-Object Collections.Generic.List[string]
    $o.Add("KATK Tools $global:KATK_Version | nhánh $global:KATK_Branch")
    $o.Add("Windows: " + [Environment]::OSVersion.VersionString)
    $wmi = @(
        @('Win32_OperatingSystem', 'Caption,Version,BuildNumber,OSArchitecture,MUILanguages'),
        @('Win32_ComputerSystem', 'Manufacturer,Model,SystemType,TotalPhysicalMemory'),
        @('Win32_BaseBoard', 'Manufacturer,Product'),
        @('Win32_Processor', 'Name'),
        @('Win32_BIOS', 'SMBIOSBIOSVersion,ReleaseDate')
    )
    foreach ($w in $wmi) {
        try {
            foreach ($x in @(Get-CimInstance $w[0] -ErrorAction Stop)) {
                $o.Add($w[0] + ': ' + (($w[1] -split ',' | ForEach-Object { $v = $x.$_; if ($v -is [DateTime]) { $v = $v.ToString('yyyyMMdd') }; $_ + '=' + (@($v) -join ' ') }) -join ' | '))
            }
        } catch { $o.Add($w[0] + ': (không đọc được)') }
    }
    try { $u = Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion' -ErrorAction Stop; $o.Add("Bản Windows: $($u.EditionID) $($u.DisplayVersion) build $($u.CurrentBuild).$($u.UBR)") } catch { }
    $o.Add("PowerShell: $($PSVersionTable.PSVersion) | quyền Admin: $(Test-KATKAdmin) | Windows Terminal: $([bool]$env:WT_SESSION)")
    try { $mp = Get-MpComputerStatus -ErrorAction Stop; $o.Add("Defender: quét thời gian thực=$($mp.RealTimeProtectionEnabled) | Tamper=$($mp.IsTamperProtected) | SAC=$($mp.SmartAppControlState)") } catch { }
    try { $o.Add("Smart App Control (registry): " + (Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\CI\Policy' -ErrorAction Stop).VerifiedAndReputablePolicyState) } catch { }
    try { foreach ($d in @(Get-CimInstance Win32_LogicalDisk -Filter 'DriveType=3' -ErrorAction Stop)) { $o.Add(("Ổ {0} {1}: trống {2:N1} / {3:N1} GB" -f $d.DeviceID, $d.FileSystem, ($d.FreeSpace / 1GB), ($d.Size / 1GB))) } } catch { }
    try { $o.Add("Mạng: " + ((@(Get-NetAdapter -Physical -ErrorAction Stop | Where-Object Status -eq 'Up' | ForEach-Object { $_.InterfaceDescription + ' (' + $_.LinkSpeed + ')' })) -join '; ')) } catch { }
    return ($o -join "`r`n")
}

function global:Get-KATKNetInfo {
    $o = New-Object Collections.Generic.List[string]
    $o.Add('Thông tin mạng của máy gửi báo lỗi')
    try {
        $up = @(Get-NetAdapter -ErrorAction Stop | Where-Object { $_.Status -eq 'Up' })
        $real = @($up | Where-Object { $_.InterfaceDescription -notmatch 'VMware|Virtual|Hyper-V' })
        if ($real.Count -eq 0) { $real = $up }
        if ($real.Count -eq 0) { $o.Add('(không có kết nối mạng)'); return ($o -join "`r`n") }
        $url = if ($env:KATK_BAOLOI_URL) { $env:KATK_BAOLOI_URL.TrimEnd('/') } else { 'https://baoloi.katk.io.vn' }
        $pub = '(không lấy được)'
        try {
            $t = "$(Invoke-RestMethod -Uri "$url/cdn-cgi/trace" -TimeoutSec 6 -UserAgent 'KATK-BaoLoi/1' -ErrorAction Stop)"
            if ($t -match '(?m)^ip=([0-9A-Fa-f.:]{3,45})\s*$') { $pub = $Matches[1] }
        } catch { }
        $ssid = '(không đọc được tên)'
        foreach ($l in @(netsh wlan show interfaces 2>$null)) { if ("$l" -match '^\s*SSID\s*:\s*(.+?)\s*$') { $ssid = $Matches[1]; break } }
        foreach ($a in $real) {
            $ip = @(Get-NetIPAddress -InterfaceIndex $a.InterfaceIndex -AddressFamily IPv4 -ErrorAction SilentlyContinue | ForEach-Object { $_.IPAddress }) -join ', '
            if (-not $ip) { continue }
            $w = if ("$($a.PhysicalMediaType)" -match '802\.11') { $ssid } else { '(mạng dây)' }
            $o.Add("WiFi: $w | Adapter: $($a.Name) ($($a.InterfaceDescription)) | Speed: $($a.LinkSpeed) | IP Local: $ip | IP Public: $pub")
        }
    } catch { $o.Add('(không đọc được)') }
    return ($o -join "`r`n")
}

function global:Get-KATKBugFiles([int]$MaxEach = 3MB) {
    $files = [ordered]@{}
    $files['he-thong.txt'] = Protect-KATKText (Get-KATKSystemInfo)
    $errs = New-Object Text.StringBuilder
    foreach ($e in @($global:Error | Select-Object -First 60)) {
        try {
            [void]$errs.AppendLine('• ' + "$($e.Exception.Message)".Trim())
            if ($e.InvocationInfo -and $e.InvocationInfo.PositionMessage) { [void]$errs.AppendLine(($e.InvocationInfo.PositionMessage -split "`n" | Select-Object -First 2) -join "`n") }
            if ($e.ScriptStackTrace) { [void]$errs.AppendLine(($e.ScriptStackTrace -split "`n" | Select-Object -First 4) -join "`n") }
            [void]$errs.AppendLine()
        } catch { }
    }
    $files['loi-powershell.txt'] = Protect-KATKText ("60 lỗi PowerShell gần nhất (mới nhất trước):`r`n`r`n" + $errs.ToString())
    if (Test-Path $global:KATK_LogDir) {
        foreach ($f in @(Get-ChildItem $global:KATK_LogDir -File -ErrorAction SilentlyContinue | Sort-Object LastWriteTime -Descending | Select-Object -First 20)) {
            $t = Read-KATKTail $f.FullName $MaxEach
            if ($null -ne $t) { $files['Logs/' + $f.Name] = Protect-KATKText $t }
        }
    }
    return $files
}

function global:New-KATKBugZip([string]$Desc, [int]$MaxEach = 3MB) {
    Add-Type -AssemblyName System.IO.Compression
    $ms = New-Object IO.MemoryStream
    $zip = New-Object IO.Compression.ZipArchive($ms, [IO.Compression.ZipArchiveMode]::Create, $true)
    $utf8 = New-Object Text.UTF8Encoding($true)
    $add = {
        param($name, $text)
        $e = $zip.CreateEntry($name, [IO.Compression.CompressionLevel]::Optimal)
        $b = $utf8.GetBytes("$text")
        $s = $e.Open(); try { $s.Write($utf8.GetPreamble(), 0, 3); $s.Write($b, 0, $b.Length) } finally { $s.Dispose() }
    }
    & $add 'mo-ta.txt' (Protect-KATKText ("Mô tả của người dùng:`r`n" + $(if ($Desc) { $Desc } else { '(không ghi)' }) + "`r`n`r`nGửi lúc: " + (Get-Date -Format 'yyyy-MM-dd HH:mm:ss zzz')))
    & $add 'mang.txt' (Get-KATKNetInfo)
    $files = Get-KATKBugFiles $MaxEach
    foreach ($k in $files.Keys) { & $add $k $files[$k] }
    $zip.Dispose()
    return $ms.ToArray()
}

function global:Send-KATKBugZip([byte[]]$Zip, [string]$Desc) {

    $url = if ($env:KATK_BAOLOI_URL) { $env:KATK_BAOLOI_URL.TrimEnd('/') } else { 'https://baoloi.katk.io.vn' }
    $r = [pscustomobject]@{ Ok = $false; Code = ''; Reason = ''; Detail = ''; RetryMin = 0; Limit = 0 }
    $text = $null
    try {
        [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
        $req = [Net.HttpWebRequest][Net.WebRequest]::Create("$url/report")
        $req.Method = 'POST'; $req.Timeout = 120000; $req.ReadWriteTimeout = 120000; $req.UserAgent = 'KATK-BaoLoi/1'
        $req.ServicePoint.Expect100Continue = $false
        $req.Headers['X-App'] = 'kt'
        $req.Headers['X-Device'] = Get-KATKDeviceId
        $req.Headers['X-Version'] = ("$global:KATK_Version $global:KATK_Branch").Trim()
        $d = "$Desc".Trim(); if ($d.Length -gt 500) { $d = $d.Substring(0, 500) }
        if ($d) { $req.Headers['X-Desc'] = [Uri]::EscapeDataString($d) }
        $req.ContentType = 'application/zip'; $req.ContentLength = $Zip.Length
        $s = $req.GetRequestStream(); try { $s.Write($Zip, 0, $Zip.Length) } finally { $s.Dispose() }
        $resp = $req.GetResponse()
        try { $text = (New-Object IO.StreamReader($resp.GetResponseStream(), [Text.Encoding]::UTF8)).ReadToEnd() } finally { $resp.Dispose() }
    }
    catch [Net.WebException] {
        $resp = $_.Exception.Response
        if ($resp) { try { $text = (New-Object IO.StreamReader($resp.GetResponseStream(), [Text.Encoding]::UTF8)).ReadToEnd() } catch { }; $r.Detail = "HTTP $([int]$resp.StatusCode)" }
        else { $r.Reason = 'network'; $r.Detail = $_.Exception.Message; return $r }
    }
    catch { $r.Reason = 'network'; $r.Detail = $_.Exception.Message; return $r }
    try {
        $j = $text | ConvertFrom-Json -ErrorAction Stop
        $r.Ok = [bool]$j.ok; $r.Code = "$($j.code)"; $r.Reason = "$($j.reason)"; if ($j.detail) { $r.Detail = "$($j.detail)" }
        $r.RetryMin = [int]("0$($j.retryMin)"); $r.Limit = [int]("0$($j.limit)")
    }
    catch { $r.Reason = 'busy' }
    if (-not $r.Ok -and -not $r.Reason) { $r.Reason = 'server' }
    return $r
}

function global:Get-KATKBugMessage($R) {
    switch ($R.Reason) {
        'rate'      { return "Máy này đã gửi $([Math]::Max(2, $R.Limit)) báo lỗi trong 1 giờ qua. Thử lại sau khoảng $([Math]::Max(1, $R.RetryMin)) phút." }
        'rate_ip'   { return "Mạng này đã gửi quá nhiều báo lỗi trong 1 giờ qua. Thử lại sau khoảng $([Math]::Max(1, $R.RetryMin)) phút." }
        'full'      { return "Máy chủ báo lỗi đang tạm ngưng nhận (đã chạm giới hạn miễn phí). Thử lại sau." }
        'busy'      { return "Máy chủ báo lỗi đang quá tải. Thử lại sau." }
        'too_large' { return "Báo cáo quá lớn để gửi." }
        'network'   { return "Không kết nối được máy chủ báo lỗi. Kiểm tra mạng rồi thử lại." }
        'bad_app'   { return "Máy chủ báo lỗi chưa nhận báo cáo từ KATK Tools." }
        default     { return "Gửi không thành công ($($R.Reason) $($R.Detail))." }
    }
}

$global:KATK_BugExeSha = '9815BAF5EB8D9BB990B016F332E0501439295E5FDEEDB0537CC54F862C2358D1'

function global:Get-KATKSha256([byte[]]$Data) {
    $sha = [Security.Cryptography.SHA256]::Create()
    try { return -join ($sha.ComputeHash($Data) | ForEach-Object { $_.ToString('X2') }) } finally { $sha.Dispose() }
}

function global:Start-KATKBugDownload {

    if (Test-KATKExeBlocked) { return }
    if ($global:KATK_BugExe -or ($global:KATK_BugTask -and -not $global:KATK_BugTask.IsCompleted)) { return }
    try {
        $f = Join-Path $global:KATK_Dir 'BaoLoi\KATKBaoLoi.exe'
        if (Test-Path -LiteralPath $f) {
            $b = [IO.File]::ReadAllBytes($f)
            if ((Get-KATKSha256 $b) -eq $global:KATK_BugExeSha) { $global:KATK_BugExe = $b; return }
        }
        $wc = New-Object Net.WebClient
        $global:KATK_BugTask = $wc.DownloadDataTaskAsync([Uri]"$global:KATK_BaseUrl/modules/BugReport/KATKBaoLoi.exe")
    } catch { $global:KATK_BugTask = $null }
}

function global:Get-KATKBugExe {

    if (-not $global:KATK_BugExe) {
        Start-KATKBugDownload
        if (-not $global:KATK_BugExe) {
            try {
                if ($global:KATK_BugTask -and $global:KATK_BugTask.Wait(15000)) {
                    $b = $global:KATK_BugTask.Result
                    if ((Get-KATKSha256 $b) -eq $global:KATK_BugExeSha) { $global:KATK_BugExe = $b }
                    else { Write-KATKLog 'Hộp thoại báo lỗi: tệp tải về không khớp mã SHA256' }
                }
            } catch { Write-KATKLog ('Hộp thoại báo lỗi: không tải được, ' + $_.Exception.GetBaseException().Message) }
            if ($global:KATK_BugTask -and $global:KATK_BugTask.IsCompleted) { $global:KATK_BugTask = $null }
        }
    }
    if (-not $global:KATK_BugExe) { return $null }
    $dir = Join-Path $global:KATK_Dir 'BaoLoi'
    $f = Join-Path $dir 'KATKBaoLoi.exe'
    if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Force $dir | Out-Null }
    if ((Test-Path -LiteralPath $f) -and (Get-KATKSha256 ([IO.File]::ReadAllBytes($f))) -eq $global:KATK_BugExeSha) { return $f }
    [IO.File]::WriteAllBytes($f, $global:KATK_BugExe)
    return $f
}

function global:Open-KATKBugDialog {

    $data = $null
    try {
        $exe = Get-KATKBugExe
        if (-not $exe) { return $false }
        $data = Join-Path $global:KATK_Dir ('BaoLoi\goi-' + [guid]::NewGuid().ToString('N'))
        New-Item -ItemType Directory -Force (Join-Path $data 'Logs') -ErrorAction Stop | Out-Null
        $log = Join-Path $global:KATK_LogDir 'su-kien.log'
        $ver = "$global:KATK_Version $global:KATK_Branch".Trim()
        $p = Start-Process -FilePath $exe -ArgumentList "--dir `"$data`" --device $(Get-KATKDeviceId) --ver `"$ver`" --log `"$log`"" -PassThru -ErrorAction Stop
        $null = $p.Handle
        Write-KATKLog 'Mở hộp thoại báo lỗi'
        $files = Get-KATKBugFiles
        $utf8 = New-Object Text.UTF8Encoding($true)
        try {
            foreach ($k in $files.Keys) { [IO.File]::WriteAllText((Join-Path $data ($k -replace '/', '\')), "$($files[$k])", $utf8) }
            [IO.File]::WriteAllText((Join-Path $data 'xong.txt'), 'xong')
        } catch { }
        for ($i = 0; $i -lt 40 -and -not $p.HasExited; $i++) {
            $p.Refresh()
            if ($p.MainWindowHandle -ne [IntPtr]::Zero) { break }
            Start-Sleep -Milliseconds 250
        }
        if ($p.HasExited -and $p.ExitCode -ne 0) {
            Remove-Item -LiteralPath $data -Recurse -Force -ErrorAction SilentlyContinue
            Write-KATKLog "Hộp thoại báo lỗi tự đóng, mã $($p.ExitCode)"
            return $false
        }
        return $true
    }
    catch {
        Write-KATKLog ('Không mở được hộp thoại báo lỗi: ' + $_.Exception.Message)
        if ($data) { Remove-Item -LiteralPath $data -Recurse -Force -ErrorAction SilentlyContinue }
        return $false
    }
}

function global:Test-KATKExeBlocked {
    try { return (Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\CI\Policy' -ErrorAction Stop).VerifiedAndReputablePolicyState -eq 1 } catch { return $false }
}

function global:Start-KATKBugSend([string]$Desc) {
    $iss = [Management.Automation.Runspaces.InitialSessionState]::CreateDefault()
    foreach ($c in @(Get-Command -CommandType Function | Where-Object { $_.Name -like '*-KATK*' })) {
        $iss.Commands.Add((New-Object Management.Automation.Runspaces.SessionStateFunctionEntry(($c.Name -replace '^global:', ''), $c.Definition)))
    }
    $rs = [RunspaceFactory]::CreateRunspace($iss)
    $rs.Open()
    foreach ($n in 'KATK_Dir', 'KATK_LogDir', 'KATK_Version', 'KATK_Branch') { $rs.SessionStateProxy.SetVariable($n, (Get-Variable -Name $n -Scope Global -ValueOnly -ErrorAction SilentlyContinue)) }
    $ps = [PowerShell]::Create()
    $ps.Runspace = $rs
    [void]$ps.AddScript({
        param($Desc, $Errs)
        $global:Error.Clear()
        foreach ($e in $Errs) { [void]$global:Error.Add($e) }
        $zip = New-KATKBugZip $Desc
        if ($zip.Length -gt 9MB) { $zip = New-KATKBugZip $Desc 1MB }
        if ($zip.Length -gt 9MB) { $zip = New-KATKBugZip $Desc 256KB }
        $r = Send-KATKBugZip $zip $Desc
        $saved = ''
        if ($r.Ok) { Write-KATKLog "Đã gửi báo lỗi $($r.Code)" }
        else {
            Write-KATKLog "Gửi báo lỗi không được: $($r.Reason) $($r.Detail)"
            $saved = Save-KATKBugZip $zip
        }
        return [pscustomobject]@{ Ok = $r.Ok; Code = $r.Code; Message = $(if ($r.Ok) { '' } else { Get-KATKBugMessage $r }); Saved = $saved }
    }).AddArgument($Desc).AddArgument(@($global:Error | Select-Object -First 60))
    return @{ PS = $ps; Runspace = $rs; Async = $ps.BeginInvoke() }
}

function global:Save-KATKBugZip([byte[]]$Zip) {
    foreach ($dir in [Environment]::GetFolderPath('Desktop'), $env:TEMP) {
        if (-not $dir) { continue }
        try {
            $p = Join-Path $dir ('KATK-BaoLoi_' + (Get-Date -Format 'yyyyMMdd-HHmmss') + '.zip')
            [IO.File]::WriteAllBytes($p, $Zip)
            return $p
        } catch { }
    }
    return ''
}

function global:Open-KATKBugWindow {

    if ([Threading.Thread]::CurrentThread.GetApartmentState() -ne 'STA') { return $false }
    try {
        Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase -ErrorAction Stop
        $btn = '<ControlTemplate TargetType="Button"><Border x:Name="b" CornerRadius="6" Background="{TemplateBinding Background}" BorderBrush="{TemplateBinding BorderBrush}" BorderThickness="1"><ContentPresenter Margin="{TemplateBinding Padding}" HorizontalAlignment="Center" VerticalAlignment="Center"/></Border><ControlTemplate.Triggers><Trigger Property="IsMouseOver" Value="True"><Setter TargetName="b" Property="Opacity" Value="0.85"/></Trigger><Trigger Property="IsKeyboardFocused" Value="True"><Setter TargetName="b" Property="BorderBrush" Value="#B0FFFFFF"/></Trigger></ControlTemplate.Triggers></ControlTemplate>'
        [xml]$x = @"
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml" Title="Gửi báo lỗi cho KATK" Width="500" SizeToContent="Height" ResizeMode="CanMinimize" WindowStartupLocation="CenterScreen" Topmost="True" Background="#14171B" Foreground="#F1F3F5" FontFamily="Segoe UI" FontSize="13.5" UseLayoutRounding="True" TextOptions.TextFormattingMode="Display">
  <Window.Resources>
    <Style x:Key="Nut" TargetType="Button"><Setter Property="Template"><Setter.Value>$btn</Setter.Value></Setter><Setter Property="Background" Value="#262B31"/><Setter Property="BorderBrush" Value="#343A42"/><Setter Property="Foreground" Value="#F1F3F5"/><Setter Property="Padding" Value="16,8"/><Setter Property="MinWidth" Value="100"/><Setter Property="Margin" Value="8,0,0,0"/><Setter Property="Cursor" Value="Hand"/><Setter Property="FocusVisualStyle" Value="{x:Null}"/></Style>
    <Style x:Key="Chinh" TargetType="Button" BasedOn="{StaticResource Nut}"><Setter Property="Background" Value="#E53935"/><Setter Property="BorderBrush" Value="#E53935"/><Setter Property="FontWeight" Value="SemiBold"/></Style>
    <Style x:Key="O" TargetType="TextBox"><Setter Property="Background" Value="#0E1013"/><Setter Property="Foreground" Value="#F1F3F5"/><Setter Property="CaretBrush" Value="#F1F3F5"/><Setter Property="BorderBrush" Value="#343A42"/><Setter Property="Padding" Value="8,7"/></Style>
  </Window.Resources>
  <StackPanel Margin="22,18">
    <StackPanel x:Name="Nhap">
      <TextBlock Foreground="#B9C0C8" TextWrapping="Wrap" LineHeight="20" Text="Gửi nhật ký KATK Tools, thông tin máy (hãng, model, CPU, RAM, ổ đĩa, bản Windows) và mạng (tên Wi-Fi, địa chỉ IP) để KATK tìm lỗi, không dùng cho mục đích khác. Đã che tên máy, tên người dùng, khoá Windows, mã kết nối máy in."/>
      <DockPanel Margin="0,14,0,6"><TextBlock x:Name="Dem" DockPanel.Dock="Right" FontSize="12" Foreground="#8A929C" Text="0/500"/><TextBlock FontSize="12.5" Foreground="#B9C0C8" Text="Mô tả ngắn (không bắt buộc)"/></DockPanel>
      <TextBox x:Name="MoTa" Style="{StaticResource O}" Height="96" MaxLength="500" AcceptsReturn="True" TextWrapping="Wrap" VerticalScrollBarVisibility="Auto"/>
      <TextBlock FontSize="12" Foreground="#8A929C" Margin="0,6,0,0" TextWrapping="Wrap" Text="Ví dụ: cài máy in Canon LBP2900 báo lỗi 0x709. Nếu Unikey không gõ được dấu ở đây, cứ gõ không dấu."/>
      <StackPanel Orientation="Horizontal" HorizontalAlignment="Right" Margin="0,18,0,0"><Button x:Name="Huy" Content="Hủy" Style="{StaticResource Nut}"/><Button x:Name="Gui" Content="Gửi" Style="{StaticResource Chinh}"/></StackPanel>
    </StackPanel>
    <StackPanel x:Name="Cho" Visibility="Collapsed">
      <TextBlock FontSize="18" FontWeight="SemiBold" Margin="0,0,0,8" Text="Đang gửi báo lỗi..."/>
      <TextBlock Foreground="#B9C0C8" TextWrapping="Wrap" LineHeight="20" Text="Đang gom nhật ký và gửi cho KATK. Mạng chậm có thể mất một hai phút."/>
      <ProgressBar IsIndeterminate="True" Height="4" Margin="0,16,0,4" Background="#262B31" Foreground="#E53935" BorderThickness="0"/>
    </StackPanel>
    <StackPanel x:Name="Xong" Visibility="Collapsed">
      <TextBlock x:Name="KqDau" FontSize="18" FontWeight="SemiBold" Margin="0,0,0,8"/>
      <TextBlock x:Name="KqChu" Foreground="#B9C0C8" TextWrapping="Wrap" LineHeight="20"/>
      <TextBox x:Name="Ma" Style="{StaticResource O}" IsReadOnly="True" FontSize="24" FontWeight="SemiBold" TextAlignment="Center" Margin="0,14,0,0"/>
      <StackPanel Orientation="Horizontal" HorizontalAlignment="Right" Margin="0,18,0,0"><Button x:Name="Phu" Style="{StaticResource Nut}"/><Button x:Name="ThuLai" Content="Thử lại" Style="{StaticResource Nut}"/><Button x:Name="Dong" Content="Đóng" Style="{StaticResource Chinh}"/></StackPanel>
    </StackPanel>
  </StackPanel>
</Window>
"@
        $w = [Windows.Markup.XamlReader]::Load((New-Object Xml.XmlNodeReader $x))
        $ui = @{ W = $w; Job = $null; Saved = '' }
        foreach ($n in 'Nhap', 'Dem', 'MoTa', 'Huy', 'Gui', 'Cho', 'Xong', 'KqDau', 'KqChu', 'Ma', 'Phu', 'ThuLai', 'Dong') { $ui[$n] = $w.FindName($n) }
        $global:KATK_BugUi = $ui
        $ui.Show = { param($name) foreach ($k in 'Nhap', 'Cho', 'Xong') { $global:KATK_BugUi[$k].Visibility = if ($k -eq $name) { 'Visible' } else { 'Collapsed' } } }
        $ui.Timer = New-Object Windows.Threading.DispatcherTimer
        $ui.Timer.Interval = [TimeSpan]::FromMilliseconds(250)
        $ui.Timer.Add_Tick({
            $u = $global:KATK_BugUi
            if (-not $u.Job.Async.IsCompleted) { return }
            $u.Timer.Stop()
            $r = $null; $err = ''
            try { $r = @($u.Job.PS.EndInvoke($u.Job.Async))[-1] } catch { $err = $_.Exception.GetBaseException().Message; Write-KATKLog "Gửi báo lỗi không được: $err" }
            try { $u.Job.PS.Dispose(); $u.Job.Runspace.Dispose() } catch { }
            $u.Job = $null
            $ok = [bool]($r -and $r.Ok)
            $u.Ma.Visibility = if ($ok) { 'Visible' } else { 'Collapsed' }
            $u.ThuLai.Visibility = if ($ok) { 'Collapsed' } else { 'Visible' }
            if ($ok) {
                $u.KqDau.Text = 'Đã gửi báo lỗi'; $u.KqDau.Foreground = '#3DDC97'
                $u.KqChu.Text = 'Báo mã này cho KATK khi liên hệ để được hỗ trợ nhanh.'
                $u.Ma.Text = $r.Code; $u.Phu.Content = 'Chép mã'; $u.Phu.Visibility = 'Visible'; $u.Saved = ''
            }
            else {
                $u.KqDau.Text = 'Chưa gửi được'; $u.KqDau.Foreground = '#FF7A7A'
                $u.Saved = if ($r) { "$($r.Saved)" } else { '' }
                $u.KqChu.Text = $(if ($r) { $r.Message } else { "Không gom được nhật ký: $err" }) + $(if ($u.Saved) { "`n`nĐã lưu báo cáo tại $($u.Saved). Có thể gửi tệp này cho KATK qua Zalo hoặc email." } else { '' })
                $u.Phu.Content = 'Mở thư mục'; $u.Phu.Visibility = if ($u.Saved) { 'Visible' } else { 'Collapsed' }
            }
            & $u.Show 'Xong'
            [void]$u.Dong.Focus()
        })
        $ui.MoTa.Add_TextChanged({ $global:KATK_BugUi.Dem.Text = "$($global:KATK_BugUi.MoTa.Text.Length)/500" })
        $ui.Huy.Add_Click({ $global:KATK_BugUi.W.Close() })
        $ui.Dong.Add_Click({ $global:KATK_BugUi.W.Close() })
        $ui.ThuLai.Add_Click({ & $global:KATK_BugUi.Show 'Nhap' })
        $ui.Gui.Add_Click({
            $u = $global:KATK_BugUi
            & $u.Show 'Cho'
            Write-KATKLog 'Người dùng gửi báo lỗi'
            $u.Job = Start-KATKBugSend $u.MoTa.Text.Trim()
            $u.Timer.Start()
        })
        $ui.Phu.Add_Click({
            $u = $global:KATK_BugUi
            if ($u.Saved) { Start-Process explorer.exe "/select,`"$($u.Saved)`""; return }
            try { [Windows.Clipboard]::SetText($u.Ma.Text); $u.Phu.Content = 'Đã chép' } catch { [void]$u.Ma.Focus(); $u.Ma.SelectAll(); $u.Phu.Content = 'Bấm Ctrl+C' }
        })
        $w.Add_KeyDown({ if ($_.Key -eq 'Escape') { $global:KATK_BugUi.W.Close() } })
        $w.Add_Closing({ if ($global:KATK_BugUi.Job) { $_.Cancel = $true } })
        $w.Add_ContentRendered({ $u = $global:KATK_BugUi; [void]$u.W.Activate(); [void]$u.MoTa.Focus() })
        Write-KATKLog 'Mở hộp thoại báo lỗi (cửa sổ PowerShell)'
        [void]$w.ShowDialog()
        return $true
    }
    catch {
        Write-KATKLog ('Không mở được cửa sổ báo lỗi: ' + $_.Exception.GetBaseException().Message)
        return $false
    }
    finally { $global:KATK_BugUi = $null }
}

function global:Show-KATKBugReport {
    Clear-Host
    Write-Host ""
    Write-Host "Đang mở hộp thoại báo lỗi..." -ForegroundColor Cyan
    if (-not (Test-KATKExeBlocked) -and (Open-KATKBugDialog)) { return }
    if (Open-KATKBugWindow) { return }
    Clear-Host
    Show-KATKHeader "GỬI BÁO LỖI CHO KATK"
    Write-Host ""
    Write-Host "Sẽ gửi cho KATK:" -ForegroundColor Yellow
    Write-Host " • Nhật ký KATK Tools trên máy này (C:\KATK-Tools\Logs)" -ForegroundColor Gray
    Write-Host " • Thông tin máy: hãng, model, CPU, RAM, ổ đĩa, phiên bản Windows" -ForegroundColor Gray
    Write-Host " • Thông tin mạng: tên Wi-Fi, địa chỉ IP (không gửi mật khẩu Wi-Fi)" -ForegroundColor Gray
    Write-Host "Chỉ dùng để kiểm lỗi và xử lý kỹ thuật, không dùng cho mục đích khác." -ForegroundColor DarkGray
    Write-Host "Đã che trước khi gửi: tên máy, tên người dùng, khoá Windows, mã kết nối máy in." -ForegroundColor DarkGray
    Write-Host "Nhật ký tự xoá khi khởi động lại máy." -ForegroundColor DarkGray
    Write-Host ""
    Write-KATKLine
    $desc = Read-Host "Mô tả ngắn lỗi gặp phải (Enter = bỏ qua, 0 = Hủy)"
    if ("$desc".Trim() -eq '0') { return }
    Write-KATKLog "Người dùng gửi báo lỗi"
    Write-Host ""
    Write-Host "Đang đóng gói và gửi..." -ForegroundColor Cyan
    $zip = New-KATKBugZip $desc
    if ($zip.Length -gt 9MB) { $zip = New-KATKBugZip $desc 1MB }
    if ($zip.Length -gt 9MB) { $zip = New-KATKBugZip $desc 256KB }
    $r = Send-KATKBugZip $zip $desc
    Write-Host ""
    if ($r.Ok) {
        Write-KATKLog "Đã gửi báo lỗi $($r.Code)"
        Show-KATKBox "✅ ĐÃ GỬI BÁO LỖI - MÃ: $($r.Code)" -Color Green -TextColor Yellow
        $copied = $false
        try { Set-Clipboard -Value $r.Code -ErrorAction Stop; $copied = $true } catch { }
        Write-Host "Hãy gửi mã $($r.Code) cho KATK để được hỗ trợ$(if ($copied) { ' (đã chép sẵn, dán bằng Ctrl+V)' })." -ForegroundColor White
    }
    else {
        $msg = Get-KATKBugMessage $r
        Write-KATKLog "Gửi báo lỗi không được: $($r.Reason) $($r.Detail)"
        Write-Host "❌ $msg" -ForegroundColor Red
        $p = Save-KATKBugZip $zip
        if ($p) {
            Write-Host "Đã lưu báo cáo tại: $p" -ForegroundColor Yellow
            Write-Host "Có thể gửi tệp này cho KATK qua Zalo / email." -ForegroundColor Gray
        }
    }
    Wait-KATKBack
}

if (Test-KATKAdmin) { Start-KATKLog }
