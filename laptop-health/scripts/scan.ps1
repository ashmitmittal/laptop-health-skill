# Read-only: reads facts about this laptop and writes scan.json. It changes no settings and installs nothing.
param([string]$OutDir = '.', [switch]$NoElevate)

$ErrorActionPreference = 'Stop'
$ProgressPreference    = 'SilentlyContinue'
$OutDir = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($OutDir).TrimEnd('\')
if (-not (Test-Path -LiteralPath $OutDir)) { New-Item -ItemType Directory -Path $OutDir -Force | Out-Null }
$outFile = Join-Path $OutDir 'scan.json'

$identity = [Security.Principal.WindowsIdentity]::GetCurrent()
$isAdmin  = (New-Object Security.Principal.WindowsPrincipal $identity).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $isAdmin -and -not $NoElevate) {
    if (Test-Path -LiteralPath $outFile) { Remove-Item -LiteralPath $outFile -Force }
    try {
        $argLine = '-NoProfile -ExecutionPolicy Bypass -File "{0}" -OutDir "{1}" -NoElevate' -f $PSCommandPath, $OutDir
        Start-Process -FilePath 'powershell.exe' -Verb RunAs -Wait -WindowStyle Hidden -ArgumentList $argLine
    } catch { }
    if (Test-Path -LiteralPath $outFile) { Write-Host ('Wrote ' + $outFile + ' (scanned as administrator)'); exit 0 }
    Write-Host 'Administrator rights were not given, so some details will be missing.'
}

$clock   = [Diagnostics.Stopwatch]::StartNew()
$inv     = [Globalization.CultureInfo]::InvariantCulture

$script:Notes    = New-Object System.Collections.Generic.List[string]
$script:Noted    = New-Object System.Collections.Generic.HashSet[string]
$script:Failed   = @{}

function Add-Note([string]$Path, [string]$Why) {
    if ($script:Noted.Add($Path)) { $script:Notes.Add($Path + ': ' + $Why) }
}
function Clean($v) {
    if ($v -is [string]) { $t = $v.Trim(); if ($t -eq '') { return $null }; return $t }
    return $v
}

function Val([string]$Path, [scriptblock]$Get, [string]$Why) {
    $v = $null
    try { $v = Clean (& $Get) }
    catch { Add-Note $Path ('read failed - ' + ($_.Exception.Message -replace '\s+', ' ').Trim()); return $null }
    if ($null -eq $v) { Add-Note $Path $Why }
    return $v
}
function Section([string]$Name, [scriptblock]$Body) {
    try { & $Body }
    catch {
        $m = ($_.Exception.Message -replace '\s+', ' ').Trim()
        $script:Failed[$Name] = $m
        Add-Note $Name ('section aborted - ' + $m)
    }
}
function D($dt) { if ($null -eq $dt) { return $null }; return ([datetime]$dt).ToString('yyyy-MM-dd', $inv) }
function Rnd($v, [int]$n = 1) { if ($null -eq $v) { return $null }; return [math]::Round([double]$v, $n) }
function Decode-U16($arr) {
    if (-not $arr) { return $null }
    $s = -join ($arr | Where-Object { $_ -ne 0 } | ForEach-Object { [char]$_ })
    return (Clean $s)
}
function Get-Ev([hashtable]$Filter) {
    try { return @(Get-WinEvent -FilterHashtable $Filter -ErrorAction Stop) }
    catch {
        if ($_.FullyQualifiedErrorId -like 'NoMatchingEventsFound*') { return @() }
        throw
    }
}
function Get-TempReading {

    try {
        $z = @(Get-CimInstance -Namespace root/wmi -ClassName MSAcpi_ThermalZoneTemperature -ErrorAction Stop)
        $vals = @($z | ForEach-Object { ([double]$_.CurrentTemperature / 10.0) - 273.15 } | Where-Object { $_ -gt 0 -and $_ -lt 130 })
        if ($vals.Count -gt 0) { return @{ C = [math]::Round(($vals | Measure-Object -Maximum).Maximum, 1); Source = 'ACPI thermal zone (MSAcpi_ThermalZoneTemperature, hottest zone)' } }
    } catch { }
    try {
        $c = Get-Counter '\Thermal Zone Information(*)\Temperature' -ErrorAction Stop
        $vals = @($c.CounterSamples | ForEach-Object { [double]$_.CookedValue - 273.15 } | Where-Object { $_ -gt 0 -and $_ -lt 130 })
        if ($vals.Count -gt 0) { return @{ C = [math]::Round(($vals | Measure-Object -Maximum).Maximum, 1); Source = 'Thermal Zone Information perf counter (hottest zone)' } }
    } catch { }
    return $null
}

$R = [ordered]@{
    meta = [ordered]@{ scannedAt = $null; admin = $null; durationSeconds = $null; definitions = $null }
    system = [ordered]@{ manufacturer = $null; modelName = $null; modelNumber = $null; machineType = $null; serial = $null; biosVersion = $null; biosDate = $null }
    cpu = [ordered]@{ name = $null; cores = $null; threads = $null; baseMHz = $null
        temperatureRestC = $null; temperatureSource = $null
        loadTestSeconds = $null; temperatureLoadC = $null; percentOfMaxFrequencyLoad = $null; avgMHzLoad = $null
        windowsReportedMHz = $null; effectiveMHzLoad = $null; minEffectiveMHzLoad = $null; avgCpuUtilizationLoad = $null
        minPercentOfMaxFrequencyLoad = $null; throttled = $null; throttleEvidence = $null; onAcDuringLoad = $null }
    memory = [ordered]@{ totalGB = $null; usableGB = $null; slotsTotal = $null; slotsUsed = $null; maxGB = $null; sticks = $null
        memoryErrorEvents = $null; memoryErrorDetail = $null }
    disks = [ordered]@{ physical = $null; volumes = $null; sequentialReadMBpsC = $null }
    battery = [ordered]@{ designMWh = $null; fullChargeMWh = $null; cycleCount = $null; chargePercent = $null; onAC = $null
        maker = $null; name = $null; chemistry = $null; manufactureDate = $null
        runtimeAtFullChargeNowMinutes = $null; runtimeAtDesignCapacityMinutes = $null }
    display = [ordered]@{ resolution = $null; widthPx = $null; heightPx = $null; sizeInches = $null; refreshHz = $null
        panelMaker = $null; panelProductCode = $null; panelModelName = $null; panelYear = $null; panelWeek = $null; allMonitors = $null }
    gpu = [ordered]@{ name = $null; all = $null }
    wireless = [ordered]@{ wifiAdapter = $null; radioTypes = $null; bluetoothPresent = $null; bluetoothVersion = $null }
    windows = [ordered]@{ edition = $null; version = $null; build = $null; installDate = $null; activated = $null; licenceChannel = $null
        latestUpdateDate = $null; secureBoot = $null; tpmPresent = $null; tpmVersion = $null; bitlockerC = $null; bitlockerCVolumeStatus = $null
        defenderInstalled = $null; defenderRealTimeProtection = $null; antivirusProducts = $null }
    security = [ordered]@{ domainJoined = $null; azureAdJoined = $null; mdmEnrolled = $null; remoteAccessApps = $null; remoteDesktopEnabled = $null; uacEnabled = $null
        biosPasswordSet = $null; computrace = $null; computraceAgentFilePresent = $null }
    stability = [ordered]@{ logCoverageDays = $null; windowDays = $null; windowStart = $null; unexpectedShutdowns = $null; blueScreens = $null
        diskErrors = $null; wheaErrors = $null; wheaByEventId = $null; lastUnexpectedShutdown = $null; lastBlueScreen = $null }
    notes = $null
}
$R.meta.definitions = [ordered]@{
    gb = 'GB = 2^30 bytes (as Windows shows it)'
    wearPercent = 'percent of SSD life used, as reported by the drive (0 = new)'
    temperature = 'CPU temperatures come from the ACPI thermal zone, which is the laptop chassis/CPU zone sensor, not a per-core die sensor'
    percentOfMaxFrequency = 'Windows "% of Maximum Frequency" counter, averaged over the 20 s all-thread load; 100 = rated base frequency'
    throttled = 'true when, during the load, "% Performance Limit" fell below 100, or "Performance Limit Flags" was non-zero, or the average of the last 10 s was below 90% of base MHz'
    sizeInches = 'diagonal computed from the physical size the panel reports in its EDID (cm, whole-number precision)'
    runtimeMinutes = 'Windows battery report runtime estimate (ActiveRuntime)'
}

