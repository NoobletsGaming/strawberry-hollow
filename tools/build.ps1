<#
.SYNOPSIS
Build Chibi for Windows and Android using the project's Godot export presets.

.EXAMPLE
.\tools\build.ps1

.EXAMPLE
.\tools\build.ps1 -Target Android -GodotPath 'C:\Tools\Godot\Godot_console.exe'

.EXAMPLE
.\tools\build.ps1 -Target WindowsDebug -GodotPath 'C:\Tools\Godot\Godot_console.exe'

.NOTES
Install the export templates for your Godot version. Android also requires Python 3.12,
zstandard==0.26.0, Java, the Android SDK, and a debug keystore. See tools/compact/README.md
for SDK and signing environment variables.
#>
[CmdletBinding()]
param(
    [ValidateSet('All', 'Windows', 'WindowsDebug', 'Android')]
    [string]$Target = 'All',

    [string]$GodotPath = $env:GODOT_PATH
)

$ErrorActionPreference = 'Stop'
$projectRoot = Split-Path -Parent $PSScriptRoot

if (-not $GodotPath) {
    $command = Get-Command godot, godot4 -CommandType Application -ErrorAction SilentlyContinue |
        Select-Object -First 1
    if ($command) {
        $GodotPath = $command.Source
    } elseif ($env:USERPROFILE) {
        $godotFolder = Join-Path $env:USERPROFILE 'Downloads/Godot'
        $download = Get-ChildItem -LiteralPath $godotFolder -Filter 'Godot_*_console.exe' -File -ErrorAction SilentlyContinue |
            Sort-Object LastWriteTime -Descending | Select-Object -First 1
        if ($download) {
            $GodotPath = $download.FullName
        }
    }
}
if (-not $GodotPath -or -not (Test-Path -LiteralPath $GodotPath -PathType Leaf)) {
    throw 'Godot editor executable not found. Pass -GodotPath or set GODOT_PATH to its full path.'
}
$GodotPath = (Resolve-Path -LiteralPath $GodotPath).ProviderPath
if ($GodotPath -like '*.exe' -and $GodotPath -notlike '*_console.exe') {
    $consolePath = [IO.Path]::ChangeExtension($GodotPath, $null) + '_console.exe'
    if (Test-Path -LiteralPath $consolePath -PathType Leaf) {
        $GodotPath = $consolePath
    }
}

$exports = @(
    @{ Target = 'Windows'; Preset = 'Windows Desktop'; Mode = '--export-release'; Folder = 'windows'; File = 'Chibi.exe' }
    @{ Target = 'WindowsDebug'; Preset = 'Windows Desktop'; Mode = '--export-debug'; Folder = 'windows-debug'; File = 'Chibi.exe' }
    @{ Target = 'Android'; Preset = 'Android'; Mode = '--export-debug'; Folder = 'android'; File = 'Chibi.apk' }
) | Where-Object { ($Target -eq 'All' -and $_.Target -ne 'WindowsDebug') -or $Target -eq $_.Target }

function Get-GitBuildState {
    $state = @{
        git_revision = $null
        git_worktree_dirty = $null
    }
    $gitCommand = Get-Command git, git.exe -CommandType Application -ErrorAction SilentlyContinue |
        Select-Object -First 1
    if (-not $gitCommand) {
        return $state
    }

    try {
        $revisionLines = @(& $gitCommand.Source -C $projectRoot rev-parse HEAD 2>$null)
        if ($LASTEXITCODE -eq 0) {
            $revision = ($revisionLines -join "`n").Trim()
            if ($revision) {
                $state.git_revision = $revision
            }
        }
    } catch {
        # Build identity is optional when Git cannot inspect this checkout.
    }

    try {
        $statusLines = @(& $gitCommand.Source -C $projectRoot status --porcelain --untracked-files=normal 2>$null)
        if ($LASTEXITCODE -eq 0) {
            $state.git_worktree_dirty = $statusLines.Count -gt 0
        }
    } catch {
        # Keep the status unknown if Git is unavailable or the folder is not a worktree.
    }

    return $state
}

function Get-PathEntry {
    param(
        [Parameter(Mandatory = $true)]
        [string]$LiteralPath
    )

    try {
        return Get-Item -LiteralPath $LiteralPath -Force -ErrorAction Stop
    } catch {
        if ($_.CategoryInfo.Category -eq [System.Management.Automation.ErrorCategory]::ObjectNotFound) {
            return $null
        }
        throw
    }
}

function Get-GodotVersion {
    try {
        $versionLines = @(& $GodotPath --version 2>$null)
        if ($LASTEXITCODE -eq 0) {
            $version = ($versionLines -join "`n").Trim()
            if ($version) {
                return $version
            }
        }
    } catch {
        # The export itself remains authoritative; a missing version string is reported as unknown.
    }
    return 'unknown'
}

function Write-BuildInfo {
    param(
        [Parameter(Mandatory = $true)]
        [string]$OutputFolder,

        [Parameter(Mandatory = $true)]
        [string]$Target,

        [Parameter(Mandatory = $true)]
        [ValidateSet('release', 'debug')]
        [string]$ExportMode
    )

    $gitState = Get-GitBuildState
    $buildInfo = [ordered]@{
        schema_version = 1
        target = $Target
        preset = 'Windows Desktop'
        export_mode = $ExportMode
        built_at_utc = [DateTime]::UtcNow.ToString('o', [Globalization.CultureInfo]::InvariantCulture)
        godot_version = Get-GodotVersion
        git_revision = $gitState.git_revision
        git_worktree_dirty = $gitState.git_worktree_dirty
    }
    $json = ConvertTo-Json -InputObject $buildInfo -Depth 4
    $metadataPath = Join-Path $OutputFolder 'build_info.json'
    $utf8WithoutBom = New-Object System.Text.UTF8Encoding -ArgumentList $false
    [IO.File]::WriteAllText($metadataPath, $json + [Environment]::NewLine, $utf8WithoutBom)
}

