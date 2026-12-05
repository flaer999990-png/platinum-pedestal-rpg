param([switch]$Verify)
$ErrorActionPreference = 'Stop'
$projectRoot = $PSScriptRoot
$engineRoot = 'D:\Чат GPT\Godot_v4.7.2-stable_win64.exe'
$consolePath = Join-Path $engineRoot 'Godot_v4.7.2-stable_win64_console.exe'
$enginePath = Join-Path $engineRoot 'Godot_v4.7.2-stable_win64.exe'
$taskTemp = Join-Path $projectRoot '.tmp'
$projectErrorPattern = 'SCRIPT ERROR:|^ERROR:(?! Failed to read the root certificate store\.)'
New-Item -ItemType Directory -Force -Path $taskTemp | Out-Null
$previousEnvironment = @{}
foreach ($key in @('APPDATA','LOCALAPPDATA','TEMP','TMP')) {
    $previousEnvironment[$key] = [Environment]::GetEnvironmentVariable($key,'Process')
    [Environment]::SetEnvironmentVariable($key,$taskTemp,'Process')
}
Push-Location -LiteralPath $projectRoot
try {
    & $consolePath --headless --path . --editor --import --quit --log-file .tmp/prologue-import.log
    if ($LASTEXITCODE -ne 0 -or (Select-String -LiteralPath .tmp/prologue-import.log -Pattern $projectErrorPattern -Quiet)) { throw 'Ошибка подготовки ресурсов пролога.' }
    if ($Verify) {
        foreach ($suite in @('prologue_state_tests','prologue_camp_tests','prologue_battle_bridge_tests','prologue_flow_tests','prologue_pause_handoff_tests','prologue_autosave_feedback_tests')) {
            $suiteLog = ".tmp/$suite.log"
            & $consolePath --headless --path . --script "res://tests/$suite.gd" --log-file $suiteLog
            if ($LASTEXITCODE -ne 0 -or (Select-String -LiteralPath $suiteLog -Pattern $projectErrorPattern -Quiet)) { throw "Проверка пролога завершилась с ошибкой ($suite)." }
        }
        foreach ($mode in @('write','read')) {
            $suiteLog = ".tmp/prologue-process-$mode.log"
            & $consolePath --headless --path . --script res://tests/prologue_save_process_tests.gd --log-file $suiteLog -- "--$mode"
            if ($LASTEXITCODE -ne 0 -or (Select-String -LiteralPath $suiteLog -Pattern $projectErrorPattern -Quiet)) { throw "Проверка сохранения между процессами завершилась с ошибкой ($mode)." }
        }
    } else {
        $gameArgs = @('--path','.', '--log-file','.tmp/prologue-game.log','res://scenes/prologue_game.tscn')
        $process = Start-Process -FilePath $enginePath -WorkingDirectory $projectRoot -ArgumentList $gameArgs -PassThru
        Write-Output "Пролог запущен. PID: $($process.Id)"
    }
} finally {
    Pop-Location
    foreach ($key in $previousEnvironment.Keys) { [Environment]::SetEnvironmentVariable($key,$previousEnvironment[$key],'Process') }
}

