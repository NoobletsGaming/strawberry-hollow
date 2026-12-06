[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [ValidateSet('ValidateInput', 'InstallGodot', 'InstallSigningKey', 'BuildAndroid', 'Package', 'Publish')]
    [string]$Mode
)

$ErrorActionPreference = 'Stop'
$projectRoot = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$expectedRepository = 'NoobletsGaming/strawberry-hollow'

function Assert-SemVer {
    param([Parameter(Mandatory = $true)][string]$Version)

    $numeric = '(?:0|[1-9][0-9]*)'
    $prereleaseIdentifier = '(?:0|[1-9][0-9]*|[0-9A-Za-z-]*[A-Za-z-][0-9A-Za-z-]*)'
    $pattern = '^v' + $numeric + '\.' + $numeric + '\.' + $numeric + '(?:-' + $prereleaseIdentifier + '(?:\.' + $prereleaseIdentifier + ')*)?$'
    if ($Version -cnotmatch $pattern) {
        throw "Version '$Version' must use SemVer vX.Y.Z with an optional valid prerelease suffix."
    }
}

function Invoke-Git {
    param([Parameter(Mandatory = $true)][string[]]$Arguments)
    $lines = @(& git -C $projectRoot @Arguments)
    if ($LASTEXITCODE -ne 0) {
        throw "git $($Arguments -join ' ') failed with exit code $LASTEXITCODE."
    }
    return ($lines -join "`n").Trim()
}

function Write-OutputValue {
    param(
        [Parameter(Mandatory = $true)][string]$Name,
        [Parameter(Mandatory = $true)][string]$Value,
        [Parameter(Mandatory = $true)][string]$Path
    )
    Add-Content -LiteralPath $Path -Value "$Name=$Value" -Encoding utf8
}

function Get-RequiredEnvironment {
    param([Parameter(Mandatory = $true)][string]$Name)
    $value = [Environment]::GetEnvironmentVariable($Name)
    if ([string]::IsNullOrWhiteSpace($value)) {
        throw "Required environment variable $Name is missing."
    }
    return $value
}

function Assert-Sha512 {
    param(
        [Parameter(Mandatory = $true)][string]$Path,
        [Parameter(Mandatory = $true)][string]$Expected
    )
    $actual = (Get-FileHash -LiteralPath $Path -Algorithm SHA512).Hash.ToLowerInvariant()
    if ($actual -cne $Expected) {
        throw "SHA-512 verification failed for $(Split-Path -Leaf $Path)."
    }
}

function Get-GodotExecutable {
    param([Parameter(Mandatory = $true)][string]$Folder)
    $candidate = Get-ChildItem -LiteralPath $Folder -File -Filter '*win64*exe' -Recurse |
        Where-Object { $_.Name -match '^Godot_v4\.7\.2-stable_win64(?:_console)?\.exe$' } |
        Sort-Object { if ($_.Name -like '*_console.exe') { 0 } else { 1 } } |
        Select-Object -First 1
    if (-not $candidate) {
        throw 'Pinned Godot archive did not contain its expected Windows x86_64 executable.'
    }
    return $candidate.FullName
}

function Get-ReleaseNames {
    $version = Get-RequiredEnvironment -Name 'RELEASE_VERSION'
    $runNumber = Get-RequiredEnvironment -Name 'RUN_NUMBER'
    return @{
        archive = "Strawberry-Hollow-$version-run$runNumber.zip"
        apk = "Strawberry-Hollow-$version-run$runNumber.apk"
    }
}

