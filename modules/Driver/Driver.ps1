if (-not (Get-Command Show-KATKHeader -ErrorAction SilentlyContinue)) {
    $katkBase = if ($global:KATK_BaseUrl) { $global:KATK_BaseUrl } else { "https://raw.githubusercontent.com/katk410/KATK-Tools/stable" }
    Invoke-Expression ((Invoke-RestMethod -Uri "$katkBase/core/UI.ps1" -UseBasicParsing).TrimStart([char]0xFEFF))
}
Assert-KATKAdmin
[System.Net.ServicePointManager]::SecurityProtocol = [System.Net.SecurityProtocolType]::Tls12

$global:KD_Home = $global:KATK_Dir
$global:KD_Arch = if ("$env:PROCESSOR_ARCHITECTURE$env:PROCESSOR_ARCHITEW6432" -match 'ARM64') { 'arm64' } else { 'x64' }
$global:KD_Build = [int](Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion').CurrentBuildNumber
$global:KD_Extra = @()

try {
    if (-not ('KATKDriver.Api' -as [type])) {
        $kdText = if ($global:KATK_DrvLocal) { [IO.File]::ReadAllText((Join-Path $global:KATK_DrvLocal 'Kho.cs')) }
        else { (Invoke-RestMethod -Uri "$(if ($global:KATK_BaseUrl) { $global:KATK_BaseUrl } else { 'https://raw.githubusercontent.com/katk410/KATK-Tools/stable' })/modules/Driver/Kho.cs" -UseBasicParsing -ErrorAction Stop).TrimStart([char]0xFEFF) }
        Add-Type -TypeDefinition $kdText -ReferencedAssemblies System.Core, System.IO.Compression -ErrorAction Stop
    }
}
catch {
    Write-Host "❌ Không tải được KATK Driver, vui lòng kiểm tra mạng hoặc liên hệ ADMIN!" -ForegroundColor Red
    Write-Host "Chi tiết: $($_.Exception.Message)" -ForegroundColor DarkGray
    Wait-KATKBack
    return
}

function Read-KDNumbers([string]$Text, [int]$Max) {
    $out = @()
    foreach ($tok in ($Text -split '[\s,;]+' | Where-Object { $_ })) {
        if ($tok -match '^(\d{1,4})-(\d{1,4})$') { foreach ($n in [int]$Matches[1]..[int]$Matches[2]) { $out += $n } }
        elseif ($tok -match '^\d{1,4}$') { $out += [int]$tok }
    }
    return @($out | Where-Object { $_ -ge 1 -and $_ -le $Max } | Select-Object -Unique)
}

function Format-KDSize([long]$Bytes) {
    if ($Bytes -ge 1GB) { return ('{0:0.#} GB' -f ($Bytes / 1GB)) }
    return ('{0:0} MB' -f [Math]::Max(1, $Bytes / 1MB))
}

function Get-KDDevices {

    $out = @()
    foreach ($r in [KATKDriver.Api]::Devices()) {
        $e = @{ DeviceID = $r[0]; Name = $r[1]; PNPClass = $r[2]; Service = $r[3]; ConfigManagerErrorCode = $r[5]; HardwareID = $r[6]; CompatibleID = $r[7] }
        $hid = @($e.HardwareID | Where-Object { $_ })
        if ($hid.Count -eq 0 -or $hid[0] -notmatch '^(PCI|USB|ACPI|HDAUDIO|INTELAUDIO|SD)\\') { continue }
        $x = $null
        $dk = $r[4]
        if ($dk) {
            $rk = [Microsoft.Win32.Registry]::LocalMachine.OpenSubKey("SYSTEM\CurrentControlSet\Control\Class\$dk")
            if ($rk) { $x = @{ InfName = $rk.GetValue('InfPath'); DriverVersion = $rk.GetValue('DriverVersion'); DriverProviderName = $rk.GetValue('ProviderName'); DriverDate = $rk.GetValue('DriverDate') }; $rk.Close() }
        }
        $d = New-Object KATKDriver.KhoDevice
        $d.Name = "$($e.Name)"; $d.Class = "$($e.PNPClass)"; $d.Instance = "$($e.DeviceID)"; $d.Inf = "$($x.InfName)"
        foreach ($i in $hid) { $d.Ids.Add("$i".ToUpperInvariant()) }
        $d.HardwareCount = $hid.Count
        foreach ($i in @($e.CompatibleID | Where-Object { $_ })) { $d.Ids.Add("$i".ToUpperInvariant()) }
        $code = [int]$e.ConfigManagerErrorCode
        $d.Started = $code -eq 0
        $d.Kind = [KATKDriver.Kho]::KindOf($d)
        $basic = $d.Kind -eq [KATKDriver.Kho]::Display -and "$($e.Service)" -eq 'BasicDisplay'
        $bare = -not $dk -and -not $e.Service -and $hid[0] -match '^(PCI|USB|HDAUDIO)\\'
        $state = if ($code -in 18, 28 -or $basic -or $bare) { 'miss' } elseif ($code -in 22, 29) { 'off' } elseif ($code -eq 14) { 'restart' } elseif ($code -in 0, 45, 47) { 'ok' } else { 'bad' }
        if ($basic -or $bare) { $d.Started = $false }
        $out += [pscustomobject]@{
            Dev = $d; Id = $d.Instance; Kind = $d.Kind; Code = $code; State = $state; Name = [KATKDriver.Kho]::FriendlyName($d, $null)
            Version = "$($x.DriverVersion)"; Provider = "$($x.DriverProviderName)"; Inf = "$($x.InfName)"
            Date = $(if ("$($x.DriverDate)" -match '^(\d+)-(\d+)-(\d+)$') { '{0:00}/{1:00}/{2}' -f [int]$Matches[2], [int]$Matches[1], $Matches[3] } else { '' })
        }
    }
    return @($out | Sort-Object { [Array]::IndexOf([KATKDriver.Kho]::Order, $_.Kind) }, Name)
}

function Get-KDStateText($D) {
    switch ($D.State) {
        'miss' { 'chưa có driver' }
        'bad' { "driver bị lỗi (mã $($D.Code))" }
        'off' { 'đang bị tắt' }
        'restart' { 'cần khởi động lại máy' }
        default { 'hoạt động bình thường' }
    }
}

function Get-KDMachineName {
    $k = Get-ItemProperty 'HKLM:\HARDWARE\DESCRIPTION\System\BIOS' -ErrorAction SilentlyContinue
    $bad = '^$|O\.E\.M|Default string|System Product Name|^Not |^None$|^Unknown'
    foreach ($p in @("$($k.SystemManufacturer)".Trim(), "$($k.SystemProductName)".Trim()), @("$($k.BaseBoardManufacturer)".Trim(), "$($k.BaseBoardProduct)".Trim())) {
        if ($p[1] -match $bad) { continue }
        $n = if ($p[1].StartsWith($p[0], [StringComparison]::OrdinalIgnoreCase)) { $p[1] } else { "$($p[0]) $($p[1])".Trim() }
        return ($n -replace '[;|=]', ' ')
    }
    return 'May tinh'
}

function Get-KDKey([object[]]$Devices) {
    $l = New-Object 'Collections.Generic.List[KATKDriver.KhoDevice]'
    foreach ($d in $Devices) { $l.Add($d.Dev) }
    return [KATKDriver.May]::KeyOf($l)
}

function Get-KDPlaces([long]$Need = 1MB, [switch]$UsbOnly) {

    $usb = @{}
    try {
        foreach ($disk in @(Get-Disk -ErrorAction Stop | Where-Object { $_.BusType -eq 'USB' })) {
            foreach ($p in @(Get-Partition -DiskNumber $disk.Number -ErrorAction SilentlyContinue)) { if ($p.DriveLetter) { $usb["$($p.DriveLetter)"] = 1 } }
        }
    } catch { }
    $out = @()
    foreach ($d in [IO.DriveInfo]::GetDrives()) {
        try {
            if (-not $d.IsReady -or $d.DriveType -notin 'Removable', 'Fixed') { continue }
            if ($d.DriveType -ne 'Removable' -and -not $usb.ContainsKey($d.Name.Substring(0, 1))) { continue }
            if ($d.AvailableFreeSpace -lt $Need) { continue }
            $kho = [KATKDriver.May]::HasKho($d.Name)
            $out += [pscustomobject]@{ Root = $d.Name; Kho = $kho; Free = $d.AvailableFreeSpace; Local = $false
                Text = "USB $($d.Name.Substring(0, 2)) $($d.VolumeLabel)".TrimEnd() + $(if ($kho) { ' · kho driver' }) + " · trống $(Format-KDSize $d.AvailableFreeSpace)" }
        } catch { }
    }
    if (-not $UsbOnly) {
        $c = New-Object IO.DriveInfo $global:KD_Home.Substring(0, 1)
        if ($c.AvailableFreeSpace -ge $Need) { $out += [pscustomobject]@{ Root = $global:KD_Home; Kho = $false; Free = $c.AvailableFreeSpace; Local = $true; Text = "Máy này · $($global:KD_Home)\Driver Tools · trống $(Format-KDSize $c.AvailableFreeSpace)" } }
    }
    return $out
}

function Select-KDPlace([string]$Title, [long]$Need = 1MB) {
    while ($true) {
        $l = @(Get-KDPlaces $Need)
        Write-Host ""
        Write-Host $Title -ForegroundColor Yellow
        if (@($l | Where-Object { -not $_.Local }).Count -eq 0) { Write-Host "Chưa thấy USB nào đủ chỗ. Cắm USB rồi chọn R." -ForegroundColor DarkGray }
        for ($i = 0; $i -lt $l.Count; $i++) { Write-Host "[$($i + 1)] $($l[$i].Text)" -ForegroundColor White }
        Write-Host "[R] Tìm lại USB" -ForegroundColor White
        Write-Host "[0] Quay lại" -ForegroundColor Red
        $c = Read-Host "Chọn"
        if ($c -eq '0') { return $null }
        if ($c -match '^\d{1,3}$' -and [int]$c -ge 1 -and [int]$c -le $l.Count) { return $l[[int]$c - 1] }
        if ($c -notmatch '^[rR]?$') { Write-Host "❌ Lựa chọn không hợp lệ" -ForegroundColor Red }
    }
}

function Get-KDStores {
    $l = @([KATKDriver.Kho]::Plugged($global:KD_Arch, $true))
    $own = Join-Path $global:KD_Home "Driver Tools\$($global:KD_Arch)"
    if (Test-Path -LiteralPath $own) { $l = @($own) + $l }
    return @($global:KD_Extra) + $l
}

function Read-KDPacks([object[]]$Devices, [string[]]$Stores) {

    $ids = New-Object 'Collections.Generic.HashSet[string]' ([StringComparer]::OrdinalIgnoreCase)
    foreach ($d in $Devices) { foreach ($i in $d.Dev.Ids) { [void]$ids.Add($i) } }
    $all = New-Object 'Collections.Generic.List[KATKDriver.DriverPack]'
    foreach ($s in $Stores) {
        Write-Host "   Đọc $s ..." -ForegroundColor DarkGray
        foreach ($p in [KATKDriver.Kho]::LoadStore($s, $global:KD_Arch, $ids, [IO.Path]::GetTempPath())) { $all.Add($p) }
    }
    return , $all
}

function Expand-KDPack($Pack) {

    $to = Join-Path $global:KD_Home ('tam-driver-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
    if (-not [KATKDriver.Kho]::Extract($Pack.Path, $to, $false)) { Remove-Item -LiteralPath $to -Recurse -Force -ErrorAction SilentlyContinue; throw "Gói $([IO.Path]::GetFileName($Pack.Path)) bị hỏng" }
    return $to
}

function Get-KDError([int]$Code) {
    $u = '0x{0:X8}' -f $Code
    switch ($u) {
        '0x00000103' { 'Windows đang dùng bản tốt bằng hoặc hơn' }
        '0x00000005' { 'Không đủ quyền' }
        '0xE0000247' { 'Driver không có chữ ký hợp lệ' }
        '0x800B0109' { 'Driver không có chữ ký hợp lệ' }
        '0xE000020B' { 'Thiết bị không còn cắm' }
        '0xE0000203' { 'Gói không có driver cho thiết bị này' }
        default { "Windows báo lỗi $u" }
    }
}

function Get-KDNow([string]$Id) {
    foreach ($r in [KATKDriver.Api]::Devices()) { if ($r[0] -eq $Id) { return @{ Service = $r[3]; ConfigManagerErrorCode = $r[5] } } }
    return $null
}

function Wait-KDReady([string]$Id, [int]$Sec = 20) {
    for ($i = 0; $i -lt $Sec; $i++) {
        $e = Get-KDNow $Id
        if ($e -and $e.ConfigManagerErrorCode -eq 0 -and $e.Service -ne 'BasicDisplay') { return $true }
        Start-Sleep -Seconds 1
    }
    return $false
}

function Install-KDMatch($Device, $Match, [switch]$Force) {

    $p = $Match.Pack; $dir = $null
    try {
        if ($p.Folder) { $inf = $Match.Inf.File; $from = Split-Path $inf }
        else {
            Write-Host "   Mở gói $([IO.Path]::GetFileName($p.Path)) ($(Format-KDSize $p.Size))..." -ForegroundColor Gray
            $dir = Expand-KDPack $p; $inf = Join-Path $dir $Match.Inf.File; $from = $dir
        }
        Write-Host "   Cài $($Match.Id.Name) · $($Match.Inf.Version)..." -ForegroundColor Gray
        & pnputil.exe /add-driver (Join-Path $from '*.inf') /subdirs 2>&1 | Out-Null
        $rc = [KATKDriver.Api]::Update($Match.Id.Id, $inf, [bool]$Force)
        Write-KATKLog "KATK Driver: $($Device.Name) <- $($p.Path) $($Match.Inf.Version), mã $rc"
        if ($rc -eq 3010) { $script:KDReboot = $true; return $true }
        if ($rc -eq 0) { return $true }
        Write-Host "   ❌ $(Get-KDError $rc)" -ForegroundColor Red
        return $false
    }
    catch { Write-Host "   ❌ $($_.Exception.Message)" -ForegroundColor Red; Write-KATKLog "KATK Driver: lỗi $($_.Exception.Message)"; return $false }
    finally { if ($dir) { Remove-Item -LiteralPath $dir -Recurse -Force -ErrorAction SilentlyContinue } }
}

function Install-KDWindowsUpdate([object[]]$Devices) {

    if ($Devices.Count -eq 0) { return }
    Write-Host ""
    Write-Host "▶ Windows Update" -ForegroundColor Cyan
    Write-Host "   Đang hỏi Microsoft (có thể mất 1-3 phút)..." -ForegroundColor Gray
    try {
        $sess = New-Object -ComObject Microsoft.Update.Session
        $sr = $sess.CreateUpdateSearcher(); $sr.ServerSelection = 2; $sr.Online = $true
        $found = @($sr.Search("IsInstalled=0 and Type='Driver'").Updates)
    }
    catch {
        Write-Host "   ❌ Không hỏi được Windows Update: $($_.Exception.Message)" -ForegroundColor Red
        Write-Host "   Kiểm tra mạng, hoặc dùng kho driver trên USB" -ForegroundColor Gray
        return
    }
    $col = New-Object -ComObject Microsoft.Update.UpdateColl; $seen = @{}
    foreach ($d in $Devices) {
        $best = $found | Where-Object { $_.DriverHardwareID -and $d.Dev.Ids -contains $_.DriverHardwareID.ToUpperInvariant() } | Sort-Object @{ Expression = { $d.Dev.Ids.IndexOf($_.DriverHardwareID.ToUpperInvariant()) } }, @{ Expression = 'DriverVerDate'; Descending = $true } | Select-Object -First 1
        if (-not $best) { Write-Host "   $($d.Name): Microsoft không có driver" -ForegroundColor Yellow; continue }
        Write-Host "   $($d.Name): $($best.Title)" -ForegroundColor White
        if ($seen.ContainsKey($best.Identity.UpdateID)) { continue }
        $seen[$best.Identity.UpdateID] = 1
        if (-not $best.EulaAccepted) { $best.AcceptEula() }
        [void]$col.Add($best)
    }
    if ($col.Count -eq 0) { return }
    try {
        Write-Host "   Đang tải $($col.Count) gói..." -ForegroundColor Gray
        $dl = $sess.CreateUpdateDownloader(); $dl.Updates = $col; [void]$dl.Download()
        Write-Host "   Đang cài..." -ForegroundColor Gray
        $in = $sess.CreateUpdateInstaller(); $in.Updates = $col; $r = $in.Install()
        for ($i = 0; $i -lt $col.Count; $i++) {
            $x = $r.GetUpdateResult($i)
            if ($x.ResultCode -in 2, 3) { Write-Host "   ✔ $($col.Item($i).Title)" -ForegroundColor Green } else { Write-Host "   ❌ $($col.Item($i).Title) (mã 0x$('{0:X8}' -f $x.HResult))" -ForegroundColor Red }
        }
        if ($r.RebootRequired) { $script:KDReboot = $true }
        Write-KATKLog "KATK Driver: Windows Update cài $($col.Count) gói, mã $($r.ResultCode)"
    }
    catch { Write-Host "   ❌ Windows Update lỗi: $($_.Exception.Message)" -ForegroundColor Red }
}

function New-KDRestorePoint {

    if ($script:KDPoint) { return }
    $script:KDPoint = $true
    Write-Host "   Tạo điểm khôi phục Windows..." -ForegroundColor Gray
    try { Checkpoint-Computer -Description 'KATK Driver' -RestorePointType DEVICE_DRIVER_INSTALL -ErrorAction Stop -WarningAction SilentlyContinue; Write-Host "   ✔ Đã có điểm khôi phục" -ForegroundColor Green }
    catch { Write-Host "   ⚠ Windows đang tắt System Restore, không tạo được điểm khôi phục" -ForegroundColor Yellow }
}

function Export-KDDriver([string]$Inf, [string]$To) {
    New-Item -ItemType Directory -Force $To | Out-Null
    & pnputil.exe /export-driver $Inf $To 2>&1 | Out-Null
    return ($LASTEXITCODE -eq 0 -and @(Get-ChildItem -LiteralPath $To -Filter *.inf -Recurse).Count -gt 0)
}

function Backup-KDDevice($Device) {

    if ($Device.Inf -notmatch '^oem\d+\.inf$') { return $null }
    $safe = ("$($Device.Kind) $($Device.Version)" -replace '[\\/:*?"<>|]', ' ').Trim()
    $have = Get-ChildItem -LiteralPath (Join-Path $global:KD_Home 'Driver Tools\Sao luu') -Directory -ErrorAction SilentlyContinue | Where-Object { $_.Name -match '^\d{8}-\d{6} ' -and $_.Name.Substring(16) -eq $safe -and @(Get-ChildItem -LiteralPath $_.FullName -Filter *.inf -Recurse).Count } | Select-Object -First 1
    if ($have) { Write-Host "   ✔ Driver đang dùng đã có bản lưu: $($have.FullName)" -ForegroundColor Green; return $have.FullName }
    $to = Join-Path $global:KD_Home "Driver Tools\Sao luu\$(Get-Date -Format 'yyyyMMdd-HHmmss') $safe"
    if (Export-KDDriver $Device.Inf $to) { Write-Host "   ✔ Đã lưu driver đang dùng: $to" -ForegroundColor Green; return $to }
    Remove-Item -LiteralPath $to -Recurse -Force -ErrorAction SilentlyContinue
    return $null
}

function Write-KDDevice($D, [string]$Prefix = '') {
    $col = switch ($D.State) { 'ok' { 'White' } 'off' { 'DarkGray' } default { 'Yellow' } }
    Write-Host "$Prefix$($D.Name)$(if ($D.Many) { " × $($D.Many)" })" -ForegroundColor $col -NoNewline
    if ($D.State -eq 'ok') { Write-Host "" } else { Write-Host "  · $(Get-KDStateText $D)" -ForegroundColor $(if ($D.State -eq 'off') { 'DarkGray' } else { 'Red' }) }
    $pad = ' ' * $Prefix.Length
    if ($D.Version) { Write-Host "$pad$($D.Provider) · $($D.Version) · $($D.Date)" -ForegroundColor DarkGray }
    if ($D.State -in 'miss', 'bad') { Write-Host "$pad$($D.Dev.Ids[0])" -ForegroundColor DarkGray }
}

function Complete-KDUsb([string]$Key) {

    foreach ($drv in [IO.DriveInfo]::GetDrives()) {
        try {
            if (-not $drv.IsReady -or $drv.DriveType -notin 'Removable', 'Fixed') { continue }
            foreach ($m in @([KATKDriver.May]::List($drv.Name) | Where-Object { $_.Key -eq $Key -and -not $_.Kept })) {
                if ($m.PacksOn($drv.Name).Count -eq 0) { continue }
                $u = $drv.Name.Substring(0, 2)
                if ([KATKDriver.May]::HasKho($drv.Name)) { $to = $m.Keep($drv.Name); Write-Host "✔ Đã chuyển driver của máy này từ Driver Tools vào kho ($to)" -ForegroundColor Green; continue }
                $kho = [KATKDriver.May]::KhoElsewhere($drv.Name)
                Write-Host ""
                Write-Host "Driver của máy này trên USB $u đã dùng xong ($(Format-KDSize ([KATKDriver.May]::SizeOf($m.PacksOn($drv.Name)))))" -ForegroundColor Yellow
                Write-Host "[1] Giữ lại trên USB" -ForegroundColor White
                Write-Host "[2] Xoá khỏi USB" -ForegroundColor White
                if ($kho) { Write-Host "[3] Chuyển sang kho driver ở ổ $($kho.Substring(0, 2))" -ForegroundColor White }
                $c = Read-Host "Chọn (Enter = 1)"
                if ($c -eq '2') { $m.Delete($drv.Name); Write-Host "✔ Đã xoá" -ForegroundColor Green }
                elseif ($c -eq '3' -and $kho) { Write-Host "✔ Đã chuyển vào $($m.MoveTo($drv.Name, $kho))" -ForegroundColor Green }
                else { [void]$m.Keep($drv.Name); Write-Host "✔ Đã giữ lại" -ForegroundColor Green }
            }
        }
        catch { Write-Host "⚠ $($drv.Name): $($_.Exception.Message)" -ForegroundColor Yellow }
    }
}

function Show-KDReboot { if ($script:KDReboot) { Write-Host "⚠ Cần khởi động lại máy để driver hoạt động hẳn" -ForegroundColor Yellow } }

function Select-KDFolder {
    Write-Host ""
    Write-Host "Dán đường dẫn thư mục driver đã giải nén (có tệp .inf), Enter = mở cửa sổ chọn, 0 = quay lại" -ForegroundColor Yellow
    $p = "$(Read-Host 'Thư mục')".Trim('"')
    if ($p -eq '0') { return $null }
    if (-not $p) {
        try {
            Add-Type -AssemblyName System.Windows.Forms
            $dlg = New-Object System.Windows.Forms.FolderBrowserDialog -Property @{ Description = 'Chọn thư mục driver'; ShowNewFolderButton = $false }
            $own = New-Object System.Windows.Forms.Form -Property @{ TopMost = $true; ShowInTaskbar = $false }
            $r = $dlg.ShowDialog($own); $own.Dispose()
            if ($r -eq 'OK') { $p = $dlg.SelectedPath }
        } catch { Write-Host "⚠ Không mở được cửa sổ chọn, hãy dán đường dẫn" -ForegroundColor Yellow }
    }
    if (-not $p) { return $null }
    if (-not (Test-Path -LiteralPath $p -PathType Container)) { Write-Host "❌ Không thấy thư mục: $p" -ForegroundColor Red; Wait-KATKBack; return $null }
    return $p
}

function Show-KDMissing {
    Clear-Host
    Show-KATKHeader "KATK DRIVER - CÀI DRIVER CÒN THIẾU"
    Write-Host ""
    Write-Host "Đang kiểm tra phần cứng..." -ForegroundColor Gray
    $all = @(Get-KDDevices); $key = Get-KDKey $all
    $need = @($all | Where-Object { $_.State -in 'miss', 'bad' -and -not ($_.State -eq 'bad' -and $_.Kind -eq [KATKDriver.Kho]::Disk) })
    Write-Host ""
    if ($need.Count -eq 0) {
        Write-Host "✔ Cả $($all.Count) thiết bị đều có driver và chạy bình thường." -ForegroundColor Green
        foreach ($d in @($all | Where-Object State -in 'restart', 'off')) { Write-Host "- $($d.Name): $(Get-KDStateText $d)" -ForegroundColor Yellow }
        Write-Host "Thiết bị vẫn chạy sai? Dùng mục [2] Sửa driver của một thiết bị." -ForegroundColor Gray
        Wait-KATKBack; return
    }
    Write-Host "THIẾT BỊ CẦN DRIVER ($($need.Count)):" -ForegroundColor Yellow
    Write-KATKLine
    foreach ($d in $need) { Write-KDDevice $d '- ' }
    $stores = @(Get-KDStores)
    Write-Host ""
    Write-Host "LẤY DRIVER TỪ ĐÂU:" -ForegroundColor Yellow
    Write-Host "[1] Tự động (kho trên USB trước, còn thiếu thì Windows Update)" -ForegroundColor White
    Write-Host "[2] Chỉ kho driver$(if ($stores.Count) { ': ' + (@($stores | ForEach-Object { $_.Substring(0, 2) } | Select-Object -Unique) -join ', ') } else { ' (chưa thấy USB kho nào)' })" -ForegroundColor White
    Write-Host "[3] Chỉ Windows Update" -ForegroundColor White
    Write-Host "[4] Thư mục driver tôi đã tải" -ForegroundColor White
    Write-Host "[5] Máy chưa có mạng: lưu danh sách phần cứng để tải ở máy khác" -ForegroundColor White
    Write-Host "[0] Quay lại" -ForegroundColor Red
    $c = Read-Host "`nChọn"
    if ($c -eq '5') { Save-KDHardware $all; return }
    if ($c -notin '1', '2', '3', '4') { return }
    if ($c -eq '4') { $f = Select-KDFolder; if (-not $f) { return }; $stores = @($f) }
    elseif ($c -ne '3') { $stores = @(Get-KDStores) }
    if ($c -eq '2' -and $stores.Count -eq 0) { Write-Host "❌ Chưa thấy kho driver. Cắm USB có KATK DATABASE hoặc Driver Tools rồi thử lại." -ForegroundColor Red; Wait-KATKBack; return }
    $script:KDReboot = $false
    $left = $need
    New-KDRestorePoint
    if ($c -ne '3' -and $stores.Count) {
        Write-Host ""
        Write-Host "▶ Kho driver" -ForegroundColor Cyan
        $packs = Read-KDPacks $need $stores
        $left = @()
        foreach ($d in $need) {
            $m = [KATKDriver.Kho]::Best($d.Dev, $packs, $global:KD_Build)
            if (-not $m) { Write-Host "   $($d.Name): kho không có" -ForegroundColor Yellow; $left += $d; continue }
            Write-Host ""
            Write-Host "▶ $($d.Name)" -ForegroundColor Cyan
            if ($d.State -eq 'bad') { [void](Backup-KDDevice $d) }
            if (Install-KDMatch $d $m -Force:($d.State -eq 'bad')) {
                if ($script:KDReboot -or (Wait-KDReady $d.Id)) { Write-Host "   ✔ Đã cài" -ForegroundColor Green } else { Write-Host "   ⚠ Đã cài nhưng thiết bị chưa chạy" -ForegroundColor Yellow; $left += $d }
            }
            else { $left += $d }
        }
    }
    if ($c -in '1', '3') { Install-KDWindowsUpdate $left }
    [void][KATKDriver.Api]::Rescan()
    Start-Sleep -Seconds 3
    $ids = @($need.Id)
    $still = @(Get-KDDevices | Where-Object { $_.State -in 'miss', 'bad' })
    Write-Host ""
    Write-KATKLine
    $done = @($ids | Where-Object { @($still.Id) -notcontains $_ }).Count
    Write-Host "✔ Xong $done / $($need.Count) thiết bị" -ForegroundColor $(if ($done) { 'Green' } else { 'Yellow' })
    if ($still.Count -and -not $script:KDReboot) {
        Write-Host "CÒN THIẾU:" -ForegroundColor Yellow
        foreach ($d in $still) { Write-KDDevice $d '- ' }
        Write-Host "Thử: [5] lưu danh sách ra USB, tải bằng MakeKATKPE ở máy khác; hoặc tải ở trang của hãng máy rồi chọn [4]." -ForegroundColor Gray
    }
    Show-KDReboot
    Complete-KDUsb $key
    Wait-KATKBack
}

function Show-KDRepair {
    Clear-Host
    Show-KATKHeader "KATK DRIVER - SỬA DRIVER CỦA MỘT THIẾT BỊ"
    Write-Host ""
    Write-Host "Đang đọc danh sách thiết bị..." -ForegroundColor Gray
    $ok = [KATKDriver.Kho]::Display, [KATKDriver.Kho]::Lan, [KATKDriver.Kho]::Wifi, [KATKDriver.Kho]::Bt, [KATKDriver.Kho]::Input, [KATKDriver.Kho]::Audio, [KATKDriver.Kho]::Usb, [KATKDriver.Kho]::Npu
    $all = @(Get-KDDevices)
    $l = @($all | Where-Object { $_.Kind -in $ok -and $_.Dev.Class -notin 'System', 'SCSIAdapter', 'HDC', 'Firmware', 'Processor', 'Computer' -and $_.Id -notmatch '\\ROOT_HUB' -and -not ($_.Dev.Ids -match 'CC_0C03|^USB\\(CLASS_0[89]|COMPOSITE)') })
    if ($l.Count -eq 0) { Write-Host "Không có thiết bị nào." -ForegroundColor Gray; Wait-KATKBack; return }
    $kind = ''
    for ($i = 0; $i -lt $l.Count; $i++) {
        if ($l[$i].Kind -ne $kind) { $kind = $l[$i].Kind; Write-Host ""; Write-Host $kind.ToUpper() -ForegroundColor Yellow }
        Write-KDDevice $l[$i] ("[{0}] " -f ($i + 1))
    }
    Write-Host ""
    Write-Host "Ổ cứng và chipset không có trong danh sách: đổi sai có thể làm máy không khởi động được." -ForegroundColor DarkGray
    $c = Read-Host "Nhập số thiết bị cần sửa, 0 = quay lại"
    $n = @(Read-KDNumbers $c $l.Count) | Select-Object -First 1
    if (-not $n) { return }
    $d = $l[$n - 1]
    $net = $d.Kind -in [KATKDriver.Kho]::Lan, [KATKDriver.Kho]::Wifi
    Clear-Host
    Show-KATKHeader "KATK DRIVER - SỬA DRIVER"
    Write-Host ""
    Write-KDDevice $d
    Write-Host ""
    Write-Host "[1] Quay về driver trước đó" -ForegroundColor White
    Write-Host "    Dùng khi lỗi xuất hiện sau khi Windows vừa cập nhật driver" -ForegroundColor DarkGray
    Write-Host "[2] Cài lại driver từ kho trên USB" -ForegroundColor White
    Write-Host "    Kho KATK DATABASE, Driver Tools hoặc bản sao lưu trên máy" -ForegroundColor DarkGray
    Write-Host "[3] Lấy driver từ Windows Update" -ForegroundColor White
    Write-Host "    Chỉ có khi Microsoft có bản khác bản đang dùng" -ForegroundColor DarkGray
    Write-Host "[4] Gỡ thiết bị rồi để Windows nhận lại" -ForegroundColor White
    Write-Host "    Đưa thiết lập của thiết bị về ban đầu, driver giữ nguyên" -ForegroundColor DarkGray
    Write-Host "[5] Thư mục driver tôi đã tải" -ForegroundColor White
    Write-Host "[0] Quay lại" -ForegroundColor Red
    $c = Read-Host "`nChọn"
    if ($c -notin '1', '2', '3', '4', '5') { return }
    $script:KDReboot = $false; $m = $null
    if ($c -in '2', '5') {
        if ($c -eq '5') { $f = Select-KDFolder; if (-not $f) { return }; $stores = @($f) }
        else { $stores = @(Get-KDStores); $bk = Join-Path $global:KD_Home 'Driver Tools\Sao luu'; if (Test-Path -LiteralPath $bk) { $stores += $bk } }
        if ($stores.Count -eq 0) { Write-Host "❌ Chưa thấy kho driver. Cắm USB có KATK DATABASE hoặc Driver Tools rồi thử lại." -ForegroundColor Red; Wait-KATKBack; return }
        $packs = Read-KDPacks @($d) $stores
        $cand = @(); $left = New-Object 'Collections.Generic.List[KATKDriver.DriverPack]'; foreach ($p in $packs) { $left.Add($p) }
        while ($cand.Count -lt 9) { $x = [KATKDriver.Kho]::Best($d.Dev, $left, $global:KD_Build); if (-not $x) { break }; [void]$left.Remove($x.Pack); if (-not ($cand | Where-Object { $_.Inf.Version -eq $x.Inf.Version -and $_.Id.Name -eq $x.Id.Name })) { $cand += $x } }
        if ($cand.Count -eq 0) { Write-Host "❌ Không có driver nào hợp với thiết bị này." -ForegroundColor Red; Wait-KATKBack; return }
        Write-Host ""
        Write-Host "DRIVER DÙNG ĐƯỢC:" -ForegroundColor Yellow
        for ($i = 0; $i -lt $cand.Count; $i++) {
            $x = $cand[$i]
            Write-Host "[$($i + 1)] $($x.Id.Name) · $($x.Inf.Version) · $($x.Inf.Date.ToString('dd/MM/yyyy'))$(if ($x.Inf.Version -eq $d.Version) { ' (bằng bản đang dùng)' })" -ForegroundColor White
            Write-Host "    $($x.Pack.Path)" -ForegroundColor DarkGray
        }
        $n = @(Read-KDNumbers (Read-Host "Chọn driver, 0 = quay lại") $cand.Count) | Select-Object -First 1
        if (-not $n) { return }
        $m = $cand[$n - 1]
    }
    Write-Host ""
    if ($net) { Write-Host "⚠ Đây là thiết bị mạng: mạng có thể mất một lúc trong khi cài" -ForegroundColor Yellow }
    if ($d.Kind -eq [KATKDriver.Kho]::Display) { Write-Host "⚠ Màn hình có thể nháy đen vài giây, đừng tắt máy" -ForegroundColor Yellow }
    if ((Read-Host "Y = làm, Enter = Hủy") -notmatch '^[yY]') { return }
    New-KDRestorePoint
    $bak = Backup-KDDevice $d
    $good = $false
    switch ($c) {
        '1' {
            $rc = [KATKDriver.Api]::Rollback($d.Id)
            if ($rc -eq 3010) { $script:KDReboot = $true }
            $good = $rc -in 0, 3010
            if (-not $good) { Write-Host $(if ($rc -eq 259) { "❌ Windows không giữ driver trước của thiết bị này" } else { "❌ $(Get-KDError $rc)" }) -ForegroundColor Red }
        }
        '3' {
            Install-KDWindowsUpdate @($d)
            $good = $true
        }
        '4' {
            $rc = [KATKDriver.Api]::Remove($d.Id)
            if ($rc -eq 3010) { $script:KDReboot = $true }
            $good = $rc -in 0, 3010
            if (-not $good) { Write-Host "❌ $(Get-KDError $rc)" -ForegroundColor Red }
            [void][KATKDriver.Api]::Rescan()
        }
        default { $good = Install-KDMatch $d $m -Force }
    }
    if ($good) {
        $run = Wait-KDReady $d.Id 30
        $now = @(Get-KDDevices | Where-Object Id -eq $d.Id) | Select-Object -First 1
        Write-Host ""
        if ($run) { Write-Host "✔ $($now.Name) đang chạy, driver $($now.Version) ($($now.Date))" -ForegroundColor Green }
        elseif (-not $script:KDReboot) {
            Write-Host "⚠ Thiết bị chưa chạy bình thường: $(if ($now) { Get-KDStateText $now } else { 'Windows chưa thấy lại thiết bị' })" -ForegroundColor Yellow
            $inf = if ($bak) { Get-ChildItem -LiteralPath $bak -Filter *.inf -Recurse | Select-Object -First 1 }
            if ($inf -and $c -ne '4' -and (Read-Host "Trả lại driver cũ? (Enter = có, N = không)") -notmatch '^[nN]') {
                $rc = [KATKDriver.Api]::Update($d.Dev.Ids[0], $inf.FullName, $true)
                if ($rc -in 0, 3010) { Write-Host "✔ Đã trả lại driver cũ" -ForegroundColor Green } else { Write-Host "❌ $(Get-KDError $rc)" -ForegroundColor Red }
            }
        }
    }
    Show-KDReboot
    Wait-KATKBack
}

function Save-KDHardware([object[]]$Devices) {

    $p = Select-KDPlace "LƯU DANH SÁCH PHẦN CỨNG VÀO ĐÂU:"
    if (-not $p) { return }
    try {
        $m = New-Object KATKDriver.May
        $m.Key = Get-KDKey $Devices; $m.Name = Get-KDMachineName; $m.Build = $global:KD_Build; $m.Date = Get-Date
        $m.Windows = "$((Get-CimInstance Win32_OperatingSystem).Caption -replace '^Microsoft\s+', '')"
        foreach ($d in $Devices) {
            if ($m.Devices | Where-Object { $_.Dev.Ids[0] -eq $d.Dev.Ids[0] }) { continue }
            $x = New-Object KATKDriver.MayDevice; $x.Dev = $d.Dev; $x.Dev.Name = $d.Name; $x.Need = $d.State -in 'miss', 'bad'; $m.Devices.Add($x)
        }
        $old = @([KATKDriver.May]::List($p.Root) | Where-Object { $_.Key -eq $m.Key }) | Select-Object -First 1
        if ($old) { $m.Packs = $old.Packs; if ($old.PacksOn($p.Root).Count) { $m.Folder = $old.Folder }; $m.Name = $old.Name }
        $m.Write($p.Root)
        $file = @(Get-ChildItem -LiteralPath $m.Root($p.Root) -Filter "*$($m.Key).katkhw") | Select-Object -First 1
        $t = New-Object Text.StringBuilder
        [void]$t.AppendLine("PHẦN CỨNG CỦA MÁY: $($m.Name)").AppendLine("$($m.Windows) (build $($m.Build), $($global:KD_Arch)) · quét lúc $((Get-Date).ToString('dd/MM/yyyy HH:mm'))").AppendLine()
        foreach ($l in @(Get-KDSummary)) { [void]$t.AppendLine($l) }
        foreach ($g in @($Devices | Group-Object Kind)) {
            [void]$t.AppendLine().AppendLine($g.Name.ToUpper())
            foreach ($d in $g.Group) {
                [void]$t.AppendLine("- $($d.Name): $(Get-KDStateText $d)")
                if ($d.Version) { [void]$t.AppendLine("  Driver: $($d.Provider) $($d.Version), $($d.Date), $($d.Inf)") }
                [void]$t.AppendLine("  Mã: $($d.Dev.Ids[0])")
            }
        }
        [IO.File]::WriteAllText([IO.Path]::ChangeExtension($file.FullName, '.txt'), $t.ToString(), (New-Object Text.UTF8Encoding $true))
        $n = @($m.Devices | Where-Object Need).Count
        Write-Host ""
        Write-Host "✔ Đã lưu $($m.Devices.Count) thiết bị, $n thiết bị cần driver" -ForegroundColor Green
        Write-Host "   $($file.FullName)" -ForegroundColor Gray
        Write-Host "   Bản .txt cùng tên để đọc nhanh" -ForegroundColor Gray
        if ($global:KD_Arch -eq 'x64') {
            Write-Host ""
            Write-Host "Tải driver ở máy có mạng: cắm USB, mở MakeKATKPE > Driver Tools, tải xong cắm lại vào máy này và chọn [1]." -ForegroundColor Cyan
            if ($p.Local) { Write-Host "Tệp đang ở máy này: MakeKATKPE trên chính máy này đọc được ngay (Đọc từ: Máy tính này)." -ForegroundColor Cyan }
        }
        Write-KATKLog "KATK Driver: lưu phần cứng vào $($file.FullName)"
    }
    catch { Write-Host "❌ Không lưu được: $($_.Exception.Message)" -ForegroundColor Red }
    Wait-KATKBack
}

function Get-KDSummary {
    $cpu = Get-CimInstance Win32_Processor | Select-Object -First 1
    $ram = @(Get-CimInstance Win32_PhysicalMemory)
    $bios = Get-CimInstance Win32_BIOS; $bb = Get-CimInstance Win32_BaseBoard | Select-Object -First 1
    "CPU: $("$($cpu.Name)".Trim()) ($($cpu.NumberOfCores) nhân, $($cpu.NumberOfLogicalProcessors) luồng)"
    $mhz = @($ram | ForEach-Object { if ($_.ConfiguredClockSpeed) { $_.ConfiguredClockSpeed } else { $_.Speed } } | Where-Object { $_ } | Select-Object -Unique)
    "RAM: $([Math]::Round(($ram | Measure-Object Capacity -Sum).Sum / 1GB)) GB, $($ram.Count) thanh$(if ($mhz.Count) { ", $($mhz -join ' / ') MHz" })"
    if ("$($bb.Manufacturer)$($bb.Product)".Trim()) { "Bo mạch: $("$($bb.Manufacturer) $($bb.Product)".Trim())" }
    "BIOS: $($bios.SMBIOSBIOSVersion)$(if ($bios.ReleaseDate) { ', ' + $bios.ReleaseDate.ToString('dd/MM/yyyy') })"
    foreach ($d in @(Get-PhysicalDisk -ErrorAction SilentlyContinue)) { "Ổ cứng: $($d.FriendlyName), $([Math]::Round($d.Size / 1e9)) GB, $("$($d.MediaType)" -replace 'Unspecified|^0$', '') $($d.BusType)" -replace ' {2,}', ' ' }
}

function Show-KDHardware {
    Clear-Host
    Show-KATKHeader "KATK DRIVER - PHẦN CỨNG MÁY NÀY"
    Write-Host ""
    Write-Host "Đang quét phần cứng..." -ForegroundColor Gray
    $all = @(Get-KDDevices)
    Write-Host ""
    Write-Host (Get-KDMachineName) -ForegroundColor Cyan
    foreach ($l in @(Get-KDSummary)) { Write-Host $l -ForegroundColor White }
    $kind = ''; $seen = @{}
    foreach ($d in $all) {
        if ($d.Kind -ne $kind) { $kind = $d.Kind; Write-Host ""; Write-Host $kind.ToUpper() -ForegroundColor Yellow }
        if ($d.State -eq 'ok') {
            $same = "$($d.Kind)|$($d.Name)|$($d.Version)"
            if ($seen.ContainsKey($same)) { continue }
            $seen[$same] = 1
            $x = @($all | Where-Object { $_.State -eq 'ok' -and "$($_.Kind)|$($_.Name)|$($_.Version)" -eq $same }).Count
            if ($x -gt 1) { Write-KDDevice ($d | Select-Object *, @{ Name = 'Many'; Expression = { $x } }) '- '; continue }
        }
        Write-KDDevice $d '- '
    }
    $n = @($all | Where-Object State -in 'miss', 'bad').Count
    Write-Host ""
    Write-KATKLine
    Write-Host "$($all.Count) thiết bị, $(if ($n) { "$n thiết bị cần driver" } else { 'tất cả đều có driver' })" -ForegroundColor $(if ($n) { 'Yellow' } else { 'Green' })
    if ((Read-Host "L = lưu danh sách, Enter = quay lại") -match '^[lL]') { Save-KDHardware $all }
}

function Get-KDFolderName($D) {
    $s = (("$($D.Provider) $($D.Dev.Class) $($D.Version)" -replace '[^A-Za-z0-9 ._-]', '') -replace ' {2,}', ' ').Trim()
    $h = [BitConverter]::ToString([Security.Cryptography.SHA1]::Create().ComputeHash([IO.File]::ReadAllBytes("$env:SystemRoot\INF\$($D.Inf)")), 0, 4).Replace('-', '')
    return "$(if ($s.Length -gt 80) { $s.Substring(0, 80).Trim() } else { $s }) $h"
}

function Show-KDBackup {
    Clear-Host
    Show-KATKHeader "KATK DRIVER - SAO LƯU DRIVER"
    Write-Host ""
    Write-Host "Đang đọc driver đang dùng..." -ForegroundColor Gray
    $l = @(Get-KDDevices | Where-Object { $_.State -eq 'ok' -and $_.Inf -match '^oem\d+\.inf$' } | Group-Object Inf | ForEach-Object { $_.Group[0] })
    if ($l.Count -eq 0) { Write-Host "Máy này chỉ dùng driver có sẵn của Windows, không cần sao lưu." -ForegroundColor Green; Wait-KATKBack; return }
    $size = 0
    foreach ($d in $l) {
        $orig = (Get-ChildItem "$env:SystemRoot\System32\DriverStore\FileRepository" -Directory -ErrorAction SilentlyContinue | Where-Object { $_.Name -like "$((Get-KDOriginal $d.Inf))_*" } | ForEach-Object { (Get-ChildItem $_.FullName -Recurse -File -ErrorAction SilentlyContinue | Measure-Object Length -Sum).Sum } | Measure-Object -Maximum).Maximum
        $size += [long]$orig
        Write-Host "- $($d.Name) · $($d.Version)" -ForegroundColor White
    }
    Write-Host ""
    Write-Host "$($l.Count) driver, khoảng $(Format-KDSize $size)" -ForegroundColor Yellow
    $p = Select-KDPlace "LƯU VÀO ĐÂU:" ($size + 50MB)
    if (-not $p) { return }
    $name = Get-KDMachineName
    $to = if ($p.Kho) { [KATKDriver.Kho]::Dir($p.Root, $global:KD_Arch) } else { Join-Path $p.Root "Driver Tools\Sao luu\$(($name -replace '[\\/:*?"<>|]', ' ').Trim()) $(Get-Date -Format 'yyyyMMdd')" }
    Write-Host ""
    $ok = 0
    foreach ($d in $l) {
        Write-Host "   $($d.Name)..." -ForegroundColor Gray
        $dir = Join-Path $to (Get-KDFolderName $d); $tmp = "$dir.part"
        if (Test-Path -LiteralPath $dir) { $ok++; continue }
        try {
            if (Test-Path -LiteralPath $tmp) { Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction Stop }
            if (-not (Export-KDDriver $d.Inf $tmp)) { throw "Windows không xuất được driver này" }
            [IO.File]::WriteAllText((Join-Path $tmp 'katk-may.txt'), $name)
            Rename-Item -LiteralPath $tmp -NewName (Split-Path $dir -Leaf) -ErrorAction Stop
            $ok++
        }
        catch { Write-Host "   ❌ $($_.Exception.Message)" -ForegroundColor Red; Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue }
    }
    Write-Host ""
    Write-Host "✔ Đã lưu $ok / $($l.Count) driver vào $to" -ForegroundColor $(if ($ok -eq $l.Count) { 'Green' } else { 'Yellow' })
    if ($p.Kho) { Write-Host "Nằm trong kho driver: KATK PE và KATK Driver tự dùng khi cài lại Windows." -ForegroundColor Gray } else { Write-Host "Cài lại Windows xong: mục [5] Khôi phục driver." -ForegroundColor Gray }
    if ($p.Local) { Write-Host "⚠ Bản sao nằm trên ổ Windows, cài lại Windows là mất. Nên chép ra USB." -ForegroundColor Yellow }
    Wait-KATKBack
}

function Get-KDOriginal([string]$Inf) {
    if (-not $script:KDNames) {
        $script:KDNames = @{}
        foreach ($x in @(Get-WindowsDriver -Online -ErrorAction SilentlyContinue)) { $script:KDNames[$x.Driver.ToLower()] = [IO.Path]::GetFileName($x.OriginalFileName).ToLower() }
    }
    $n = $script:KDNames[$Inf.ToLower()]
    if ($n) { return $n } else { return $Inf }
}

function Show-KDRestore {
    Clear-Host
    Show-KATKHeader "KATK DRIVER - KHÔI PHỤC DRIVER"
    $name = Get-KDMachineName; $src = @()
    foreach ($r in @($global:KD_Home) + @(Get-KDPlaces 0 -UsbOnly | ForEach-Object Root)) {
        foreach ($d in @(Get-ChildItem -LiteralPath (Join-Path $r 'Driver Tools\Sao luu') -Directory -ErrorAction SilentlyContinue | Sort-Object LastWriteTime -Descending)) {
            $infs = @(Get-ChildItem -LiteralPath $d.FullName -Filter *.inf -Recurse -ErrorAction SilentlyContinue)
            if ($infs.Count) { $mf = Get-ChildItem -LiteralPath $d.FullName -Filter katk-may.txt -Recurse | Select-Object -First 1; $src += [pscustomobject]@{ Path = $d.FullName; Count = $infs.Count; Machine = $(if ($mf) { [IO.File]::ReadAllText($mf.FullName).Trim() } else { $name }) } }
        }
    }
    Write-Host ""
    if ($src.Count -eq 0) {
        Write-Host "Không thấy bản sao lưu nào trên máy hoặc USB đang cắm." -ForegroundColor Yellow
        Write-Host "Bản lưu vào USB kho driver: dùng mục [1], KATK Driver tự lấy trong kho." -ForegroundColor Gray
        Wait-KATKBack; return
    }
    Write-Host "BẢN SAO LƯU:" -ForegroundColor Yellow
    for ($i = 0; $i -lt $src.Count; $i++) {
        Write-Host "[$($i + 1)] $(Split-Path $src[$i].Path -Leaf) · $($src[$i].Count) driver" -ForegroundColor White
        Write-Host "    $($src[$i].Path)" -ForegroundColor DarkGray
        if ($src[$i].Machine -ne $name) { Write-Host "    ⚠ Của máy khác: $($src[$i].Machine)" -ForegroundColor Yellow }
    }
    $n = @(Read-KDNumbers (Read-Host "`nChọn bản cần khôi phục, 0 = quay lại") $src.Count) | Select-Object -First 1
    if (-not $n) { return }
    $s = $src[$n - 1]
    Write-Host ""
    Write-Host "Windows chỉ dùng driver nào hợp và tốt hơn bản đang chạy. Driver ổ cứng được bỏ qua." -ForegroundColor Gray
    if ((Read-Host "Y = khôi phục, Enter = Hủy") -notmatch '^[yY]') { return }
    $script:KDReboot = $false
    New-KDRestorePoint
    $ok = 0; $fail = 0
    foreach ($f in @(Get-ChildItem -LiteralPath $s.Path -Filter *.inf -Recurse)) {
        $i = [KATKDriver.InfReader]::ReadFile($f.FullName, [KATKDriver.Kho]::InfArch($global:KD_Arch))
        if ($i.Class -in 'SCSIAdapter', 'HDC') { continue }
        & pnputil.exe /add-driver $f.FullName /install 2>&1 | Out-Null
        if ($LASTEXITCODE -in 0, 259, 3010) { $ok++; if ($LASTEXITCODE -eq 3010) { $script:KDReboot = $true } } else { $fail++; Write-Host "   ❌ $($f.Name): $(Get-KDError $LASTEXITCODE)" -ForegroundColor Red }
    }
    [void][KATKDriver.Api]::Rescan()
    Write-Host ""
    Write-Host "✔ Đã khôi phục $ok driver$(if ($fail) { ", $fail driver lỗi" })" -ForegroundColor $(if ($fail) { 'Yellow' } else { 'Green' })
    Show-KDReboot
    Wait-KATKBack
}

function Show-KDMenu {
    Clear-Host
    Show-KATKHeader "KATK DRIVER"
    Write-Host ""
    Write-Host "LỰA CHỌN CÔNG CỤ:" -ForegroundColor Yellow
    Write-KATKLine
    Write-Host " [1] Cài driver còn thiếu" -ForegroundColor White
    Write-Host "     Lấy từ kho trên USB, Windows Update hoặc thư mục đã tải`n" -ForegroundColor DarkGray
    Write-Host " [2] Sửa driver của một thiết bị" -ForegroundColor White
    Write-Host "     Quay về bản trước, cài lại, để Windows nhận lại`n" -ForegroundColor DarkGray
    Write-Host " [3] Quét phần cứng" -ForegroundColor White
    Write-Host "     Xem chi tiết, lưu ra USB hoặc máy này để tải driver ở máy khác`n" -ForegroundColor DarkGray
    Write-Host " [4] Sao lưu driver" -ForegroundColor White
    Write-Host "     Lưu driver đang dùng trước khi cài lại Windows`n" -ForegroundColor DarkGray
    Write-Host " [5] Khôi phục driver" -ForegroundColor White
    Write-Host "     Từ bản sao lưu ở mục [4]`n" -ForegroundColor DarkGray
    Write-KATKBackOption
    Write-KATKLine
}

[KATKDriver.Kho]::Log = [Action[string]] { param($s) Write-KATKLog $s }
[KATKDriver.Kho]::SevenZip = @("$env:ProgramFiles\7-Zip\7z.exe", "${env:ProgramFiles(x86)}\7-Zip\7z.exe") + @([IO.DriveInfo]::GetDrives() | Where-Object { $_.IsReady -and $_.DriveType -in 'Removable', 'Fixed' } | ForEach-Object { "$($_.Name)OEM\Apps\7-Zip\$(if ($global:KD_Arch -eq 'arm64') { 'arm64\' })7z.exe" }) | Where-Object { Test-Path -LiteralPath $_ } | Select-Object -First 1

if (-not $global:KATK_DrvNoMenu) {
    do {
        Show-KDMenu
        switch (Read-Host "`nNhập lựa chọn của bạn") {
            '1' { Show-KDMissing }
            '2' { Show-KDRepair }
            '3' { Show-KDHardware }
            '4' { Show-KDBackup }
            '5' { Show-KDRestore }
            '0' { Exit-KATKModule }
            default { Write-Host "❌ Lựa chọn không hợp lệ!" -ForegroundColor Red; Start-Sleep 1 }
        }
    } while ($true)
}
