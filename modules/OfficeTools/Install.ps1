Add-Type -AssemblyName System.Net.Http

function Format-OfficeSize([double]$Bytes) {
    if ($Bytes -ge 1GB) { return "{0:N2} GB" -f ($Bytes / 1GB) }
    if ($Bytes -ge 1MB) { return "{0:N1} MB" -f ($Bytes / 1MB) }
    return "{0:N0} KB" -f ($Bytes / 1KB)
}

function Format-OfficeDuration([double]$Seconds) {
    $t = [TimeSpan]::FromSeconds([math]::Max(0, $Seconds))
    if ($t.TotalHours -ge 1) { return "{0}:{1:D2}:{2:D2}" -f [int][math]::Floor($t.TotalHours), $t.Minutes, $t.Seconds }
    return "{0:D2}:{1:D2}" -f $t.Minutes, $t.Seconds
}

function Show-OfficeProgress([double]$Downloaded, [double]$Total, [double]$Elapsed, [double]$Speed, [int]$Tick) {
    $spinner = '|', '/', '-', '\'
    $avgSpeed = if ($Elapsed -gt 0) { $Downloaded / $Elapsed } else { 0 }
    $rate = if ($Speed -gt 1KB) { $Speed } else { $avgSpeed }
    if ($Total -gt 0) {
        $Total = [math]::Max($Total, $Downloaded)
        $percent = if ($Downloaded -ge $Total) { 100 } else { [math]::Min(99, [math]::Floor($Downloaded / $Total * 100)) }
        $eta = if ($rate -gt 1KB) { Format-OfficeDuration (($Total - $Downloaded) / $rate) } else { "--:--" }
        $bar = ('█' * [math]::Floor($percent / 5)).PadRight(20, '░')
        $line = " $($spinner[$Tick % 4]) $bar $("$percent%".PadLeft(3))  ·  $(Format-OfficeSize $Downloaded) / $(Format-OfficeSize $Total)  ·  Đã chạy $(Format-OfficeDuration $Elapsed)  ·  $(Format-OfficeSize $Speed)/s  ·  Còn ~$eta"
    } else {
        $line = " $($spinner[$Tick % 4]) Đã tải $(Format-OfficeSize $Downloaded)  ·  Đã chạy $(Format-OfficeDuration $Elapsed)  ·  $(Format-OfficeSize $Speed)/s"
    }
    $width = [math]::Max(40, $Host.UI.RawUI.WindowSize.Width - 1)
    if ($line.Length -gt $width) { $line = $line.Substring(0, $width) }
    Write-Host ("`r" + $line.PadRight($width)) -NoNewline -ForegroundColor Cyan
}

function Test-OfficeInstalled {
    $regPaths = @(
        "HKLM:\SOFTWARE\Microsoft\Office\ClickToRun\Configuration",
        "HKLM:\SOFTWARE\WOW6432Node\Microsoft\Office",
        "HKCU:\Software\Microsoft\Office"
    )
    foreach ($path in $regPaths) {
        if (Test-Path $path) {
            $officePaths = @(
                "$env:ProgramFiles\Microsoft Office\root\Office16\WINWORD.EXE",
                "${env:ProgramFiles(x86)}\Microsoft Office\root\Office16\WINWORD.EXE",
                "$env:ProgramFiles\Microsoft Office\Office16\WINWORD.EXE",
                "${env:ProgramFiles(x86)}\Microsoft Office\Office16\WINWORD.EXE"
            )
            foreach ($officePath in $officePaths) {
                if (Test-Path $officePath) {
                    return $true
                }
            }
            return $false
        }
    }
    return $false
}