$buildRoot = Join-Path $projectRoot 'builds'
$null = New-Item -Path $buildRoot -ItemType Directory -Force
$buildRoot = (Resolve-Path -LiteralPath $buildRoot).ProviderPath
$ignorePath = Join-Path $buildRoot '.gdignore'
if (-not (Test-Path -LiteralPath $ignorePath)) {
    $null = New-Item -Path $ignorePath -ItemType File
}

$lockPath = Join-Path $buildRoot '.build.lock'
try {
    $lock = [IO.File]::Open($lockPath, 'OpenOrCreate', 'ReadWrite', 'None')
} catch {
    throw "Could not lock $buildRoot. Close other build processes and check directory access. $_"
}

$stageName = '.stage-' + [guid]::NewGuid().ToString('N')
$staging = Join-Path $buildRoot $stageName
$keepStage = $false
try {
    foreach ($export in $exports) {
        $stagedFolder = Join-Path $staging $export.Folder
        $null = New-Item -Path $stagedFolder -ItemType Directory -Force
        $stagedFile = Join-Path $stagedFolder $export.File

        Write-Host "Exporting $($export.Target)..."
        if ($export.Target -eq 'Android') {
            & python -B (Join-Path $projectRoot 'tools/compact/build.py') --godot $GodotPath --output $stagedFile
        } else {
            & $GodotPath --headless --path $projectRoot $($export.Mode) $($export.Preset) $stagedFile
        }
        if ($LASTEXITCODE -ne 0 -or -not (Test-Path -LiteralPath $stagedFile -PathType Leaf)) {
            throw "$($export.Target) export failed. Check the build output, export templates, and platform settings."
        }
        if ($export.Target -eq 'Windows' -and
                -not (Test-Path -LiteralPath (Join-Path $stagedFolder 'Chibi.pck') -PathType Leaf)) {
            throw 'Windows export did not produce Chibi.pck.'
        }
        if ($export.Target -eq 'WindowsDebug' -and
                -not (Test-Path -LiteralPath (Join-Path $stagedFolder 'Chibi.pck') -PathType Leaf)) {
            throw 'Windows debug export did not produce Chibi.pck.'
        }
        if ($export.Target -eq 'Windows' -or $export.Target -eq 'WindowsDebug') {
            $buildTarget = if ($export.Target -eq 'WindowsDebug') { 'windows-debug' } else { 'windows' }
            $exportMode = if ($export.Target -eq 'WindowsDebug') { 'debug' } else { 'release' }
            Write-BuildInfo -OutputFolder $stagedFolder -Target $buildTarget -ExportMode $exportMode
        }
    }

    # Publish complete directories so Windows sidecar files stay with the executable.
    foreach ($export in $exports) {
        $published = Join-Path $buildRoot $export.Folder
        $previous = Join-Path $staging ('previous-' + $export.Folder)
        if ($export.Target -eq 'WindowsDebug') {
            $publishedEntry = Get-PathEntry -LiteralPath $published
            if ($publishedEntry -and
                    ($publishedEntry.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
                throw "Refusing to replace a linked Windows debug output folder: $published"
            }
            if ($publishedEntry) {
                [IO.Directory]::Move($published, $previous)
            }
        } elseif (Test-Path -LiteralPath $published) {
            [IO.Directory]::Move($published, $previous)
        }

        $reportsMoved = $false
        $previousReports = Join-Path $previous 'bug-reports'
        $stagedReports = Join-Path (Join-Path $staging $export.Folder) 'bug-reports'
        try {
            if ($export.Target -eq 'WindowsDebug') {
                $previousReportsEntry = Get-PathEntry -LiteralPath $previousReports
                if ($previousReportsEntry) {
                    if (-not $previousReportsEntry.PSIsContainer) {
                        throw "Existing debug bug-reports path is not a folder: $previousReports"
                    }
                    [IO.Directory]::Move($previousReports, $stagedReports)
                    $reportsMoved = $true
                }
            }

            [IO.Directory]::Move((Join-Path $staging $export.Folder), $published)
        } catch {
            $publishFailure = $_
            $rollbackFailed = $false
            if ($reportsMoved) {
                try {
                    [IO.Directory]::Move($stagedReports, $previousReports)
                } catch {
                    $rollbackFailed = $true
                    Write-Warning "Could not restore existing reports to the previous build. Reports remain at $stagedReports."
                }
            }
            try {
                if (Get-PathEntry -LiteralPath $previous) {
                    [IO.Directory]::Move($previous, $published)
                }
            } catch {
                $rollbackFailed = $true
                Write-Warning "Could not restore the previous build. It remains at $previous."
            }
            if ($rollbackFailed) {
                $keepStage = $true
            }
            throw $publishFailure
        }
        Write-Host "Built $(Join-Path $published $export.File)"
    }
} finally {
    try {
        if (-not $keepStage -and (Test-Path -LiteralPath $staging -PathType Container)) {
            $resolvedStage = Get-Item -LiteralPath $staging -Force
            if (-not $resolvedStage.LinkType -and $resolvedStage.Parent.FullName -eq $buildRoot -and
                    $resolvedStage.Name -eq $stageName) {
                Remove-Item -LiteralPath $resolvedStage.FullName -Recurse -Force
            }
        }
    } finally {
        $lock.Dispose()
    }
}