Section 'meta' {
    $R.meta.scannedAt = (Get-Date).ToString('yyyy-MM-dd HH:mm:ss', $inv)
    $id = [Security.Principal.WindowsIdentity]::GetCurrent()
    $R.meta.admin = (New-Object Security.Principal.WindowsPrincipal $id).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

$isLenovo = $false
Section 'system' {
    $cs   = Get-CimInstance Win32_ComputerSystem
    $csp  = Get-CimInstance Win32_ComputerSystemProduct
    $bios = Get-CimInstance Win32_BIOS
    $R.system.manufacturer = Val 'system.manufacturer' { $cs.Manufacturer } 'Win32_ComputerSystem returned no manufacturer'
    if ($R.system.manufacturer -match 'LENOVO') { $script:isLenovo = $true }
    $R.system.modelNumber = Val 'system.modelNumber' { $cs.Model } 'Win32_ComputerSystem returned no model'
    $R.system.modelName = Val 'system.modelName' {
        if ($script:isLenovo) { $v = $csp.Version } else { $v = $cs.Model }
        if ($v -match '^(None|Not Applicable|System Version|To Be Filled|Default string)') { $null } else { $v }
    } 'firmware gave no usable model name'
    $R.system.machineType = Val 'system.machineType' {
        if ($script:isLenovo -and $cs.Model.Length -ge 4) { $cs.Model.Substring(0, 4) } else { $null }
    } 'machine type is only derivable on Lenovo (first 4 characters of the model number); this is not a Lenovo'
    $R.system.serial = Val 'system.serial' {
        $s = $bios.SerialNumber
        if ($s -match 'To Be Filled|Default string|System Serial|^None$|^0+$') { $null } else { $s }
    } 'BIOS serial is empty or a placeholder'
    $R.system.biosVersion = Val 'system.biosVersion' { $bios.SMBIOSBIOSVersion } 'Win32_BIOS returned no version'
    $R.system.biosDate = Val 'system.biosDate' { D $bios.ReleaseDate } 'Win32_BIOS returned no release date'
}

Section 'cpu' {
    $p = @(Get-CimInstance Win32_Processor)
    $R.cpu.name    = Val 'cpu.name' { ($p[0].Name -replace '\s+', ' ') } 'Win32_Processor returned no name'
    $R.cpu.cores   = Val 'cpu.cores' { [int](($p | Measure-Object NumberOfCores -Sum).Sum) } 'Win32_Processor returned no core count'
    $R.cpu.threads = Val 'cpu.threads' { [int](($p | Measure-Object NumberOfLogicalProcessors -Sum).Sum) } 'Win32_Processor returned no thread count'
    $R.cpu.windowsReportedMHz = Val 'cpu.windowsReportedMHz' {
        $m = [int]$p[0].MaxClockSpeed
        if ($m -le 0) { $m = [int](Get-ItemProperty 'HKLM:\HARDWARE\DESCRIPTION\System\CentralProcessor\0').'~MHz' }
        if ($m -gt 0) { $m } else { $null }
    } 'neither Win32_Processor nor the registry gave a clock speed'

    $R.cpu.baseMHz = Val 'cpu.baseMHz' {
        if ($p[0].Name -match '@\s*([\d\.]+)\s*GHz') { [int][math]::Round([double]::Parse($Matches[1], $inv) * 1000) }
        else { $R.cpu.windowsReportedMHz }
    } 'no rated base clock in the brand string and Windows reported none'

    $rest = Get-TempReading
    $R.cpu.temperatureRestC = Val 'cpu.temperatureRestC' { if ($rest) { $rest.C } else { $null } } 'no readable temperature sensor (ACPI thermal zone and thermal perf counter both empty)'

    $logical = [int]$R.cpu.threads
    if ($logical -lt 1) { $logical = [Environment]::ProcessorCount }
    $secs = 20
    $R.cpu.loadTestSeconds = $secs
    $pool = [runspacefactory]::CreateRunspacePool(1, $logical)
    $pool.Open()
    $jobs = @()
    $samples = New-Object System.Collections.Generic.List[object]
    try {
        $burn = {
            param($s)
            $sw = [Diagnostics.Stopwatch]::StartNew()
            $b = [System.Numerics.BigInteger]::Parse('123456789012345678901234567890123456789012345678901234567890')
            $e = [System.Numerics.BigInteger]::Parse('98765432109876543210987654321098765432109876543210987654321')
            $m = [System.Numerics.BigInteger]::Parse('340282366920938463463374607431768211297')
            while ($sw.Elapsed.TotalSeconds -lt $s) { for ($i = 0; $i -lt 200; $i++) { $null = [System.Numerics.BigInteger]::ModPow($b, $e, $m) } }
        }
        for ($i = 0; $i -lt $logical; $i++) {
            $ps = [powershell]::Create()
            $ps.RunspacePool = $pool
            [void]$ps.AddScript($burn).AddArgument($secs)
            $jobs += [pscustomobject]@{ PS = $ps; H = $ps.BeginInvoke() }
        }
        $paths = '\Processor Information(_Total)\% of Maximum Frequency', '\Processor Information(_Total)\% Performance Limit',
                 '\Processor Information(_Total)\Performance Limit Flags', '\Processor Information(_Total)\Processor Frequency',
                 '\Processor Information(_Total)\% Processor Performance', '\Processor Information(_Total)\% Processor Time'
        $t0 = [Diagnostics.Stopwatch]::StartNew()
        for ($n = 1; $n -le $secs; $n++) {
            while ($t0.ElapsedMilliseconds -lt ($n * 1000 - 150)) { Start-Sleep -Milliseconds 25 }
            $row = [ordered]@{ pct = $null; limit = $null; flags = $null; mhz = $null; perf = $null; util = $null; tempC = $null }
            try {
                $c = Get-Counter $paths -ErrorAction Stop
                foreach ($cs in $c.CounterSamples) {
                    if     ($cs.Path -like '*% of maximum frequency') { $row.pct   = [double]$cs.CookedValue }
                    elseif ($cs.Path -like '*% performance limit')    { $row.limit = [double]$cs.CookedValue }
                    elseif ($cs.Path -like '*performance limit flags'){ $row.flags = [double]$cs.CookedValue }
                    elseif ($cs.Path -like '*processor frequency')    { $row.mhz   = [double]$cs.CookedValue }
                    elseif ($cs.Path -like '*% processor performance'){ $row.perf  = [double]$cs.CookedValue }
                    elseif ($cs.Path -like '*% processor time')       { $row.util  = [double]$cs.CookedValue }
                }
            } catch { }
            $t = Get-TempReading
            if ($t) { $row.tempC = $t.C }
            $samples.Add([pscustomobject]$row)
        }
        foreach ($j in $jobs) { [void]$j.PS.EndInvoke($j.H) }
    }
    finally {
        foreach ($j in $jobs) { try { $j.PS.Dispose() } catch { } }
        $pool.Close(); $pool.Dispose()
    }

    $pcts  = @($samples | Where-Object { $null -ne $_.pct }   | ForEach-Object { $_.pct })
    $mhzs  = @($samples | Where-Object { $null -ne $_.mhz }   | ForEach-Object { $_.mhz })
    $temps = @($samples | Where-Object { $null -ne $_.tempC } | ForEach-Object { $_.tempC })
    $R.cpu.temperatureSource = Val 'cpu.temperatureSource' { if ($rest) { $rest.Source } else { $null } } 'no temperature source was readable'
    $R.cpu.temperatureLoadC = Val 'cpu.temperatureLoadC' { if ($temps.Count) { ($temps | Measure-Object -Maximum).Maximum } else { $null } } 'no temperature readings during the load (peak would be reported)'
    $R.cpu.percentOfMaxFrequencyLoad = Val 'cpu.percentOfMaxFrequencyLoad' { if ($pcts.Count) { Rnd (($pcts | Measure-Object -Average).Average) 1 } else { $null } } '"% of Maximum Frequency" counter gave no samples during the load'
    $R.cpu.minPercentOfMaxFrequencyLoad = Val 'cpu.minPercentOfMaxFrequencyLoad' { if ($pcts.Count) { Rnd (($pcts | Measure-Object -Minimum).Minimum) 1 } else { $null } } '"% of Maximum Frequency" counter gave no samples during the load'
    $R.cpu.avgMHzLoad = Val 'cpu.avgMHzLoad' { if ($mhzs.Count) { Rnd (($mhzs | Measure-Object -Average).Average) 0 } else { $null } } '"Processor Frequency" counter gave no samples during the load'

    $ev = New-Object System.Collections.Generic.List[string]
    $lim = @($samples | Where-Object { $null -ne $_.limit -and $_.limit -lt 100 })
    $flg = @($samples | Where-Object { $null -ne $_.flags -and $_.flags -ne 0 })
    if ($lim.Count) { $ev.Add('% Performance Limit below 100 in ' + $lim.Count + ' of ' + $samples.Count + ' samples (min ' + (($lim | Measure-Object limit -Minimum).Minimum) + ')') }
    if ($flg.Count) { $ev.Add('Performance Limit Flags non-zero in ' + $flg.Count + ' of ' + $samples.Count + ' samples') }

    $nominal = if ($R.cpu.windowsReportedMHz) { [double]$R.cpu.windowsReportedMHz } elseif ($mhzs.Count) { ($mhzs | Measure-Object -Maximum).Maximum } else { $null }
    $eff = @()
    if ($nominal) { $eff = @($samples | Where-Object { $null -ne $_.perf } | ForEach-Object { $_.perf * $nominal / 100.0 }) }
    $utils = @($samples | Where-Object { $null -ne $_.util } | ForEach-Object { $_.util })
    $R.cpu.effectiveMHzLoad    = Val 'cpu.effectiveMHzLoad'    { if ($eff.Count) { Rnd (($eff | Measure-Object -Average).Average) 0 } else { $null } } '"% Processor Performance" counter gave no samples during the load'
    $R.cpu.minEffectiveMHzLoad = Val 'cpu.minEffectiveMHzLoad' { if ($eff.Count) { Rnd (($eff | Measure-Object -Minimum).Minimum) 0 } else { $null } } '"% Processor Performance" counter gave no samples during the load'
    $R.cpu.avgCpuUtilizationLoad = Val 'cpu.avgCpuUtilizationLoad' { if ($utils.Count) { Rnd (($utils | Measure-Object -Average).Average) 1 } else { $null } } '"% Processor Time" counter gave no samples during the load'
    $lastEff = @($eff | Select-Object -Last 10)
    $base = $R.cpu.baseMHz
    $canJudge = ($lastEff.Count -gt 0 -and $base) -or ($samples | Where-Object { $null -ne $_.limit })
    if ($lastEff.Count -gt 0 -and $base) {
        $avgLast = ($lastEff | Measure-Object -Average).Average
        if ($avgLast -lt (0.9 * $base)) { $ev.Add(('average effective clock of the last 10 s was ' + [math]::Round($avgLast) + ' MHz, below 90% of base ' + $base + ' MHz')) }
    }
    if ($utils.Count -and (($utils | Measure-Object -Average).Average) -lt 90) { Add-Note 'cpu.loadQuality' ('average CPU utilisation during the load was only ' + $R.cpu.avgCpuUtilizationLoad + '%, so the load may not have been full (not a null; informational)') }
    if ($canJudge) { $R.cpu.throttled = ($ev.Count -gt 0); $R.cpu.throttleEvidence = $ev.ToArray() }
    else { Add-Note 'cpu.throttled' 'no frequency or performance-limit samples were readable during the load, so no verdict'; Add-Note 'cpu.throttleEvidence' 'no verdict (see cpu.throttled)' }
    $R.cpu.onAcDuringLoad = Val 'cpu.onAcDuringLoad' {
        $b = Get-CimInstance Win32_Battery
        if ($b) { [bool](@($b)[0].BatteryStatus -in 2, 3, 4, 6, 7, 8, 9, 11) } else { $true }
    } 'Win32_Battery returned no status'
}

Section 'memory' {
    $cs    = Get-CimInstance Win32_ComputerSystem
    $sticks = @(Get-CimInstance Win32_PhysicalMemory)
    $arr   = @(Get-CimInstance Win32_PhysicalMemoryArray) | Where-Object { $_.Use -eq 3 } | Select-Object -First 1
    if (-not $arr) { $arr = @(Get-CimInstance Win32_PhysicalMemoryArray) | Select-Object -First 1 }
    $R.memory.totalGB  = Val 'memory.totalGB'  { if ($sticks.Count) { Rnd ((($sticks | Measure-Object Capacity -Sum).Sum) / 1GB) 2 } else { $null } } 'Win32_PhysicalMemory listed no modules'
    $R.memory.usableGB = Val 'memory.usableGB' { Rnd ($cs.TotalPhysicalMemory / 1GB) 2 } 'Win32_ComputerSystem returned no TotalPhysicalMemory'
    $R.memory.slotsTotal = Val 'memory.slotsTotal' { [int]$arr.MemoryDevices } 'Win32_PhysicalMemoryArray returned no slot count'
    $R.memory.slotsUsed  = Val 'memory.slotsUsed'  { if ($sticks.Count) { [int]$sticks.Count } else { $null } } 'Win32_PhysicalMemory listed no modules'
    $R.memory.maxGB = Val 'memory.maxGB' {
        $kb = [double]$arr.MaxCapacity
        if ($kb -ge 2147483648 -and $arr.MaxCapacityEx) { $kb = [double]$arr.MaxCapacityEx }
        if ($kb -gt 0) { Rnd ($kb / 1MB) 0 } else { $null }
    } 'firmware reported no maximum capacity'
    $typeMap = @{ 20 = 'DDR'; 21 = 'DDR2'; 24 = 'DDR3'; 26 = 'DDR4'; 27 = 'LPDDR'; 28 = 'LPDDR2'; 29 = 'LPDDR3'; 30 = 'LPDDR4'; 34 = 'DDR5'; 35 = 'LPDDR5' }
    $list = @()
    $i = 0
    foreach ($s in $sticks) {
        $p = "memory.sticks[$i]"
        $list += [ordered]@{
            slot       = Val "$p.slot"       { $s.DeviceLocator } 'SMBIOS slot label empty'
            sizeGB     = Val "$p.sizeGB"     { Rnd ($s.Capacity / 1GB) 2 } 'no capacity reported'
            speedMHz   = Val "$p.speedMHz"   { if ($s.Speed) { [int]$s.Speed } else { $null } } 'SMBIOS speed field is 0/empty'
            configuredMHz = Val "$p.configuredMHz" { if ($s.ConfiguredClockSpeed) { [int]$s.ConfiguredClockSpeed } else { $null } } 'SMBIOS configured speed is 0/empty'
            type       = Val "$p.type"       { $t = [int]$s.SMBIOSMemoryType; if ($typeMap.ContainsKey($t)) { $typeMap[$t] } else { $null } } ('SMBIOS memory type code ' + $s.SMBIOSMemoryType + ' is unknown/unmapped')
            maker      = Val "$p.maker"      { $m = $s.Manufacturer; if ($m -match '^(Unknown|0+|Undefined|Not Specified)$') { $null } else { $m } } 'SMBIOS manufacturer empty or placeholder'
            partNumber = Val "$p.partNumber" { $s.PartNumber } 'SMBIOS part number empty'
        }
        $i++
    }
    $R.memory.sticks = $list

    $diag = @(Get-Ev @{ LogName = 'System'; ProviderName = 'Microsoft-Windows-MemoryDiagnostics-Results'; Id = 1201 })
    $start = (Get-Date).AddDays(-30)
    $wheaMem = @(Get-Ev @{ LogName = 'System'; ProviderName = 'Microsoft-Windows-WHEA-Logger'; StartTime = $start } | Where-Object { $_.Message -match 'memory' })
    $R.memory.memoryErrorDetail = [ordered]@{ memoryDiagnosticFailuresAllHistory = $diag.Count; wheaMemoryEventsLast30Days = $wheaMem.Count }
    $R.memory.memoryErrorEvents = $diag.Count + $wheaMem.Count
}

Section 'disks' {
    $cDisk = $null
    try { $cDisk = [string](Get-Partition -DriveLetter C | Get-Disk).Number } catch { Add-Note 'disks.physical[].hostsC' ('could not map C: to a disk - ' + $_.Exception.Message) }
    $pds = @(Get-PhysicalDisk)
    $list = @()
    $i = 0
    foreach ($pd in $pds) {
        $p = "disks.physical[$i]"
        $rel = $null
        try { $rel = Get-StorageReliabilityCounter -PhysicalDisk $pd } catch { Add-Note "$p.reliability" ('Get-StorageReliabilityCounter failed - ' + $_.Exception.Message) }
        $list += [ordered]@{
            model        = Val "$p.model"  { $pd.FriendlyName } 'no friendly name'
            type         = Val "$p.type"   { if ($pd.MediaType -in 'SSD', 'HDD') { [string]$pd.MediaType } else { $null } } ('MediaType is "' + $pd.MediaType + '" (drive/driver does not say SSD or HDD)')
            bus          = Val "$p.bus"    { if ($pd.BusType -in 'SATA', 'NVMe') { [string]$pd.BusType } elseif ($pd.BusType) { [string]$pd.BusType } else { $null } } 'no bus type'
            sizeGB       = Val "$p.sizeGB" { Rnd ($pd.Size / 1GB) 1 } 'no size'
            health       = Val "$p.health" { [string]$pd.HealthStatus } 'no health status'
            wearPercent  = Val "$p.wearPercent"    { if ($rel -and $null -ne $rel.Wear) { [int]$rel.Wear } else { $null } } 'drive does not report wear through Windows storage reliability counters'
            powerOnHours = Val "$p.powerOnHours"   { if ($rel -and $null -ne $rel.PowerOnHours) { [int64]$rel.PowerOnHours } else { $null } } 'drive does not report power-on hours through Windows storage reliability counters'
            temperatureC = Val "$p.temperatureC"   { if ($rel -and $null -ne $rel.Temperature -and $rel.Temperature -gt 0) { [int]$rel.Temperature } else { $null } } 'drive does not report temperature through Windows storage reliability counters'
            readErrors   = Val "$p.readErrors"     { if ($rel -and $null -ne $rel.ReadErrorsTotal) { [int64]$rel.ReadErrorsTotal } else { $null } } 'drive does not report read-error totals through Windows storage reliability counters'
            writeErrors  = Val "$p.writeErrors"    { if ($rel -and $null -ne $rel.WriteErrorsTotal) { [int64]$rel.WriteErrorsTotal } else { $null } } 'drive does not report write-error totals through Windows storage reliability counters'
            hostsC       = if ($null -ne $cDisk) { ([string]$pd.DeviceId -eq $cDisk) } else { $null }
        }
        $i++
    }
    $R.disks.physical = $list

    $vols = @(Get-Volume | Where-Object { $_.DriveLetter })
    $vl = @()
    foreach ($v in $vols) {
        $vl += [ordered]@{ letter = [string]$v.DriveLetter; label = (Clean $v.FileSystemLabel); fileSystem = (Clean $v.FileSystem)
                           sizeGB = (Rnd ($v.Size / 1GB) 2); freeGB = (Rnd ($v.SizeRemaining / 1GB) 2) }
    }
    $R.disks.volumes = $vl

    $R.disks.sequentialReadMBpsC = Val 'disks.sequentialReadMBpsC' {
        $out = (& winsat.exe disk -seq -read -drive c | Out-String)
        if ($out -match 'Sequential\s+64\.0\s+Read\s+([\d\.,]+)\s*MB/s') { [double](($Matches[1]) -replace ',', '.') }
        else { throw ('winsat output had no sequential read line: ' + (($out -replace '\s+', ' ').Trim())) }
    } 'winsat gave no result'
}

Section 'battery' {
    $b      = Get-CimInstance Win32_Battery | Select-Object -First 1
    if (-not $b) { throw 'no battery present (Win32_Battery empty)' }
    $stat   = Get-CimInstance -Namespace root/wmi -ClassName BatteryStaticData -ErrorAction SilentlyContinue | Select-Object -First 1
    $full   = Get-CimInstance -Namespace root/wmi -ClassName BatteryFullChargedCapacity -ErrorAction SilentlyContinue | Select-Object -First 1
    $cyc    = Get-CimInstance -Namespace root/wmi -ClassName BatteryCycleCount -ErrorAction SilentlyContinue | Select-Object -First 1
    $bst    = Get-CimInstance -Namespace root/wmi -ClassName BatteryStatus -ErrorAction SilentlyContinue | Select-Object -First 1
    $pb     = Get-CimInstance Win32_PortableBattery -ErrorAction SilentlyContinue | Select-Object -First 1

    $xmlPath = Join-Path $env:TEMP ('laptop-scan-battery-' + [guid]::NewGuid().ToString('N') + '.xml')
    $rep = $null
    try {
        & powercfg.exe /batteryreport /xml /output $xmlPath | Out-Null
        if (Test-Path $xmlPath) { $rep = [xml](Get-Content -LiteralPath $xmlPath -Raw -Encoding UTF8) }
    } catch { Add-Note 'battery.report' ('powercfg /batteryreport failed - ' + $_.Exception.Message) }
    finally { if (Test-Path $xmlPath) { Remove-Item -LiteralPath $xmlPath -Force -ErrorAction SilentlyContinue } }
    $rb = $null
    if ($rep) { $rb = @($rep.BatteryReport.Batteries.Battery) | Select-Object -First 1 }

    $R.battery.designMWh = Val 'battery.designMWh' {
        if ($stat -and $stat.DesignedCapacity -gt 0) { [int]$stat.DesignedCapacity }
        elseif ($rb -and $rb.DesignCapacity) { [int]$rb.DesignCapacity } else { $null }
    } 'neither BatteryStaticData nor the battery report gave a design capacity'
    $R.battery.fullChargeMWh = Val 'battery.fullChargeMWh' {
        if ($full -and $full.FullChargedCapacity -gt 0) { [int]$full.FullChargedCapacity }
        elseif ($rb -and $rb.FullChargeCapacity) { [int]$rb.FullChargeCapacity } else { $null }
    } 'neither BatteryFullChargedCapacity nor the battery report gave a full-charge capacity'
    $R.battery.cycleCount = Val 'battery.cycleCount' {
        if ($cyc -and $cyc.CycleCount -gt 0) { [int]$cyc.CycleCount }
        elseif ($rb -and [int]$rb.CycleCount -gt 0) { [int]$rb.CycleCount } else { $null }
    } 'battery does not report a cycle count (WMI and battery report both 0/empty)'
    $R.battery.chargePercent = Val 'battery.chargePercent' { [int]$b.EstimatedChargeRemaining } 'Win32_Battery returned no charge percent'
    $R.battery.onAC = Val 'battery.onAC' {
        if ($bst) { [bool]$bst.PowerOnline } else { [bool](@($b.BatteryStatus) -in 2, 3, 4, 6, 7, 8, 9, 11) }
    } 'no power-source status available'
    $R.battery.maker = Val 'battery.maker' {
        if ($rb -and $rb.Manufacturer) { $rb.Manufacturer } elseif ($stat) { $stat.ManufactureName } else { $null }
    } 'no battery manufacturer in battery report or BatteryStaticData'
    $R.battery.name = Val 'battery.name' {
        if ($rb -and $rb.Id) { $rb.Id } elseif ($stat -and $stat.DeviceName) { $stat.DeviceName } else { $b.Name }
    } 'no battery name'
    $R.battery.chemistry = Val 'battery.chemistry' {
        if ($rb -and $rb.Chemistry) { $rb.Chemistry } else { $null }
    } 'battery report gave no chemistry'
    $R.battery.manufactureDate = Val 'battery.manufactureDate' {
        $d = $null
        if ($rb -and $rb.ManufactureDate) { $d = [datetime]::Parse($rb.ManufactureDate, $inv) }
        elseif ($pb -and $pb.ManufactureDate) { $d = $pb.ManufactureDate }
        if ($d) { D $d } else { $null }
    } 'battery report and Win32_PortableBattery both have an empty manufacture date (the pack does not publish one)'
    $ra = $null; $rd = $null
    if ($rep -and $rep.BatteryReport.RuntimeEstimates) {
        try { $ra = [math]::Round(([Xml.XmlConvert]::ToTimeSpan($rep.BatteryReport.RuntimeEstimates.FullChargeCapacity.ActiveRuntime)).TotalMinutes, 0) } catch { }
        try { $rd = [math]::Round(([Xml.XmlConvert]::ToTimeSpan($rep.BatteryReport.RuntimeEstimates.DesignCapacity.ActiveRuntime)).TotalMinutes, 0) } catch { }
    }
    $R.battery.runtimeAtFullChargeNowMinutes   = Val 'battery.runtimeAtFullChargeNowMinutes'   { $ra } 'battery report has no runtime estimate for the current full-charge capacity'
    $R.battery.runtimeAtDesignCapacityMinutes  = Val 'battery.runtimeAtDesignCapacityMinutes'  { $rd } 'battery report has no runtime estimate for the design capacity'
}

Section 'display' {
    $ids = @(Get-CimInstance -Namespace root/wmi -ClassName WmiMonitorID)
    $bp  = @(Get-CimInstance -Namespace root/wmi -ClassName WmiMonitorBasicDisplayParams)
    $cp  = @(Get-CimInstance -Namespace root/wmi -ClassName WmiMonitorConnectionParams -ErrorAction SilentlyContinue)
    $mons = @()
    foreach ($m in $ids) {
        $b = $bp | Where-Object { $_.InstanceName -eq $m.InstanceName } | Select-Object -First 1
        $c = $cp | Where-Object { $_.InstanceName -eq $m.InstanceName } | Select-Object -First 1
        $inches = $null
        if ($b -and $b.MaxHorizontalImageSize -gt 0 -and $b.MaxVerticalImageSize -gt 0) {
            $inches = [math]::Round([math]::Sqrt([math]::Pow($b.MaxHorizontalImageSize, 2) + [math]::Pow($b.MaxVerticalImageSize, 2)) / 2.54, 1)
        }
        $tech = $null; $internal = $null
        if ($c) { $tech = [int64]$c.VideoOutputTechnology; $internal = ($tech -in -2147483648, 2147483648, 6, 11, 13) }
        $mons += [pscustomobject]@{
            maker = (Decode-U16 $m.ManufacturerName); productCode = (Decode-U16 $m.ProductCodeID); modelName = (Decode-U16 $m.UserFriendlyName)
            year = $m.YearOfManufacture; week = $m.WeekOfManufacture; sizeInches = $inches; internal = $internal
        }
    }
    $R.display.allMonitors = @($mons | ForEach-Object { [ordered]@{ maker = $_.maker; productCode = $_.productCode; modelName = $_.modelName; year = $_.year; week = $_.week; sizeInches = $_.sizeInches; internal = $_.internal } })
    $panel = @($mons | Where-Object { $_.internal }) | Select-Object -First 1
    if (-not $panel) { $panel = $mons | Select-Object -First 1 }
    $why = 'WmiMonitorID returned no panel / field is empty in the EDID'
    $R.display.panelMaker       = Val 'display.panelMaker'       { $panel.maker } $why
    $R.display.panelProductCode = Val 'display.panelProductCode' { $panel.productCode } $why
    $R.display.panelModelName   = Val 'display.panelModelName'   { $panel.modelName } $why
    $R.display.panelYear        = Val 'display.panelYear'        { if ($panel -and $panel.year -gt 0) { [int]$panel.year } else { $null } } $why
    $R.display.panelWeek        = Val 'display.panelWeek'        { if ($panel -and $panel.week -gt 0) { [int]$panel.week } else { $null } } $why
    $R.display.sizeInches       = Val 'display.sizeInches'       { $panel.sizeInches } 'EDID reports no physical size'
    $vc = @(Get-CimInstance Win32_VideoController | Where-Object { $_.CurrentHorizontalResolution } ) | Select-Object -First 1
    $R.display.widthPx   = Val 'display.widthPx'   { [int]$vc.CurrentHorizontalResolution } 'no active video controller reports a resolution'
    $R.display.heightPx  = Val 'display.heightPx'  { [int]$vc.CurrentVerticalResolution } 'no active video controller reports a resolution'
    $R.display.resolution = Val 'display.resolution' { if ($vc) { "$($vc.CurrentHorizontalResolution)x$($vc.CurrentVerticalResolution)" } else { $null } } 'no active video controller reports a resolution'
    $R.display.refreshHz = Val 'display.refreshHz' { if ($vc -and $vc.CurrentRefreshRate -gt 0) { [int]$vc.CurrentRefreshRate } else { $null } } 'video controller reports no refresh rate'
}
Section 'gpu' {
    $g = @(Get-CimInstance Win32_VideoController | Where-Object { $_.Name })
    $R.gpu.all  = @($g | ForEach-Object { $_.Name })
    $R.gpu.name = Val 'gpu.name' { if ($g.Count) { ($g | ForEach-Object { $_.Name }) -join '; ' } else { $null } } 'Win32_VideoController listed no adapters'
}

Section 'wireless' {
    $wifi = @(Get-NetAdapter -Physical -ErrorAction Stop | Where-Object { $_.PhysicalMediaType -match '802\.11' -or $_.InterfaceDescription -match 'Wireless|Wi-?Fi|WLAN|802\.11' }) | Select-Object -First 1
    $R.wireless.wifiAdapter = Val 'wireless.wifiAdapter' { $wifi.InterfaceDescription } 'no Wi-Fi adapter found among physical network adapters'
    $types = $null
    try {
        $drv = (& netsh.exe wlan show drivers | Out-String)
        if ($drv -match 'Radio types supported\s*:\s*([^\r\n]+)') { $types = @(($Matches[1].Trim() -split '\s+') | Where-Object { $_ }) }
    } catch { Add-Note 'wireless.radioTypes' ('netsh wlan show drivers failed - ' + $_.Exception.Message) }
    if ($types -and $types.Count) { $R.wireless.radioTypes = $types } else { Add-Note 'wireless.radioTypes' 'netsh wlan show drivers has no "Radio types supported" line (no WLAN driver/service or non-English output)' }

    $bt = @(Get-PnpDevice -Class Bluetooth -PresentOnly -ErrorAction SilentlyContinue)
    $R.wireless.bluetoothPresent = [bool]($bt.Count -gt 0)
    $radio = $bt | Where-Object { $_.InstanceId -match '^(USB|PCI|ACPI)\\' -and $_.FriendlyName -notmatch 'Enumerator|RFCOMM|Device|Service' } | Select-Object -First 1
    $lmpMap = @{ 0 = '1.0b'; 1 = '1.1'; 2 = '1.2'; 3 = '2.0+EDR'; 4 = '2.1+EDR'; 5 = '3.0+HS'; 6 = '4.0'; 7 = '4.1'; 8 = '4.2'; 9 = '5.0'; 10 = '5.1'; 11 = '5.2'; 12 = '5.3'; 13 = '5.4' }
    $R.wireless.bluetoothVersion = Val 'wireless.bluetoothVersion' {
        if (-not $radio) { return $null }
        $prop = Get-PnpDeviceProperty -InstanceId $radio.InstanceId -KeyName 'DEVPKEY_Bluetooth_RadioLmpVersion' -ErrorAction Stop
        if ($null -eq $prop.Data) { return $null }
        $n = [int]$prop.Data
        if ($lmpMap.ContainsKey($n)) { $lmpMap[$n] } else { $null }
    } 'Bluetooth radio does not expose its LMP version property to Windows'
}

Section 'windows' {
    $os = Get-CimInstance Win32_OperatingSystem
    $cv = Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion'
    $R.windows.edition = Val 'windows.edition' { ($os.Caption -replace '^Microsoft\s+', '') } 'no OS caption'
    $R.windows.version = Val 'windows.version' { if ($cv.DisplayVersion) { $cv.DisplayVersion } else { $cv.ReleaseId } } 'registry has no DisplayVersion/ReleaseId'
    $R.windows.build   = Val 'windows.build'   { if ($cv.UBR -ne $null) { "$($cv.CurrentBuildNumber).$($cv.UBR)" } else { [string]$os.BuildNumber } } 'no build number'
    $R.windows.installDate = Val 'windows.installDate' { D $os.InstallDate } 'Win32_OperatingSystem returned no InstallDate'

    $lic = Get-CimInstance SoftwareLicensingProduct -Filter "ApplicationId='55c92734-d682-4d71-983e-d6ec3f16059f' AND PartialProductKey IS NOT NULL" | Select-Object -First 1
    $R.windows.activated      = Val 'windows.activated'      { if ($lic) { [bool]($lic.LicenseStatus -eq 1) } else { $null } } 'no licensed Windows product with a product key found in SoftwareLicensingProduct'
    $R.windows.licenceChannel = Val 'windows.licenceChannel' { if ($lic.ProductKeyChannel) { $lic.ProductKeyChannel } else { $null } } 'SoftwareLicensingProduct has no ProductKeyChannel'

    $R.windows.latestUpdateDate = Val 'windows.latestUpdateDate' {
        $hf = @(Get-HotFix | Where-Object { $_.InstalledOn } | Sort-Object InstalledOn -Descending) | Select-Object -First 1
        if ($hf) { D $hf.InstalledOn }
        else {
            $se = (New-Object -ComObject Microsoft.Update.Session).CreateUpdateSearcher()
            $n = $se.GetTotalHistoryCount()
            $h = @($se.QueryHistory(0, [math]::Min($n, 100)) | Where-Object { $_.ResultCode -eq 2 -and $_.Title -notmatch 'Defender|Security Intelligence|Malicious Software Removal' } | Sort-Object Date -Descending) | Select-Object -First 1
            if ($h) { D $h.Date } else { $null }
        }
    } 'neither Get-HotFix nor Windows Update history lists an installed update'

    $R.windows.secureBoot = Val 'windows.secureBoot' {
        try { [bool](Confirm-SecureBootUEFI) }
        catch {
            $k = Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\SecureBoot\State' -ErrorAction Stop
            [bool]($k.UEFISecureBootEnabled -eq 1)
        }
    } 'Confirm-SecureBootUEFI failed and the SecureBoot\State registry key is missing (typically legacy BIOS boot)'

    $tpm = $null
    try { $tpm = Get-Tpm } catch { Add-Note 'windows.tpmPresent' ('Get-Tpm failed - ' + $_.Exception.Message) }
    if ($tpm) { $R.windows.tpmPresent = [bool]$tpm.TpmPresent }
    $R.windows.tpmVersion = Val 'windows.tpmVersion' {
        $t = Get-CimInstance -Namespace 'root\cimv2\Security\MicrosoftTpm' -ClassName Win32_Tpm -ErrorAction Stop
        if ($t -and $t.SpecVersion) { ($t.SpecVersion -split ',')[0].Trim() } else { $null }
    } 'no TPM exposed through Win32_Tpm (none present, or disabled in firmware)'

    $bl = $null
    try { $bl = Get-BitLockerVolume -MountPoint 'C:' -ErrorAction Stop } catch {
        try {
            $o = (& manage-bde.exe -status C: | Out-String)
            if ($o -match 'Protection Status:\s*(Protection (On|Off))') { $bl = [pscustomobject]@{ ProtectionStatus = $Matches[2]; VolumeStatus = $(if ($o -match 'Conversion Status:\s*([^\r\n]+)') { $Matches[1].Trim() } else { $null }) } }
        } catch { }
    }

    $blAbsent = -not ((Test-Path "$env:windir\System32\manage-bde.exe") -or (Test-Path "$env:windir\System32\drivers\fvevol.sys") -or (Test-Path "$env:windir\System32\fveapi.dll"))
    if (-not $bl -and $blAbsent) {
        $R.windows.bitlockerC = 'NotInstalled'
        $R.windows.bitlockerCVolumeStatus = 'BitLocker components are not present on this Windows image (manage-bde.exe, fvevol.sys and fveapi.dll are missing)'
    } else {
        $R.windows.bitlockerC = Val 'windows.bitlockerC' { if ($bl) { [string]$bl.ProtectionStatus } else { $null } } 'neither Get-BitLockerVolume nor manage-bde could read C:'
        $R.windows.bitlockerCVolumeStatus = Val 'windows.bitlockerCVolumeStatus' { if ($bl) { [string]$bl.VolumeStatus } else { $null } } 'neither Get-BitLockerVolume nor manage-bde could read C:'
    }

    $defPresent = (Test-Path "$env:ProgramFiles\Windows Defender\MsMpEng.exe") -or ((Get-Service WinDefend -ErrorAction SilentlyContinue) -ne $null)
    $R.windows.defenderInstalled = [bool]$defPresent
    $av = @()
    try { $av = @(Get-CimInstance -Namespace root/SecurityCenter2 -ClassName AntiVirusProduct -ErrorAction Stop | ForEach-Object { $_.displayName }) } catch { }
    $R.windows.antivirusProducts = $av
    if ($defPresent) {
        $R.windows.defenderRealTimeProtection = Val 'windows.defenderRealTimeProtection' {
            try { [bool](Get-MpComputerStatus -ErrorAction Stop).RealTimeProtectionEnabled }
            catch { [bool](-not (Get-MpPreference -ErrorAction Stop).DisableRealtimeMonitoring) }
        } 'Defender is installed but its status could not be read'
    } else {
        $R.windows.defenderRealTimeProtection = $false
    }
}

Section 'security' {
    $cs = Get-CimInstance Win32_ComputerSystem
    $R.security.domainJoined = Val 'security.domainJoined' { [bool]$cs.PartOfDomain } 'Win32_ComputerSystem returned no PartOfDomain'
    $dsreg = $null
    try { $dsreg = (& dsregcmd.exe /status | Out-String) } catch { Add-Note 'security.azureAdJoined' ('dsregcmd failed - ' + $_.Exception.Message) }
    $R.security.azureAdJoined = Val 'security.azureAdJoined' { if ($dsreg -match 'AzureAdJoined\s*:\s*(YES|NO)') { [bool]($Matches[1] -eq 'YES') } else { $null } } 'dsregcmd /status has no AzureAdJoined line'

    $R.security.mdmEnrolled = Val 'security.mdmEnrolled' {
        $enr = @(Get-ChildItem 'HKLM:\SOFTWARE\Microsoft\Enrollments' -ErrorAction Stop | ForEach-Object { Get-ItemProperty $_.PSPath } |
                 Where-Object { $_.ProviderID -and $_.EnrollmentState -eq 1 })
        $url = ($dsreg -match 'MdmUrl\s*:\s*https?://')
        [bool]($enr.Count -gt 0 -or $url)
    } 'Enrollments registry key unreadable'

    $pat = 'TeamViewer|AnyDesk|RustDesk|Chrome Remote Desktop|Splashtop|LogMeIn|ScreenConnect|ConnectWise|VNC|Ammyy|Radmin|DameWare|Zoho Assist|GoToAssist|GoToMyPC|BeyondTrust|Bomgar|NinjaRMM|NinjaOne|Atera|Parsec|NoMachine|Supremo|RemotePC|Remote Utilities|Take Control|Kaseya|N-able|Pulseway|Action1|MeshAgent|Mesh Agent|DWService|Getscreen|AweSun|ToDesk|Sunlogin'
    $found = New-Object System.Collections.Generic.List[string]
    try {
        $keys = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*', 'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*', 'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*'
        Get-ItemProperty $keys -ErrorAction SilentlyContinue | Where-Object { $_.DisplayName -match $pat } | ForEach-Object { $found.Add($_.DisplayName.Trim() + ' [installed]') }
        Get-Service -ErrorAction SilentlyContinue | Where-Object { $_.DisplayName -match $pat -or $_.Name -match $pat } | ForEach-Object { $found.Add($_.DisplayName + ' [service, ' + $_.Status + ']') }
        Get-Process -ErrorAction SilentlyContinue | Where-Object { $_.ProcessName -match $pat } | Select-Object -ExpandProperty ProcessName -Unique | ForEach-Object { $found.Add($_ + ' [running process]') }
        $R.security.remoteAccessApps = @($found | Sort-Object -Unique)
    } catch { Add-Note 'security.remoteAccessApps' ('scan failed - ' + $_.Exception.Message) }

    $R.security.remoteDesktopEnabled = Val 'security.remoteDesktopEnabled' {
        [bool]((Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\Terminal Server' -ErrorAction Stop).fDenyTSConnections -eq 0)
    } 'Terminal Server registry key unreadable'

    $R.security.uacEnabled = Val 'security.uacEnabled' {
        [bool]((Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\System' -ErrorAction Stop).EnableLUA -ne 0)
    } 'Policies\System registry key unreadable'

    $R.security.biosPasswordSet = Val 'security.biosPasswordSet' {
        if (-not $script:isLenovo) { return $null }
        $s = Get-CimInstance -Namespace root/wmi -ClassName Lenovo_BiosPasswordSettings -ErrorAction Stop | Select-Object -First 1
        if ($s) { [bool]([int]$s.PasswordState -ne 0) } else { $null }
    } 'Lenovo_BiosPasswordSettings unavailable (not a Lenovo, or WMI BIOS interface missing)'

    $R.security.computrace = Val 'security.computrace' {
        if (-not $script:isLenovo) { return $null }
        $s = @(Get-CimInstance -Namespace root/wmi -ClassName Lenovo_BiosSetting -ErrorAction Stop | Where-Object { $_.CurrentSetting -match 'Absolute|Computrace' }) | Select-Object -First 1
        if ($s) { ($s.CurrentSetting -split ',', 2)[1] } else { $null }
    } 'this BIOS lists no Absolute/Computrace setting through Lenovo_BiosSetting, so the BIOS state is not readable'
    $R.security.computraceAgentFilePresent = Val 'security.computraceAgentFilePresent' {
        [bool]((Test-Path "$env:windir\System32\rpcnet.exe") -or (Test-Path "$env:windir\SysWOW64\rpcnet.exe") -or (Test-Path "$env:windir\System32\rpcnetp.exe") -or (Test-Path "$env:windir\SysWOW64\rpcnetp.exe"))
    } 'file check failed'
}

Section 'stability' {
    $now   = Get-Date
    $start = $now.AddDays(-30)
    $oldest = Get-WinEvent -LogName System -Oldest -MaxEvents 1
    $cov = ($now - $oldest.TimeCreated).TotalDays
    $R.stability.logCoverageDays = [math]::Round($cov, 1)
    $R.stability.windowDays      = [math]::Round([math]::Min($cov, 30), 1)
    $R.stability.windowStart     = D $(if ($cov -lt 30) { $oldest.TimeCreated } else { $start })

    $kp = @(Get-Ev @{ LogName = 'System'; ProviderName = 'Microsoft-Windows-Kernel-Power'; Id = 41; StartTime = $start })
    $bc = @(Get-Ev @{ LogName = 'System'; ProviderName = 'Microsoft-Windows-WER-SystemErrorReporting'; Id = 1001; StartTime = $start })
    $dk = @(Get-Ev @{ LogName = 'System'; ProviderName = 'disk'; Id = 7, 11, 15, 51, 52, 153; StartTime = $start })
    $nt = @(Get-Ev @{ LogName = 'System'; ProviderName = 'Ntfs'; Id = 55, 140; StartTime = $start })
    $wh = @(Get-Ev @{ LogName = 'System'; ProviderName = 'Microsoft-Windows-WHEA-Logger'; StartTime = $start })
    $R.stability.unexpectedShutdowns = $kp.Count
    $R.stability.blueScreens = $bc.Count
    $R.stability.diskErrors  = $dk.Count + $nt.Count
    $R.stability.wheaErrors  = $wh.Count
    $by = [ordered]@{}
    foreach ($g in ($wh | Group-Object Id | Sort-Object Name)) { $by[[string]$g.Name] = $g.Count }
    $R.stability.wheaByEventId = $by
    if ($kp.Count) { $R.stability.lastUnexpectedShutdown = D (($kp | Sort-Object TimeCreated -Descending | Select-Object -First 1).TimeCreated) }
    else { Add-Note 'stability.lastUnexpectedShutdown' 'no Kernel-Power 41 events in the window (count is 0)' }
    if ($bc.Count) { $R.stability.lastBlueScreen = D (($bc | Sort-Object TimeCreated -Descending | Select-Object -First 1).TimeCreated) }
    else { Add-Note 'stability.lastBlueScreen' 'no BugCheck 1001 events in the window (count is 0)' }
}

function Find-Nulls($obj, [string]$path) {
    if ($null -eq $obj) {
        if (-not $script:Noted.Contains($path)) {
            $top = ($path -split '[\.\[]')[0]
            if ($path -match 'volumes\[\d+\]\.label') { Add-Note $path 'volume has no label' }
            elseif ($path -match 'allMonitors\[\d+\]\.modelName') { Add-Note $path 'EDID has no monitor-name descriptor' }
            elseif ($script:Failed.ContainsKey($top)) { Add-Note $path ('not collected because section "' + $top + '" aborted: ' + $script:Failed[$top]) }
            else { Add-Note $path 'no source returned a value' }
        }
        return
    }
    if ($obj -is [System.Collections.IDictionary]) {
        foreach ($k in @($obj.Keys)) { Find-Nulls $obj[$k] ($(if ($path) { "$path.$k" } else { [string]$k })) }
    }
    elseif ($obj -is [System.Collections.IEnumerable] -and $obj -isnot [string]) {
        $i = 0; foreach ($e in $obj) { Find-Nulls $e "$path[$i]"; $i++ }
    }
}
$R.meta.durationSeconds = [math]::Round($clock.Elapsed.TotalSeconds, 1)
foreach ($k in @($R.Keys)) { if ($k -ne 'notes') { Find-Nulls $R[$k] $k } }
$R.notes = $script:Notes.ToArray()

$json = $R | ConvertTo-Json -Depth 8
[IO.File]::WriteAllText($outFile, $json, (New-Object Text.UTF8Encoding($false)))
Write-Host ('Wrote ' + $outFile + ' (' + $R.meta.durationSeconds + ' s, admin=' + $R.meta.admin + ', ' + $R.notes.Count + ' notes)')
