# Builds laptop-health.html from scan.json (and notes.json, if present) in one folder, then prints a short summary.
param(
    [Parameter(Mandatory = $true)][string]$Dir,
    [string]$Template,
    [string]$Browser,
    [switch]$Open
)

$ErrorActionPreference = 'Stop'
$utf8 = New-Object Text.UTF8Encoding($false)
$Dir = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Dir)
if (-not $Template) { $Template = Join-Path (Join-Path (Split-Path -Parent $PSScriptRoot) 'assets') 'template.html' }

function Read-Json([string]$Path) {
    $text = [IO.File]::ReadAllText($Path, [Text.Encoding]::UTF8).TrimStart([char]0xFEFF).Trim()
    try { $null = $text | ConvertFrom-Json } catch { throw ((Split-Path -Leaf $Path) + ' is not valid JSON: ' + $_.Exception.Message) }
    return $text.Replace('</', '<\/')
}
function Put([string]$Page, [string]$Name, [string]$Json) {
    $a = '/*__' + $Name + '__*/'
    $b = '/*__' + $Name + '_END__*/'
    $i = $Page.IndexOf($a)
    $j = $Page.IndexOf($b)
    if ($i -lt 0 -or $j -lt 0) { throw ('the template has no ' + $Name + ' marker') }
    return $Page.Substring(0, $i + $a.Length) + $Json + $Page.Substring($j)
}

$scanPath = Join-Path $Dir 'scan.json'
if (-not (Test-Path -LiteralPath $scanPath)) { throw ('scan.json was not found in ' + $Dir + '. Run scan.ps1 first.') }
$notesPath = Join-Path $Dir 'notes.json'
$notes = 'null'
if (Test-Path -LiteralPath $notesPath) { $notes = Read-Json $notesPath }

$page = [IO.File]::ReadAllText($Template, [Text.Encoding]::UTF8)
$page = Put $page 'SCAN' (Read-Json $scanPath)
$page = Put $page 'NOTES' $notes
$out = Join-Path $Dir 'laptop-health.html'
[IO.File]::WriteAllText($out, $page, $utf8)
Write-Host ('PAGE ' + $out)

$found = @()
if ($Browser) { $found += $Browser }
function Under($Base, [string]$Rel) { if ($Base) { Join-Path $Base $Rel } }
$found += @(
    (Under ${env:ProgramFiles(x86)} 'Microsoft\Edge\Application\msedge.exe'),
    (Under $env:ProgramFiles 'Microsoft\Edge\Application\msedge.exe'),
    (Under $env:ProgramFiles 'Google\Chrome\Application\chrome.exe'),
    (Under ${env:ProgramFiles(x86)} 'Google\Chrome\Application\chrome.exe'),
    (Under $env:LOCALAPPDATA 'Google\Chrome\Application\chrome.exe'),
    (Under $env:ProgramFiles 'BraveSoftware\Brave-Browser\Application\brave.exe')
)
$exe = $found | Where-Object { $_ -and (Test-Path -LiteralPath $_) } | Select-Object -First 1

$summary = $null
$why = 'no Edge or Chrome was found to read the page'
if ($exe) {
    $why = 'the browser did not return the page'
    $tmpProfile = Join-Path ([IO.Path]::GetTempPath()) ('laptop-health-' + [guid]::NewGuid().ToString('N'))
    $domFile = $tmpProfile + '.dom.txt'
    $errFile = $tmpProfile + '.err.txt'
    try {
        $url = 'file:///' + [Uri]::EscapeUriString(($out -replace '\\', '/').TrimStart('/')).Replace('#', '%23').Replace('?', '%3F')
        $q = ''
        if ($env:OS -eq 'Windows_NT') { $q = '"' }
        $list = @('--headless=new', '--disable-gpu', '--no-first-run', ('--user-data-dir=' + $q + $tmpProfile + $q), '--virtual-time-budget=4000', '--dump-dom', ($q + $url + $q))
        $proc = Start-Process -FilePath $exe -ArgumentList $list -RedirectStandardOutput $domFile -RedirectStandardError $errFile -NoNewWindow -PassThru
        if (-not $proc.WaitForExit(25000)) { try { $proc.Kill() } catch { } }
        $dom = ''
        for ($try = 0; $try -lt 40; $try++) {
            if (Test-Path -LiteralPath $domFile) {
                try {
                    $fs = [IO.File]::Open($domFile, [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]::ReadWrite)
                    try { $dom = (New-Object IO.StreamReader($fs, [Text.Encoding]::UTF8)).ReadToEnd() } finally { $fs.Dispose() }
                } catch { }
                if ($dom -match '</html>') { break }
            }
            Start-Sleep -Milliseconds 250
        }
        if ($dom -match '(?s)<script[^>]*id="lh-summary"[^>]*>(.*?)</script>') { $summary = $Matches[1] | ConvertFrom-Json }
    } catch { $why = ($_.Exception.Message -replace '\s+', ' ').Trim() }
    finally {
        foreach ($p in $domFile, $errFile) { if (Test-Path -LiteralPath $p) { Remove-Item -LiteralPath $p -Force -ErrorAction SilentlyContinue } }
        if (Test-Path -LiteralPath $tmpProfile) { Remove-Item -LiteralPath $tmpProfile -Recurse -Force -ErrorAction SilentlyContinue }
    }
}

if ($summary) {
    [IO.File]::WriteAllText((Join-Path $Dir 'summary.json'), ($summary | ConvertTo-Json -Depth 6), $utf8)
    Write-Host ('SUMMARY ' + $summary.model + ': ' + $summary.score + ' out of 100, ' + $summary.grade)
    if ($summary.made) { Write-Host ('  ' + $summary.made + ', about ' + $summary.age + ' years old') }
    foreach ($state in 'weak', 'ageing', 'healthy', 'manual', 'info') {
        $names = @($summary.parts | Where-Object { $_.state -eq $state } | ForEach-Object { $_.name + ' (' + $_.brief + ')' })
        if ($names.Count) { Write-Host ('  ' + $state.ToUpper() + ': ' + ($names -join '; ')) }
    }
} else {
    Write-Host ('SUMMARY not available: ' + $why + '. Open the page to see the result.')
}

if ($Open) { Invoke-Item -LiteralPath $out }
