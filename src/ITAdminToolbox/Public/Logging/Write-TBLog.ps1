function Write-TBLog {
    <#
    .SYNOPSIS
        Écrit une entrée de log structurée (console colorée + fichier JSON Lines filtrable).

    .DESCRIPTION
        Fonction de journalisation unique de la Toolbox : toutes les fonctions l'utilisent.
        Chaque entrée contient : Timestamp (ISO 8601), Level, Component, Function (appelant
        détecté automatiquement), Location (fichier:ligne), Message, SessionId, Mode, Data
        (données complémentaires) et Error (détail d'une exception).

        Deux sorties indépendantes, chacune avec son seuil (voir Set-TBLogConfig) :
          - console : si Level >= ConsoleLevel (Warning par défaut) ;
          - fichier : si Level >= FileLevel (Info par défaut), un fichier par jour
            ITAdminToolbox_yyyyMMdd.jsonl (une ligne JSON par entrée), relu par Get-TBLog.

        La journalisation ne lève jamais d'erreur bloquante : en cas d'échec d'écriture
        (fichier verrouillé, disque plein), un avertissement est émis et le traitement continue.

    .PARAMETER Message
        Texte du message. Exemple : -Message 'Connexion à Microsoft Graph réussie'

    .PARAMETER Level
        Gravité : Debug, Verbose, Info (défaut), Warning, Error, Critical.
        Exemple : -Level Warning

    .PARAMETER Component
        Composant fonctionnel émetteur, utilisé pour filtrer (Core, Logging, EntraID,
        ExchangeOnline, Audit...). Défaut : 'General'.
        Exemple : -Component 'EntraID'

    .PARAMETER Data
        Données complémentaires sérialisées dans l'entrée (identifiants, compteurs...).
        Ne jamais y mettre de secret (mot de passe, jeton).
        Exemple : -Data @{ UserPrincipalName = 'jdupont@contoso.com'; Count = 42 }

    .PARAMETER ErrorRecord
        Erreur PowerShell à détailler (message, type d'exception, pile d'appels du script).
        Exemple : catch { Write-TBLog -Message 'Échec' -Level Error -ErrorRecord $_ }

    .PARAMETER PassThru
        Renvoie l'entrée créée (utile pour les tests ou pour l'afficher).
        Exemple : -PassThru

    .EXAMPLE
        Write-TBLog -Message 'Début de l''audit Entra ID'

        Entrée de niveau Info, composant General.

    .EXAMPLE
        Write-TBLog -Message 'Utilisateur sans licence' -Level Warning -Component 'EntraID' -Data @{ UserPrincipalName = 'jdupont@contoso.com' }

        Avertissement classé sous EntraID, avec l'UPN dans les données complémentaires.

    .EXAMPLE
        try { Get-Item 'C:\introuvable' -ErrorAction Stop } catch { Write-TBLog -Message 'Lecture impossible' -Level Error -Component 'Audit' -ErrorRecord $_ }

        Journalise l'erreur avec son type d'exception et sa pile d'appels.

    .EXAMPLE
        $entry = Write-TBLog -Message 'Test' -Level Debug -PassThru

        Renvoie l'entrée créée dans $entry.

    .OUTPUTS
        Aucune par défaut ; ITAdminToolbox.LogEntry avec -PassThru.

    .NOTES
        Dépendances
          Consomme :
            - Get-TBLogLevelValue : compare le niveau de l'entrée aux seuils console et fichier.
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingWriteHost', '', Justification = 'Affichage console coloré volontaire, sans polluer le pipeline.')]
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory, Position = 0)]
        [AllowEmptyString()]
        [string]$Message,

        [Parameter(Position = 1)]
        [ValidateSet('Debug', 'Verbose', 'Info', 'Warning', 'Error', 'Critical')]
        [string]$Level = 'Info',

        [Parameter()]
        [ValidateNotNullOrEmpty()]
        [string]$Component = 'General',

        [Parameter()]
        [hashtable]$Data,

        [Parameter()]
        [System.Management.Automation.ErrorRecord]$ErrorRecord,

        [Parameter()]
        [switch]$PassThru
    )

    $context = $script:TBContext

    # Appelant : la pile [0] est Write-TBLog, [1] est la fonction qui journalise.
    $callStack = @(Get-PSCallStack)
    $functionName = 'Console'
    $location = ''
    if ($callStack.Count -gt 1) {
        $caller = $callStack[1]
        if ($caller.FunctionName -and $caller.FunctionName -notlike '<ScriptBlock>*') {
            $functionName = $caller.FunctionName
        }
        if ($caller.ScriptName) {
            $location = '{0}:{1}' -f (Split-Path -Path $caller.ScriptName -Leaf), $caller.ScriptLineNumber
        }
    }

    $now = Get-Date
    $errorInfo = $null
    if ($ErrorRecord) {
        $errorInfo = [ordered]@{
            Message          = $ErrorRecord.Exception.Message
            Type             = $ErrorRecord.Exception.GetType().FullName
            ScriptStackTrace = $ErrorRecord.ScriptStackTrace
        }
    }

    $entry = [ordered]@{
        Timestamp = $now.ToString('o')
        Level     = $Level
        Component = $Component
        Function  = $functionName
        Location  = $location
        Message   = $Message
        SessionId = $(if ($context) { $context.SessionId } else { $null })
        Mode      = $(if ($context) { $context.Mode } else { $null })
        Data      = $Data
        Error     = $errorInfo
    }

    $levelValue = Get-TBLogLevelValue -Level $Level

    # --- Sortie console ---------------------------------------------------------------
    $consoleLevel = 'Warning'
    if ($context) { $consoleLevel = $context.Logging.ConsoleLevel }
    if ($levelValue -ge (Get-TBLogLevelValue -Level $consoleLevel)) {
        $color = switch ($Level) {
            'Debug' { 'DarkGray' }
            'Verbose' { 'Gray' }
            'Info' { 'Cyan' }
            'Warning' { 'Yellow' }
            'Error' { 'Red' }
            'Critical' { 'Magenta' }
        }
        $line = '[{0:HH:mm:ss}] [{1,-8}] [{2}] {3}' -f $now, $Level.ToUpperInvariant(), $Component, $Message
        if ($errorInfo) { $line += " | $($errorInfo.Message)" }
        Write-Host $line -ForegroundColor $color
    }

    # --- Sortie fichier (JSON Lines) -------------------------------------------------
    if ($context -and $context.Logging.Enabled -and $context.Logging.Path -and
        $levelValue -ge (Get-TBLogLevelValue -Level $context.Logging.FileLevel)) {

        $filePath = Join-Path -Path $context.Logging.Path -ChildPath ('ITAdminToolbox_{0:yyyyMMdd}.jsonl' -f $now)
        $json = ConvertTo-Json -InputObject $entry -Compress -Depth 6
        $encoding = New-Object -TypeName System.Text.UTF8Encoding -ArgumentList $false
        $written = $false
        $lastError = $null

        # Plusieurs sessions peuvent écrire dans le même fichier : on réessaie si verrouillé.
        for ($attempt = 1; $attempt -le 5 -and -not $written; $attempt++) {
            try {
                [System.IO.File]::AppendAllText($filePath, $json + [Environment]::NewLine, $encoding)
                $written = $true
            }
            catch {
                $lastError = $_
                Start-Sleep -Milliseconds (20 * $attempt)
            }
        }
        if (-not $written) {
            Write-Warning "ITAdminToolbox : écriture du log impossible dans '$filePath' : $($lastError.Exception.Message)"
        }
    }

    if ($PassThru) {
        $result = [pscustomobject]$entry
        $result.PSObject.TypeNames.Insert(0, 'ITAdminToolbox.LogEntry')
        return $result
    }
}
