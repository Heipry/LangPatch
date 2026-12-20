# LangPatch 1.0
# Anade la caracteristica "lang patch" a los juegos cuyo espanol requiere un parche/descarga,
# leyendo (solo lectura) los datos de Check Localizations y usando la API oficial de Playnite.
# Solo ASCII a proposito (PowerShell 5.1 lee los .psm1 sin BOM como ANSI).

function Get-LPConfig
{
    return @{
        ClGuid   = '7ce83cfe-7894-4ad9-957d-7249c0fb3e7d'   # ID del plugin Check Localizations
        FeatName = 'lang patch'
        WorkDir  = (Join-Path $PlayniteApi.Paths.ExtensionsDataPath 'LangPatch')
    }
}

# Estados de Check Localizations: 0 Native, 1 NoNative, 2 Hackable, 3 NotApplicable, 4 Unknown
# Regla A : espanol Hackable (UI, audio o subtitulos) y ninguna fila de espanol totalmente oficial
#           (Ui y Sub Native y sin nota).
# Regla B1: nota de espanol que menciona "retail" y una descarga/archivos/conversion
#           (espanol solo en version fisica + descarga).
function Get-LPPlan
{
    $cfg = Get-LPConfig
    $dir = Join-Path $PlayniteApi.Paths.ExtensionsDataPath (Join-Path $cfg.ClGuid 'CheckLocalizations')
    if (-not (Test-Path $dir)) { return $null }

    $feat = $PlayniteApi.Database.Features | Where-Object { $_.Name -ieq $cfg.FeatName } | Select-Object -First 1

    $items   = New-Object System.Collections.Generic.List[object]
    $missing = 0
    $scanned = 0

    foreach ($f in (Get-ChildItem $dir -Filter *.json))
    {
        $scanned++
        try { $g = Get-Content $f.FullName -Raw -Encoding UTF8 | ConvertFrom-Json } catch { continue }
        if (-not $g.Items) { continue }

        $es = @($g.Items | Where-Object { $_.Language -match 'Spanish' })
        if ($es.Count -eq 0) { continue }

        $hack  = @($es | Where-Object { 2 -in @($_.Ui, $_.Audio, $_.Sub) })
        $clean = @($es | Where-Object { $_.Ui -eq 0 -and $_.Sub -eq 0 -and -not $_.Notes })
        $b1    = @($es | Where-Object { $_.Notes -match 'retail' -and $_.Notes -match 'download|language files|converted' })

        $rule = $null
        if ($hack.Count -gt 0 -and $clean.Count -eq 0) { $rule = 'A' }
        elseif ($b1.Count -gt 0)                       { $rule = 'B1' }
        if (-not $rule) { continue }

        $game = $PlayniteApi.Database.Games.Get([guid]$g.Id)
        if ($null -eq $game) { $missing++; continue }

        $already = $false
        if ($feat -and $game.FeatureIds) { $already = $game.FeatureIds.Contains($feat.Id) }

        $items.Add([pscustomobject]@{
            Rule       = $rule
            GameId     = [string]$game.Id
            Name       = $game.Name
            AlreadyHas = $already
            Notes      = (($es | Where-Object { $_.Notes } | ForEach-Object { "$($_.Language): $($_.Notes)" }) -join ' | ')
        })
    }

    return [pscustomobject]@{ Items = $items; Missing = $missing; Scanned = $scanned }
}

function Save-LPReport
{
    param($plan, $prefix)
    $cfg = Get-LPConfig
    New-Item -ItemType Directory -Force -Path $cfg.WorkDir | Out-Null
    $path = Join-Path $cfg.WorkDir ("{0}_{1}.csv" -f $prefix, (Get-Date -Format 'yyyyMMdd_HHmmss'))
    $plan.Items | Export-Csv $path -NoTypeInformation -Encoding UTF8
    return $path
}

function LangPatchDryRun
{
    param($scriptMainMenuItemActionArgs)
    $plan = Get-LPPlan
    if ($null -eq $plan)
    {
        $PlayniteApi.Dialogs.ShowErrorMessage('No encuentro la carpeta de datos de Check Localizations.', 'Lang Patch')
        return
    }
    $path  = Save-LPReport $plan 'dryrun'
    $total = $plan.Items.Count
    $new   = @($plan.Items | Where-Object { -not $_.AlreadyHas }).Count
    $a     = @($plan.Items | Where-Object { $_.Rule -eq 'A' }).Count
    $b1    = @($plan.Items | Where-Object { $_.Rule -eq 'B1' }).Count
    $msg = "SIMULACION (no se ha cambiado nada)`n`n" +
           "Archivos revisados: $($plan.Scanned)`n" +
           "Juegos que cumplen la regla: $total (regla A: $a, regla B1: $b1)`n" +
           "Recibirian la caracteristica ahora: $new`n" +
           "Ya la tienen: $($total - $new)`n" +
           "IDs sin juego en Playnite (ignorados): $($plan.Missing)`n`n" +
           "Informe: $path"
    $PlayniteApi.Dialogs.ShowMessage($msg, 'Lang Patch')
}

