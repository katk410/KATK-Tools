if (-not (Get-Command Show-KATKHeader -ErrorAction SilentlyContinue)) {
    $katkBase = if ($global:KATK_BaseUrl) { $global:KATK_BaseUrl } else { "https://raw.githubusercontent.com/katk410/KATK-Tools/stable" }
    Invoke-Expression ((Invoke-RestMethod -Uri "$katkBase/core/UI.ps1" -UseBasicParsing).TrimStart([char]0xFEFF))
}
Assert-KATKAdmin
[System.Net.ServicePointManager]::SecurityProtocol = [System.Net.SecurityProtocolType]::Tls12

try {
    if ($global:KATK_PrnLocal) {
        $global:KP_CoreText = [IO.File]::ReadAllText((Join-Path $global:KATK_PrnLocal 'PrinterCore.ps1'))
        $global:KP_HostText = [IO.File]::ReadAllText((Join-Path $global:KATK_PrnLocal 'PrinterHost.ps1'))
        $global:KP_VendorText = [IO.File]::ReadAllText((Join-Path $global:KATK_PrnLocal 'vendors.json'))
        $menuText = @('PrinterNet.ps1', 'PrinterFix.ps1' | ForEach-Object { [IO.File]::ReadAllText((Join-Path $global:KATK_PrnLocal $_)) })
    }
    else {
        $prnBase = "$(if ($global:KATK_BaseUrl) { $global:KATK_BaseUrl } else { 'https://raw.githubusercontent.com/katk410/KATK-Tools/stable' })/modules/Printer"
        $global:KP_CoreText = (Invoke-RestMethod -Uri "$prnBase/PrinterCore.ps1" -UseBasicParsing -ErrorAction Stop).TrimStart([char]0xFEFF)
        $global:KP_HostText = (Invoke-RestMethod -Uri "$prnBase/PrinterHost.ps1" -UseBasicParsing -ErrorAction Stop).TrimStart([char]0xFEFF)
        $menuText = @('PrinterNet.ps1', 'PrinterFix.ps1' | ForEach-Object { (Invoke-RestMethod -Uri "$prnBase/$_" -UseBasicParsing -ErrorAction Stop).TrimStart([char]0xFEFF) })
    }
    if (-not $global:KATK_PrnLocal) {

        $global:KP_VendorText = $null
        try { $global:KP_VendorText = (Invoke-WebRequest -Uri "$prnBase/vendors.json" -UseBasicParsing -ErrorAction Stop).Content.TrimStart([char]0xFEFF) } catch { Write-Host "⚠ Chưa tải được danh mục driver của hãng" -ForegroundColor Yellow }
    }
    . ([ScriptBlock]::Create($global:KP_CoreText.TrimStart([char]0xFEFF)))
    foreach ($t in $menuText) { . ([ScriptBlock]::Create($t.TrimStart([char]0xFEFF))) }
}
catch {
    Write-Host "❌ Không tải được KATK Printer, vui lòng kiểm tra mạng hoặc liên hệ ADMIN!" -ForegroundColor Red
    Write-Host "Chi tiết: $($_.Exception.Message)" -ForegroundColor DarkGray
    Wait-KATKBack
    return
}

function Read-KPNumbers([string]$Text, [int]$Max) {
    $out = @()
    foreach ($tok in ($Text -split '[\s,;]+' | Where-Object { $_ })) {
        if ($tok -match '^(\d+)-(\d+)$') { foreach ($n in [int]$Matches[1]..[int]$Matches[2]) { $out += $n } }
        elseif ($tok -match '^\d+$') { $out += [int]$tok }
    }
    return @($out | Where-Object { $_ -ge 1 -and $_ -le $Max } | Select-Object -Unique)
}

function Format-KPAgo([string]$Stamp) {
    try { $t = [datetime]::ParseExact($Stamp, 'yyyy-MM-dd HH:mm:ss', $null) } catch { return $Stamp }
    $m = [int]((Get-Date) - $t).TotalMinutes
    if ($m -lt 1) { return "vừa xong" } elseif ($m -lt 60) { return "$m phút trước" } elseif ($m -lt 1440) { return "$([int]($m / 60)) giờ trước" } else { return $t.ToString('dd/MM HH:mm') }
}

function Show-KPAttached {
    Clear-Host
    Show-KATKHeader "KATK PRINTER - DRIVER MÁY IN"
    $arch = (Get-KPArch).ToUpper()
    Write-Host ""
    Write-Host "Máy này: Windows $arch" -ForegroundColor Gray
    Write-Host "Đang tìm máy in cắm trên máy (USB / LPT)..." -ForegroundColor Gray
    $devs = @(Get-KPAttachedPrinters)
    if ($devs.Count -eq 0) {
        Write-Host ""
        Write-Host "Không thấy máy in nào đang cắm." -ForegroundColor Yellow
        Write-Host "- Kiểm tra cáp USB và bật nguồn máy in" -ForegroundColor Gray
        Write-Host "- Máy in Wi-Fi / mạng: dùng mục [3] Máy in mạng" -ForegroundColor Gray
        Wait-KATKBack; return
    }
    Write-Host ""
    for ($i = 0; $i -lt $devs.Count; $i++) {
        $d = $devs[$i]
        Write-Host ("[{0}] {1}" -f ($i + 1), $d.Name) -ForegroundColor White -NoNewline
        if ($d.HasDriver) { $dn = Get-KPDeviceDriver $d; if ($dn -match '(?i)IPP Class Driver') { Write-Host "  ✔ driver chung của Windows, chỉ in cơ bản (chọn số để cài driver hãng)" -ForegroundColor Cyan } else { Write-Host "  ✔ đã có driver$(if ($dn) { ": $dn" })" -ForegroundColor Green } } else { Write-Host "  ✖ chưa có driver" -ForegroundColor Yellow }
        Write-Host "    $($d.HwIds[0])" -ForegroundColor DarkGray
    }
    $need = @($devs | Where-Object { -not $_.HasDriver })
    Write-Host ""
    if ($need.Count -eq 0) { Write-Host "Mọi máy in đều đã có driver." -ForegroundColor Green }
    Write-Host "Nhập số máy in cần cài driver (vd: 1 2)$(if ($need.Count) { ', Enter = tất cả máy in chưa có driver' }), 0 = quay lại" -ForegroundColor Yellow
    $c = Read-Host "Chọn"
    if ($c -eq '0') { return }
    $pick = if ([string]::IsNullOrWhiteSpace($c)) { $need } else { @(Read-KPNumbers $c $devs.Count | ForEach-Object { $devs[$_ - 1] }) }
    if ($pick.Count -eq 0) { Write-Host "Không có máy in nào để cài." -ForegroundColor Gray; Wait-KATKBack; return }
    if (-not (Confirm-KPVendorDriverAllowed)) { Wait-KATKBack; return }
    foreach ($d in $pick) {
        Write-Host ""
        Write-Host "▶ $($d.Name)" -ForegroundColor Cyan
        if (Install-KPAttachedDriver -Device $d) { Write-Host "   ✔ Đã cài driver" -ForegroundColor Green; $q = Get-KPDeviceQueue $d; if ($q) { Read-KPTestPrint $q } }
        else {
            Write-Host "   ❌ Không tìm được driver $arch cho máy in này" -ForegroundColor Red
            if ($arch -eq 'ARM64') { Write-Host "   - Nhiều hãng chưa có driver ARM64; máy in đời mới thường in được bằng driver chung của Windows (Mopria)" -ForegroundColor Gray }
            Write-Host "   - Tải driver trên trang của hãng rồi dùng mục [2] Cài từ gói đã tải" -ForegroundColor Gray
        }
    }
    Wait-KATKBack
}

