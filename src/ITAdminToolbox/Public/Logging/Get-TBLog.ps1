function Get-TBLog {
    <#
    .SYNOPSIS
        Lit et filtre les logs de la Toolbox (niveau, composant, fonction, session, période, texte).

    .DESCRIPTION
        Relit les fichiers ITAdminToolbox_*.jsonl écrits par Write-TBLog et renvoie des objets
        ITAdminToolbox.LogEntry filtrés. Les filtres se combinent (ET logique).
        Les lignes illisibles sont ignorées (signalées en Verbose). Les fichiers sont ouverts
        en lecture partagée : on peut lire les logs pendant qu'une autre session écrit.

    .PARAMETER Path
        Dossier de logs ou fichier .jsonl précis. Défaut : dossier de logs du contexte courant.
        Exemple : -Path 'C:\Clients\Contoso\Logs'

    .PARAMETER Level
        Ne garde que les niveaux listés (correspondance exacte).
        Exemple : -Level Error, Critical

    .PARAMETER MinimumLevel
        Ne garde que les entrées de ce niveau ou plus grave.
        Exemple : -MinimumLevel Warning (renvoie Warning, Error et Critical)

    .PARAMETER Component
        Composant(s), jokers acceptés. Exemple : -Component 'Exchange*', 'EntraID'

    .PARAMETER FunctionName
        Fonction(s) émettrice(s), jokers acceptés. Exemple : -FunctionName 'Invoke-TBChange'

    .PARAMETER SessionId
        Identifiant de session (voir Get-TBContext). Exemple : -SessionId '3f9a1c2b7d4e'

    .PARAMETER Mode
        Mode au moment de l'écriture : Normal, Demo ou Training. Exemple : -Mode Training

    .PARAMETER Since
        Entrées postérieures ou égales à cette date. Exemple : -Since (Get-Date).AddHours(-2)

    .PARAMETER Until
        Entrées antérieures ou égales à cette date. Exemple : -Until '2026-12-09 18:00'

    .PARAMETER Pattern
        Expression régulière recherchée dans le message (insensible à la casse).
        Exemple : -Pattern 'licence|license'

    .PARAMETER Last
        Ne renvoie que les N dernières entrées après filtrage. Exemple : -Last 20

    .EXAMPLE
        Get-TBLog -Last 20

        Les 20 dernières entrées du dossier de logs courant.

    .EXAMPLE
        Get-TBLog -MinimumLevel Warning -Since (Get-Date).AddHours(-2)

        Avertissements et erreurs des deux dernières heures.

    .EXAMPLE
        Get-TBLog -Path 'C:\Clients\Contoso\Logs' -Component 'Exchange*', 'EntraID' -Level Error, Critical

        Erreurs Exchange et Entra ID dans les logs du client Contoso.

    .EXAMPLE
        Get-TBLog -SessionId (Get-TBContext -Property SessionId) -FunctionName 'Invoke-TBChange'

        Toutes les modifications de la session en cours.

    .EXAMPLE
        Get-TBLog -Mode Training -Pattern 'exercice' -Until '2026-12-09 18:00'

        Entrées de formation contenant « exercice », jusqu'au 9 décembre 2026 18 h.

    .OUTPUTS
        ITAdminToolbox.LogEntry

    .NOTES
        Dépendances
          Consomme :
            - Get-TBLogLevelValue : évalue le filtre MinimumLevel.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Position = 0)]
        [string]$Path,

        [Parameter()]
        [ValidateSet('Debug', 'Verbose', 'Info', 'Warning', 'Error', 'Critical')]
        [string[]]$Level,

        [Parameter()]
        [ValidateSet('Debug', 'Verbose', 'Info', 'Warning', 'Error', 'Critical')]
        [string]$MinimumLevel,

        [Parameter()]
        [string[]]$Component,

        [Parameter()]
        [string[]]$FunctionName,

        [Parameter()]
        [string]$SessionId,

        [Parameter()]
        [ValidateSet('Normal', 'Demo', 'Training')]
        [string]$Mode,

        [Parameter()]
        [datetime]$Since,

        [Parameter()]
        [datetime]$Until,

        [Parameter()]
        [string]$Pattern,

        [Parameter()]
        [ValidateRange(1, 2147483647)]
        [int]$Last
    )

    if (-not $Path) {
        $Path = $script:TBContext.Logging.Path
    }
    if (-not $Path -or -not (Test-Path -LiteralPath $Path)) {
        Write-Warning "Aucun log trouvé : chemin '$Path' inexistant."
        return
    }

    if (Test-Path -LiteralPath $Path -PathType Container) {
        $files = @(Get-ChildItem -LiteralPath $Path -Filter 'ITAdminToolbox_*.jsonl' -File | Sort-Object -Property Name)
    }
    else {
        $files = @(Get-Item -LiteralPath $Path)
    }

    $minimumValue = -1
    if ($MinimumLevel) { $minimumValue = Get-TBLogLevelValue -Level $MinimumLevel }

    # Lecture tolérante d'une propriété (anciennes entrées sans certains champs, StrictMode).
    $read = {
        param($object, $name)
        $prop = $object.PSObject.Properties[$name]
        if ($prop) { $prop.Value } else { $null }
    }

    $results = New-Object -TypeName System.Collections.Generic.List[object]

    foreach ($file in $files) {
        $stream = New-Object -TypeName System.IO.FileStream -ArgumentList $file.FullName, 'Open', 'Read', 'ReadWrite'
        $reader = New-Object -TypeName System.IO.StreamReader -ArgumentList $stream, ([System.Text.Encoding]::UTF8)
        $lineNumber = 0
        try {
            while ($null -ne ($line = $reader.ReadLine())) {
                $lineNumber++
                if ([string]::IsNullOrWhiteSpace($line)) { continue }
                try {
                    $raw = ConvertFrom-Json -InputObject $line -ErrorAction Stop
                }
                catch {
                    Write-Verbose "Ligne $lineNumber ignorée dans $($file.Name) : JSON invalide."
                    continue
                }

                $entryLevel = [string](& $read $raw 'Level')
                $timestampValue = & $read $raw 'Timestamp'
                $timestamp = $null
                if ($timestampValue -is [datetime]) { $timestamp = $timestampValue }
                elseif ($timestampValue) { $timestamp = [datetime]::Parse([string]$timestampValue, [System.Globalization.CultureInfo]::InvariantCulture) }

                if ($Level -and $Level -notcontains $entryLevel) { continue }
                if ($minimumValue -ge 0) {
                    if ($entryLevel -notin @('Debug', 'Verbose', 'Info', 'Warning', 'Error', 'Critical')) { continue }
                    if ((Get-TBLogLevelValue -Level $entryLevel) -lt $minimumValue) { continue }
                }
                $entryComponent = [string](& $read $raw 'Component')
                if ($Component -and -not ($Component | Where-Object { $entryComponent -like $_ })) { continue }
                $entryFunction = [string](& $read $raw 'Function')
                if ($FunctionName -and -not ($FunctionName | Where-Object { $entryFunction -like $_ })) { continue }
                $entrySession = [string](& $read $raw 'SessionId')
                if ($SessionId -and $entrySession -ne $SessionId) { continue }
                $entryMode = [string](& $read $raw 'Mode')
                if ($Mode -and $entryMode -ne $Mode) { continue }
                if ($PSBoundParameters.ContainsKey('Since') -and $timestamp -lt $Since) { continue }
                if ($PSBoundParameters.ContainsKey('Until') -and $timestamp -gt $Until) { continue }
                $entryMessage = [string](& $read $raw 'Message')
                if ($Pattern -and $entryMessage -notmatch $Pattern) { continue }

                $results.Add([pscustomobject]@{
                        PSTypeName = 'ITAdminToolbox.LogEntry'
                        Timestamp  = $timestamp
                        Level      = $entryLevel
                        Component  = $entryComponent
                        Function   = $entryFunction
                        Location   = [string](& $read $raw 'Location')
                        Message    = $entryMessage
                        SessionId  = $entrySession
                        Mode       = $entryMode
                        Data       = & $read $raw 'Data'
                        Error      = & $read $raw 'Error'
                        File       = $file.Name
                    })
            }
        }
        finally {
            $reader.Dispose()
            $stream.Dispose()
        }
    }

    if ($Last) {
        $results | Select-Object -Last $Last
    }
    else {
        $results
    }
}