function Get-OfficeLanguage {
    do {
        Clear-Host
        Show-KATKHeader "CHỌN NGÔN NGỮ HIỂN THỊ"
        Write-Host ""
        Write-Host "DANH SÁCH NGÔN NGỮ:" -ForegroundColor Yellow
        Write-Host "────────────────────────────────────────" -ForegroundColor DarkGray

        Write-Host "  [1] Tiếng Việt" -ForegroundColor White
        Write-Host "  [2] English" -ForegroundColor White
        Write-Host "  [3] 中文(简体) - Tiếng Trung Giản Thể" -ForegroundColor White
        Write-Host "  [4] 中文(繁體) - Tiếng Trung Phồn Thể" -ForegroundColor White

        Write-Host "  [0] Quay lại" -ForegroundColor Yellow
        Write-Host "  [E] Menu Office Tools" -ForegroundColor Red
        Write-Host "────────────────────────────────────────" -ForegroundColor DarkGray
        $langChoice = Read-Host "`nChọn ngôn ngữ hiển thị Office..."
        switch ($langChoice.ToUpper()) {
            '1' { return "vi-vn" }
            '2' { return "en-us" }
            '3' { return "zh-cn" }
            '4' { return "zh-tw" }
            '0' { return "BACK" }
            'E' { return "EXIT" }
            default {
                Write-Host "❌ Lựa chọn không hợp lệ" -ForegroundColor Red
                Read-Host "Nhấn Enter để thử lại"
            }
        }
    } while ($true)
}

function Get-OfficeSuiteType {
    do {
        Clear-Host
        Show-KATKHeader "CHỌN SKU OFFICE"
        Write-Host ""
        Write-Host "DANH SÁCH SKU:" -ForegroundColor Yellow
        Write-Host "────────────────────────────────────────" -ForegroundColor DarkGray

        Write-Host "  [1] Pro Plus" -ForegroundColor White
        Write-Host "  [2] Business" -ForegroundColor White
        Write-Host "  [3] Home & Student" -ForegroundColor White
        Write-Host "  [4] Home & Business" -ForegroundColor White
        Write-Host "  [5] Home" -ForegroundColor White

        Write-Host "  `n[0] Quay lại menu" -ForegroundColor Red
        Write-Host "────────────────────────────────────────" -ForegroundColor DarkGray
        $choice = Read-Host "`nChọn gói"
        switch ($choice) {
            '1' { return '1' }
            '2' { return '2' }
            '3' { return '3' }
            '4' { return '4' }
            '5' { return '5' }
            '0' { return 'EXIT' }
            default {
                Write-Host "❌ Lựa chọn không hợp lệ" -ForegroundColor Red
                Read-Host "Nhấn Enter để thử lại"
            }
        }
    } while ($true)
}

function Show-VersionMenu {
    param([string]$suiteChoice)
    Show-KATKHeader "CHỌN VERSION OFFICE"
    Write-Host "────────────────────────────────────────`n" -ForegroundColor DarkGray
    switch ($suiteChoice) {
        '1' { Write-Host " [1] 365`n [2] 2024`n [3] 2021" }
        '2' { Write-Host " [1] 365" }
        '3' { Write-Host " [1] 2021" }
        '4' { Write-Host " [1] 2024`n [2] 2021" }
        '5' { Write-Host " [1] 365`n [2] 2024" }
    }
    Write-Host "`n [0] Quay lại" -ForegroundColor Yellow
    Write-Host " [E] Menu Office Tools" -ForegroundColor Red
    Write-Host "────────────────────────────────────────" -ForegroundColor DarkGray
}

function Get-OfficeProductID {
    param([string]$suiteChoice, [string]$versionChoice)
    switch ($suiteChoice) {
        '1' { switch ($versionChoice) {
                '1' { return "O365ProPlusRetail" }
                '2' { return "ProPlus2024Retail" }
                '3' { return "ProPlus2021Retail" }
            }
        }
        '2' { switch ($versionChoice) { '1' { return "O365BusinessRetail" } } }
        '3' { switch ($versionChoice) { '1' { return "HomeStudent2021Retail" } } }
        '4' { switch ($versionChoice) {
                '1' { return "HomeBusiness2024Retail" }
                '2' { return "HomeBusiness2021Retail" }
            }
        }
        '5' { switch ($versionChoice) {
                '1' { return "O365HomePremRetail" }
                '2' { return "Home2024Retail" }
            }
        }
    }
    return $null
}

