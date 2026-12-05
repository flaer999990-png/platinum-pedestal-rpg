param(
    [switch]$Verify,
    [switch]$TestBot
)

$ErrorActionPreference = 'Stop'
if (-not $Verify -and $TestBot) { throw 'Визуальный тестбот относился к архивной боевой системе 3×3. Для поля на 20 клеток требуется отдельная адаптация.' }
$projectRoot = $PSScriptRoot
$engineRoot = 'D:\Чат GPT\Godot_v4.7.2-stable_win64.exe'
$engineName = if ($Verify) { 'Godot_v4.7.2-stable_win64_console.exe' } else { 'Godot_v4.7.2-stable_win64.exe' }
$enginePath = Join-Path $engineRoot $engineName
$projectErrorPattern = 'SCRIPT ERROR:|^ERROR:(?! Failed to read the root certificate store\.)'
if (-not (Test-Path -LiteralPath $enginePath -PathType Leaf)) {
    throw "Godot не найден: $enginePath"
}
$taskTemp = Join-Path $projectRoot '.tmp'
New-Item -ItemType Directory -Force -Path $taskTemp | Out-Null
# These changes apply only to this launch and its child process.
$previousEnvironment = @{}
foreach ($key in @('APPDATA', 'LOCALAPPDATA', 'TEMP', 'TMP')) {
    $previousEnvironment[$key] = [Environment]::GetEnvironmentVariable($key, 'Process')
    [Environment]::SetEnvironmentVariable($key, $taskTemp, 'Process')
}
Push-Location -LiteralPath $projectRoot
try {
    if ($Verify) {
        & $enginePath --headless --path . --editor --import --quit --log-file .tmp/import.log
        if ($LASTEXITCODE -ne 0) { throw 'Проверка импорта завершилась с ошибкой.' }
        if (Select-String -LiteralPath .tmp/import.log -Pattern $projectErrorPattern -Quiet) { throw 'Импорт содержит ошибки Godot.' }
        foreach ($suite in @('formation_rules_tests', 'enemy_contact_tests', 'formation_timing_tests', 'formation_ui_tests', 'formation_presentation_tests', 'formation_cycle_regressions', 'formation_stress_tests', 'formation_playthrough_tests')) {
            $suiteLog = ".tmp/$suite.log"
            & $enginePath --headless --path . --script "res://tests/$suite.gd" --log-file $suiteLog
            if ($LASTEXITCODE -ne 0 -or (Select-String -LiteralPath $suiteLog -Pattern $projectErrorPattern -Quiet)) {
                throw "Проверка модели строя завершилась с ошибкой ($suite)."
            }
        }
    } else {
        # A source archive has no .godot cache; import before the first playable run.
        $consolePath = Join-Path $engineRoot 'Godot_v4.7.2-stable_win64_console.exe'
        & $consolePath --headless --path . --editor --import --quit --log-file .tmp/import.log
        if ($LASTEXITCODE -ne 0) { throw 'Подготовка игровых ресурсов завершилась с ошибкой.' }
        if (Select-String -LiteralPath .tmp/import.log -Pattern $projectErrorPattern -Quiet) { throw 'Подготовка ресурсов содержит ошибки Godot.' }
        $gameArgs = @('--path', '.', '--log-file', '.tmp/game.log', 'res://scenes/formation_battle.tscn')
        Start-Process -FilePath $enginePath -WorkingDirectory $projectRoot -ArgumentList $gameArgs | Out-Null
    }
} finally {
    Pop-Location
    foreach ($key in $previousEnvironment.Keys) {
        [Environment]::SetEnvironmentVariable($key, $previousEnvironment[$key], 'Process')
    }
}