function Assert-PackageContents {
    param(
        [Parameter(Mandatory = $true)][string]$Folder,
        [Parameter(Mandatory = $true)][string]$ArchiveName,
        [Parameter(Mandatory = $true)][string]$ApkName
    )

    $archivePath = Join-Path $Folder $ArchiveName
    $apkPath = Join-Path $Folder $ApkName
    $sumsPath = Join-Path $Folder 'SHA256SUMS'
    foreach ($file in @($archivePath, $apkPath, $sumsPath)) {
        if (-not (Test-Path -LiteralPath $file -PathType Leaf)) {
            throw "Release package file is missing: $file"
        }
    }

    $expectedNames = @($ArchiveName, $ApkName)
    $sumLines = @(Get-Content -LiteralPath $sumsPath)
    if ($sumLines.Count -ne $expectedNames.Count) {
        throw 'SHA256SUMS must contain exactly the release ZIP and standalone APK.'
    }
    foreach ($fileName in $expectedNames) {
        $path = Join-Path $Folder $fileName
        $actualHash = (Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash.ToLowerInvariant()
        $matchingLine = $sumLines | Where-Object { $_ -ceq "$actualHash  $fileName" }
        if (-not $matchingLine) {
            throw "SHA256SUMS does not match $fileName."
        }
    }

    Add-Type -AssemblyName System.IO.Compression
    $zip = [System.IO.Compression.ZipFile]::OpenRead($archivePath)
    try {
        $entryNames = @($zip.Entries | ForEach-Object { $_.FullName.Replace('\', '/') })
        foreach ($required in @('Chibi.exe', 'Chibi.pck', 'build_info.json', 'libterrain.windows.release.x86_64.dll', 'release_info.json')) {
            if ($entryNames -cnotcontains $required) {
                throw "Release ZIP is missing $required."
            }
        }
        if ($entryNames -ccontains 'Chibi.apk') {
            throw 'The Android APK must remain a separate release asset outside the Windows ZIP.'
        }
        $infoEntry = $zip.GetEntry('build_info.json')
        $reader = [System.IO.StreamReader]::new($infoEntry.Open())
        try {
            $buildInfo = $reader.ReadToEnd() | ConvertFrom-Json
        } finally {
            $reader.Dispose()
        }
        if ($buildInfo.schema_version -ne 1 -or $buildInfo.target -ne 'windows' -or
            $buildInfo.preset -ne 'Windows Desktop' -or $buildInfo.export_mode -ne 'release') {
            throw 'The packaged build_info.json has unexpected schema or export metadata.'
        }
        if ($buildInfo.git_revision -cne (Get-RequiredEnvironment -Name 'GITHUB_SHA')) {
            throw 'The packaged build_info.json does not identify the workflow commit.'
        }
        if ($buildInfo.git_worktree_dirty -ne $false) {
            throw 'The release export was not built from a clean Git worktree.'
        }
        $releaseEntry = $zip.GetEntry('release_info.json')
        $reader = [System.IO.StreamReader]::new($releaseEntry.Open())
        try {
            $releaseInfo = $reader.ReadToEnd() | ConvertFrom-Json
        } finally {
            $reader.Dispose()
        }
        if ($releaseInfo.schema_version -ne 1 -or
            $releaseInfo.repository -cne $expectedRepository -or
            $releaseInfo.version -cne (Get-RequiredEnvironment -Name 'RELEASE_VERSION') -or
            $releaseInfo.tag -cne (Get-RequiredEnvironment -Name 'RELEASE_VERSION') -or
            [string]$releaseInfo.workflow_run_number -cne (Get-RequiredEnvironment -Name 'RUN_NUMBER') -or
            $releaseInfo.commit -cne (Get-RequiredEnvironment -Name 'GITHUB_SHA') -or
            [string]$releaseInfo.android_version_code -cne (Get-RequiredEnvironment -Name 'RUN_NUMBER') -or
            $releaseInfo.android_version_name -cne "$($releaseInfo.version.Substring(1))+build.$($releaseInfo.workflow_run_number)" -or
            -not $releaseInfo.android_signer_sha256) {
            throw 'The packaged release_info.json does not identify this release build.'
        }
    } finally {
        $zip.Dispose()
    }

    return @{ ArchivePath = $archivePath; ApkPath = $apkPath; SumsPath = $sumsPath }
}

switch ($Mode) {
    'ValidateInput' {
        if ((Get-RequiredEnvironment -Name 'GITHUB_REPOSITORY') -cne $expectedRepository) {
            throw "This workflow is restricted to $expectedRepository."
        }
        $eventName = Get-RequiredEnvironment -Name 'EVENT_NAME'
        if ($eventName -eq 'push') {
            $ref = Get-RequiredEnvironment -Name 'GITHUB_REF'
            $version = Get-RequiredEnvironment -Name 'GITHUB_REF_NAME'
            if (-not $ref.StartsWith('refs/tags/', [StringComparison]::Ordinal)) {
                throw 'Push-triggered builds are allowed only for version tags.'
            }
            Assert-SemVer -Version $version
            $commit = Get-RequiredEnvironment -Name 'GITHUB_SHA'
            $head = Invoke-Git -Arguments @('rev-parse', 'HEAD')
            if ($head -cne $commit) {
                throw 'The checked-out commit does not match the tagged workflow commit.'
            }
            $peeledTagCommit = Invoke-Git -Arguments @('rev-parse', "${version}^{commit}")
            if ($peeledTagCommit -cne $commit) {
                throw 'The peeled version tag does not point at the workflow commit.'
            }
            $null = Invoke-Git -Arguments @('fetch', '--no-tags', 'origin', '+refs/heads/main:refs/remotes/origin/main')
            $null = Invoke-Git -Arguments @('merge-base', '--is-ancestor', $commit, 'refs/remotes/origin/main')
            Write-OutputValue -Name 'version' -Value $version -Path (Get-RequiredEnvironment -Name 'GITHUB_OUTPUT')
            Write-OutputValue -Name 'is_release' -Value 'true' -Path (Get-RequiredEnvironment -Name 'GITHUB_OUTPUT')
        } elseif ($eventName -eq 'workflow_dispatch') {
            $version = Get-RequiredEnvironment -Name 'INPUT_VERSION'
            Assert-SemVer -Version $version
            Write-OutputValue -Name 'version' -Value $version -Path (Get-RequiredEnvironment -Name 'GITHUB_OUTPUT')
            Write-OutputValue -Name 'is_release' -Value 'false' -Path (Get-RequiredEnvironment -Name 'GITHUB_OUTPUT')
        } else {
            throw "Unsupported event: $eventName."
        }
        Write-Host "Validated $version for $eventName."
    }

    'InstallGodot' {
        $runnerTemp = Get-RequiredEnvironment -Name 'RUNNER_TEMP'
        $godotRoot = Join-Path $runnerTemp 'godot-4.7.2'
        $downloadRoot = Join-Path $runnerTemp 'godot-downloads'
        $templateInstall = Join-Path $env:APPDATA 'Godot/export_templates/4.7.2.stable'
        $null = New-Item -Path $downloadRoot -ItemType Directory -Force
        $null = New-Item -Path $templateInstall -ItemType Directory -Force
        $engineZip = Join-Path $downloadRoot 'Godot_v4.7.2-stable_win64.exe.zip'
        $templatesTpz = Join-Path $downloadRoot 'Godot_v4.7.2-stable_export_templates.tpz'
        $releaseBase = 'https://github.com/godotengine/godot-builds/releases/download/4.7.2-stable'
        & curl.exe --fail --location --retry 5 --retry-delay 3 --output $engineZip "$releaseBase/Godot_v4.7.2-stable_win64.exe.zip"
        if ($LASTEXITCODE -ne 0) { throw 'Could not download the official Godot 4.7.2 Windows archive.' }
        & curl.exe --fail --location --retry 5 --retry-delay 3 --output $templatesTpz "$releaseBase/Godot_v4.7.2-stable_export_templates.tpz"
        if ($LASTEXITCODE -ne 0) { throw 'Could not download the official Godot 4.7.2 export templates.' }
        Assert-Sha512 -Path $engineZip -Expected '83decd58fdf67b9d657958a1ae6bf1929c20785315a81effe245874cdc57acb709bf868e00778a96984338c1b29dafdb453c6847747694621c6ecf5da2259993'
        Assert-Sha512 -Path $templatesTpz -Expected 'ca4d71c4d7b81dfc15d1a98baa07534aa95b03fdda78a0075b06672e1648d2e5f40980c9adc28d23e1b92e732ee7bf3461997aa804af74ec2fcd7a93ccb84079'
        if (Test-Path -LiteralPath $godotRoot) { Remove-Item -LiteralPath $godotRoot -Recurse -Force }
        $null = New-Item -Path $godotRoot -ItemType Directory -Force
        Expand-Archive -LiteralPath $engineZip -DestinationPath $godotRoot -Force
        $godotPath = Get-GodotExecutable -Folder $godotRoot

        Add-Type -AssemblyName System.IO.Compression
        $extractRoot = Join-Path $runnerTemp 'godot-template-extract'
        if (Test-Path -LiteralPath $extractRoot) { Remove-Item -LiteralPath $extractRoot -Recurse -Force }
        $null = New-Item -Path $extractRoot -ItemType Directory -Force
        [System.IO.Compression.ZipFile]::ExtractToDirectory($templatesTpz, $extractRoot)
        $payload = Join-Path $extractRoot 'templates'
        if (-not (Test-Path -LiteralPath $payload -PathType Container)) { $payload = $extractRoot }
        Get-ChildItem -LiteralPath $payload -Force | ForEach-Object {
            Move-Item -LiteralPath $_.FullName -Destination $templateInstall -Force
        }
        $installedVersion = ((& $godotPath --version) -join "`n").Trim()
        if ($LASTEXITCODE -ne 0 -or $installedVersion -notmatch '^4\.7\.2\.stable') {
            throw 'The installed Godot executable did not report version 4.7.2.stable.'
        }
        Write-OutputValue -Name 'godot_path' -Value $godotPath -Path (Get-RequiredEnvironment -Name 'GITHUB_OUTPUT')
        Write-Host "Installed Godot 4.7.2 and templates at $templateInstall."
    }

    'InstallSigningKey' {
        $encoded = Get-RequiredEnvironment -Name 'ANDROID_DEBUG_KEYSTORE_BASE64'
        $alias = Get-RequiredEnvironment -Name 'ANDROID_DEBUG_KEYSTORE_USER'
        $password = Get-RequiredEnvironment -Name 'ANDROID_DEBUG_KEYSTORE_PASSWORD'
        try { $bytes = [Convert]::FromBase64String($encoded) } catch { throw 'ANDROID_DEBUG_KEYSTORE_BASE64 is not valid base64.' }
        if ($bytes.Length -lt 128) { throw 'The supplied Android debug keystore is unexpectedly small.' }
        $keyPath = Join-Path (Get-RequiredEnvironment -Name 'RUNNER_TEMP') 'strawberry-hollow-ci-debug.keystore'
        [IO.File]::WriteAllBytes($keyPath, $bytes)
        $keytool = Get-Command keytool.exe -ErrorAction SilentlyContinue
        if (-not $keytool) { throw 'keytool.exe was not found after installing Java 17.' }
        & $keytool.Source -list -keystore $keyPath -storepass $password -alias $alias *> $null
        if ($LASTEXITCODE -ne 0) { throw 'The Android debug keystore password or alias is invalid.' }
        $certificatePath = Join-Path (Get-RequiredEnvironment -Name 'RUNNER_TEMP') 'strawberry-hollow-ci-debug.cer'
        & $keytool.Source -exportcert -keystore $keyPath -storepass $password -alias $alias -file $certificatePath *> $null
        if ($LASTEXITCODE -ne 0 -or -not (Test-Path -LiteralPath $certificatePath -PathType Leaf)) {
            throw 'Could not export the public certificate for the CI Android debug key.'
        }
        $certificateHash = (Get-FileHash -LiteralPath $certificatePath -Algorithm SHA256).Hash.ToLowerInvariant()
        $certificateText = @(& $keytool.Source -printcert -file $certificatePath)
        $certificateOwner = ($certificateText | Where-Object { $_ -match '^Owner:' } | Select-Object -First 1).Trim()
        if (-not $certificateOwner) { throw 'Could not read the Android debug certificate subject.' }
        @(
            "GODOT_ANDROID_KEYSTORE_DEBUG_PATH=$keyPath"
            "GODOT_ANDROID_KEYSTORE_DEBUG_USER=$alias"
            "GODOT_ANDROID_KEYSTORE_DEBUG_PASSWORD=$password"
            "GODOT_ANDROID_KEYSTORE_DEBUG_CERT_SHA256=$certificateHash"
            "GODOT_ANDROID_KEYSTORE_DEBUG_CERT_OWNER=$($certificateOwner -replace '^Owner:\s*', '')"
        ) | Add-Content -LiteralPath (Get-RequiredEnvironment -Name 'GITHUB_ENV') -Encoding utf8
        Write-Host "Installed the dedicated CI debug signing key. Public certificate $certificateOwner; SHA-256 $certificateHash."
    }

    'BuildAndroid' {
        $version = Get-RequiredEnvironment -Name 'RELEASE_VERSION'
        Assert-SemVer -Version $version
        $runNumber = [long](Get-RequiredEnvironment -Name 'RUN_NUMBER')
        if ($runNumber -lt 1 -or $runNumber -gt 2100000000) {
            throw 'The GitHub Actions run number is outside the Android versionCode range.'
        }
        $godotPath = Get-RequiredEnvironment -Name 'GODOT_PATH'
        $presetPath = Join-Path $projectRoot 'export_presets.cfg'
        $originalBytes = [IO.File]::ReadAllBytes($presetPath)
        $originalText = [Text.Encoding]::UTF8.GetString($originalBytes)
        $newline = if ($originalText.Contains("`r`n")) { "`r`n" } else { "`n" }
        $header = '[preset.1.options]'
        $headerStart = $originalText.IndexOf($header, [StringComparison]::Ordinal)
        if ($headerStart -lt 0) { throw 'Could not find the Android preset options block.' }
        $bodyStart = $headerStart + $header.Length
        $tail = $originalText.Substring($bodyStart)
        $nextSection = [regex]::Match($tail, '(?m)^\[preset\.[^\r\n]+\]')
        $bodyLength = if ($nextSection.Success) { $nextSection.Index } else { $tail.Length }
        $body = $tail.Substring(0, $bodyLength)
        $hasTrailingNewline = $body.EndsWith("`n", [StringComparison]::Ordinal)
        $lines = [System.Collections.Generic.List[string]]::new()
        foreach ($line in ($body -split "\r?\n")) {
            if (-not ($hasTrailingNewline -and $line -eq '' -and $lines.Count -gt 0)) { $lines.Add($line) }
        }
        $codeIndex = -1
        $nameIndex = -1
        for ($index = 0; $index -lt $lines.Count; $index++) {
            if ($lines[$index] -match '^\s*version/code\s*=') {
                $lines[$index] = "version/code=$runNumber"
                $codeIndex = $index
            } elseif ($lines[$index] -match '^\s*version/name\s*=') {
                $lines[$index] = "version/name=`"$($version.Substring(1))+build.$runNumber`""
                $nameIndex = $index
            }
        }
        if ($codeIndex -lt 0) { throw 'Could not find Android version/code in the checked-in preset.' }
        if ($nameIndex -lt 0) {
            $lines.Insert($codeIndex + 1, "version/name=`"$($version.Substring(1))+build.$runNumber`"")
        }
        $replacementBody = [string]::Join($newline, $lines)
        if ($hasTrailingNewline) { $replacementBody += $newline }
        $modified = $originalText.Substring(0, $bodyStart) + $replacementBody + $tail.Substring($bodyLength)
        try {
            [IO.File]::WriteAllText($presetPath, $modified, [System.Text.UTF8Encoding]::new($false))
            & (Join-Path $projectRoot 'tools/build.ps1') -Target Android -GodotPath $godotPath
            if (-not $?) { throw 'Android build script did not complete successfully.' }
        } finally {
            [IO.File]::WriteAllBytes($presetPath, $originalBytes)
        }
        Write-Host "Stamped Android version $($version.Substring(1))+build.$runNumber (versionCode $runNumber) and restored the checked-in preset."
    }

    'Package' {
        $version = Get-RequiredEnvironment -Name 'RELEASE_VERSION'
        Assert-SemVer -Version $version
        $runNumber = Get-RequiredEnvironment -Name 'RUN_NUMBER'
        $runAttempt = Get-RequiredEnvironment -Name 'RUN_ATTEMPT'
        $commit = Get-RequiredEnvironment -Name 'GITHUB_SHA'
        $godotPath = Get-RequiredEnvironment -Name 'GODOT_PATH'
        $godotVersion = ((& $godotPath --version) -join "`n").Trim()
        if ($LASTEXITCODE -ne 0 -or $godotVersion -notmatch '^4\.7\.2\.stable') {
            throw "Expected Godot 4.7.2.stable, got '$godotVersion'."
        }

        $buildRoot = Join-Path $projectRoot 'builds'
        $windowsRoot = Join-Path $buildRoot 'windows'
        $androidRoot = Join-Path $buildRoot 'android'
        $windowsExe = Join-Path $windowsRoot 'Chibi.exe'
        $windowsPck = Join-Path $windowsRoot 'Chibi.pck'
        $buildInfoPath = Join-Path $windowsRoot 'build_info.json'
        $apkSource = Join-Path $androidRoot 'Chibi.apk'
        foreach ($path in @($windowsExe, $windowsPck, $buildInfoPath, $apkSource)) {
            if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { throw "Expected build output is missing: $path" }
        }
        $buildInfo = Get-Content -LiteralPath $buildInfoPath -Raw | ConvertFrom-Json
        if ($buildInfo.schema_version -ne 1 -or $buildInfo.target -ne 'windows' -or
            $buildInfo.preset -ne 'Windows Desktop' -or $buildInfo.export_mode -ne 'release' -or
            $buildInfo.godot_version -notmatch '^4\.7\.2\.stable' -or $buildInfo.git_revision -cne $commit -or
            $buildInfo.git_worktree_dirty -ne $false) {
            throw 'Windows build_info.json failed its release metadata checks.'
        }
        if ((Get-Item -LiteralPath $windowsExe).Length -le 0 -or (Get-Item -LiteralPath $windowsPck).Length -le 0) {
            throw 'Windows release executable or PCK is empty.'
        }
        $exeStream = [IO.File]::OpenRead($windowsExe)
        try {
            $magic = [byte[]]::new(2)
            if ($exeStream.Read($magic, 0, 2) -ne 2 -or $magic[0] -ne 0x4D -or $magic[1] -ne 0x5A) {
                throw 'Windows release executable does not have a valid MZ header.'
            }
        } finally { $exeStream.Dispose() }

        $sdkRoot = if ($env:ANDROID_HOME) { $env:ANDROID_HOME } else { $env:ANDROID_SDK_ROOT }
        if (-not $sdkRoot) { throw 'Android SDK path was not configured by setup-android.' }
        $buildTools = Join-Path $sdkRoot 'build-tools/36.0.0'
        $signer = Join-Path $buildTools 'apksigner.bat'
        if (-not (Test-Path -LiteralPath $signer -PathType Leaf)) {
            throw 'Android build tools 36.0.0 apksigner is missing.'
        }
        $signatureOutput = @(& $signer verify --print-certs $apkSource)
        if ($LASTEXITCODE -ne 0) { throw 'Android APK signature verification failed.' }
        $fingerprint = [regex]::Match(($signatureOutput -join "`n"), '(?im)^Signer #1 certificate SHA-256 digest:\s*(?<hash>[\da-f:]+)\s*$')
        if (-not $fingerprint.Success) {
            throw "apksigner did not report the APK certificate fingerprint: $($signatureOutput -join ' ')"
        }
        $apkCertificateHash = $fingerprint.Groups['hash'].Value.Replace(':', '').ToLowerInvariant()
        $expectedCertificateHash = Get-RequiredEnvironment -Name 'GODOT_ANDROID_KEYSTORE_DEBUG_CERT_SHA256'
        if ($apkCertificateHash -cne $expectedCertificateHash) {
            throw 'The Android APK was not signed by the configured persistent CI debug keystore.'
        }
        Write-Host "Verified Android signer: $($env:GODOT_ANDROID_KEYSTORE_DEBUG_CERT_OWNER), SHA-256 $apkCertificateHash."
        Add-Type -AssemblyName System.IO.Compression
        $apk = [System.IO.Compression.ZipFile]::OpenRead($apkSource)
        try {
            if (-not $apk.GetEntry('AndroidManifest.xml')) { throw 'Android APK does not contain AndroidManifest.xml.' }
        } finally { $apk.Dispose() }

        $aapt = Join-Path $buildTools 'aapt2.exe'
        if (-not (Test-Path -LiteralPath $aapt -PathType Leaf)) {
            throw 'Android build tools 36.0.0 aapt2 is missing.'
        }
        $apkMetadata = @(& $aapt dump badging $apkSource)
        if ($LASTEXITCODE -ne 0) { throw 'Could not read Android APK version metadata.' }
        if (-not ($apkMetadata -match "^native-code: 'arm64-v8a'$")) {
            throw 'Android APK does not target the expected arm64-v8a ABI.'
        }
        $expectedVersionName = "$($version.Substring(1))+build.$runNumber"
        $metadataLine = $apkMetadata | Where-Object { $_ -match "^package: name='com\.strawberryhollow\.chibi'" } | Select-Object -First 1
        $escapedVersionName = [regex]::Escape($expectedVersionName)
        if (-not $metadataLine -or $metadataLine -notmatch "versionCode='$runNumber'" -or
            $metadataLine -notmatch "versionName='$escapedVersionName'") {
            throw "Android APK version metadata did not match $expectedVersionName and versionCode $runNumber."
        }

        $dist = Join-Path $buildRoot 'release'
        if (Test-Path -LiteralPath $dist) { Remove-Item -LiteralPath $dist -Recurse -Force }
        $null = New-Item -Path $dist -ItemType Directory -Force
        $names = Get-ReleaseNames
        Copy-Item -LiteralPath $apkSource -Destination (Join-Path $dist $names.apk)

        $packageRoot = Join-Path (Get-RequiredEnvironment -Name 'RUNNER_TEMP') 'strawberry-hollow-package'
        if (Test-Path -LiteralPath $packageRoot) { Remove-Item -LiteralPath $packageRoot -Recurse -Force }
        $null = New-Item -Path $packageRoot -ItemType Directory -Force
        Get-ChildItem -LiteralPath $windowsRoot -Force | Copy-Item -Destination $packageRoot -Recurse -Force
        $windowsRelativeFiles = @(Get-ChildItem -LiteralPath $windowsRoot -File -Recurse | ForEach-Object {
            [IO.Path]::GetRelativePath($windowsRoot, $_.FullName).Replace('\', '/')
        } | Sort-Object)
        $packageRelativeFiles = @(Get-ChildItem -LiteralPath $packageRoot -File -Recurse | ForEach-Object {
            [IO.Path]::GetRelativePath($packageRoot, $_.FullName).Replace('\', '/')
        } | Sort-Object)
        foreach ($relativeFile in $windowsRelativeFiles) {
            if ($packageRelativeFiles -cnotcontains $relativeFile) { throw "Windows ZIP staging omitted $relativeFile." }
        }
        $releaseInfo = [ordered]@{
            schema_version = 1
            repository = $expectedRepository
            version = $version
            tag = $version
            workflow_run_number = [long]$runNumber
            workflow_run_attempt = [int]$runAttempt
            commit = $commit
            godot_version = $godotVersion
            android_version_name = $expectedVersionName
            android_version_code = $runNumber
            android_signer_subject = $env:GODOT_ANDROID_KEYSTORE_DEBUG_CERT_OWNER
            android_signer_sha256 = $apkCertificateHash
            built_at_utc = [DateTime]::UtcNow.ToString('o', [Globalization.CultureInfo]::InvariantCulture)
        }
        $releaseInfoPath = Join-Path $packageRoot 'release_info.json'
        $utf8WithoutBom = [System.Text.UTF8Encoding]::new($false)
        [IO.File]::WriteAllText($releaseInfoPath, (ConvertTo-Json -InputObject $releaseInfo -Depth 4) + [Environment]::NewLine, $utf8WithoutBom)
        $zipPath = Join-Path $dist $names.archive
        [System.IO.Compression.ZipFile]::CreateFromDirectory($packageRoot, $zipPath, [System.IO.Compression.CompressionLevel]::Optimal, $false)
        $sumLines = foreach ($fileName in @($names.archive, $names.apk)) {
            $filePath = Join-Path $dist $fileName
            $hash = (Get-FileHash -LiteralPath $filePath -Algorithm SHA256).Hash.ToLowerInvariant()
            "$hash  $fileName"
        }
        [IO.File]::WriteAllLines((Join-Path $dist 'SHA256SUMS'), [string[]]$sumLines, $utf8WithoutBom)
        $smokeRoot = Join-Path (Get-RequiredEnvironment -Name 'RUNNER_TEMP') 'strawberry-hollow-windows-smoke'
        if (Test-Path -LiteralPath $smokeRoot) { Remove-Item -LiteralPath $smokeRoot -Recurse -Force }
        $null = New-Item -Path $smokeRoot -ItemType Directory -Force
        [System.IO.Compression.ZipFile]::ExtractToDirectory($zipPath, $smokeRoot)
        $smokeExecutable = Join-Path $smokeRoot 'Chibi.exe'
        $smokeProcess = Start-Process -FilePath $smokeExecutable -ArgumentList '--headless --quit-after 30' `
            -WorkingDirectory $smokeRoot -PassThru -WindowStyle Hidden
        try {
            if (-not $smokeProcess.WaitForExit(120000)) {
                Stop-Process -Id $smokeProcess.Id -Force -ErrorAction SilentlyContinue
                throw 'Packaged Windows build did not exit within the 120-second smoke-test limit.'
            }
            $smokeProcess.Refresh()
            if ($smokeProcess.ExitCode -ne 0) {
                throw "Packaged Windows build smoke launch exited with code $($smokeProcess.ExitCode)."
            }
        } finally {
            $smokeProcess.Refresh()
            if (-not $smokeProcess.HasExited) { Stop-Process -Id $smokeProcess.Id -Force -ErrorAction SilentlyContinue }
        }
        $null = Assert-PackageContents -Folder $dist -ArchiveName $names.archive -ApkName $names.apk
        Write-OutputValue -Name 'archive' -Value $names.archive -Path (Get-RequiredEnvironment -Name 'GITHUB_OUTPUT')
        Write-OutputValue -Name 'apk' -Value $names.apk -Path (Get-RequiredEnvironment -Name 'GITHUB_OUTPUT')
        Write-Host "Verified and packaged the complete Windows ZIP, separate Android APK, and SHA256SUMS."
    }

    'Publish' {
        if ((Get-RequiredEnvironment -Name 'GITHUB_REPOSITORY') -cne $expectedRepository) {
            throw "Publishing is restricted to $expectedRepository."
        }
        $tag = Get-RequiredEnvironment -Name 'GITHUB_REF_NAME'
        if ($tag -cne (Get-RequiredEnvironment -Name 'RELEASE_VERSION')) { throw 'Release tag and validated version differ.' }
        Assert-SemVer -Version $tag
        $commit = Get-RequiredEnvironment -Name 'GITHUB_SHA'
        $head = Invoke-Git -Arguments @('rev-parse', 'HEAD')
        if ($head -cne $commit) { throw 'Publish checkout does not match the tagged workflow commit.' }
        $peeledTagCommit = Invoke-Git -Arguments @('rev-parse', "${tag}^{commit}")
        if ($peeledTagCommit -cne $commit) { throw 'The peeled release tag does not point at the workflow commit.' }
        $names = Get-ReleaseNames
        $assets = Join-Path $projectRoot 'release-assets'
        $checked = Assert-PackageContents -Folder $assets -ArchiveName $names.archive -ApkName $names.apk
        $gh = Get-Command gh.exe, gh -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
        if (-not $gh) { throw 'GitHub CLI was not found on the Windows runner.' }
        $isPrerelease = $tag.Contains('-')
        $notesPath = Join-Path (Get-RequiredEnvironment -Name 'RUNNER_TEMP') 'release-notes.md'
        $notes = @(
            "Strawberry Hollow $tag (build $($env:RUN_NUMBER))."
            ''
            'This release includes the Windows desktop release, its build metadata, and the signed Android arm64 debug APK.'
            ''
            "Source commit: $commit"
            "Godot: 4.7.2 stable"
            ''
            'Verify downloads with SHA256SUMS.'
        ) -join "`n"
        [IO.File]::WriteAllText($notesPath, $notes + "`n", [System.Text.UTF8Encoding]::new($false))
        # gh release view also finds drafts. The REST lookup by tag only finds published releases.
        $releaseFields = 'tagName,isDraft,isPrerelease,assets'
        $releaseJsonLines = @(& $gh.Source release view $tag --json $releaseFields 2>&1)
        $releaseExit = $LASTEXITCODE
        $release = $null
        if ($releaseExit -eq 0) {
            $release = ($releaseJsonLines -join "`n") | ConvertFrom-Json
        } elseif (($releaseJsonLines -join "`n").Trim() -cne 'release not found') {
            throw "Could not inspect the release: $($releaseJsonLines -join ' ')"
        }

        $expectedAssets = @($names.archive, $names.apk, 'SHA256SUMS') | Sort-Object
        $remoteFolder = Join-Path (Get-RequiredEnvironment -Name 'RUNNER_TEMP') 'downloaded-release-assets'
        if ($release -and -not $release.isDraft) {
            if ($release.tagName -cne $tag -or [bool]$release.isPrerelease -ne $isPrerelease) {
                throw 'An already-published release exists for this tag with unexpected release state.'
            }
            $publishedNames = @($release.assets | ForEach-Object { $_.name } | Sort-Object)
            if (Compare-Object -ReferenceObject $expectedAssets -DifferenceObject $publishedNames) {
                throw 'The already-published release has unexpected assets; refusing to replace it.'
            }
            if (Test-Path -LiteralPath $remoteFolder) { Remove-Item -LiteralPath $remoteFolder -Recurse -Force }
            $null = New-Item -Path $remoteFolder -ItemType Directory -Force
            & $gh.Source release download $tag --dir $remoteFolder
            if ($LASTEXITCODE -ne 0) { throw 'Could not download existing published assets for retry verification.' }
            $null = Assert-PackageContents -Folder $remoteFolder -ArchiveName $names.archive -ApkName $names.apk
            Write-Host "Existing published release $tag has matching tag, commit, metadata, assets, and SHA-256 values; retry is complete."
            return
        }

        if ($release) {
            if ($release.tagName -cne $tag -or $release.isDraft -ne $true -or
                [bool]$release.isPrerelease -ne $isPrerelease) {
                throw 'An existing draft release does not match this tag, commit, or prerelease state.'
            }
            $draftNames = @($release.assets | ForEach-Object { $_.name } | Sort-Object)
            if (@($draftNames | Where-Object { $_ -cnotin $expectedAssets }).Count) {
                throw 'The existing draft release contains unexpected assets; refusing to modify it.'
            }
            Write-Host "Resuming partial draft release $tag."
        } else {
            $createArgs = @('release', 'create', $tag, '--draft', '--verify-tag', '--target', $commit,
                '--title', "Strawberry Hollow $tag", '--notes-file', $notesPath)
            if ($isPrerelease) { $createArgs += '--prerelease' } else { $createArgs += '--latest=false' }
            & $gh.Source @createArgs
            if ($LASTEXITCODE -ne 0) { throw 'Could not create the draft GitHub release.' }
        }

        & $gh.Source release upload $tag $checked.ArchivePath $checked.ApkPath $checked.SumsPath --clobber
        if ($LASTEXITCODE -ne 0) { throw 'Could not upload all verified release assets.' }

        $releaseJsonLines = @(& $gh.Source release view $tag --json $releaseFields 2>&1)
        if ($LASTEXITCODE -ne 0) { throw 'Could not inspect the uploaded draft release.' }
        $draft = ($releaseJsonLines -join "`n") | ConvertFrom-Json
        if ($draft.tagName -cne $tag -or $draft.isDraft -ne $true -or
            [bool]$draft.isPrerelease -ne $isPrerelease) {
            throw 'The uploaded GitHub release is not the expected draft.'
        }
        $remoteNames = @($draft.assets | ForEach-Object { $_.name } | Sort-Object)
        if (Compare-Object -ReferenceObject $expectedAssets -DifferenceObject $remoteNames) {
            throw 'Uploaded draft release asset names do not match the verified package.'
        }

        if (Test-Path -LiteralPath $remoteFolder) { Remove-Item -LiteralPath $remoteFolder -Recurse -Force }
        $null = New-Item -Path $remoteFolder -ItemType Directory -Force
        & $gh.Source release download $tag --dir $remoteFolder
        if ($LASTEXITCODE -ne 0) { throw 'Could not download the draft release assets for verification.' }
        $null = Assert-PackageContents -Folder $remoteFolder -ArchiveName $names.archive -ApkName $names.apk

        $editArgs = @('release', 'edit', $tag, '--draft=false', '--title', "Strawberry Hollow $tag", '--notes-file', $notesPath)
        if ($isPrerelease) { $editArgs += @('--prerelease', '--latest=false') } else { $editArgs += '--latest' }
        & $gh.Source @editArgs
        if ($LASTEXITCODE -ne 0) { throw 'Could not publish the verified draft release.' }
        $publishedJsonLines = @(& $gh.Source release view $tag --json $releaseFields 2>&1)
        if ($LASTEXITCODE -ne 0) { throw 'Could not verify the published GitHub release.' }
        $published = ($publishedJsonLines -join "`n") | ConvertFrom-Json
        if ($published.tagName -cne $tag -or $published.isDraft -ne $false -or
            [bool]$published.isPrerelease -ne $isPrerelease) {
            throw 'The GitHub release was not published in the expected stable or prerelease state.'
        }
        Write-Host "Published $tag with the verified Windows, Android, and SHA256SUMS assets."
    }
}