function Get-DownloadURL {
    param([string]$productID, [string]$language)
    $baseUrl = "https://officecdn.microsoft.com/db/492350F6-3A01-4F97-B9C0-C7C6DDF67D60/media"
    $langCode = $language
    if ($language -eq "vi-vn") { $langCode = "vi-vn" }
    if ($language -eq "en-us") { $langCode = "en-us" }
    if ($language -eq "zh-cn") { $langCode = "zh-cn" }
    if ($language -eq "zh-tw") { $langCode = "zh-tw" }
    return "$baseUrl/$langCode/$productID.img"
}

function Get-OfficeImageInfo([System.Net.Http.HttpClient]$Client, [string]$Url) {
    $rq = New-Object System.Net.Http.HttpRequestMessage ([System.Net.Http.HttpMethod]::Get), $Url
    $rq.Headers.Range = New-Object System.Net.Http.Headers.RangeHeaderValue 0, 0
    $resp = $Client.SendAsync($rq, [System.Net.Http.HttpCompletionOption]::ResponseHeadersRead).GetAwaiter().GetResult()
    try {
        $resp.EnsureSuccessStatusCode() | Out-Null
        $total = 0
        if ($resp.Content.Headers.ContentRange -and $resp.Content.Headers.ContentRange.Length) { $total = [long]$resp.Content.Headers.ContentRange.Length }
        elseif ($resp.Content.Headers.ContentLength) { $total = [long]$resp.Content.Headers.ContentLength }
        $etag = if ($resp.Headers.ETag) { $resp.Headers.ETag.Tag } else { "" }
        return @{ Total = $total; ETag = $etag; Range = ([int]$resp.StatusCode -eq 206) }
    }
    finally { $resp.Dispose() }
}

