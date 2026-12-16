$global:KP_PrnPol = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows NT\Printers'

function global:Test-KPProtectedPrint {
    # Chế độ in được bảo vệ (Windows protected print): chặn mọi driver của hãng
    $w = Get-ItemProperty "$global:KP_PrnPol\WPP" -ErrorAction SilentlyContinue
    return [bool]($w -and ($w.WindowsProtectedPrintGroupPolicyState -eq 1 -or $w.WindowsProtectedPrintMode -eq 1))
}

function global:Disable-KPProtectedPrint {
    $k = "$global:KP_PrnPol\WPP"
    Set-ItemProperty $k -Name EnabledBy -Value 0 -Type DWord -ErrorAction Stop
    foreach ($v in 'WindowsProtectedPrintGroupPolicyState', 'WindowsProtectedPrintMode', 'WindowsProtectedPrintOobeConfigComplete') { Remove-ItemProperty $k -Name $v -ErrorAction SilentlyContinue }
    Restart-Service Spooler -Force -ErrorAction SilentlyContinue
    [void](Wait-KPSpooler)
}

function global:Confirm-KPVendorDriverAllowed {
    # Gọi trước khi cài driver hãng. $false = không cài được / người dùng không đồng ý
    if (Test-KPProtectedPrint) {
        Write-Host ""
        Write-Host "⚠ Windows đang bật chế độ in được bảo vệ, chế độ này chặn mọi driver của hãng" -ForegroundColor Yellow
        if ((Read-Host "Y = tắt chế độ này để cài driver hãng, Enter = giữ nguyên") -notmatch '^[yY]') { return $false }
        try { Disable-KPProtectedPrint; Write-Host "✔ Đã tắt chế độ in được bảo vệ" -ForegroundColor Green }
        catch { Write-Host "❌ Không tắt được: $($_.Exception.Message)" -ForegroundColor Red; return $false }
    }
    Set-KPVendorFirst
    return $true
}

