<#
    Fonctions communes aux tests Pester. Chargé dans BeforeAll par chaque fichier de tests :
        BeforeAll { . (Join-Path $PSScriptRoot '../TestHelpers.ps1') }
#>

# Racines du dépôt et du module, calculées depuis l'emplacement de ce fichier.
$script:RepoRoot = Split-Path -Path $PSScriptRoot -Parent
$script:ModuleRoot = Join-Path -Path $script:RepoRoot -ChildPath 'src/ITAdminToolbox'
$script:ManifestPath = Join-Path -Path $script:ModuleRoot -ChildPath 'ITAdminToolbox.psd1'

function Import-TBTestModule {
    <#
    .SYNOPSIS
        (Ré)importe le module depuis les sources et l'initialise avec des logs isolés.
    .PARAMETER LogPath
        Dossier de logs de test (généralement sous $TestDrive).
    .PARAMETER Mode
        Mode d'initialisation (Normal par défaut).
    #>
    param(
        [Parameter(Mandatory)][string]$LogPath,
        [ValidateSet('Normal', 'Demo', 'Training')][string]$Mode = 'Normal'
    )
    Import-Module -Name $script:ManifestPath -Force -ErrorAction Stop
    Initialize-TBToolbox -Mode $Mode -LogPath $LogPath
    # Les tests ne doivent pas encombrer la console.
    Set-TBLogConfig -ConsoleLevel None -FileLevel Debug
}