function Save-OfficeImage([string]$Url, [string]$Path) {
    $part = "$Path.part"
    $tagFile = "$Path.etag"
    New-Item -ItemType Directory -Path (Split-Path $Path -Parent) -Force | Out-Null
    foreach ($p in $Path, $part) {
        if (Test-Path -LiteralPath $p) { try { Dismount-DiskImage -ImagePath $p -ErrorAction Stop | Out-Null } catch { } }
    }

    [System.Net.ServicePointManager]::SecurityProtocol = [System.Net.SecurityProtocolType]::Tls12
    $client = New-Object System.Net.Http.HttpClient
    $client.Timeout = [TimeSpan]::FromMinutes(2)
    $client.DefaultRequestHeaders.Add("User-Agent", "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36")
    $client.DefaultRequestHeaders.Add("Accept", "*/*")
    $fileStream = $null
    try {
        $info = Get-OfficeImageInfo $client $Url
        $total = $info.Total

        if (Test-Path -LiteralPath $Path) {
            if ($total -gt 0 -and (Get-Item -LiteralPath $Path).Length -eq $total) {
                Write-Host "✔ Đã có sẵn file tải lần trước, bỏ qua bước tải." -ForegroundColor Green
                return $true
            }
            Remove-Item -LiteralPath $Path -Force -ErrorAction Stop
        }

        $oldTag = if (Test-Path -LiteralPath $tagFile) { (Get-Content -LiteralPath $tagFile -Raw).Trim() } else { "" }
        if ((Test-Path -LiteralPath $part) -and (-not $info.Range -or -not $info.ETag -or $oldTag -ne $info.ETag)) {
            Remove-Item -LiteralPath $part -Force -ErrorAction Stop
        }
        Set-Content -LiteralPath $tagFile -Value $info.ETag -Encoding ASCII

        $fileStream = New-Object System.IO.FileStream $part, ([System.IO.FileMode]::OpenOrCreate), ([System.IO.FileAccess]::Write), ([System.IO.FileShare]::Read)
        $pos = $fileStream.Length
        if ($total -gt 0 -and $pos -gt $total) { $fileStream.SetLength(0); $pos = 0 }
        if ($pos -gt 0) { Write-Host "→ Tải tiếp từ lần trước (đã có $(Format-OfficeSize $pos))" -ForegroundColor Gray }

        $buffer = New-Object byte[] 81920
        $sw = [System.Diagnostics.Stopwatch]::StartNew()
        $lastUpdate = 0.0
        $lastPos = $pos
        $speed = 0.0
        $tick = 0
        $fails = 0
        while ($total -eq 0 -or $pos -lt $total) {
            $response = $null; $stream = $null
            try {
                $rq = New-Object System.Net.Http.HttpRequestMessage ([System.Net.Http.HttpMethod]::Get), $Url
                if ($pos -gt 0) { $rq.Headers.Range = New-Object System.Net.Http.Headers.RangeHeaderValue $pos, $null }
                $response = $client.SendAsync($rq, [System.Net.Http.HttpCompletionOption]::ResponseHeadersRead).GetAwaiter().GetResult()
                $response.EnsureSuccessStatusCode() | Out-Null
                if ($pos -gt 0 -and [int]$response.StatusCode -ne 206) { $pos = 0; $lastPos = 0 }
                $fileStream.SetLength($pos)
                $fileStream.Position = $pos
                $stream = $response.Content.ReadAsStreamAsync().Result
                try { $stream.ReadTimeout = 30000 } catch { }
                while (($read = $stream.Read($buffer, 0, $buffer.Length)) -gt 0) {
                    $fileStream.Write($buffer, 0, $read)
                    $pos += $read
                    $fails = 0
                    $elapsed = $sw.Elapsed.TotalSeconds
                    if ($elapsed - $lastUpdate -ge 1) {
                        $current = ($pos - $lastPos) / ($elapsed - $lastUpdate)
                        $speed = if ($speed -eq 0) { $current } else { $speed * 0.7 + $current * 0.3 }
                        $lastUpdate = $elapsed
                        $lastPos = $pos
                        $tick++
                        Show-OfficeProgress $pos $total $elapsed $speed $tick
                    }
                }
                $fileStream.Flush()
                if ($total -eq 0) { break }
                if ($pos -lt $total) { throw "Kết nối bị ngắt ở $(Format-OfficeSize $pos)" }
            }
            catch {
                $fileStream.Flush()
                $fails++
                if ($fails -gt 5) { throw }
                Write-Host ""
                Write-Host "⚠ Mất kết nối, thử tải tiếp lần $fails/5 sau 5 giây..." -ForegroundColor Yellow
                Start-Sleep -Seconds 5
            }
            finally {
                if ($stream) { $stream.Dispose() }
                if ($response) { $response.Dispose() }
            }
        }
        $fileStream.Close()
        $fileStream = $null
        if ($total -gt 0) { Show-OfficeProgress $pos $total $sw.Elapsed.TotalSeconds $speed ($tick + 1) }
        Write-Host ""
        Move-Item -LiteralPath $part -Destination $Path -Force
        Remove-Item -LiteralPath $tagFile -Force -ErrorAction SilentlyContinue
        Write-Host "✔ TẢI HOÀN TẤT!" -ForegroundColor Green
        Write-Host "→ $(Split-Path $Path -Leaf) ($(Format-OfficeSize (Get-Item -LiteralPath $Path).Length))" -ForegroundColor Gray
        return $true
    }
    catch {
        Write-Host "`n❌ LỖI TẢI FILE: $($_.Exception.GetBaseException().Message)" -ForegroundColor Red
        if (Test-Path -LiteralPath $part) { Write-Host "→ Phần đã tải được giữ lại, chạy lại sẽ tải tiếp." -ForegroundColor Gray }
        return $false
    }
    finally {
        if ($fileStream) { $fileStream.Dispose() }
        $client.Dispose()
    }
}

function Create-DesktopShortcuts {
    $desktop = [Environment]::GetFolderPath("Desktop")
    $shell = New-Object -ComObject WScript.Shell
    $officePaths = @(
        "$env:ProgramFiles\Microsoft Office\root\Office16",
        "${env:ProgramFiles(x86)}\Microsoft Office\root\Office16"
    )
    $apps = @{ "Word" = "WINWORD.EXE"; "Excel" = "EXCEL.EXE"; "PowerPoint" = "POWERPNT.EXE" }
    foreach ($basePath in $officePaths) {
        if (-not (Test-Path $basePath)) { continue }
        foreach ($app in $apps.GetEnumerator()) {
            $target = Join-Path $basePath $app.Value
            if (Test-Path $target) {
                $shortcut = $shell.CreateShortcut("$desktop\$($app.Key).lnk")
                $shortcut.TargetPath = $target
                $shortcut.Save()
            }
        }
        break
    }
}

