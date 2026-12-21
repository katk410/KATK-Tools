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

function Show-OfficeProgress([double]$Downloaded, [double]$Total, [double]$Elapsed, [double]$Speed, [int]$Tick, [double]$Start = 0) {
    $spinner = '|', '/', '-', '\'
    $avgSpeed = if ($Elapsed -gt 0) { ($Downloaded - $Start) / $Elapsed } else { 0 }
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

function Get-OfficeServers {
    return @("https://officecdn-microsoft-com.akamaized.net", "https://officecdn.microsoft.com")
}

function Get-OfficeResponse([string]$Url, [long]$From, [long]$To = -1) {
    $rq = [System.Net.HttpWebRequest][System.Net.WebRequest]::Create($Url)
    $rq.UserAgent = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36"
    $rq.Accept = "*/*"
    $rq.Timeout = 30000
    $rq.ReadWriteTimeout = 30000
    $rq.KeepAlive = $false
    if ($To -ge 0) { $rq.AddRange($From, $To) } else { $rq.AddRange($From) }
    return $rq.GetResponse()
}

function Get-OfficeRangeTotal($Response) {
    if ([int]$Response.StatusCode -eq 206 -and "$($Response.Headers['Content-Range'])" -match '/(\d+)\s*$') { return [long]$Matches[1] }
    if ($Response.ContentLength -gt 0) { return [long]$Response.ContentLength }
    return [long]0
}

function Get-OfficeDownloadError([Exception]$Exception) {
    $web = $Exception
    while ($web -and $web -isnot [System.Net.WebException]) { $web = $web.InnerException }
    $detail = $Exception.GetBaseException().Message
    if ($web -and $web.Response -is [System.Net.HttpWebResponse]) {
        $code = [int]$web.Response.StatusCode
        $detail = "$code $($web.Response.StatusDescription)"
        $web.Response.Dispose()
        if ($code -eq 429 -or $code -ge 500) { return @{ Kind = "busy"; Text = "Máy chủ Microsoft đang quá tải"; Detail = $detail } }
        return @{ Kind = "refused"; Text = "Máy chủ Microsoft từ chối"; Detail = $detail }
    }
    if ($web -and $web.Status -eq [System.Net.WebExceptionStatus]::NameResolutionFailure) { return @{ Kind = "network"; Text = "Không tìm thấy máy chủ tải (lỗi DNS hoặc mất mạng)"; Detail = $detail } }
    if ($web -and $web.Status -eq [System.Net.WebExceptionStatus]::Timeout) { return @{ Kind = "network"; Text = "Máy chủ tải không trả lời"; Detail = $detail } }
    return @{ Kind = "network"; Text = "Kết nối tới máy chủ tải bị ngắt"; Detail = $detail }
}

function Get-OfficeGiveUpText([hashtable]$E) {
    $hint = switch ($E.Kind) {
        "busy" { "Lỗi phía Microsoft, không phải do mạng của máy. Hãy thử lại sau 15-30 phút." }
        "refused" { "Tệp này có thể đã bị Microsoft gỡ. Hãy chọn phiên bản hoặc ngôn ngữ khác." }
        default { "Hãy kiểm tra Wi-Fi / dây mạng rồi thử lại." }
    }
    return "$($E.Text) ($($E.Detail)). $hint"
}

function Get-OfficeStallSeconds { return 180 }

function Get-OfficeImageInfo([string[]]$Urls) {
    $limit = [System.Diagnostics.Stopwatch]::StartNew()
    $fails = 0
    while ($true) {
        $refused = 0
        foreach ($u in $Urls) {
            $response = $null
            try {
                $response = Get-OfficeResponse $u 0 0
                return @{ Total = (Get-OfficeRangeTotal $response); ETag = "$($response.Headers['ETag'])"; Range = ([int]$response.StatusCode -eq 206) }
            }
            catch {
                $e = Get-OfficeDownloadError $_.Exception
                if ($e.Kind -eq "refused") { $refused++ }
            }
            finally { if ($response) { $response.Dispose() } }
        }
        $fails++
        if ($refused -eq $Urls.Count -or $limit.Elapsed.TotalSeconds -ge (Get-OfficeStallSeconds)) { throw (Get-OfficeGiveUpText $e) }
        $wait = [math]::Min(30, 5 * $fails)
        Write-Host "⚠ $($e.Text) ($($e.Detail)), thử lại sau $wait giây..." -ForegroundColor Yellow
        Start-Sleep -Seconds $wait
    }
}

$script:OfficeWorker = {
    param($S, [int]$Id)
    $buffer = New-Object byte[] 131072
    $server = $Id % $S.Urls.Count
    $fails = 0
    $file = $null
    try { $file = New-Object System.IO.FileStream $S.Part, ([System.IO.FileMode]::Open), ([System.IO.FileAccess]::Write), ([System.IO.FileShare]::ReadWrite) }
    catch { $S.DiskError = $_.Exception.GetBaseException().Message; return }
    try {
        while (-not $S.Stop) {
            $job = $null
            if (-not $S.Queue.TryDequeue([ref]$job)) {
                if ($S.Left -le 0) { break }
                Start-Sleep -Milliseconds 200
                continue
            }
            $index = $job[0]; $done = $job[1]
            $from = $index * $S.Chunk
            $size = [math]::Min($S.Chunk, $S.Total - $from)
            $rq = $null; $response = $null; $stream = $null; $bad = $false; $slow = $false
            try {
                $rq = [System.Net.HttpWebRequest][System.Net.WebRequest]::Create($S.Urls[$server])
                $rq.UserAgent = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36"
                $rq.Accept = "*/*"
                $rq.Timeout = 20000
                $rq.ReadWriteTimeout = 15000
                $rq.KeepAlive = $false
                $rq.AddRange([long]($from + $done), [long]($from + $size - 1))
                $S.Requests[$Id] = $rq
                $response = $rq.GetResponse()
                if ([int]$response.StatusCode -ne 206 -or "$($response.Headers['ETag'])" -ne $S.ETag) { throw "Máy chủ này đang giữ bản khác của tệp" }
                $stream = $response.GetResponseStream()
                $file.Position = $from + $done
                $clock = [System.Diagnostics.Stopwatch]::StartNew(); $mark = $done
                while ($done -lt $size -and -not $S.Stop) {
                    $read = $stream.Read($buffer, 0, [int][math]::Min($buffer.Length, $size - $done))
                    if ($read -le 0) { throw "Máy chủ ngắt giữa chừng" }
                    try { $file.Write($buffer, 0, $read) } catch { $S.DiskError = $_.Exception.GetBaseException().Message; $S.Stop = $true; return }
                    $done += $read
                    $S.Got[$Id] += $read
                    if ($clock.Elapsed.TotalSeconds -ge 8) {
                        $rate = ($done - $mark) / $clock.Elapsed.TotalSeconds
                        if ($rate -lt 120KB -and $rate * 16 -lt $S.Peak) { $slow = $true; break }
                        $clock.Restart(); $mark = $done
                    }
                }
                $fails = 0
            }
            catch { $bad = $true; $S.LastError = $_.Exception }
            finally {
                if ($rq) { try { $rq.Abort() } catch { } }
                if ($response) { try { $response.Dispose() } catch { } }
                $S.Requests[$Id] = $null
            }
            if ($done -ge $size) {
                try { $file.Flush() } catch { $S.DiskError = $_.Exception.GetBaseException().Message; $S.Stop = $true; return }
                $S.Done[$index] = $true
                continue
            }
            $S.Queue.Enqueue([long[]]($index, $done))
            if ($bad -or $slow) { $server = ($server + 1) % $S.Urls.Count }
            if ($bad) {
                $fails++
                $until = [DateTime]::UtcNow.AddSeconds([math]::Min(10, $fails))
                while (-not $S.Stop -and [DateTime]::UtcNow -lt $until) { Start-Sleep -Milliseconds 250 }
            }
        }
    }
    finally { $file.Dispose() }
}

function Save-OfficeImage([string]$Url, [string]$Path) {
    $part = "$Path.part"
    $mapFile = "$Path.etag"
    New-Item -ItemType Directory -Path (Split-Path $Path -Parent) -Force | Out-Null
    if (Test-Path -LiteralPath $Path) { try { Dismount-DiskImage -ImagePath $Path -ErrorAction Stop | Out-Null } catch { } }

    [System.Net.ServicePointManager]::SecurityProtocol = [System.Net.SecurityProtocolType]::Tls12
    if ([System.Net.ServicePointManager]::DefaultConnectionLimit -lt 32) { [System.Net.ServicePointManager]::DefaultConnectionLimit = 32 }
    $filePart = ([Uri]$Url).PathAndQuery
    $urls = @(Get-OfficeServers | ForEach-Object { $_.TrimEnd('/') + $filePart })
    $pool = $null
    $workers = @()
    $state = $null
    try {
        $info = Get-OfficeImageInfo $urls
        $total = [long]$info.Total
        if (-not $info.Range -or $total -le 0) { throw "Máy chủ tải không cho biết dung lượng tệp. Hãy thử lại sau." }

        if (Test-Path -LiteralPath $Path) {
            if ((Get-Item -LiteralPath $Path).Length -eq $total) {
                Write-Host "✔ Đã có sẵn file tải lần trước, bỏ qua bước tải." -ForegroundColor Green
                return $true
            }
            Remove-Item -LiteralPath $Path -Force -ErrorAction Stop
        }

        $chunk = [long]8MB
        $count = [int][math]::Ceiling($total / $chunk)
        $have = New-Object bool[] $count
        if (Test-Path -LiteralPath $part) {
            $map = @(if (Test-Path -LiteralPath $mapFile) { Get-Content -LiteralPath $mapFile })
            $size = (Get-Item -LiteralPath $part).Length
            if ($info.ETag -and $map.Count -ge 1 -and "$($map[0])".Trim() -eq $info.ETag -and $size -le $total) {
                if ($map.Count -ge 3 -and "$($map[1])" -eq "$total|$chunk" -and $size -eq $total) { foreach ($i in "$($map[2])".Split(',')) { if ($i -match '^\d+$' -and [int]$i -lt $count) { $have[[int]$i] = $true } } }
                elseif ($map.Count -eq 1) { for ($i = 0; ($i + 1) * $chunk -le $size -and $i -lt $count; $i++) { $have[$i] = $true } }
            }
            else { Remove-Item -LiteralPath $part -Force -ErrorAction Stop }
        }

        $drive = New-Object System.IO.DriveInfo ([System.IO.Path]::GetPathRoot($Path))
        $need = $total - $(if (Test-Path -LiteralPath $part) { (Get-Item -LiteralPath $part).Length } else { 0 })
        if ($drive.AvailableFreeSpace -lt $need + 200MB) { throw "Ổ $($drive.Name) không đủ chỗ: cần thêm $(Format-OfficeSize ($need + 200MB)), chỉ còn trống $(Format-OfficeSize $drive.AvailableFreeSpace)." }
        $fs = New-Object System.IO.FileStream $part, ([System.IO.FileMode]::OpenOrCreate), ([System.IO.FileAccess]::Write), ([System.IO.FileShare]::ReadWrite)
        try { $fs.SetLength($total) } finally { $fs.Dispose() }

        $threads = 8
        $state = [hashtable]::Synchronized(@{
            Urls = $urls; Part = $part; ETag = $info.ETag; Total = $total; Chunk = $chunk; Done = $have; Left = 1
            Queue = (New-Object 'System.Collections.Concurrent.ConcurrentQueue[long[]]')
            Got = (New-Object long[] $threads); Requests = (New-Object object[] $threads); Peak = 0.0; Stop = $false; DiskError = $null; LastError = $null
        })
        $startPos = [long]0
        for ($i = 0; $i -lt $count; $i++) {
            if ($have[$i]) { $startPos += [math]::Min($chunk, $total - $i * $chunk) } else { $state.Queue.Enqueue([long[]]($i, 0)) }
        }
        if ($startPos -gt 0) { Write-Host "→ Tải tiếp từ lần trước (đã có $(Format-OfficeSize $startPos))" -ForegroundColor Gray }

        $saveMap = {
            $ids = @(for ($i = 0; $i -lt $count; $i++) { if ($state.Done[$i]) { $i } })
            [System.IO.File]::WriteAllLines($mapFile, [string[]]@($info.ETag, "$total|$chunk", ($ids -join ',')))
            return $ids.Count
        }
        $finished = & $saveMap
        $state.Left = $count - $finished

        $pool = [RunspaceFactory]::CreateRunspacePool(1, $threads)
        $pool.Open()
        for ($i = 0; $i -lt $threads; $i++) {
            $ps = [PowerShell]::Create()
            $ps.RunspacePool = $pool
            [void]$ps.AddScript($script:OfficeWorker.ToString()).AddArgument($state).AddArgument($i)
            $workers += @{ PS = $ps; Async = $ps.BeginInvoke() }
        }

        $sw = [System.Diagnostics.Stopwatch]::StartNew()
        $pos = $startPos; $lastPos = $pos; $lastUpdate = 0.0; $speed = 0.0; $tick = 0
        $lastData = 0.0; $lastWarn = 0.0
        while ($state.Left -gt 0) {
            Start-Sleep -Milliseconds 500
            if ($state.DiskError) { throw "Không ghi được vào ổ đĩa: $($state.DiskError)" }
            $elapsed = $sw.Elapsed.TotalSeconds
            $pos = $startPos; foreach ($g in $state.Got) { $pos += $g }
            $now = @($state.Done | Where-Object { $_ }).Count
            if ($now -ne $finished) { $finished = & $saveMap; $state.Left = $count - $finished }
            if ($pos -gt $lastPos) { $lastData = $elapsed; $lastWarn = 0.0 }
            if ($elapsed - $lastUpdate -ge 1) {
                $current = ($pos - $lastPos) / ($elapsed - $lastUpdate)
                $speed = if ($speed -eq 0) { $current } else { $speed * 0.7 + $current * 0.3 }
                $lastUpdate = $elapsed; $lastPos = $pos; $tick++
                if ($speed -gt $state.Peak) { $state.Peak = $speed }
                Show-OfficeProgress $pos $total $elapsed $speed $tick $startPos
            }
            $idle = $elapsed - $lastData
            if ($idle -ge 15 -and $state.LastError) {
                if ($idle -ge (Get-OfficeStallSeconds)) { throw (Get-OfficeGiveUpText (Get-OfficeDownloadError $state.LastError)) }
                if ($lastWarn -eq 0 -or $elapsed - $lastWarn -ge 30) {
                    $e = Get-OfficeDownloadError $state.LastError
                    $lastWarn = $elapsed
                    Write-Host ""
                    Write-Host "⚠ $($e.Text) ($($e.Detail)), vẫn đang tự thử lại..." -ForegroundColor Yellow
                }
            }
            if (@($workers | Where-Object { -not $_.Async.IsCompleted }).Count -eq 0 -and $state.Left -gt 0) {
                if (@($state.Done | Where-Object { $_ }).Count -ge $count) { $state.Left = 0 } else { throw "Phần tải dừng ngoài dự kiến. Hãy chạy lại để tải tiếp." }
            }
        }
        $state.Stop = $true
        foreach ($w in $workers) { [void]$w.Async.AsyncWaitHandle.WaitOne(5000) }
        Show-OfficeProgress $total $total $sw.Elapsed.TotalSeconds $speed ($tick + 1) $startPos
        Write-Host ""
        Move-Item -LiteralPath $part -Destination $Path -Force -ErrorAction Stop
        Remove-Item -LiteralPath $mapFile -Force -ErrorAction SilentlyContinue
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
        if ($state) {
            $state.Stop = $true
            foreach ($r in @($state.Requests)) { if ($r) { try { $r.Abort() } catch { } } }
        }
        foreach ($w in $workers) { try { [void]$w.Async.AsyncWaitHandle.WaitOne(3000); $w.PS.Dispose() } catch { } }
        if ($pool) { try { $pool.Dispose() } catch { } }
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
            $sig = Get-AuthenticodeSignature -LiteralPath $setupFile
            if ("$($sig.Status)" -in 'NotSigned', 'HashMismatch' -or ($sig.SignerCertificate -and $sig.SignerCertificate.Subject -notmatch 'O=Microsoft Corporation')) {
                Write-Host "❌ File cài đặt không có chữ ký hợp lệ của Microsoft, đã dừng để an toàn." -ForegroundColor Red
                try { Dismount-DiskImage -ImagePath $imgFile -ErrorAction SilentlyContinue | Out-Null } catch { }
                Remove-Item -LiteralPath $imgFile -Force -ErrorAction SilentlyContinue
                Read-Host "Nhấn Enter để quay lại"
                return
            }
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