function global:Set-KPVendorFirst {
    # Từ 07/2026 Windows 11 ưu tiên driver chung (Windows Ready Print) hơn driver hãng: tắt ưu tiên này để driver hãng được dùng
    if ([int](Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion').CurrentBuildNumber -lt 26100) { return }
    $k = "$global:KP_PrnPol\DriverRanking"
    $v = Get-ItemProperty $k -ErrorAction SilentlyContinue
    if ($v -and $null -ne $v.UseWindowsReadyPrintDriverRankingGroupPolicy) {
        if ($v.UseWindowsReadyPrintDriverRankingGroupPolicy -eq 1) { Write-Host "⚠ Chính sách của công ty đang ưu tiên driver chung của Windows" -ForegroundColor Yellow }
        return
    }
    if ($v -and $v.UseWindowsReadyPrintDriverRanking -eq 0) { return }
    try {
        if (-not (Test-Path $k)) { New-Item $k -Force | Out-Null }
        Set-ItemProperty $k -Name UseWindowsReadyPrintDriverRanking -Value 0 -Type DWord -ErrorAction Stop
        Write-Host "✔ Đã đặt Windows ưu tiên driver hãng hơn driver chung (Windows Ready Print)" -ForegroundColor Gray
    } catch { }
}

function global:Get-KPJobs {
    $out = @()
    foreach ($p in @(Get-Printer -ErrorAction SilentlyContinue)) { foreach ($j in @(Get-PrintJob -PrinterObject $p -ErrorAction SilentlyContinue)) { if ($j) { $out += [pscustomobject]@{ Printer = $p.Name; Id = $j.Id; Doc = $j.DocumentName; User = $j.UserName; Time = $j.SubmittedTime; Status = "$($j.JobStatus)" } } } }
    return $out
}

function global:Clear-KPSpool {
    $dir = (Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\Print\Printers' -ErrorAction SilentlyContinue).DefaultSpoolDirectory
    if (-not $dir) { $dir = "$env:SystemRoot\System32\spool\PRINTERS" }
    Stop-Service Spooler -Force -ErrorAction Stop
    try { Get-ChildItem -LiteralPath $dir -File -Force -ErrorAction SilentlyContinue | Where-Object { $_.Extension -in '.spl', '.shd', '.tmp' } | Remove-Item -Force -ErrorAction SilentlyContinue }
    finally { Start-Service Spooler -ErrorAction SilentlyContinue }
    return (Wait-KPSpooler)
}

function global:Test-KPTcp([string]$Ip, [int]$Port) {
    try { $c = [KATKPrn.Net]::Connect($Ip, $Port, 2500); $c.Close(); return $true } catch { return $false }
}

function global:Get-KPDiag {
    # Mỗi dòng: Level (ok / warn / bad), Text, Fix
    $out = New-Object System.Collections.ArrayList
    function D($l, $t, $f = '') { [void]$out.Add([pscustomobject]@{ Level = $l; Text = $t; Fix = $f }) }
    $sp = Get-Service Spooler -ErrorAction SilentlyContinue
    if ($sp.Status -ne 'Running') { D 'bad' "Dịch vụ in (Print Spooler) đang dừng" 'Chọn [2]' }
    else {
        D 'ok' "Dịch vụ in (Print Spooler) đang chạy"
        if ($sp.StartType -eq 'Disabled') { D 'warn' "Dịch vụ in không tự chạy khi khởi động máy" 'Chọn [2]' }
    }
    if (Test-KPProtectedPrint) { D 'warn' "Đang bật chế độ in được bảo vệ: không cài được driver hãng" 'Chọn [5]' }
    $jobs = @(Get-KPJobs)
    $old = @($jobs | Where-Object { $_.Time -and ((Get-Date) - $_.Time).TotalMinutes -gt 10 })
    if ($old.Count) { D 'bad' "Có $($old.Count) lệnh in kẹt quá 10 phút" 'Chọn [2]' } elseif ($jobs.Count) { D 'ok' "Có $($jobs.Count) lệnh in đang chờ" } else { D 'ok' "Không có lệnh in kẹt" }
    $ports = @{}; foreach ($p in @(Get-PrinterPort -ErrorAction SilentlyContinue)) { $ports[$p.Name] = $p }
    foreach ($w in @(Get-CimInstance Win32_Printer -ErrorAction SilentlyContinue)) {
        if ($w.PortName -match '^(PORTPROMPT:|nul:|FILE:|SHRFAX:|XPS)') { continue }
        if ($w.Network -and $w.Name -like '\\*') {
            $h = $w.Name.Split('\')[2]
            if (Test-KPTcp $h 445) { D 'ok' "$($w.Name): tới được máy $h" } else { D 'bad' "$($w.Name): không tới được máy $h" 'Bật máy đó, kiểm tra cùng mạng' }
            continue
        }
        $n = $w.Name
        if ($w.WorkOffline) { D 'bad' "$n đang để chế độ ngoại tuyến (Offline)" 'Chọn [3]' }
        if ($w.PrinterState -band 1) { D 'bad' "$n đang tạm dừng (Paused)" 'Chọn [3]' }
        $pt = $ports[$w.PortName]
        if ($pt -and $pt.PrinterHostAddress) {
            $num = if ($pt.PortNumber) { [int]$pt.PortNumber } else { 9100 }
            if (Test-KPTcp $pt.PrinterHostAddress $num) { D 'ok' "$n kết nối được ($($pt.PrinterHostAddress):$num)" }
            elseif ($n -like "*$($global:KP_QueueTag)*") { D 'bad' "$n không tới được máy chủ $($pt.PrinterHostAddress)" 'Bật máy chủ, kiểm tra cùng mạng; máy này tự tìm lại mỗi 10 phút' }
            else { D 'bad' "$n không trả lời ở $($pt.PrinterHostAddress)" 'Bật máy in; nếu máy in đã đổi IP thì thêm lại ở [1] > [3]' }
        }
        elseif ($w.PortName -match '^USB\d+$') {
            $dev = @(Get-KPAttachedPrinters | Where-Object { $_.DeviceId -match ([regex]::Escape($w.PortName) + '$') })
            if ($dev.Count) { D 'ok' "$n đang cắm ($($w.PortName))" } else { D 'warn' "$n chưa cắm hoặc đang tắt nguồn ($($w.PortName))" 'Kiểm tra cáp và nguồn' }
        }
    }
    foreach ($d in @(Get-KPAttachedPrinters | Where-Object { -not $_.HasDriver })) { D 'bad' "$($d.Name) đang cắm nhưng chưa có driver" 'Vào [1] Cài driver' }
    $cfg = Get-KPServerConfig
    if ($cfg -and @($cfg.printers).Count) { if (Test-KPServerRunning) { D 'ok' "Máy chủ KATK Printer đang chạy" } else { D 'bad' "Máy chủ KATK Printer không chạy" 'Vào [2] Máy chủ > [1]' } }
    return @($out)
}

function global:Repair-KPOffline {
    $n = 0
    foreach ($w in @(Get-CimInstance Win32_Printer -ErrorAction SilentlyContinue)) {
        if ($w.WorkOffline) { try { Set-CimInstance -InputObject $w -Property @{ WorkOffline = $false } -ErrorAction Stop; Write-Host "✔ $($w.Name): đã bỏ chế độ ngoại tuyến" -ForegroundColor Green; $n++ } catch { Write-Host "❌ $($w.Name): $($_.Exception.Message)" -ForegroundColor Red } }
        if ($w.PrinterState -band 1) { try { [void](Invoke-CimMethod -InputObject $w -MethodName Resume -ErrorAction Stop); Write-Host "✔ $($w.Name): đã cho in tiếp" -ForegroundColor Green; $n++ } catch { Write-Host "❌ $($w.Name): $($_.Exception.Message)" -ForegroundColor Red } }
    }
    # Nhiều máy in không trả lời SNMP nên Windows báo "Offline" dù vẫn in được
    $key = 'HKLM:\SYSTEM\CurrentControlSet\Control\Print\Monitors\Standard TCP/IP Port\Ports'
    $used = @((Get-Printer -ErrorAction SilentlyContinue).PortName)
    foreach ($p in @(Get-ChildItem $key -ErrorAction SilentlyContinue)) {
        if ($used -contains $p.PSChildName -and $p.GetValue('SNMP Enabled') -eq 1) { Set-ItemProperty -LiteralPath $p.PSPath -Name 'SNMP Enabled' -Value 0; Write-Host "✔ Cổng $($p.PSChildName): đã tắt kiểm tra trạng thái SNMP" -ForegroundColor Green; $n++ }
    }
    if ($n) { Restart-Service Spooler -Force -ErrorAction SilentlyContinue; [void](Wait-KPSpooler) }
    return $n
}

function global:Get-KPRpcState {
    $r = Get-ItemProperty "$global:KP_PrnPol\RPC" -ErrorAction SilentlyContinue
    $p = Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\Print' -ErrorAction SilentlyContinue
    return @{ Pipe = ($r.RpcUseNamedPipeProtocol -eq 1 -and $r.RpcProtocols -eq 7); NoPrivacy = ($null -ne $p.RpcAuthnLevelPrivacyEnabled -and $p.RpcAuthnLevelPrivacyEnabled -eq 0) }
}

function global:Set-KPRpc([ValidateSet('Pipe', 'NoPrivacy', 'Default')][string]$Mode) {
    $k = "$global:KP_PrnPol\RPC"; $p = 'HKLM:\SYSTEM\CurrentControlSet\Control\Print'
    if ($Mode -eq 'Pipe') {
        if (-not (Test-Path $k)) { New-Item $k -Force | Out-Null }
        Set-ItemProperty $k -Name RpcUseNamedPipeProtocol -Value 1 -Type DWord -ErrorAction Stop
        Set-ItemProperty $k -Name RpcProtocols -Value 7 -Type DWord -ErrorAction Stop
    }
    elseif ($Mode -eq 'NoPrivacy') { Set-ItemProperty $p -Name RpcAuthnLevelPrivacyEnabled -Value 0 -Type DWord -ErrorAction Stop }
    else {
        foreach ($v in 'RpcUseNamedPipeProtocol', 'RpcProtocols') { Remove-ItemProperty $k -Name $v -ErrorAction SilentlyContinue }
        Remove-ItemProperty $p -Name RpcAuthnLevelPrivacyEnabled -ErrorAction SilentlyContinue
    }
    Restart-Service Spooler -Force -ErrorAction SilentlyContinue
    [void](Wait-KPSpooler)
}

function global:Export-KPDriver([string]$DriverName, [string]$OutDir) {
    # Đóng gói driver thành .zip, dùng lại ở [1] > [2] trên máy khác
    $pkg = Get-KPDriverPackage $DriverName
    if ($pkg.Inbox -and $pkg.Dir) { throw "Driver này có sẵn trong Windows, không cần xuất" }
    if (-not $pkg.Dir -or -not (Test-Path -LiteralPath $pkg.Dir)) { throw "Windows không giữ gói cài của driver này (thường do cài qua máy in chia sẻ)" }
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $safe = ($DriverName -replace '[\\/:*?"<>|]+', '-').Trim()
    $zip = Join-Path $OutDir "Driver - $safe - $($pkg.Arch).zip"
    if (Test-Path -LiteralPath $zip) { Remove-Item -LiteralPath $zip -Force }
    [IO.Compression.ZipFile]::CreateFromDirectory($pkg.Dir, $zip)
    return $zip
}