function Get-SystemArchitecture {
    if ($ForceARM) { return "ARM64" }
    $arch = $env:PROCESSOR_ARCHITECTURE
    if ($arch -eq "ARM64") { return "ARM64" }
    if ($arch -eq "AMD64") { return "AMD64" }
    if ($arch -eq "x86") {
        $arch6432 = $env:PROCESSOR_ARCHITEW6432
        if ($arch6432 -eq "ARM64") { return "ARM64" }
        if ($arch6432 -eq "AMD64") { return "AMD64" }
    }
    return "UNKNOWN"
}

function Get-OdtSetup([string]$WorkDir) {
    $setupExe = Join-Path $WorkDir "setup.exe"
    if ((Test-Path -LiteralPath $setupExe) -and (Get-AuthenticodeSignature -FilePath $setupExe).Status -eq 'Valid') { return $setupExe }

    $odtUrl = "https://download.microsoft.com/download/6c1eeb25-cf8b-41d9-8d0d-cc1dbc032140/officedeploymenttool_20527-20150.exe"
    try {
        $page = (Invoke-WebRequest -Uri "https://www.microsoft.com/en-us/download/details.aspx?id=49117" -UseBasicParsing -TimeoutSec 20).Content
        $m = [regex]::Match($page, 'https://download\.microsoft\.com/download/[^"\\]+officedeploymenttool[^"\\]+\.exe')
        if ($m.Success) { $odtUrl = $m.Value }
    } catch { }

    $odtExe = Join-Path $WorkDir "ODT.exe"
    Invoke-WebRequest -Uri $odtUrl -OutFile $odtExe -UseBasicParsing
    $sig = Get-AuthenticodeSignature -FilePath $odtExe
    if ($sig.Status -ne 'Valid' -or $sig.SignerCertificate.Subject -notmatch 'O=Microsoft Corporation') {
        Remove-Item $odtExe -Force -ErrorAction SilentlyContinue
        throw "Công cụ ODT tải về không có chữ ký hợp lệ của Microsoft"
    }
    Start-Process -FilePath $odtExe -ArgumentList "/quiet /extract:`"$WorkDir`"" -Wait
    Remove-Item $odtExe -Force -ErrorAction SilentlyContinue
    if (-not (Test-Path -LiteralPath $setupExe)) { throw "Không giải nén được công cụ ODT" }
    return $setupExe
}

function New-OdtConfig([string]$Path, [string]$ProductID, [string]$Language, [string]$SourceDir) {
    $xml = @"
<Configuration>
  <Add OfficeClientEdition="ARM64" Channel="Current" SourcePath="$SourceDir">
    <Product ID="$ProductID">
      <Language ID="$Language" />
    </Product>
  </Add>
  <Display Level="None" AcceptEULA="TRUE" />
</Configuration>
"@
    Set-Content -Path $Path -Value $xml -Encoding UTF8
}

function Get-OdtDeliveryBytes([switch]$Baseline) {
    $map = @{}
    try {
        foreach ($d in Get-DeliveryOptimizationStatus -ErrorAction Stop) {
            if ($d.FileId -and $d.SourceURL -match 'cdn\.office\.net|officecdn') { $map[$d.FileId] = if ($Baseline -and $d.Status -eq 'Downloading') { 0.0 } else { [double]$d.TotalBytesDownloaded } }
        }
    } catch { return $null }
    return $map
}

function Test-OdtBusy([string]$WorkDir) {
    if (Get-Process -Name setup -ErrorAction SilentlyContinue | Where-Object { $_.Path -and $_.Path.StartsWith($WorkDir, [StringComparison]::OrdinalIgnoreCase) }) { return $true }
    try { if (Get-DeliveryOptimizationStatus -ErrorAction Stop | Where-Object { $_.SourceURL -match 'cdn\.office\.net|officecdn' -and $_.Status -eq 'Downloading' }) { return $true } } catch { }
    return $false
}

function Watch-OdtProgress([string]$SourceDir, [double]$EstimateBytes, [scriptblock]$While) {
    $base = [double]((Get-ChildItem $SourceDir -Recurse -File -ErrorAction SilentlyContinue | Measure-Object -Property Length -Sum).Sum)
    $doBase = Get-OdtDeliveryBytes -Baseline
    $start = Get-Date
    $last = $base
    $lastTime = $start
    $speed = 0.0
    $tick = 0
    while (& $While) {
        Start-Sleep -Milliseconds 1000
        $tick++
        $now = Get-Date
        $current = $base
        $doNow = if ($null -ne $doBase) { Get-OdtDeliveryBytes } else { $null }
        $delta = 0.0
        if ($doNow) {
            foreach ($id in $doNow.Keys) {
                $d = $doNow[$id] - $(if ($doBase.ContainsKey($id)) { $doBase[$id] } else { 0 })
                if ($d -gt 0) { $delta += $d }
            }
        }
        if ($delta -gt 0) { $current = $base + $delta }
        else { $current = [double]((Get-ChildItem $SourceDir -Recurse -File -ErrorAction SilentlyContinue | Measure-Object -Property Length -Sum).Sum) }
        $interval = ($now - $lastTime).TotalSeconds
        if ($tick -gt 1 -and $interval -gt 0 -and $current -ge $last) {
            $rate = ($current - $last) / $interval
            $speed = if ($speed -eq 0) { $rate } else { $speed * 0.7 + $rate * 0.3 }
        }
        $last = $current
        $lastTime = $now
        Show-OfficeProgress $current $EstimateBytes ($now - $start).TotalSeconds $speed $tick
    }
    Write-Host ""
}

function Wait-OdtIdle([string]$WorkDir, [string]$SourceDir, [double]$EstimateBytes) {
    if (-not (Test-OdtBusy $WorkDir)) { return }
    Write-Host "→ Lần tải trước vẫn đang chạy ngầm, chờ hoàn tất..." -ForegroundColor Gray
    $deadline = (Get-Date).AddHours(2)
    Watch-OdtProgress $SourceDir $EstimateBytes { (Test-OdtBusy $WorkDir) -and (Get-Date) -lt $deadline }
    Start-Sleep -Seconds 3
}

function Invoke-OdtDownload([string]$SetupExe, [string]$ConfigXml, [string]$SourceDir, [double]$EstimateBytes) {
    $proc = Start-Process -FilePath $SetupExe -ArgumentList "/download `"$ConfigXml`"" -PassThru -WindowStyle Hidden
    Watch-OdtProgress $SourceDir $EstimateBytes { -not $proc.HasExited }
    $proc.WaitForExit()
    return $proc.ExitCode
}
function Install-OfficeWithODT {
    param(
        [string]$ProductID,
        [string]$Language
    )

    $workDir = Join-Path $global:tempDir "ODT"
    $sourceDir = Join-Path $workDir "Source"
    $marker = Join-Path $workDir "product.txt"
    $key = "$ProductID|$Language"
    if ((Test-Path $workDir) -and -not ((Test-Path $marker) -and (Get-Content $marker -Raw).Trim() -eq $key)) {
        Remove-Item -Recurse -Force $workDir -ErrorAction SilentlyContinue
    }
    New-Item -ItemType Directory -Path $sourceDir -Force | Out-Null
    Set-Content -Path $marker -Value $key -Encoding ASCII

    $ok = $false
    try {
        Write-Host "⏳ Đang chuẩn bị công cụ cài đặt..." -ForegroundColor Cyan
        $setupExe = Get-OdtSetup $workDir
        $config = Join-Path $workDir "config.xml"
        New-OdtConfig $config $ProductID $Language $sourceDir

        $resumed = [double]((Get-ChildItem $sourceDir -Recurse -File -ErrorAction SilentlyContinue | Measure-Object -Property Length -Sum).Sum)
        if ($resumed -gt 0) { Write-Host "→ Tải tiếp từ lần trước (đã có $(Format-OfficeSize $resumed))" -ForegroundColor Gray }
        Write-Host "`n⏳ Đang tải gói Office ARM64 (khoảng 3.6 GB)..." -ForegroundColor Cyan
        $estimate = 3.6GB
        Wait-OdtIdle $workDir $sourceDir $estimate
        $code = 1
        for ($try = 1; $try -le 3; $try++) {
            $code = Invoke-OdtDownload $setupExe $config $sourceDir $estimate
            if ($code -eq 0) { break }
            if ($try -lt 3) {
                Write-Host "⚠ Tải bị gián đoạn (mã: $code), thử lại lần $($try + 1)..." -ForegroundColor Yellow
                Start-Sleep -Seconds 5
                Wait-OdtIdle $workDir $sourceDir $estimate
            }
        }
        if ($code -ne 0) { throw "Lỗi khi tải gói Office (mã: $code). Chạy lại sẽ tải tiếp phần còn thiếu." }
        $finalSize = [double]((Get-ChildItem $sourceDir -Recurse -File | Measure-Object -Property Length -Sum).Sum)
        Write-Host "✔ Đã tải xong $(Format-OfficeSize $finalSize)" -ForegroundColor Green

        Write-Host "`n⏳ Đang cài đặt Office (từ source đã tải)..." -ForegroundColor Cyan
        $proc = Start-Process -FilePath $setupExe -ArgumentList "/configure `"$config`"" -Wait -PassThru
        if ($proc.ExitCode -ne 0) {
            throw "Lỗi khi cài đặt Office (mã: $($proc.ExitCode))"
        }
        Write-Host "✔ Cài đặt hoàn tất!" -ForegroundColor Green
        $ok = $true
    }
    catch {
        Write-Host "❌ LỖI: $_" -ForegroundColor Red
    }
    finally {
        if ($ok -and (Test-Path $workDir)) {
            Remove-Item -Recurse -Force $workDir -ErrorAction SilentlyContinue
            Write-Host "✔ Đã xóa file tạm" -ForegroundColor Gray
        }
    }
    return $ok
}

function Install-Office {
    if (-not (Test-Path variable:global:tempDir) -or -not $global:tempDir) {
        $global:tempDir = "C:\KATK-Tools"
    }
    if (-not (Test-Path $global:tempDir)) {
        New-Item -ItemType Directory -Path $global:tempDir -Force | Out-Null
    }

    do {
        $suiteChoice = Get-OfficeSuiteType
        if ($suiteChoice -eq 'EXIT') { return }

        do {
            Clear-Host
            Show-VersionMenu $suiteChoice
            $versionChoice = Read-Host "`nChọn phiên bản"
            if ($versionChoice.ToUpper() -eq '0') { break }
            if ($versionChoice.ToUpper() -eq 'E') { return }

            $productID = Get-OfficeProductID $suiteChoice $versionChoice
            if (-not $productID) {
                Write-Host "❌ Lựa chọn không hợp lệ" -ForegroundColor Red
                Read-Host "Nhấn Enter để thử lại"
                continue
            }

            $language = Get-OfficeLanguage
            if ($language -eq 'BACK') { continue }
            if ($language -eq 'EXIT') { return }

            if (Test-OfficeInstalled) {
                Write-Host "`n⚠ ĐÃ PHÁT HIỆN OFFICE TRÊN MÁY" -ForegroundColor Yellow
                Write-Host "Vui lòng gỡ Office cũ trước khi cài đặt mới!" -ForegroundColor Gray
                Read-Host "Nhấn Enter để quay về menu Office Tools"
                return
            }

            $arch = Get-SystemArchitecture
            if ($arch -eq "ARM64") {
                Write-Host "`n🔍 Phát hiện kiến trúc ARM64 – Sử dụng ODT để tải và cài." -ForegroundColor Cyan
                if (Install-OfficeWithODT -ProductID $productID -Language $language) {
                    Create-DesktopShortcuts
                    Write-Host "`n✔ CÀI ĐẶT HOÀN TẤT!" -ForegroundColor Green
                }
                Read-Host "`nNhấn Enter để quay lại menu Office Tools"
                return
            }
            elseif ($arch -ne "AMD64") {
                Write-Host "`n⚠ Không xác định được kiến trúc ($arch). Vẫn thử dùng phương thức AMD64." -ForegroundColor Yellow
            }

            $downloadUrl = Get-DownloadURL -productID $productID -language $language
            $imgFile = Join-Path $global:tempDir "$productID.img"

            Clear-Host
            Show-Step "ĐANG TẢI FILE CÀI ĐẶT (4~6GB)"
            if (-not (Save-OfficeImage $downloadUrl $imgFile)) {
                Read-Host "Nhấn Enter để quay lại"
                return
            }

            Show-Step "ĐANG MOUNT FILE CÀI ĐẶT"
            try {
                $mountResult = Mount-DiskImage -ImagePath $imgFile -PassThru
                $driveLetter = $null
                for ($i = 0; $i -le 10; $i++) {
                    $driveLetter = ($mountResult | Get-Volume).DriveLetter
                    if ($driveLetter) { break }
                    Start-Sleep -Seconds 1
                }
                if (-not $driveLetter) {
                    throw "Không xác định được ổ đĩa sau khi mount"
                }
                $driveRoot = "$driveLetter`:\"
                Write-Host "✔ Đã mount thành công tại ổ $driveRoot" -ForegroundColor Green
            }
            catch {
                Write-Host "❌ LỖI MOUNT FILE IMG: $_" -ForegroundColor Red
                try { Dismount-DiskImage -ImagePath $imgFile -ErrorAction SilentlyContinue | Out-Null } catch { }
                Read-Host "Nhấn Enter để quay lại"
                return
            }

            Show-Step "ĐANG TIẾN HÀNH CÀI ĐẶT"
            Write-Host "→ Đang xác định file cài đặt..." -ForegroundColor Cyan

            if (-not $driveRoot.EndsWith('\')) { $driveRoot = $driveRoot + '\' }
            $setupFile = $driveRoot + 'Office\Setup64.exe'

            if (-not (Test-Path -LiteralPath $setupFile)) {
                Write-Host "❌ KHÔNG TÌM THẤY FILE CÀI ĐẶT TẠI $setupFile" -ForegroundColor Red
                try { Dismount-DiskImage -ImagePath $imgFile -ErrorAction SilentlyContinue | Out-Null } catch { }
                Read-Host "Nhấn Enter để quay lại"
                return
            }

            $fileInfo = Get-Item -LiteralPath $setupFile
            Write-Host "→ Tìm thấy: $($fileInfo.FullName)" -ForegroundColor Gray
            Write-Host "→ Kích thước: $([math]::Round($fileInfo.Length/1MB,2)) MB" -ForegroundColor Gray
            Write-Host "→ Đang chạy trình cài đặt, vui lòng chờ..." -ForegroundColor Cyan

            try {
                $process = Start-Process -FilePath $fileInfo.FullName -Wait -PassThru
                if ($process.ExitCode -ne 0) {
                    Write-Host "⚠ Trình cài đặt kết thúc với mã: $($process.ExitCode)" -ForegroundColor Yellow
                }
            } catch {
                Write-Host "⚠ Không thể khởi chạy tự động, vui lòng chạy thủ công: $($fileInfo.FullName)" -ForegroundColor Yellow
            }

            Show-Step "ĐANG DỌN DẸP..."
            try {
                Dismount-DiskImage -ImagePath $imgFile
                Write-Host "✔ Đã unmount ổ đĩa ảo" -ForegroundColor Green
            }
            catch { }
            if (-not (Test-OfficeInstalled)) {
                Write-Host "`n❌ CHƯA CÀI ĐƯỢC OFFICE: trình cài đặt báo lỗi hoặc đã bị hủy." -ForegroundColor Red
                Write-Host "→ File đã tải được giữ lại, chạy lại sẽ không phải tải lần nữa (trước khi khởi động lại máy)." -ForegroundColor Gray
                Read-Host "`nNhấn Enter để quay lại menu Office Tools"
                return
            }
            try {
                Remove-Item $imgFile -Force -ErrorAction SilentlyContinue
            }
            catch { }

            Show-Step "ĐANG TẠO SHORTCUT..."
            Create-DesktopShortcuts

            Write-Host "`n✔ CÀI ĐẶT HOÀN TẤT!" -ForegroundColor Green
            Read-Host "`nNhấn Enter để quay lại menu Office Tools"
            return

        } while ($true)
    } while ($true)
}