function Select-KPPackage {
    Write-Host ""
    Write-Host "Nhận: .exe .msi .zip .cab .7z .rar .inf hoặc thư mục đã giải nén" -ForegroundColor Gray
    Write-Host "Enter = mở cửa sổ chọn tệp, hoặc dán đường dẫn tệp / thư mục, 0 = quay lại" -ForegroundColor Yellow
    $p = "$(Read-Host 'Gói driver')".Trim().Trim('"')
    if ($p -eq '0') { return $null }
    if ($p) { return $p }
    try {
        Add-Type -AssemblyName System.Windows.Forms
        $dlg = New-Object System.Windows.Forms.OpenFileDialog
        $dlg.Title = "Chọn gói driver máy in"
        $dlg.Filter = "Gói driver|*.exe;*.msi;*.zip;*.cab;*.7z;*.rar;*.inf|Mọi tệp|*.*"
        $down = Join-Path $env:USERPROFILE 'Downloads'
        if (Test-Path $down) { $dlg.InitialDirectory = $down }
        $own = New-Object System.Windows.Forms.Form -Property @{ TopMost = $true; ShowInTaskbar = $false }
        $r = $dlg.ShowDialog($own); $own.Dispose()
        if ($r -eq 'OK') { return $dlg.FileName }
    }
    catch { Write-Host "⚠ Không mở được cửa sổ chọn tệp, hãy dán đường dẫn" -ForegroundColor Yellow; Start-Sleep 2 }
    return $null
}

function Install-KPOffline {
    Clear-Host
    Show-KATKHeader "KATK PRINTER - CÀI TỪ GÓI ĐÃ TẢI"
    $arch = Get-KPArch
    Write-Host ""
    Write-Host "Máy này: Windows $($arch.ToUpper()). Không cần mạng, chưa cắm máy in cũng cài được." -ForegroundColor Gray
    $path = Select-KPPackage
    if (-not $path) { return }
    if (-not (Test-Path -LiteralPath $path)) { Write-Host "❌ Không thấy: $path" -ForegroundColor Red; Wait-KATKBack; return }
    if (-not (Confirm-KPVendorDriverAllowed)) { Wait-KATKBack; return }
    $item = Get-Item -LiteralPath $path
    Initialize-KPDir
    $work = Join-Path $global:KP_Dir ('import-' + [Guid]::NewGuid().ToString('N').Substring(0, 8))
    New-Item -ItemType Directory -Force $work | Out-Null
    try {
        Write-Host ""
        Write-Host "▶ $($item.Name)" -ForegroundColor Cyan
        $infs = @()
        if ($item.PSIsContainer) { $infs = @(Get-KPPackageInfs $item.FullName $arch) }
        elseif ($item.Extension -eq '.inf') { $x = Get-KPInfInfo -InfPath $item.FullName -Arch $arch; if ($x -and @($x.Models).Count) { $infs = @($x) } }
        else { $infs = @(Expand-KPPackage $item.FullName $work $arch) }

        if ($infs.Count -eq 0 -and $item.Extension -in '.exe', '.msi') {
            $sg = Get-AuthenticodeSignature -LiteralPath $item.FullName
            Write-Host ""
            Write-Host "Không lấy được driver $($arch.ToUpper()) bằng cách giải nén." -ForegroundColor Yellow
            Write-Host "Có thể mở bộ cài của hãng, KATK sẽ lấy driver khi nó tự bung ra:" -ForegroundColor Gray
            if ($sg.Status -eq 'Valid') { Write-Host "- Chữ ký: $($sg.SignerCertificate.GetNameInfo('SimpleName', $false))" -ForegroundColor Green }
            else { Write-Host "- ⚠ Tệp KHÔNG có chữ ký hợp lệ, chỉ tiếp tục nếu tải từ trang chính hãng" -ForegroundColor Red }
            Write-Host "- Bộ cài có thể cài thêm phần mềm của hãng" -ForegroundColor Gray
            Write-Host "- Cứ cài bình thường, hoặc đóng lại khi nó hỏi cắm máy in" -ForegroundColor Gray
            Write-Host "- Xong thì quay lại cửa sổ này nhấn Enter" -ForegroundColor Gray
            if ((Read-Host "Y = mở bộ cài, Enter = Hủy") -match '^[yY]') {
                $before = @(Get-PrinterDriver -ErrorAction SilentlyContinue | ForEach-Object Name)
                Write-Host "   Đang chờ bộ cài... (nhấn Enter khi xong)" -ForegroundColor Cyan
                $infs = @(Watch-KPVendorSetup $item.FullName $work $arch)
                $new = @(Get-PrinterDriver -ErrorAction SilentlyContinue | ForEach-Object Name | Where-Object { $before -notcontains $_ })
                if ($new.Count) { Write-Host "✔ Bộ cài đã thêm driver: $($new -join ', ')" -ForegroundColor Green; if ($infs.Count -eq 0) { Write-Host "Cắm máy in là dùng được." -ForegroundColor Green; return } }
            }
            else { return }
        }
        if ($infs.Count -eq 0) {
            Write-Host "❌ Không thấy driver máy in $($arch.ToUpper()) trong gói này" -ForegroundColor Red
            Write-Host "- Kiểm tra đã tải đúng bản cho Windows $($arch.ToUpper())" -ForegroundColor Gray
            Write-Host "- Gói chỉ có phần mềm quét / tiện ích thì không có driver in" -ForegroundColor Gray
            if ($item.Extension -in '.7z', '.rar') { Write-Host "- Thử cài 7-Zip rồi chạy lại, hoặc tự giải nén và chọn thư mục" -ForegroundColor Gray }
            return
        }

        $models = @($infs | ForEach-Object { $_.Models } | ForEach-Object Name | Select-Object -Unique | Sort-Object)
        Write-Host "   Gói có $($models.Count) model: $(@($models | Select-Object -First 4) -join ', ')$(if ($models.Count -gt 4) { '...' })" -ForegroundColor Gray
        $need = @(Get-KPAttachedPrinters | Where-Object { -not $_.HasDriver })
        if ($need.Count) {
            foreach ($d in $need) {
                Write-Host ""
                Write-Host "▶ $($d.Name)" -ForegroundColor Cyan
                if (Complete-KPOfflineDevice -Device $d -Infs $infs) { Write-Host "   ✔ Đã cài xong, máy in dùng được" -ForegroundColor Green }
            }
            return
        }

        $sel = $infs
        if ($models.Count -gt 1) {
            Write-Host ""
            Write-Host "Nhập tên model máy in của bạn (vd: P1102), Enter = nạp cả gói, 0 = quay lại" -ForegroundColor Yellow
            $f = "$(Read-Host 'Model')".Trim()
            if ($f -eq '0') { return }
            if ($f) {
                $models = @($models | Where-Object { $_.IndexOf($f, [StringComparison]::OrdinalIgnoreCase) -ge 0 })
                if ($models.Count -eq 0) { Write-Host "Không có model nào khớp '$f'" -ForegroundColor Yellow; return }
                $sel = @($infs | Where-Object { @(@($_.Models).Name | Where-Object { $models -contains $_ }).Count })
            }
        }
        $ok = 0; $fail = 0
        $seen = @{}
        foreach ($i in $sel) {
            $key = (Get-FileHash -LiteralPath $i.Inf).Hash
            if ($seen.ContainsKey($key)) { continue }
            $seen[$key] = 1
            if (-not (Test-KPInfSigned $i)) { Write-Host "   ⚠ Bỏ qua $([IO.Path]::GetFileName($i.Inf)): không có chữ ký hợp lệ" -ForegroundColor Yellow; $fail++; continue }
            Write-Host "   Nạp: $([IO.Path]::GetFileName($i.Inf))" -ForegroundColor Gray
            if (Add-KPInfToStore $i) { $ok++ } else { $fail++; Write-Host "   ❌ Windows từ chối gói driver này" -ForegroundColor Red }
        }
        if ($ok -eq 0) { Write-Host "❌ Chưa nạp được driver nào" -ForegroundColor Red; return }
        if ($models.Count -le 3) { foreach ($m in $models) { try { Add-PrinterDriver -Name $m -ErrorAction Stop } catch { } } }
        Write-Host ""
        Write-Host "✔ Đã nạp driver vào Windows" -ForegroundColor Green
        Write-Host "- Cắm máy in và bật nguồn, Windows tự nhận, không cần mạng" -ForegroundColor Gray
        Write-Host "- Đang chờ máy in (tối đa 3 phút, phím bất kỳ = thôi chờ)..." -ForegroundColor Gray
        $known = @(Get-KPAttachedPrinters | ForEach-Object DeviceId)
        $end = (Get-Date).AddMinutes(3)
        while ((Get-Date) -lt $end) {
            try { if ([Console]::KeyAvailable) { [void][Console]::ReadKey($true); return } } catch { return }
            Start-Sleep -Seconds 1
            $d = Get-KPAttachedPrinters | Where-Object { $known -notcontains $_.DeviceId } | Select-Object -First 1
            if (-not $d) { continue }
            Write-Host "▶ Thấy $($d.Name)" -ForegroundColor Cyan
            for ($w = 0; $w -lt 15 -and -not $d.HasDriver; $w++) { Start-Sleep 2; $n = Get-KPAttachedPrinters | Where-Object DeviceId -eq $d.DeviceId | Select-Object -First 1; if ($n) { $d = $n } }
            if ($d.HasDriver -or (Complete-KPOfflineDevice -Device $d -Infs $infs)) { Write-Host "✔ Máy in dùng được" -ForegroundColor Green }
            return
        }
    }
    catch { Write-Host "❌ $($_.Exception.Message)" -ForegroundColor Red }
    finally {
        Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue
        Wait-KATKBack
    }
}

