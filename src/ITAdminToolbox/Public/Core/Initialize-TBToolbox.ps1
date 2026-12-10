function Initialize-TBToolbox {
    <#
    .SYNOPSIS
        Initialise (ou réinitialise) le contexte de la Toolbox : mode, configuration et logs.

    .DESCRIPTION
        Point d'entrée de la Toolbox. Appelée automatiquement à l'import du module avec la
        configuration par défaut (mode Normal), elle peut être rappelée à tout moment pour :
          - changer de mode : Normal (données réelles), Demo (données factices), Training (formation) ;
          - charger la configuration d'un client (fichier .psd1) ;
          - rediriger les logs vers un autre dossier.
        Chaque appel crée une nouvelle session (SessionId) qui est inscrite dans chaque entrée
        de log, ce qui permet de filtrer les logs d'une intervention précise avec Get-TBLog.
        Les logs expirés (RetentionDays) sont purgés à l'initialisation.

    .PARAMETER Mode
        Mode d'exécution. Si omis, la valeur General.DefaultMode de la configuration est utilisée.
          - Normal   : les fonctions métier interrogent les vrais services (Graph, Exchange...).
          - Demo     : les fonctions métier renvoient les jeux de données factices (Data\Demo).
          - Training : comme Demo, utilisé par les scénarios de formation (Start-TBTraining).
        Exemple : -Mode Demo

    .PARAMETER ConfigPath
        Chemin d'un fichier .psd1 qui surcharge la configuration par défaut (seules les clés
        présentes sont remplacées).
        Exemple : -ConfigPath 'C:\Clients\Contoso\toolbox.config.psd1'

    .PARAMETER LogPath
        Dossier des logs, prioritaire sur la configuration. Créé s'il n'existe pas.
        Exemple : -LogPath 'C:\Clients\Contoso\Logs'

    .PARAMETER PassThru
        Renvoie le contexte créé (équivalent à appeler Get-TBContext ensuite).
        Exemple : -PassThru

    .EXAMPLE
        Initialize-TBToolbox -Mode Demo

        Passe la Toolbox en mode démo : aucune connexion réelle, données factices.

    .EXAMPLE
        Initialize-TBToolbox -ConfigPath 'C:\Clients\Contoso\toolbox.config.psd1' -LogPath 'C:\Clients\Contoso\Logs'

        Charge la configuration du client Contoso et écrit les logs dans son dossier d'intervention.

    .EXAMPLE
        $ctx = Initialize-TBToolbox -Mode Normal -PassThru
        $ctx.SessionId

        Réinitialise en mode Normal et affiche l'identifiant de la nouvelle session.

    .OUTPUTS
        Aucune par défaut ; ITAdminToolbox.Context avec -PassThru.

    .NOTES
        Dépendances
          Consomme :
            - Import-TBConfig : lit la configuration par défaut et la surcharge client.
            - Remove-TBOldLog : purge les fichiers de log dépassant la rétention.
            - Write-TBLog : trace l'initialisation (niveau Debug, composant Core).
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter()]
        [ValidateSet('Normal', 'Demo', 'Training')]
        [string]$Mode,

        [Parameter()]
        [string]$ConfigPath,

        [Parameter()]
        [string]$LogPath,

        [Parameter()]
        [switch]$PassThru
    )

    $config = Import-TBConfig -Path $ConfigPath

    if (-not $Mode) {
        $Mode = $config.General.DefaultMode
    }

    # Dossier de logs : paramètre > configuration > emplacement par défaut de l'OS.
    $logDirectory = $LogPath
    if (-not $logDirectory) { $logDirectory = $config.Logging.Path }
    if (-not $logDirectory) {
        if ($env:LOCALAPPDATA) {
            $logDirectory = Join-Path -Path $env:LOCALAPPDATA -ChildPath 'ITAdminToolbox/Logs'
        }
        else {
            $logDirectory = Join-Path -Path $HOME -ChildPath '.local/share/ITAdminToolbox/Logs'
        }
    }

    $fileLogging = [bool]$config.Logging.Enabled
    if ($fileLogging -and -not (Test-Path -LiteralPath $logDirectory)) {
        try {
            $null = New-Item -Path $logDirectory -ItemType Directory -Force -ErrorAction Stop
        }
        catch {
            Write-Warning "ITAdminToolbox : impossible de créer le dossier de logs '$logDirectory'. Journalisation fichier désactivée. $($_.Exception.Message)"
            $fileLogging = $false
        }
    }

    $demoPath = $config.Demo.DataPath
    if (-not $demoPath) { $demoPath = Join-Path -Path $script:ModuleRoot -ChildPath 'Data/Demo' }
    $trainingPath = $config.Training.ScenarioPath
    if (-not $trainingPath) { $trainingPath = Join-Path -Path $script:ModuleRoot -ChildPath 'Data/Training' }

    $script:TBContext = [pscustomobject]@{
        PSTypeName    = 'ITAdminToolbox.Context'
        SessionId     = [guid]::NewGuid().ToString('N').Substring(0, 12)
        Mode          = $Mode
        StartedAt     = Get-Date
        ModuleVersion = (Get-Module -Name 'ITAdminToolbox' | Select-Object -First 1 -ExpandProperty Version)
        ConfigPath    = $ConfigPath
        DemoDataPath  = $demoPath
        TrainingPath  = $trainingPath
        Logging       = [pscustomobject]@{
            Enabled       = $fileLogging
            ConsoleLevel  = [string]$config.Logging.ConsoleLevel
            FileLevel     = [string]$config.Logging.FileLevel
            Path          = $logDirectory
            RetentionDays = [int]$config.Logging.RetentionDays
        }
        Config        = $config
    }

    if ($fileLogging) {
        Remove-TBOldLog -Path $logDirectory -RetentionDays $script:TBContext.Logging.RetentionDays
    }

    Write-TBLog -Message "Toolbox initialisée (mode $Mode)" -Level Debug -Component 'Core' -Data @{
        ConfigPath = $ConfigPath
        LogPath    = $logDirectory
    }

    if ($PassThru) {
        return $script:TBContext
    }
}