function LangPatchApply
{
    param($scriptMainMenuItemActionArgs)
    $cfg  = Get-LPConfig
    $plan = Get-LPPlan
    if ($null -eq $plan)
    {
        $PlayniteApi.Dialogs.ShowErrorMessage('No encuentro la carpeta de datos de Check Localizations.', 'Lang Patch')
        return
    }

    $todo = @($plan.Items | Where-Object { -not $_.AlreadyHas })
    if ($todo.Count -eq 0)
    {
        $PlayniteApi.Dialogs.ShowMessage('No hay nada que anadir: todos los juegos que cumplen la regla ya tienen la caracteristica.', 'Lang Patch')
        return
    }

    $preview = ($todo | Select-Object -First 25 | ForEach-Object { "- $($_.Name) [$($_.Rule)]" }) -join "`n"
    if ($todo.Count -gt 25) { $preview += "`n... y $($todo.Count - 25) mas (ver informe CSV)" }
    $ask = "Se anadira la caracteristica '$($cfg.FeatName)' a $($todo.Count) juegos.`n" +
           "No se modifica ninguna otra caracteristica.`n`n$preview`n`nContinuar?"
    $answer = $PlayniteApi.Dialogs.ShowMessage($ask, 'Lang Patch', [System.Windows.MessageBoxButton]::YesNo)
    if ($answer -ne [System.Windows.MessageBoxResult]::Yes) { return }

    $report = Save-LPReport $plan 'apply_plan'
    $feat   = $PlayniteApi.Database.Features.Add($cfg.FeatName)   # devuelve la existente si ya hay una con ese nombre
    $log    = Join-Path $cfg.WorkDir 'changes.csv'
    $stamp  = Get-Date -Format 'yyyy-MM-dd HH:mm:ss'
    $done   = 0
    $changes = New-Object System.Collections.Generic.List[object]

    $buffer = $PlayniteApi.Database.Games.BufferedUpdate()
    try
    {
        foreach ($t in $todo)
        {
            $game = $PlayniteApi.Database.Games.Get([guid]$t.GameId)
            if ($null -eq $game) { continue }
            if ($game.FeatureIds -and $game.FeatureIds.Contains($feat.Id)) { continue }

            $prevNames = ''
            $newList = New-Object 'System.Collections.Generic.List[guid]'
            if ($game.FeatureIds)
            {
                $newList.AddRange($game.FeatureIds)
                $prevNames = (($game.Features | ForEach-Object { $_.Name }) -join '; ')
            }
            $newList.Add($feat.Id)
            $game.FeatureIds = $newList
            $PlayniteApi.Database.Games.Update($game)
            $done++

            $changes.Add([pscustomobject]@{
                Date = $stamp; Rule = $t.Rule; GameId = $t.GameId; Name = $t.Name; PreviousFeatures = $prevNames
            })
        }
    }
    finally { $buffer.Dispose() }

    if ($changes.Count -gt 0)
    {
        $changes | Export-Csv $log -NoTypeInformation -Encoding UTF8 -Append
    }
    $PlayniteApi.Dialogs.ShowMessage("Hecho: '$($cfg.FeatName)' anadida a $done juegos.`n`nInforme del plan: $report`nRegistro de cambios: $log", 'Lang Patch')
}

function GetMainMenuItems
{
    param($getMainMenuItemsArgs)

    $dry = New-Object Playnite.SDK.Plugins.ScriptMainMenuItem
    $dry.Description  = 'Lang Patch: simulacion (no cambia nada)'
    $dry.FunctionName = 'LangPatchDryRun'
    $dry.MenuSection  = '@Lang Patch'

    $apply = New-Object Playnite.SDK.Plugins.ScriptMainMenuItem
    $apply.Description  = 'Lang Patch: aplicar caracteristica'
    $apply.FunctionName = 'LangPatchApply'
    $apply.MenuSection  = '@Lang Patch'

    return $dry, $apply
}