function Get-KPDeviceQueue($Device) {
    $port = Get-KPUsbPort $Device
    if ($port) { return (Get-Printer -ErrorAction SilentlyContinue | Where-Object PortName -eq $port | Select-Object -First 1).Name }
}

function Get-KPDeviceDriver($Device) {
    $q = Get-KPDeviceQueue $Device
    if ($q) { return (Get-KPPrinterExact $q).DriverName }
    return $null
}

function Read-KPTestPrint([string]$Queue) {
    if ((Read-Host "   In một trang thử? (Y = in, Enter = bỏ qua)") -notmatch '^[yY]') { return }
    $w = Get-CimInstance Win32_Printer -ErrorAction SilentlyContinue | Where-Object Name -eq $Queue | Select-Object -First 1
    $rc = if ($w) { (Invoke-CimMethod -InputObject $w -MethodName PrintTestPage -ErrorAction SilentlyContinue).ReturnValue } else { -1 }
    if ($rc -eq 0) { Write-Host "   🖨 Đã gửi trang in thử" -ForegroundColor Green } else { Write-Host "   ⚠ Không gửi được trang in thử (mã $rc)" -ForegroundColor Yellow }
}

function Add-KPNetworkUI($Info) {
    Write-Host ""
    Write-Host "▶ $($Info.Name)  ($($Info.IP))" -ForegroundColor Cyan
    $canIpp = $Info.IppUrl -and (Test-KPIppSupported)
    $c = '1'
    if ($canIpp) {
        Write-Host "   [1] Driver của hãng - đủ tính năng, có thể phải tải" -ForegroundColor White
        Write-Host "   [2] Driver chung của Windows - nhanh, không tải gì, in cơ bản" -ForegroundColor White
        Write-Host "   [0] Bỏ qua" -ForegroundColor White
        $c = Read-Host "   Chọn (Enter = 1)"; if (-not $c) { $c = '1' }
        if ($c -notin '1', '2') { return }
    }
    $queue = $null
    if ($c -eq '1' -and $Info.Raw -and (Confirm-KPVendorDriverAllowed)) {
        $drv = Install-KPNetDriver $Info
        if (-not $drv) {
            Write-Host "   ⚠ Không tìm được driver $((Get-KPArch).ToUpper()) của hãng cho máy in này" -ForegroundColor Yellow
            if (-not $canIpp -and $Info.Pcl6) { $drv = 'Microsoft PCL6 Class Driver' } elseif (-not $canIpp -and $Info.Ps) { $drv = 'Microsoft PS Class Driver' }
            if ($drv) {
                Write-Host "   Dùng driver chung: $drv" -ForegroundColor Gray
                if (-not (Test-KPDriver $drv)) { try { Add-PrinterDriver -Name $drv -ErrorAction Stop } catch { Write-Host "   ❌ Windows này không có '$drv'" -ForegroundColor Red; $drv = $null } }
            }
        }
        if ($drv) { try { $queue = Add-KPNetPrinter $Info $drv } catch { Write-Host "   ❌ $($_.Exception.Message)" -ForegroundColor Red } }
        elseif ($canIpp) { Write-Host "   Chuyển sang driver chung của Windows" -ForegroundColor Gray; $c = '2' }
    }
    elseif ($c -eq '1' -and $canIpp) { $c = '2' }
    if (-not $queue -and $c -eq '2') {
        Write-Host "   Đang thêm máy in..." -ForegroundColor Gray
        try { $queue = Add-KPIppPrinter $Info } catch { Write-Host "   ❌ $($_.Exception.Message)" -ForegroundColor Red }
    }
    if ($queue) { Write-Host "   ✔ Đã thêm máy in: $queue" -ForegroundColor Green; Read-KPTestPrint $queue; return }
    Write-Host "   ❌ Chưa thêm được máy in này" -ForegroundColor Red
    Write-Host "   - Tải driver trên trang của hãng, nạp bằng mục [2], rồi chọn lại máy in ở đây" -ForegroundColor Gray
}

