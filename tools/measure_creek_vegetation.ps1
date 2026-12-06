param(
    [Parameter(Mandatory)][string]$Output,
    [string]$Pack,
    [string]$GodotPath = 'C:/Users/count/Downloads/Godot/Godot_v4.7.2-stable_win64_console.exe'
)

$ErrorActionPreference = 'Stop'
$godot = (Resolve-Path -LiteralPath $GodotPath).Path
$project = Split-Path -Parent $PSScriptRoot
New-Item -ItemType Directory -Path $Output -Force | Out-Null
$Output = (Resolve-Path -LiteralPath $Output).Path
$source = if ($Pack) {
    @('--main-pack', (Resolve-Path -LiteralPath $Pack).Path, '--script', (Join-Path $project 'tests/run_creek_vegetation.gd'))
} else {
    @('--path', $project, '--script', 'res://tests/run_creek_vegetation.gd')
}
$order = @('off', 'on', 'on', 'off', 'off', 'on')
Push-Location -LiteralPath $Output
try {
    for ($index = 0; $index -lt $order.Count; $index++) {
        $mode = $order[$index]
        $run = '{0:D2}-{1}' -f ($index + 1), $mode
        $folder = Join-Path $Output $run
        $log = Join-Path $Output "$run.log"
        Write-Output "START $run"
        & $godot @source --resolution 844x390 --position 40,80 --rendering-method mobile --rendering-driver vulkan --log-file $log -- "--vegetation-response=$mode" "--output=$folder" 2>&1 |
            Select-String 'Forward Mobile|SETUP|FRAME|ROUTE|RESPONSE|EXIT|ERROR'
        if ($LASTEXITCODE -ne 0 -or !(Test-Path -LiteralPath (Join-Path $folder 'frames.csv')) -or
            !(Select-String -LiteralPath $log -Pattern '^EXIT vegetation_freed=true' -Quiet)) {
            throw "Run $run failed. See $log."
        }
    }
} finally {
    Pop-Location
}
