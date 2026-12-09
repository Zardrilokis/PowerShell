function Set-TBLogConfig {
    <#
    .SYNOPSIS
        Modifie à chaud la configuration de journalisation de la session courante.

    .DESCRIPTION
        Ajuste les seuils console / fichier, le dossier de logs ou l'activation de l'écriture
        fichier, sans réinitialiser la session (le SessionId est conservé). Typiquement :
        passer la console en Debug le temps de diagnostiquer un problème.
        La modification ne concerne que la session ; pour la rendre permanente, la mettre
        dans un fichier de configuration (voir Initialize-TBToolbox -ConfigPath).

    .PARAMETER ConsoleLevel
        Seuil d'affichage console : Debug, Verbose, Info, Warning, Error, Critical ou None.
        Exemple : -ConsoleLevel Debug

    .PARAMETER FileLevel
        Seuil d'écriture fichier : Debug, Verbose, Info, Warning, Error, Critical ou None.
        Exemple : -FileLevel Verbose

    .PARAMETER Path
        Nouveau dossier de logs (créé s'il n'existe pas). Exemple : -Path 'D:\Logs\Toolbox'

    .PARAMETER Enabled
        Active ($true) ou désactive ($false) l'écriture fichier. Exemple : -Enabled $false

    .PARAMETER PassThru
        Renvoie la configuration de journalisation résultante. Exemple : -PassThru

    .EXAMPLE
        Set-TBLogConfig -ConsoleLevel Debug

        Affiche tous les messages dans la console pour déboguer.

    .EXAMPLE
        Set-TBLogConfig -FileLevel Verbose -Path 'D:\Logs\Toolbox' -PassThru

        Écrit davantage de détails dans un autre dossier et affiche la configuration obtenue.

    .EXAMPLE
        Set-TBLogConfig -Enabled $false

        Coupe l'écriture des fichiers de log (la console reste active).

    .OUTPUTS
        Aucune par défaut ; objet de configuration de journalisation avec -PassThru.

    .NOTES
        Dépendances
          Consomme :
            - Write-TBLog : trace la nouvelle configuration (niveau Info, composant Logging).
    #>
    [CmdletBinding(SupportsShouldProcess)]
    [OutputType([pscustomobject])]
    param(
        [Parameter()]
        [ValidateSet('Debug', 'Verbose', 'Info', 'Warning', 'Error', 'Critical', 'None')]
        [string]$ConsoleLevel,

        [Parameter()]
        [ValidateSet('Debug', 'Verbose', 'Info', 'Warning', 'Error', 'Critical', 'None')]
        [string]$FileLevel,

        [Parameter()]
        [ValidateNotNullOrEmpty()]
        [string]$Path,

        [Parameter()]
        [bool]$Enabled,

        [Parameter()]
        [switch]$PassThru
    )

    if ($null -eq $script:TBContext) {
        throw "La Toolbox n'est pas initialisée. Exécutez Initialize-TBToolbox."
    }
    $logging = $script:TBContext.Logging

    if ($PSCmdlet.ShouldProcess('Configuration de journalisation de la session', 'Modifier')) {
        if ($PSBoundParameters.ContainsKey('ConsoleLevel')) { $logging.ConsoleLevel = $ConsoleLevel }
        if ($PSBoundParameters.ContainsKey('FileLevel')) { $logging.FileLevel = $FileLevel }
        if ($PSBoundParameters.ContainsKey('Path')) {
            if (-not (Test-Path -LiteralPath $Path)) {
                $null = New-Item -Path $Path -ItemType Directory -Force -ErrorAction Stop
            }
            $logging.Path = $Path
        }
        if ($PSBoundParameters.ContainsKey('Enabled')) { $logging.Enabled = $Enabled }

        Write-TBLog -Message 'Configuration de journalisation modifiée' -Level Info -Component 'Logging' -Data @{
            ConsoleLevel = $logging.ConsoleLevel
            FileLevel    = $logging.FileLevel
            Path         = $logging.Path
            Enabled      = $logging.Enabled
        }
    }

    if ($PassThru) {
        return $logging
    }
}