function Show-KPNetwork {
    $list = $null
    while ($true) {
        Clear-Host
        Show-KATKHeader "KATK PRINTER - MÁY IN MẠNG / WI-FI"
        Write-Host ""
        if ($null -eq $list) { Write-Host "Đang tìm máy in trong mạng (khoảng 10 giây)..." -ForegroundColor Gray; $list = @(Find-KPNetPrinters) }
        Write-Host "MÁY IN TÌM THẤY ($($list.Count)):" -ForegroundColor Yellow
        Write-KATKLine
        $ports = @(Get-PrinterPort -ErrorAction SilentlyContinue | ForEach-Object { $_.PrinterHostAddress })
        for ($i = 0; $i -lt $list.Count; $i++) {
            Write-Host ("[{0}] {1}" -f ($i + 1), $list[$i].Name) -ForegroundColor White -NoNewline
            Write-Host "  $($list[$i].IP)" -ForegroundColor Cyan -NoNewline
            if ($ports -contains $list[$i].IP) { Write-Host "  ✔ đã thêm" -ForegroundColor Green } else { Write-Host "" }
        }
        if ($list.Count -eq 0) {
            Write-Host "Không thấy máy in nào." -ForegroundColor DarkGray
            Write-Host "- Máy in phải bật và vào cùng mạng với máy tính này" -ForegroundColor DarkGray
            Write-Host "- Wi-Fi khách thường chặn các thiết bị thấy nhau" -ForegroundColor DarkGray
        }
        Write-Host ""
        Write-Host "[N] Nhập IP máy in" -ForegroundColor White
        Write-Host "[R] Tìm lại" -ForegroundColor White
        Write-Host "[0] Quay lại" -ForegroundColor Red
        $c = "$(Read-Host "`nChọn")".Trim()
        if ($c -eq '0') { return }
        if ($c -match '^[rR]$') { $list = $null; continue }
        if ($c -match '^[nN]$') {
            $ip = "$(Read-Host 'IP máy in (vd: 192.168.1.50)')".Trim()
            $x = $null
            if (-not $ip) { continue }
            if (-not [Net.IPAddress]::TryParse($ip, [ref]$x) -or $ip -notmatch '^\d+(\.\d+){3}$') { Write-Host "❌ IP không hợp lệ" -ForegroundColor Red; Start-Sleep 1; continue }
            $ps = @(9100, 631 | Where-Object { Test-KPTcp $ip $_ })
            $info = if ($ps.Count) { Get-KPNetPrinterInfo $ip $ps }
            if (-not $info) { Write-Host "❌ $ip không trả lời như một máy in" -ForegroundColor Red; Wait-KATKBack; continue }
            Add-KPNetworkUI $info; Wait-KATKBack; continue
        }
        $sel = @(Read-KPNumbers $c $list.Count)
        if ($sel.Count -eq 0) { continue }
        foreach ($n in $sel) { Add-KPNetworkUI $list[$n - 1] }
        Wait-KATKBack
    }
}

function Show-KPExport {
    Clear-Host
    Show-KATKHeader "KATK PRINTER - XUẤT DRIVER"
    $all = @(Get-Printer -ErrorAction SilentlyContinue | ForEach-Object DriverName | Select-Object -Unique | Where-Object { $_ -notmatch '(?i)Print To PDF|XPS Document|OneNote|Fax|IPP Class Driver' } | Sort-Object)
    Write-Host ""
    if ($all.Count -eq 0) { Write-Host "Máy này không có driver máy in nào để xuất." -ForegroundColor Yellow; Wait-KATKBack; return }
    Write-Host "Đóng gói driver đang dùng thành tệp .zip ra Desktop." -ForegroundColor Gray
    Write-Host "Trên máy khác: [1] Cài driver > [2] Cài từ gói đã tải, không cần mạng.`n" -ForegroundColor Gray
    for ($i = 0; $i -lt $all.Count; $i++) { Write-Host "[$($i + 1)] $($all[$i])" -ForegroundColor White }
    Write-Host ""
    $c = Read-Host "Nhập số driver cần xuất (vd: 1 2), 0 = quay lại"
    $out = [Environment]::GetFolderPath('Desktop')
    $sel = @(Read-KPNumbers $c $all.Count); if ($sel.Count -eq 0) { return }
    foreach ($n in $sel) {
        $d = $all[$n - 1]
        try { $z = Export-KPDriver $d $out; Write-Host "✔ $z  ($([Math]::Round((Get-Item -LiteralPath $z).Length / 1MB, 1)) MB)" -ForegroundColor Green }
        catch { Write-Host "❌ $($d): $($_.Exception.Message)" -ForegroundColor Red }
    }
    Wait-KATKBack
}

function Show-KPFix {
    while ($true) {
        Clear-Host
        Show-KATKHeader "KATK PRINTER - SỬA LỖI MÁY IN"
        Write-Host ""
        Write-Host " [1] Kiểm tra" -ForegroundColor White
        Write-Host "     Tìm lỗi của máy in và dịch vụ in trên máy này`n" -ForegroundColor DarkGray
        Write-Host " [2] Xoá lệnh in kẹt" -ForegroundColor White
        Write-Host "     Dọn hàng đợi và khởi động lại dịch vụ in`n" -ForegroundColor DarkGray
        Write-Host " [3] Máy in báo Offline / tạm dừng" -ForegroundColor White
        Write-Host "     Đưa máy in hoạt động trở lại`n" -ForegroundColor DarkGray
        Write-Host " [4] Lỗi máy in chia sẻ của Windows" -ForegroundColor White
        Write-Host "     0x0000011b, 0x00000709, 0x00000bcb...`n" -ForegroundColor DarkGray
        if (Test-KPProtectedPrint) { Write-Host " [5] Tắt chế độ in được bảo vệ" -ForegroundColor White; Write-Host "     Chế độ này đang chặn driver của hãng`n" -ForegroundColor DarkGray }
        Write-Host " [0] Quay lại" -ForegroundColor Red
        switch (Read-Host "`nChọn") {
            '1' {
                Write-Host ""
                Write-Host "Đang kiểm tra..." -ForegroundColor Gray
                $d = @(Get-KPDiag)
                foreach ($x in $d) {
                    $m, $col = switch ($x.Level) { 'ok' { '✔', 'Green' } 'warn' { '⚠', 'Yellow' } default { '✖', 'Red' } }
                    Write-Host "$m $($x.Text)" -ForegroundColor $col
                    if ($x.Fix) { Write-Host "    → $($x.Fix)" -ForegroundColor Gray }
                }
                if (@($d | Where-Object Level -ne 'ok').Count -eq 0) { Write-Host "`nKhông thấy lỗi nào." -ForegroundColor Green }
                Wait-KATKBack
            }
            '2' {
                $j = @(Get-KPJobs)
                Write-Host ""
                if ($j.Count) {
                    Write-Host "SẼ XOÁ $($j.Count) LỆNH IN (phải in lại từ phần mềm nếu còn cần):" -ForegroundColor Yellow
                    foreach ($x in @($j | Select-Object -First 20)) { Write-Host "- $($x.Doc)  · $($x.Printer) · $($x.User) · $(if ($x.Time) { $x.Time.ToString('dd/MM HH:mm') })" -ForegroundColor Gray }
                    if ($j.Count -gt 20) { Write-Host "- ... và $($j.Count - 20) lệnh nữa" -ForegroundColor Gray }
                }
                else { Write-Host "Không thấy lệnh in nào, vẫn có thể dọn tệp tạm và khởi động lại dịch vụ in." -ForegroundColor Gray }
                if ((Read-Host "Y = làm, Enter = Hủy") -match '^[yY]') {
                    try {
                        if ((Get-Service Spooler).StartType -eq 'Disabled') { Set-Service Spooler -StartupType Automatic }
                        if (Clear-KPSpool) { Write-Host "✔ Đã dọn hàng đợi, dịch vụ in đang chạy" -ForegroundColor Green } else { Write-Host "❌ Dịch vụ in chưa chạy lại được, hãy khởi động lại máy" -ForegroundColor Red }
                    } catch { Write-Host "❌ $($_.Exception.Message)" -ForegroundColor Red }
                    Wait-KATKBack
                }
            }
            '3' { Write-Host ""; if ((Repair-KPOffline) -eq 0) { Write-Host "Không có máy in nào bị ngoại tuyến hay tạm dừng." -ForegroundColor Gray; Write-Host "Nếu vẫn không in được: tắt bật máy in và kiểm tra cáp / Wi-Fi của máy in" -ForegroundColor Gray }; Wait-KATKBack }
            '4' { Show-KPShareFix }
            '5' { if (Test-KPProtectedPrint) { try { Disable-KPProtectedPrint; Write-Host "✔ Đã tắt, giờ cài được driver của hãng" -ForegroundColor Green } catch { Write-Host "❌ $($_.Exception.Message)" -ForegroundColor Red }; Wait-KATKBack } }
            '0' { return }
        }
    }
}

function Show-KPShareFix {
    Clear-Host
    Show-KATKHeader "KATK PRINTER - LỖI MÁY IN CHIA SẺ"
    $s = Get-KPRpcState
    Write-Host ""
    Write-Host "Dành cho máy in chia sẻ kiểu Windows (\\TENMAY\MayIn)." -ForegroundColor Gray
    Write-Host "Cách gọn hơn: chia sẻ bằng [2] Máy chủ / [3] Máy con của KATK Printer, không gặp các lỗi này.`n" -ForegroundColor Cyan
    Write-Host " [1] Kết nối kiểu cũ (RPC qua Named Pipes)$(if ($s.Pipe) { '  ✔ đang bật' })" -ForegroundColor White
    Write-Host "     Cách của Microsoft cho Windows 11 và máy đời cũ. Làm trên CẢ HAI máy`n" -ForegroundColor DarkGray
    Write-Host " [2] Bỏ yêu cầu mã hoá kết nối in$(if ($s.NoPrivacy) { '  ✔ đang bỏ' })" -ForegroundColor White
    Write-Host "     Cho lỗi 0x0000011b, làm trên máy CẮM MÁY IN khi cách [1] không được" -ForegroundColor DarkGray
    Write-Host "     ⚠ Giảm bảo mật (mở lại lỗ hổng CVE-2021-1678), chỉ dùng trong mạng tin cậy`n" -ForegroundColor Yellow
    Write-Host " [3] Trả về mặc định của Windows`n" -ForegroundColor White
    Write-Host " [0] Quay lại" -ForegroundColor Red
    $c = Read-Host "`nChọn"
    $mode = switch ($c) { '1' { 'Pipe' } '2' { 'NoPrivacy' } '3' { 'Default' } }
    if (-not $mode) { return }
    if ($mode -eq 'NoPrivacy' -and (Read-Host "Chắc chắn giảm bảo mật? (Y = có, Enter = Hủy)") -notmatch '^[yY]') { return }
    try { Set-KPRpc $mode; Write-Host "✔ Xong, đã khởi động lại dịch vụ in. Thử kết nối lại máy in." -ForegroundColor Green }
    catch { Write-Host "❌ $($_.Exception.Message)" -ForegroundColor Red }
    Wait-KATKBack
}

function Show-KPDriverMenu {
    while ($true) {
        Clear-Host
        Show-KATKHeader "KATK PRINTER - CÀI DRIVER"
        Write-Host ""
        Write-Host " [1] Tự tìm và cài" -ForegroundColor White
        Write-Host "     Cho máy in đang cắm, cần mạng`n" -ForegroundColor DarkGray
        Write-Host " [2] Cài từ gói đã tải của hãng" -ForegroundColor White
        Write-Host "     Không cần mạng: .exe .msi .zip .cab .7z .rar .inf / thư mục`n" -ForegroundColor DarkGray
        Write-Host " [3] Máy in mạng / Wi-Fi" -ForegroundColor White
        Write-Host "     Tìm máy in có sẵn mạng LAN / Wi-Fi và thêm vào máy này`n" -ForegroundColor DarkGray
        Write-Host " [4] Xuất driver ra tệp .zip" -ForegroundColor White
        Write-Host "     Để cài cho máy khác không cần mạng`n" -ForegroundColor DarkGray
        Write-Host " [0] Quay lại" -ForegroundColor Red
        switch (Read-Host "`nChọn") {
            '1' { Show-KPAttached }
            '2' { Install-KPOffline }
            '3' { Show-KPNetwork }
            '4' { Show-KPExport }
            '0' { return }
        }
    }
}

function Show-KPServerStatus {
    $cfg = Get-KPServerConfig
    $ips = @(Get-KPLanIPs)
    Write-Host ""
    Write-Host "TÊN MÁY CHỦ : $env:COMPUTERNAME" -ForegroundColor White
    if ($ips.Count) { foreach ($x in $ips) { Write-Host ("IP          : {0}  ({1})" -f $x.IP, $x.Adapter) -ForegroundColor White } }
    else { Write-Host "IP          : chưa có mạng LAN / Wi-Fi" -ForegroundColor Yellow }
    if (-not $cfg -or @($cfg.printers).Count -eq 0) { Write-Host "Trạng thái  : chưa chia sẻ máy in nào" -ForegroundColor DarkGray; return }
    $run = Test-KPServerRunning
    Write-Host ("Trạng thái  : " + $(if ($run) { "đang chạy (tự chạy khi khởi động máy)" } else { "chưa chạy - chọn [1] để bật lại" })) -ForegroundColor $(if ($run) { 'Green' } else { 'Red' })
    $pin = Get-KPPin
    Write-Host ("Mã kết nối  : " + $(if ($pin) { $pin } else { "không đặt (ai cùng mạng cũng in được)" })) -ForegroundColor $(if ($pin) { 'White' } else { 'DarkGray' })
    Write-Host "Máy in đang chia sẻ:" -ForegroundColor Gray
    foreach ($p in @($cfg.printers)) { Write-Host ("   • {0}  (cổng {1})" -f $p.name, $p.port) -ForegroundColor Gray }
}

function Show-KPClients {
    $cl = @(Get-KPClients | Sort-Object lastSeen -Descending)
    Write-Host ""
    Write-Host "MÁY CON ĐÃ KẾT NỐI ($($cl.Count)):" -ForegroundColor Yellow
    Write-KATKLine
    if ($cl.Count -eq 0) { Write-Host "Chưa có máy con nào. Trên máy con: KATK Printer > [3] Máy con." -ForegroundColor DarkGray; return }
    $i = 0
    foreach ($c in $cl) {
        $i++
        $online = $false
        try { $online = ((Get-Date) - [datetime]::ParseExact($c.lastSeen, 'yyyy-MM-dd HH:mm:ss', $null)).TotalMinutes -le 15 } catch { }
        Write-Host ("[{0}] {1}" -f $i, $c.name) -ForegroundColor White -NoNewline
        Write-Host ("  {0}" -f $c.ip) -ForegroundColor Cyan -NoNewline
        Write-Host ("  {0}" -f $(if ($online) { '● đang kết nối' } else { '○ lần cuối ' + (Format-KPAgo $c.lastSeen) })) -ForegroundColor $(if ($online) { 'Green' } else { 'DarkGray' })
        Write-Host ("    Mã {0} · {1} · {2}" -f $c.code, $c.arch, $c.user) -ForegroundColor Gray
        if ($c.os) { Write-Host "    $($c.os)" -ForegroundColor DarkGray }
        if (@($c.printers).Count) { Write-Host ("    Máy in: " + (@($c.printers) -join ', ')) -ForegroundColor Gray }
        if ($c.lastJob) { Write-Host "    In gần nhất: $($c.lastJob)" -ForegroundColor DarkGray }
    }
}

function Select-KPServerPrinters {
    $all = @(Get-KPLocalPrinters)
    if ($all.Count -eq 0) { Write-Host ""; Write-Host "Máy này chưa có máy in nào để chia sẻ. Cài driver máy in trước ([1] ở menu KATK Printer)." -ForegroundColor Yellow; Wait-KATKBack; return }
    $cfg = Get-KPServerConfig
    $shared = @(if ($cfg) { @($cfg.printers) | ForEach-Object { $_.name } })
    Write-Host ""
    Write-Host "MÁY IN TRÊN MÁY NÀY:" -ForegroundColor Yellow
    for ($i = 0; $i -lt $all.Count; $i++) {
        $p = $all[$i]
        Write-Host ("[{0}] {1}" -f ($i + 1), $p.Name) -ForegroundColor White -NoNewline
        if ($shared -contains $p.Name) { Write-Host "  ✔ đang chia sẻ" -ForegroundColor Green } else { Write-Host "" }
        Write-Host "    $($p.DriverName) · $($p.PortName)" -ForegroundColor DarkGray
    }
    Write-Host ""
    Write-Host "Nhập số máy in cần chia sẻ (vd: 1 3). Máy in không nhập sẽ ngừng chia sẻ. 0 = quay lại" -ForegroundColor Yellow
    $c = Read-Host "Chọn"
    if ($c -eq '0' -or [string]::IsNullOrWhiteSpace($c)) { return }
    $nums = @(Read-KPNumbers $c $all.Count)
    if ($nums.Count -eq 0) { Write-Host "❌ Lựa chọn không hợp lệ" -ForegroundColor Red; Start-Sleep 1; return }
    $names = @($nums | ForEach-Object { $all[$_ - 1].Name })
    Write-Host ""
    Write-Host "Đang bật máy chủ..." -ForegroundColor Gray
    try {
        $r = Set-KPServer -Printers $names
        $ok = $false
        for ($i = 0; $i -lt 20 -and -not $ok; $i++) { Start-Sleep -Milliseconds 500; $ok = Test-KPServerRunning }
        if ($ok) { Write-Host "✔ Máy chủ đang chạy, chia sẻ $(@($r.printers).Count) máy in" -ForegroundColor Green }
        else { Write-Host "⚠ Đã cài nhưng máy chủ chưa trả lời. Xem $($global:KP_Dir)\server.log" -ForegroundColor Yellow }
    }
    catch { Write-Host "❌ Không bật được máy chủ: $($_.Exception.Message)" -ForegroundColor Red; Wait-KATKBack; return }

    if (Get-CimInstance Win32_Battery -ErrorAction SilentlyContinue) {
        Write-Host ""
        Write-Host "Máy này là laptop: khi máy ngủ, máy con sẽ không in được." -ForegroundColor Yellow
        if ((Read-Host "Tắt chế độ ngủ khi cắm sạc? (Y = có, Enter = bỏ qua)") -match '^[yY]') { & powercfg.exe /change standby-timeout-ac 0; Write-Host "✔ Đã tắt ngủ khi cắm sạc" -ForegroundColor Green }
    }
    Write-Host ""
    Write-Host "Giữ IP không đổi:" -ForegroundColor Gray
    Write-Host "- Tên máy chủ luôn cố định; nếu IP đổi, máy con tự tìm lại máy chủ" -ForegroundColor Gray
    $mac = @(Get-NetAdapter -Physical -ErrorAction SilentlyContinue | Where-Object Status -eq 'Up' | ForEach-Object { "$($_.Name): $($_.MacAddress)" })
    if ($mac) { Write-Host "- Muốn IP cố định hẳn: đặt IP tĩnh cho MAC này trong modem (DHCP Reservation): $($mac -join ' · ')" -ForegroundColor Gray }
    Wait-KATKBack
}

function Watch-KPClients {
    while ($true) {
        Clear-Host
        Show-KATKHeader "KATK PRINTER - MÁY CHỦ"
        Show-KPServerStatus
        Show-KPClients
        Write-Host ""
        Write-Host "Tự làm mới mỗi 5 giây · nhấn phím bất kỳ để quay lại" -ForegroundColor DarkGray
        $end = (Get-Date).AddSeconds(5)
        while ((Get-Date) -lt $end) {
            try { if ([Console]::KeyAvailable) { [void][Console]::ReadKey($true); return } } catch { Read-Host | Out-Null; return }
            Start-Sleep -Milliseconds 200
        }
    }
}

function Set-KPPinUI {
    Write-Host ""
    if (-not (Get-KPServerConfig)) { Write-Host "Hãy bật máy chủ trước ([1])." -ForegroundColor Yellow; Wait-KATKBack; return }
    Write-Host "Máy con phải nhập đúng mã này mới in được." -ForegroundColor Gray
    Write-Host "⚠ Đổi mã thì mọi máy con đã kết nối phải kết nối lại bằng mã mới" -ForegroundColor Yellow
    $p = "$(Read-Host 'Mã mới (4-12 chữ số), X = bỏ mã, Enter = Hủy')".Trim()
    if (-not $p) { return }
    if ($p -match '^[xX]$') { $p = '' }
    elseif ($p -notmatch '^\d{4,12}$') { Write-Host "❌ Mã phải có 4-12 chữ số" -ForegroundColor Red; Start-Sleep 2; return }
    try { Set-KPPin $p; Write-Host $(if ($p) { "✔ Đã đặt mã kết nối" } else { "✔ Đã bỏ mã kết nối" }) -ForegroundColor Green } catch { Write-Host "❌ $($_.Exception.Message)" -ForegroundColor Red }
    Wait-KATKBack
}

function Confirm-KPServerPin([string]$Ip, $Info, $Cfg, [string[]]$Mine) {

    if (-not $Info.pin) { return $true }
    if ((Get-KPServerPin $Info.id) -and (Send-KPHello $Cfg $Ip ([int]$Info.ctlPort) $Mine 'keep' $Info.id) -eq 'ok') { return $true }
    for ($i = 0; $i -lt 3; $i++) {
        $p = "$(Read-Host 'Máy chủ cần mã kết nối (Enter = Hủy)')".Trim()
        if (-not $p) { return $false }
        Save-KPServerPin $Info.id $p
        $r = Send-KPHello $Cfg $Ip ([int]$Info.ctlPort) $Mine 'keep' $Info.id
        if ($r -eq 'ok') { return $true }
        Write-Host $(if ($r -eq 'pin') { "❌ Sai mã kết nối. Xem mã ở máy chủ: KATK Printer > [2] Máy chủ" } else { "❌ Máy chủ không trả lời" }) -ForegroundColor Red
    }
    return $false
}

function Show-KPServer {
    while ($true) {
        Clear-Host
        Show-KATKHeader "KATK PRINTER - MÁY CHỦ"
        Show-KPServerStatus
        Show-KPClients
        Write-Host ""
        Write-KATKLine
        Write-Host "[1] Chọn máy in chia sẻ / bật máy chủ" -ForegroundColor White
        Write-Host "[2] Theo dõi máy con (tự làm mới)" -ForegroundColor White
        Write-Host "[3] Đặt / bỏ mã kết nối" -ForegroundColor White
        Write-Host "[4] Tắt chia sẻ trên máy này" -ForegroundColor White
        Write-Host "[0] Quay lại" -ForegroundColor Red
        switch (Read-Host "`nChọn") {
            '1' { Select-KPServerPrinters }
            '2' { Watch-KPClients }
            '3' { Set-KPPinUI }
            '4' {
                Write-Host ""
                Write-Host "Sẽ tắt chia sẻ:" -ForegroundColor Yellow
                Write-Host "- Dừng và gỡ tác vụ $($global:KP_SrvTask)" -ForegroundColor Gray
                Write-Host "- Xoá luật tường lửa KATK Printer" -ForegroundColor Gray
                Write-Host "- Xoá danh sách máy con và gói driver chia sẻ" -ForegroundColor Gray
                Write-Host "- Máy con sẽ không in qua máy này được nữa" -ForegroundColor Gray
                if ((Read-Host "Y = tắt chia sẻ, Enter = Hủy") -match '^[yY]') { Remove-KPServer; Write-Host "✔ Đã tắt chia sẻ" -ForegroundColor Green; Start-Sleep 1 }
            }
            '0' { return }
        }
    }
}

function Connect-KPServerUI([string]$Ip, $Info) {
    $ps = @($Info.printers)
    Clear-Host
    Show-KATKHeader "KATK PRINTER - MÁY CON"
    Write-Host ""
    Write-Host "Máy chủ: $($Info.name)  ($Ip)" -ForegroundColor White
    if ($ps.Count -eq 0) { Write-Host "Máy chủ chưa chia sẻ máy in nào." -ForegroundColor Yellow; Wait-KATKBack; return }
    $cfg = Get-KPClientConfig
    $mine = @(@($cfg.servers) | Where-Object { $_.id -eq $Info.id } | ForEach-Object { @($_.printers) } | ForEach-Object { $_.remote })
    Write-Host ""
    Write-Host "MÁY IN ĐANG CHIA SẺ:" -ForegroundColor Yellow
    for ($i = 0; $i -lt $ps.Count; $i++) {
        Write-Host ("[{0}] {1}" -f ($i + 1), $ps[$i].name) -ForegroundColor White -NoNewline
        if ($mine -contains $ps[$i].name) { Write-Host "  ✔ đã kết nối" -ForegroundColor Green } else { Write-Host "" }
        Write-Host "    $($ps[$i].driver)" -ForegroundColor DarkGray
    }
    Write-Host ""
    Write-Host "Nhập số máy in cần dùng (vd: 1 3), 0 = quay lại" -ForegroundColor Yellow
    $c = Read-Host "Chọn"
    if ($c -eq '0' -or [string]::IsNullOrWhiteSpace($c)) { return }
    $sel = @(Read-KPNumbers $c $ps.Count | ForEach-Object { $ps[$_ - 1] })
    if ($sel.Count -eq 0) { Write-Host "❌ Lựa chọn không hợp lệ" -ForegroundColor Red; Start-Sleep 1; return }
    Save-KPClientConfig $cfg
    if (-not (Confirm-KPServerPin $Ip $Info $cfg $mine)) { Wait-KATKBack; return }
    if (-not (Confirm-KPVendorDriverAllowed)) { Wait-KATKBack; return }
    $res = @(Connect-KPPrinters -ServerIp $Ip -Info $Info -Selected $sel)
    Write-Host ""
    Write-KATKLine
    foreach ($r in $res) {
        if ($r.Ok) { Write-Host "✔ $($r.Queue)" -ForegroundColor Green } else { Write-Host "✖ $($r.Printer): $($r.Note)" -ForegroundColor Red }
    }
    if (@($res | Where-Object Ok).Count) {
        $code = New-KPShortCode (Get-KPClientConfig).id
        Write-Host ""
        Write-Host "- Trang in thử có tên máy này và mã $code" -ForegroundColor Gray
        Write-Host "- Tắt KATK Tools vẫn in được; IP máy chủ đổi thì máy này tự tìm lại" -ForegroundColor Gray
    }
    Wait-KATKBack
}

function Show-KPClient {
    $servers = $null
    while ($true) {
        Clear-Host
        Show-KATKHeader "KATK PRINTER - MÁY CON"
        $cfg = Get-KPClientConfig
        if (@($cfg.servers).Count) {
            Write-Host ""
            Write-Host "ĐÃ KẾT NỐI:" -ForegroundColor Yellow
            foreach ($s in @($cfg.servers)) { foreach ($p in @($s.printers)) { Write-Host "   • $($p.queue)  ← $($s.name) $($s.ip)" -ForegroundColor Gray } }
        }
        if ($null -eq $servers) { Write-Host ""; Write-Host "Đang tìm máy chủ KATK Printer trong mạng..." -ForegroundColor Gray; $servers = @(Find-KPServers 3000) }
        Write-Host ""
        Write-Host "MÁY CHỦ TÌM THẤY ($($servers.Count)):" -ForegroundColor Yellow
        Write-KATKLine
        for ($i = 0; $i -lt $servers.Count; $i++) {
            $s = $servers[$i]
            Write-Host ("[{0}] {1}" -f ($i + 1), $s.Name) -ForegroundColor White -NoNewline
            Write-Host ("  {0}" -f $s.IP) -ForegroundColor Cyan -NoNewline
            Write-Host ("  · {0} máy in" -f @($s.Printers).Count) -ForegroundColor Gray
        }
        if ($servers.Count -eq 0) {
            Write-Host "Không thấy máy chủ nào." -ForegroundColor DarkGray
            Write-Host "- Trên máy có máy in: KATK Printer > [2] Máy chủ > [1]" -ForegroundColor DarkGray
            Write-Host "- Hai máy phải cùng mạng; Wi-Fi khách / cách ly thiết bị sẽ chặn" -ForegroundColor DarkGray
        }
        Write-Host ""
        Write-Host "[N] Nhập tên hoặc IP máy chủ" -ForegroundColor White
        Write-Host "[R] Tìm lại" -ForegroundColor White
        Write-Host "[0] Quay lại" -ForegroundColor Red
        $c = Read-Host "`nChọn"
        if ($c -eq '0') { return }
        if ($c -match '^[rR]$') { $servers = $null; continue }
        if ($c -match '^[nN]$') {
            $t = Read-Host "Tên máy hoặc IP máy chủ"
            if ([string]::IsNullOrWhiteSpace($t)) { continue }
            Write-Host "Đang kết nối $t..." -ForegroundColor Gray
            $r = Resolve-KPServer $t
            if (-not $r) {
                Write-Host "❌ Không kết nối được máy chủ '$t'" -ForegroundColor Red
                Write-Host "- Kiểm tra máy chủ đã bật ([2] Máy chủ) và cùng mạng" -ForegroundColor Gray
                Write-Host "- Thử nhập IP thay cho tên máy" -ForegroundColor Gray
                Wait-KATKBack; continue
            }
            Connect-KPServerUI $r.IP $r.Info; continue
        }
        if ($c -match '^\d+$' -and [int]$c -ge 1 -and [int]$c -le $servers.Count) {
            $s = $servers[[int]$c - 1]
            $info = Get-KPServerInfo $s.IP $s.CtlPort
            if (-not $info) { Write-Host "❌ Máy chủ $($s.Name) không trả lời" -ForegroundColor Red; Wait-KATKBack; continue }
            Connect-KPServerUI $s.IP $info
        }
    }
}

function Show-KPRemove {
    Clear-Host
    Show-KATKHeader "KATK PRINTER - XOÁ MÁY IN"
    $all = @(Get-Printer -ErrorAction SilentlyContinue | Sort-Object Name)
    if ($all.Count -eq 0) { Write-Host ""; Write-Host "Máy này không có máy in nào." -ForegroundColor Gray; Wait-KATKBack; return }
    Write-Host ""
    for ($i = 0; $i -lt $all.Count; $i++) {
        $p = $all[$i]
        Write-Host ("[{0}] {1}" -f ($i + 1), $p.Name) -ForegroundColor White
        Write-Host "    $($p.DriverName) · $($p.PortName)" -ForegroundColor DarkGray
    }
    Write-Host ""
    Write-Host "Nhập số máy in cần xoá (vd: 1 3), 0 = quay lại" -ForegroundColor Yellow
    $c = Read-Host "Chọn"
    if ($c -eq '0' -or [string]::IsNullOrWhiteSpace($c)) { return }
    $sel = @(Read-KPNumbers $c $all.Count | ForEach-Object { $all[$_ - 1] })
    if ($sel.Count -eq 0) { Write-Host "❌ Lựa chọn không hợp lệ" -ForegroundColor Red; Start-Sleep 1; return }
    $delDrv = (Read-Host "Xoá luôn driver nếu không còn máy in nào dùng? (Y = có, Enter = không)") -match '^[yY]'
    $keepDrv = '(?i)^(Microsoft .*(Class Driver|Print To PDF|XPS Document Writer.*|Point and Print.*)|Universal Print Class Driver|Microsoft Shared Fax Driver|Send to Microsoft OneNote.*)$'
    $srv = Get-KPServerConfig
    $sharedNames = @(if ($srv) { @($srv.printers) | ForEach-Object { $_.name } })
    $others = @($all | Where-Object { $sel.Name -notcontains $_.Name })
    Write-Host ""
    Write-Host "SẼ XOÁ:" -ForegroundColor Yellow
    $shownDrv = @()
    foreach ($p in $sel) {
        Write-Host "- Máy in: $($p.Name)" -ForegroundColor White
        if ($p.PortName -like 'KATK_*' -or $p.PortName -match '^\d{1,3}(\.\d{1,3}){3}' -or $p.PortName -like 'IP_*') {
            if (-not ($others | Where-Object PortName -eq $p.PortName)) { Write-Host "  · cổng $($p.PortName)" -ForegroundColor Gray }
        }
        if ($delDrv -and $shownDrv -notcontains $p.DriverName -and -not ($others | Where-Object DriverName -eq $p.DriverName)) { $shownDrv += $p.DriverName; if ($p.DriverName -match $keepDrv) { Write-Host "  · giữ driver $($p.DriverName) (có sẵn của Windows)" -ForegroundColor DarkGray } else { Write-Host "  · driver $($p.DriverName)" -ForegroundColor Gray } }
        if ($sharedNames -contains $p.Name) { Write-Host "  · ngừng chia sẻ cho máy con" -ForegroundColor Gray }
    }
    Write-Host ""
    if ((Read-Host "Y = xoá, Enter = Hủy") -notmatch '^[yY]') { Write-Host "Đã hủy." -ForegroundColor Gray; Start-Sleep 1; return }
    $unshare = @()
    foreach ($p in $sel) {
        try {
            [void](Wait-KPSpooler)
            try { Remove-Printer -InputObject $p -ErrorAction Stop }
            catch {

                Start-Sleep -Seconds 3
                if (-not (Wait-KPSpooler)) { throw "Dịch vụ in (Spooler) không chạy" }
                $again = Get-KPPrinterExact $p.Name; if ($again) { Remove-Printer -InputObject $again -ErrorAction Stop }
            }
            Write-Host "✔ Đã xoá $($p.Name)" -ForegroundColor Green
            if ($p.Name -like "*$($global:KP_QueueTag)*") { Remove-KPClientEntry $p.Name }
            if ($sharedNames -contains $p.Name) { $unshare += $p.Name }
            $still = @(Get-Printer -ErrorAction SilentlyContinue)
            if (($p.PortName -like 'KATK_*' -or $p.PortName -match '^\d{1,3}(\.\d{1,3}){3}' -or $p.PortName -like 'IP_*') -and -not ($still | Where-Object PortName -eq $p.PortName)) {
                Remove-KPPort $p.PortName
            }
        }
        catch { Write-Host "❌ $($p.Name): $($_.Exception.Message)" -ForegroundColor Red }
    }
    if ($delDrv -and (Wait-KPSpooler)) {
        $still = @(Get-Printer -ErrorAction SilentlyContinue)
        $restarted = $false
        foreach ($dn in @($sel.DriverName | Select-Object -Unique | Where-Object { $still.DriverName -notcontains $_ -and $_ -notmatch $keepDrv })) {
            for ($try = 1; $try -le 4; $try++) {
                try { Remove-PrinterDriver -InputObject (Get-KPDriverExact $dn) -RemoveFromDriverStore -ErrorAction Stop; Write-Host "✔ Đã xoá driver $dn" -ForegroundColor Green; break }
                catch {
                    $err = $_.Exception.Message
                    if ((Wait-KPSpooler) -and -not (@(Get-PrinterDriver -ErrorAction SilentlyContinue).Name -contains $dn)) { Write-Host "✔ Đã gỡ driver $dn (gói cài vẫn giữ trong Windows)" -ForegroundColor Green; break }

                    $jobs = @($still | ForEach-Object { Get-PrintJob -PrinterObject $_ -ErrorAction SilentlyContinue })
                    if (-not $restarted -and $jobs.Count -eq 0) { Restart-Service Spooler -Force -ErrorAction SilentlyContinue; $restarted = $true }
                    if ($try -lt 4) { Start-Sleep -Seconds 3; continue }
                    try { Remove-PrinterDriver -InputObject (Get-KPDriverExact $dn) -ErrorAction Stop; Write-Host "✔ Đã gỡ driver $dn (gói cài vẫn giữ trong Windows)" -ForegroundColor Green }
                    catch { Write-Host "⚠ Chưa xoá được driver $dn (Windows đang dùng): $err" -ForegroundColor Yellow }
                }
            }
        }
    }
    if ($unshare.Count) {
        $rest = @($sharedNames | Where-Object { $unshare -notcontains $_ })
        if ($rest.Count) { [void](Set-KPServer -Printers $rest) } else { Remove-KPServer }
        Write-Host "✔ Đã cập nhật danh sách chia sẻ" -ForegroundColor Green
    }
    Wait-KATKBack
}

function Show-KPManage {
    while ($true) {
        Clear-Host
        Show-KATKHeader "KATK PRINTER - QUẢN LÝ MÁY IN"
        $all = @(Get-Printer -ErrorAction SilentlyContinue | Where-Object { $_.Name -notmatch '(?i)^(Fax|OneNote.*|Microsoft XPS Document Writer)$' } | Sort-Object Name)
        Write-Host ""
        if ($all.Count -eq 0) { Write-Host "Máy này không có máy in nào." -ForegroundColor Gray; Wait-KATKBack; return }
        $w32 = @(Get-CimInstance Win32_Printer -ErrorAction SilentlyContinue)
        $def = "$(($w32 | Where-Object Default | Select-Object -First 1).Name)"
        for ($i = 0; $i -lt $all.Count; $i++) {
            $p = $all[$i]
            Write-Host ("[{0}] {1}" -f ($i + 1), $p.Name) -ForegroundColor White -NoNewline
            if ($p.Name -eq $def) { Write-Host "  ★ mặc định" -ForegroundColor Green -NoNewline }
            if ([int]$p.JobCount -gt 0) { Write-Host "  · $($p.JobCount) lệnh đang chờ" -ForegroundColor Yellow -NoNewline }
            Write-Host ""
            Write-Host "    $($p.DriverName) · $($p.PortName)" -ForegroundColor DarkGray
        }
        Write-Host ""
        $c = "$(Read-Host "Nhập số máy in, 0 = quay lại")".Trim()
        if ($c -eq '0') { return }
        $n = @(Read-KPNumbers $c $all.Count)
        if ($n.Count -ne 1) { Write-Host "❌ Chọn đúng một máy in" -ForegroundColor Red; Start-Sleep 1; continue }
        $p = $all[$n[0] - 1]
        Write-Host ""
        Write-Host "▶ $($p.Name)" -ForegroundColor Cyan
        Write-Host "   [1] Đặt làm máy in mặc định" -ForegroundColor White
        Write-Host "   [2] In một trang thử" -ForegroundColor White
        Write-Host "   [3] Đổi tên" -ForegroundColor White
        Write-Host "   [0] Quay lại" -ForegroundColor White
        switch (Read-Host "   Chọn") {
            '1' {
                $w = $w32 | Where-Object Name -eq $p.Name | Select-Object -First 1
                $rc = if ($w) { (Invoke-CimMethod -InputObject $w -MethodName SetDefaultPrinter -ErrorAction SilentlyContinue).ReturnValue } else { -1 }
                if ($rc -eq 0) {
                    try { Set-ItemProperty 'HKCU:\Software\Microsoft\Windows NT\CurrentVersion\Windows' -Name LegacyDefaultPrinterMode -Value 1 -Type DWord -ErrorAction Stop } catch { }
                    Write-Host "✔ Đã đặt mặc định, Windows sẽ không tự đổi sang máy in khác" -ForegroundColor Green
                }
                else { Write-Host "❌ Windows không đổi được máy in mặc định (mã $rc)" -ForegroundColor Red }
                Wait-KATKBack
            }
            '2' { Read-KPTestPrint $p.Name; Wait-KATKBack }
            '3' {
                $srv = Get-KPServerConfig
                if ($p.Name -like "*$($global:KP_QueueTag)*" -or ($srv -and @($srv.printers | ForEach-Object { $_.name }) -contains $p.Name)) {
                    Write-Host "⚠ Máy in này đang dùng chung qua KATK, đổi tên sẽ làm mất kết nối nên giữ nguyên" -ForegroundColor Yellow; Wait-KATKBack; continue
                }
                $new = "$(Read-Host '   Tên mới (Enter = bỏ qua)')".Trim()
                if (-not $new -or $new -eq $p.Name) { continue }
                if ($new -match '[\\,!"]' -or $new.Length -gt 100) { Write-Host '❌ Tên không được chứa \ , ! " và tối đa 100 ký tự' -ForegroundColor Red; Wait-KATKBack; continue }
                if ($all.Name -contains $new) { Write-Host "❌ Đã có máy in tên này" -ForegroundColor Red; Wait-KATKBack; continue }
                try { Rename-Printer -InputObject $p -NewName $new -ErrorAction Stop; Write-Host "✔ Đã đổi tên thành $new" -ForegroundColor Green }
                catch { Write-Host "❌ $($_.Exception.Message)" -ForegroundColor Red }
                Wait-KATKBack
            }
        }
    }
}

function Show-KPMenu {
    Clear-Host
    Show-KATKHeader "KATK PRINTER (BETA)"
    Write-Host ""
    Write-Host "LỰA CHỌN CÔNG CỤ:" -ForegroundColor Yellow
    Write-KATKLine
    Write-Host " [1] Cài driver máy in" -ForegroundColor White
    Write-Host "     Máy in USB, máy in mạng / Wi-Fi, gói đã tải của hãng`n" -ForegroundColor DarkGray
    Write-Host " [2] Máy chủ - chia sẻ máy in" -ForegroundColor White
    Write-Host "     Chạy trên máy đang cắm máy in`n" -ForegroundColor DarkGray
    Write-Host " [3] Máy con - dùng máy in qua mạng" -ForegroundColor White
    Write-Host "     Tìm máy chủ trong mạng LAN / Wi-Fi và kết nối`n" -ForegroundColor DarkGray
    Write-Host " [4] Xoá máy in" -ForegroundColor White
    Write-Host "     Xoá máy in chỉ định (kèm cổng / driver)`n" -ForegroundColor DarkGray
    Write-Host " [5] Sửa lỗi máy in" -ForegroundColor White
    Write-Host "     Lệnh in kẹt, máy in Offline, lỗi máy in chia sẻ`n" -ForegroundColor DarkGray
    Write-Host " [6] Quản lý máy in" -ForegroundColor White
    Write-Host "     Đặt mặc định, in trang thử, đổi tên`n" -ForegroundColor DarkGray
    Write-KATKBackOption
    Write-KATKLine
}

if (-not $global:KATK_PrnNoMenu) {
    do {
        Show-KPMenu
        switch (Read-Host "`nNhập lựa chọn của bạn") {
            '1' { Show-KPDriverMenu }
            '2' { Show-KPServer }
            '3' { Show-KPClient }
            '4' { Show-KPRemove }
            '5' { Show-KPFix }
            '6' { Show-KPManage }
            '0' { Exit-KATKModule }
            default { Write-Host "❌ Lựa chọn không hợp lệ!" -ForegroundColor Red; Start-Sleep 1 }
        }
    } while ($true)
}
