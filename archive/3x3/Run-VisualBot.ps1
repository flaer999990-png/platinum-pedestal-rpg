param(
    [ValidateRange(1,10)][int]$Seeds=3,
    [int]$SeedBase=2000,
    [ValidateSet('steady','precise','late')][string[]]$Profiles=@('steady','precise','late'),
    [ValidateRange(0,2)][int[]]$Encounters=@(0,1,2)
)
$ErrorActionPreference='Stop'
$projectRoot=$PSScriptRoot
$engine='D:\Чат GPT\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64.exe'
$taskTemp=Join-Path $projectRoot '.tmp'
$reportRoot=Join-Path $projectRoot 'output\test-bot'
New-Item -ItemType Directory -Force -Path $taskTemp,$reportRoot | Out-Null
$previous=@{}
foreach($name in @('APPDATA','LOCALAPPDATA','TEMP','TMP')){
    $previous[$name]=[Environment]::GetEnvironmentVariable($name,'Process')
    [Environment]::SetEnvironmentVariable($name,$taskTemp,'Process')
}
$results=[System.Collections.Generic.List[object]]::new()
$cancelled=$false
try {
    $consoleEngine=Join-Path (Split-Path -Parent $engine) 'Godot_v4.7.2-stable_win64_console.exe'
    & $consoleEngine --headless --path $projectRoot --editor --import --quit --log-file (Join-Path $taskTemp 'bot-import.log')
    if($LASTEXITCODE -ne 0){throw 'Подготовка ресурсов тестбота не пройдена'}
    if(Select-String -LiteralPath (Join-Path $taskTemp 'bot-import.log') -Pattern 'SCRIPT ERROR:|^ERROR:' -Quiet){throw 'В ресурсах обнаружены ошибки Godot'}
    foreach($encounter in $Encounters){
        foreach($profile in $Profiles){
            for($iteration=1;$iteration -le $Seeds;$iteration++){
                $seedNumber=$SeedBase+100*$encounter+$iteration
                $jsonPath=Join-Path $reportRoot "$profile-$seedNumber.json"
                $logPath=Join-Path $taskTemp "bot-$profile-$seedNumber.log"
                $runStarted=Get-Date
                $arguments=@('--path','.', '--log-file', ".tmp/bot-$profile-$seedNumber.log",'--','--visual-bot',"--profile=$profile","--seed=$seedNumber","--encounter=$encounter")
                $process=Start-Process -FilePath $engine -WorkingDirectory $projectRoot -ArgumentList $arguments -PassThru
                $reason='external_timeout'
                while(-not $process.HasExited -and ((Get-Date)-$runStarted).TotalSeconds -lt 195){
                    if(Test-Path -LiteralPath $jsonPath){
                        $candidate=Get-Item -LiteralPath $jsonPath
                        if($candidate.LastWriteTime -ge $runStarted){
                            try {
                                $run=Get-Content -Raw -LiteralPath $jsonPath | ConvertFrom-Json
                                if($run.reason -eq 'stopped_by_user'){$cancelled=$true;break}
                            } catch {}
                        }
                    }
                    Start-Sleep -Milliseconds 250
                    $process.Refresh()
                }
                if($cancelled){Write-Output 'Тестбот остановлен пользователем. Окно оставлено для ручной игры.';break}
                if(-not $process.HasExited){
                    # Only the exact process created for this test can be terminated.
                    Stop-Process -Id $process.Id
                    $results.Add([pscustomobject]@{encounter=$encounter;profile=$profile;seed=$seedNumber;reason=$reason;duration=195;checks_observer=@();actions=@();observer_winner=-1;observer_rounds=0;mean_capture_ms=0;observer_log=@()})
                } elseif((Test-Path -LiteralPath $jsonPath) -and (Get-Item -LiteralPath $jsonPath).LastWriteTime -ge $runStarted){
                    $run=Get-Content -Raw -LiteralPath $jsonPath | ConvertFrom-Json
                    $results.Add($run)
                    Write-Output ("БОТ бой={0} профиль={1} seed={2} итог={3} секунд={4:N1} проверок={5}" -f $encounter,$profile,$seedNumber,$run.reason,$run.duration,$run.checks_observer.Count)
                } else {
                    $results.Add([pscustomobject]@{encounter=$encounter;profile=$profile;seed=$seedNumber;reason='process_failed';duration=((Get-Date)-$runStarted).TotalSeconds;checks_observer=@();actions=@();observer_winner=-1;observer_rounds=0;mean_capture_ms=0;observer_log=@()})
                }
            }
            if($cancelled){break}
        }
        if($cancelled){break}
    }
} finally {
    foreach($name in $previous.Keys){[Environment]::SetEnvironmentVariable($name,$previous[$name],'Process')}
    $results | ConvertTo-Json -Depth 20 | Set-Content -LiteralPath (Join-Path $reportRoot 'batch-results.json') -Encoding utf8
    $lines=[System.Collections.Generic.List[string]]::new()
    $lines.Add('# Визуальный тестбот - результаты')
    $lines.Add('')
    $lines.Add('Наблюдение: пиксели отрисованного окна 1600x900. Фиксированная калибровка интерфейса; без чтения модели и часов для решений. Результаты модели записывает отдельный наблюдатель после событий. Это проверка распознавания и механики, не оценка удовольствия человеком.')
    $lines.Add('')
    $lines.Add('| Бой | Профиль | Seed | Исход | Секунд | Раундов | Проверок | Плохо | Хорошо | Отлично |')
    $lines.Add('| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |')
    foreach($run in $results){
        $poor=@($run.checks_observer | Where-Object {$_.grade -eq 0}).Count
        $good=@($run.checks_observer | Where-Object {$_.grade -eq 1}).Count
        $great=@($run.checks_observer | Where-Object {$_.grade -eq 2}).Count
        $lines.Add("| $($run.encounter) | $($run.profile) | $($run.seed) | $($run.reason) | $([math]::Round($run.duration,1)) | $($run.observer_rounds) | $($run.checks_observer.Count) | $poor | $good | $great |")
    }
    $lines.Add('')
    $lines.Add('Профили: steady реагирует на видимую жёлтую зону через 25-60 мс; precise на зелёную через 0-15 мс; late на жёлтую через 120-220 мс и иногда пропускает ввод. Это заданные условия, не модели человеческого опыта. Seed воспроизводит решения и задержки, но GPU и кадры могут менять фактический результат.')
    $lines.Add('')
    $lines.Add('Детальные JSON содержат наблюдения, нажатия, уверенность распознавания, среднее время чтения кадра, оценки, HP оставшихся бойцов и журнал. Исход определяется по изображению надписи; observer_winner позволяет независимо проверить распознавание.')
    $lines | Set-Content -LiteralPath (Join-Path $reportRoot 'REPORT.md') -Encoding utf8
}
