param(
    [string]$DataDirectory = (Join-Path $env:LOCALAPPDATA 'MyYatra\demo-myyatra'),
    [string]$ImportFrom
)

$ErrorActionPreference = 'Stop'
$projectRoot = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '..\..')).Path
$dataRoot = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($DataDirectory)
if ($dataRoot.TrimEnd('\') -eq $projectRoot -or
    $dataRoot.StartsWith($projectRoot + '\', [StringComparison]::OrdinalIgnoreCase)) {
    throw 'Keep Firebase Emulator Auth and Firestore snapshots outside the Git repository.'
}

function Find-CompatibleJava {
    # Java writes -version to stderr even when it succeeds.
    $ErrorActionPreference = 'Continue'
    $candidates = @(
        if ($env:JAVA_HOME) { Join-Path $env:JAVA_HOME 'bin\java.exe' }
        (Get-Command java.exe -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1).Source
        Join-Path $env:ProgramFiles 'Android\Android Studio1\jbr\bin\java.exe'
        Join-Path $env:ProgramFiles 'Android\Android Studio\jbr\bin\java.exe'
    )
    foreach ($candidate in ($candidates | Select-Object -Unique)) {
        if (!$candidate -or !(Test-Path -LiteralPath $candidate -PathType Leaf)) { continue }
        $version = & $candidate -version 2>&1 | Out-String
        if ($LASTEXITCODE -eq 0 -and $version -match 'version\s+"(?:1\.)?(\d+)' -and [int]$Matches[1] -ge 21) {
            return @{ Executable = $candidate; Major = [int]$Matches[1] }
        }
    }
    throw 'Firebase Emulator Suite requires Java 21 or newer. Set JAVA_HOME to a supported JDK or the Android Studio jbr directory.'
}

$java = Find-CompatibleJava
$javaBin = Split-Path -Parent $java.Executable
$env:JAVA_HOME = Split-Path -Parent $javaBin
$env:Path = $javaBin + [IO.Path]::PathSeparator + $env:Path
Write-Host "Using Java $($java.Major) from $env:JAVA_HOME"

function Test-DemoSnapshot([string]$Path) {
    $metadataPath = Join-Path $Path 'firebase-export-metadata.json'
    if (!(Test-Path -LiteralPath $metadataPath -PathType Leaf)) { return $false }
    $metadata = Get-Content -LiteralPath $metadataPath -Raw | ConvertFrom-Json
    return $metadata.auth.path -and $metadata.firestore.metadata_file -and
        (Test-Path -LiteralPath (Join-Path (Join-Path $Path $metadata.auth.path) 'accounts.json') -PathType Leaf) -and
        (Test-Path -LiteralPath (Join-Path $Path $metadata.firestore.metadata_file) -PathType Leaf)
}

if ($ImportFrom) {
    $snapshot = (Resolve-Path -LiteralPath $ImportFrom).Path
    if (!(Test-DemoSnapshot $snapshot)) { throw 'Import requires a complete Auth and Firestore snapshot.' }
} elseif (Test-Path -LiteralPath $dataRoot) {
    $candidates = @(Get-ChildItem -LiteralPath $dataRoot -Directory -Filter 'session-*' | Sort-Object Name -Descending)
    if ($candidates.Count -gt 0) {
        if (!(Test-DemoSnapshot $candidates[0].FullName)) {
            throw 'The newest snapshot is incomplete. Review it and pass a known complete snapshot with -ImportFrom.'
        }
        $snapshot = $candidates[0].FullName
    }
}

$null = New-Item -ItemType Directory -Path $dataRoot -Force
$export = Join-Path $dataRoot ('session-' + [DateTime]::UtcNow.ToString('yyyyMMdd-HHmmssfff') + '-' + [Guid]::NewGuid().ToString('N'))
$firebaseArgs = @('emulators:start', '--project', 'demo-myyatra', '--only', 'auth,firestore,storage', '--export-on-exit', $export)
if ($snapshot) {
    $firebaseArgs += @('--import', $snapshot)
    Write-Host "Importing local demo snapshot: $snapshot"
} else {
    Write-Host 'Starting an empty local demo. Existing emulator exports are untouched.'
}
Write-Host "Stop with Ctrl+C and wait for the emulator export to finish: $export"
Write-Host 'Wait until Firebase reports All emulators ready with Auth on 9099 Firestore on 8080, and Storage on 9199 before running Flutter.'

Push-Location -LiteralPath $projectRoot
try {
    & firebase.cmd @firebaseArgs
    $result = $LASTEXITCODE
} finally {
    Pop-Location
}
exit $result
