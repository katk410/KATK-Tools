if (-not (Get-Command Show-KATKHeader -ErrorAction SilentlyContinue)) {
    $katkBase = if ($global:KATK_BaseUrl) { $global:KATK_BaseUrl } else { "https://raw.githubusercontent.com/katk410/KATK-Tools/stable" }
    Invoke-Expression ((Invoke-RestMethod -Uri "$katkBase/core/UI.ps1" -UseBasicParsing).TrimStart([char]0xFEFF))
}

function Set-KWCReg {
    param([string]$Path, [string]$Name, $Value, [string]$Type = "DWord")
    if (-not (Test-Path $Path)) { New-Item -Path $Path -Force | Out-Null }
    New-ItemProperty -Path $Path -Name $Name -Value $Value -PropertyType $Type -Force -ErrorAction Stop | Out-Null
}

function Test-Administrator {
    $currentUser = New-Object Security.Principal.WindowsPrincipal([Security.Principal.WindowsIdentity]::GetCurrent())
    return $currentUser.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

Assert-KATKAdmin

function Show-WindowsConfigMenu {
    Clear-Host
    Show-KATKHeader "TỐI ƯU WINDOWS"
    Write-Host ""

    $colorNumber = "Yellow"
    $colorDesc   = "White"

    $items = @(
        @{ Id = "1";  Desc = "Tắt Hibernate và Fast Startup" },
        @{ Id = "2";  Desc = "Tắt Sleep Mode" },
        @{ Id = "3";  Desc = "Ẩn nút Lock" },
        @{ Id = "4";  Desc = "Explorer mở This PC" },
        @{ Id = "5";  Desc = "Ẩn Task View và Widgets" },
        @{ Id = "6";  Desc = "Xóa Recommended khỏi Start Menu" },
        @{ Id = "7";  Desc = "Tắt Web Search trong Start Menu" },
        @{ Id = "8";  Desc = "Dọn RAM ảo khi tắt máy" },
        @{ Id = "9";  Desc = "Đóng ép ứng dụng khi tắt máy (mất tệp chưa lưu)" },
        @{ Id = "10"; Desc = "Tắt Smart App Control" },
        @{ Id = "11"; Desc = "Tự động xóa Temp cũ khi tắt máy" },
        @{ Id = "12"; Desc = "Gỡ bỏ McAfee" }
    )

    $maxIdLen = ($items | ForEach-Object { $_.Id.Length } | Measure-Object -Maximum).Maximum
    $maxDescLen = ($items | ForEach-Object { $_.Desc.Length } | Measure-Object -Maximum).Maximum

    foreach ($item in $items) {
        $id = $item.Id.PadLeft($maxIdLen)
        $desc = $item.Desc.PadRight($maxDescLen)
        Write-Host " [$id]  $desc" -ForegroundColor $colorDesc
    }

    Write-Host ""
    Write-Host (" " * 2)  "══════════════════════════════════════════" -ForegroundColor DarkGray
    Write-Host " [A]  Tối ưu toàn bộ, trừ mục 9" -ForegroundColor Green
    Write-KATKBackOption
    Write-Host ""
}

function Write-KATKStep {
    param(
        [int]$Index,
        [int]$Total,
        [string]$Text
    )
    Write-Host ""
    Write-Host "[$Index/$Total] $Text" -ForegroundColor Cyan
}

function Write-KATKResult {
    param(
        [string]$Status,
        [string]$Message
    )
    switch ($Status) {
        "Success" { Write-Host "✔ $Message" -ForegroundColor Green }
        "Warning" { Write-Host "⚠ $Message" -ForegroundColor Yellow }
        "Error"   { Write-Host "✖ $Message" -ForegroundColor Red }
    }
}

function Disable-HibernateAndFastStartup {
    powercfg /hibernate off
    Set-KWCReg "HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\Power" HiberbootEnabled 0
    return "Success"
}

function Disable-SleepMode {
    powercfg /change standby-timeout-ac 0
    powercfg /change standby-timeout-dc 0
    return "Success"
}

function Hide-LockButton {
    Set-KWCReg "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\System" DisableLockWorkstation 1
    return "Success"
}

function Set-ExplorerToThisPC {
    Set-KWCReg "HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced" LaunchTo 1
    return "Success"
}

function Hide-TaskbarElements {
    Set-KWCReg "HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced" ShowTaskViewButton 0
    Set-KWCReg "HKCU:\Software\Microsoft\Windows\CurrentVersion\Search" SearchboxTaskbarMode 3
    Set-KWCReg "HKLM:\SOFTWARE\Policies\Microsoft\Dsh" AllowNewsAndInterests 0
    return "Success"
}

function Remove-StartMenuRecommendations {
    Set-KWCReg "HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced" Start_IrisRecommendations 0
    return "Success"
}

function Disable-WebSearch {
    Set-KWCReg "HKLM:\SOFTWARE\Policies\Microsoft\Windows\Explorer" DisableSearchBoxSuggestions 1
    return "Success"
}

function Enable-ClearPageFile {
    Set-KWCReg "HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\Memory Management" ClearPageFileAtShutdown 1
    return "Success"
}

function Enable-AutoEndTasks {
    Set-KWCReg "HKCU:\Control Panel\Desktop" AutoEndTasks "1" "String"
    return "Success"
}

function Disable-SmartAppControl {

    $path = "HKLM:\SYSTEM\CurrentControlSet\Control\CI\Policy"
    $st = (Get-ItemProperty -Path $path -Name VerifiedAndReputablePolicyState -ErrorAction SilentlyContinue).VerifiedAndReputablePolicyState
    if ($null -eq $st) { return [PSCustomObject]@{ Status = "Success"; Message = "Windows này không có Smart App Control" } }

    $ci = "$env:SystemRoot\System32\CiTool.exe"
    $enforced = {
        if (-not (Test-Path $ci)) { return $false }
        try {
            $j = (& $ci -lp -json 2>$null | Out-String) | ConvertFrom-Json
            return [bool](@($j.Policies) | Where-Object { $_.FriendlyName -like 'VerifiedAndReputableDesktop*' -and $_.IsEnforced })
        } catch { return $false }
    }
    if ($st -eq 0 -and -not (& $enforced)) { return [PSCustomObject]@{ Status = "Success"; Message = "Đã tắt sẵn" } }

    try {
        Set-ItemProperty -Path $path -Name VerifiedAndReputablePolicyState -Value 0 -Type DWord -Force -ErrorAction Stop
        Set-ItemProperty -Path $path -Name SacEnabled -Value 0 -ErrorAction SilentlyContinue
        if (Test-Path $ci) { & $ci -r -json 2>$null | Out-Null }
        for ($i = 0; $i -lt 10 -and (& $enforced); $i++) { Start-Sleep -Seconds 1 }
        if ((Get-ItemProperty -Path $path -Name VerifiedAndReputablePolicyState -ErrorAction SilentlyContinue).VerifiedAndReputablePolicyState -ne 0) {
            return [PSCustomObject]@{ Status = "Error"; Message = "Windows không cho đổi cài đặt" }
        }
        if (& $enforced) { return [PSCustomObject]@{ Status = "Warning"; Message = "Đã tắt, có hiệu lực sau khi khởi động lại" } }
        return "Success"
    }
    catch {
        return [PSCustomObject]@{ Status = "Error"; Message = $_.Exception.Message }
    }
}

function Enable-AutoCleanTempOnShutdown {
    $scriptFolder = "$env:ProgramFiles\KATK\Tools"
    if (-not (Test-Path $scriptFolder)) {
        New-Item -ItemType Directory -Path $scriptFolder -Force | Out-Null
    }
    $scriptPath = "$scriptFolder\CleanTempOnShutdown.ps1"

    $scriptContent = @'
$old = (Get-Date).AddDays(-1)
$folders = @(Get-ChildItem "C:\Users" -Directory -ErrorAction SilentlyContinue | ForEach-Object { Join-Path $_.FullName "AppData\Local\Temp" }) + "C:\Windows\Temp"
foreach ($folder in $folders) {
    if (-not (Test-Path -LiteralPath $folder)) { continue }
    foreach ($item in @(Get-ChildItem -LiteralPath $folder -Force -ErrorAction SilentlyContinue)) {
        if ($item.LastWriteTime -gt $old -or $item.CreationTime -gt $old) { continue }
        if ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) { continue }
        Remove-Item -LiteralPath $item.FullName -Recurse -Force -ErrorAction SilentlyContinue
    }
}
'@

    Set-Content -Path $scriptPath -Value $scriptContent -Force -ErrorAction Stop
    Remove-Item -LiteralPath "$env:SystemRoot\Temp\CleanTempOnShutdown.ps1" -Force -ErrorAction SilentlyContinue

    $taskName = "CleanTempOnShutdown"
    try {
        $xmlContent = @"
<?xml version="1.0" encoding="UTF-16"?>
<Task version="1.2" xmlns="http://schemas.microsoft.com/windows/2004/02/mit/task">
  <RegistrationInfo>
    <Description>Clean Temp on Shutdown</Description>
  </RegistrationInfo>
  <Triggers>
    <EventTrigger>
      <Enabled>true</Enabled>
      <Subscription>&lt;QueryList&gt;&lt;Query Id="0" Path="System"&gt;&lt;Select Path="System"&gt;*[System[Provider[@Name='User32'] and EventID=1074]]&lt;/Select&gt;&lt;/Query&gt;&lt;/QueryList&gt;</Subscription>
    </EventTrigger>
  </Triggers>
  <Settings>
    <MultipleInstancesPolicy>IgnoreNew</MultipleInstancesPolicy>
    <DisallowStartIfOnBatteries>false</DisallowStartIfOnBatteries>
    <StopIfGoingOnBatteries>false</StopIfGoingOnBatteries>
    <AllowHardTerminate>true</AllowHardTerminate>
    <StartWhenAvailable>true</StartWhenAvailable>
    <RunOnlyIfNetworkAvailable>false</RunOnlyIfNetworkAvailable>
    <IdleSettings>
      <StopOnIdleEnd>true</StopOnIdleEnd>
      <RestartOnIdle>false</RestartOnIdle>
    </IdleSettings>
    <AllowStartOnDemand>true</AllowStartOnDemand>
    <Enabled>true</Enabled>
    <Hidden>false</Hidden>
    <RunOnlyIfIdle>false</RunOnlyIfIdle>
    <WakeToRun>false</WakeToRun>
    <ExecutionTimeLimit>PT0S</ExecutionTimeLimit>
    <Priority>7</Priority>
  </Settings>
  <Actions Context="Author">
    <Exec>
      <Command>powershell.exe</Command>
      <Arguments>-NoProfile -ExecutionPolicy Bypass -File "$scriptPath"</Arguments>
    </Exec>
  </Actions>
  <Principals>
    <Principal id="Author">
      <UserId>S-1-5-18</UserId>
      <RunLevel>HighestAvailable</RunLevel>
    </Principal>
  </Principals>
</Task>
"@

        $svc = New-Object -ComObject Schedule.Service
        $svc.Connect()
        $folder = $svc.GetFolder("\")
        try { $folder.DeleteTask($taskName, 0) } catch { }

        [void]$folder.RegisterTask($taskName, $xmlContent, 6, "SYSTEM", $null, 5)
        return [PSCustomObject]@{ Status = "Success"; Message = "Khi tắt máy sẽ xóa tệp tạm cũ hơn 1 ngày" }
    } catch {
        return [PSCustomObject]@{ Status = "Error"; Message = "Không thể tạo Scheduled Task: $_" }
    }
}

function Remove-McAfee {
    $found = $false
    $uninstallEntries = @()

    $regPaths = @(
        "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*",
        "HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*"
    )

    foreach ($path in $regPaths) {
        $items = Get-ItemProperty -Path $path -ErrorAction SilentlyContinue | Where-Object { $_.DisplayName -like "*McAfee*" }
        foreach ($item in $items) {
            $found = $true
            $uninst = $item.UninstallString
            if ($uninst) {
                $uninstallEntries += $uninst
            }
        }
    }

    if (-not $found) {
        return [PSCustomObject]@{ Status = "Success"; Message = "Máy không có McAfee, không cần gỡ" }
    }

    foreach ($cmd in $uninstallEntries) {
        $executable = $null
        $arguments = $null

        if ($cmd -match '^"([^"]+)"\s*(.*)$') {
            $executable = $matches[1]
            $arguments = $matches[2]
        } else {
            $parts = $cmd -split '\s+', 2
            $executable = $parts[0]
            $arguments = if ($parts.Count -gt 1) { $parts[1] } else { "" }
        }

        if ($executable -match "msiexec") {
            $arguments = $arguments -replace '/I', '/x'
            if ($arguments -notmatch '/quiet') { $arguments += " /quiet" }
            if ($arguments -notmatch '/norestart') { $arguments += " /norestart" }
        } else {
            if ($arguments -notmatch '/S') { $arguments += " /S" }
        }

        Start-Process -FilePath $executable -ArgumentList $arguments -Wait -NoNewWindow -ErrorAction SilentlyContinue
    }

    $stillExist = $false
    $regPaths | ForEach-Object {
        $items = Get-ItemProperty -Path $_ -ErrorAction SilentlyContinue | Where-Object { $_.DisplayName -like "*McAfee*" }
        if ($items) { $stillExist = $true }
    }

    if ($stillExist) {
        return [PSCustomObject]@{ Status = "Warning"; Message = "Đã chạy gỡ nhưng vẫn còn tồn tại McAfee – có thể cần gỡ thủ công hoặc dùng MCPR" }
    } else {
        return [PSCustomObject]@{ Status = "Success"; Message = "Đã gỡ thành công McAfee" }
    }
}

function Execute-SelectedFunctions {
    param([string[]]$SelectedChoices)

    $functionMap = @{
        '1'  = @("Tắt Hibernate and Fast Startup", { Disable-HibernateAndFastStartup })
        '2'  = @("Tắt Sleep Mode", { Disable-SleepMode })
        '3'  = @("Ẩn nút Lock", { Hide-LockButton })
        '4'  = @("Explorer mở This PC", { Set-ExplorerToThisPC })
        '5'  = @("Ẩn Task View và Widgets", { Hide-TaskbarElements })
        '6'  = @("Xóa Recommended khỏi Start Menu", { Remove-StartMenuRecommendations })
        '7'  = @("Tắt Web Search", { Disable-WebSearch })
        '8'  = @("Dọn RAM ảo khi tắt máy", { Enable-ClearPageFile })
        '9'  = @("Đóng ép ứng dụng khi tắt máy", { Enable-AutoEndTasks })
        '10' = @("Tắt Smart App Control", { Disable-SmartAppControl })
        '11' = @("Tự động xóa Temp khi tắt máy", { Enable-AutoCleanTempOnShutdown })
        '12' = @("Gỡ bỏ McAfee", { Remove-McAfee })
    }

    if ($SelectedChoices -contains "A") {
        $SelectedChoices = @(1..8) + @(10..12)
    }

    $total = $SelectedChoices.Count
    $i = 1
    $success = 0
    $warning = 0
    $error = 0

    Write-Host ""
    Write-Host "────────────────────────────────────────"
    Write-Host "▶ Đang thực hiện tối ưu Windows" -ForegroundColor Cyan
    Write-Host "────────────────────────────────────────"

    foreach ($choice in $SelectedChoices) {
        $key = "$choice"
        if (-not $functionMap.ContainsKey($key)) { continue }

        $name = $functionMap[$key][0]
        $func = $functionMap[$key][1]

        Write-KATKStep $i $total $name

        try { $result = & $func }
        catch { $result = [PSCustomObject]@{ Status = "Error"; Message = $_.Exception.Message } }
        $status = $null
        $message = ""

        if ($result -is [PSCustomObject]) {
            $status = $result.Status
            $message = $result.Message
        } else {
            $status = $result
            switch ($status) {
                "Success" { $message = "Thành công" }
                "Warning" { $message = "Cần tắt Tamper Protection trước" }
                default   { $message = "Có lỗi xảy ra" }
            }
        }

        switch ($status) {
            "Success" {
                Write-KATKResult "Success" $message
                $success++
            }
            "Warning" {
                Write-KATKResult "Warning" $message
                $warning++
            }
            default {
                Write-KATKResult "Error" $message
                $error++
            }
        }

        $i++
        Start-Sleep -Milliseconds 250
    }

    Write-Host ""
    Write-Host "────────────────────────────────────────"
    if ($success -gt 0) { Write-Host "✔ Hoàn tất $success tối ưu" -ForegroundColor Green }
    if ($warning -gt 0) { Write-Host "⚠ $warning tính năng cần xem xét lại" -ForegroundColor Yellow }
    if ($error -gt 0)   { Write-Host "✖ $error lỗi xảy ra" -ForegroundColor Red }
    Write-Host "────────────────────────────────────────"
}

do {
    Show-WindowsConfigMenu
    $input = Read-Host "Nhập lựa chọn của bạn..."

    if ($input -eq "0") { break }

    if ($input -eq "A") {
        Execute-SelectedFunctions @("A")
    } else {
        $all = @("$input" -split "[\s,;]+" | Where-Object { $_ })
        $choices = @($all | Where-Object { $_ -match '^([1-9]|1[0-2])$' } | Select-Object -Unique)
        $wrong = @($all | Where-Object { $_ -notmatch '^([1-9]|1[0-2])$' })
        if ($wrong.Count -gt 0) { Write-Host ("⚠ Bỏ qua lựa chọn không có: " + ($wrong -join ", ")) -ForegroundColor Yellow }
        if ($choices.Count -eq 0) {
            Write-Host "❌ Chưa chọn mục nào. Nhập số từ 1 đến 12, A hoặc 0." -ForegroundColor Red
            Start-Sleep -Seconds 2
            continue
        }
        Execute-SelectedFunctions $choices
    }

    Write-Host ""
    Read-Host "Nhấn Enter để quay lại menu Tối ưu Windows..."

} while ($true)
