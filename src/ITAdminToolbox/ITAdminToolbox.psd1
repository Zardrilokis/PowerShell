@{
    # Module racine et version (SemVer). La version pilote aussi la documentation générée
    # (docs/versions/<ModuleVersion>) : l'incrémenter à chaque release.
    RootModule           = 'ITAdminToolbox.psm1'
    ModuleVersion        = '0.1.0'
    GUID                 = '6f1d7a2e-3b8c-4f5e-9a41-2c7d8e0b5f13'
    Author               = 'Thomas'
    CompanyName          = 'Zardrilokis'
    Copyright            = '(c) Zardrilokis. Licence GPL-3.0.'
    Description          = "Toolbox PowerShell d'administration et d'audit d'un écosystème client (Entra ID, Azure, Exchange on-premise / online...). Socle : journalisation filtrable, modes démo et formation, modifications avec état avant/après."

    # Compatible Windows PowerShell 5.1 (Exchange on-premise) et PowerShell 7+.
    PowerShellVersion    = '5.1'
    CompatiblePSEditions = @('Desktop', 'Core')

    FormatsToProcess     = @('ITAdminToolbox.Format.ps1xml')

    # Liste explicite (requise pour l'auto-chargement). Un test Pester vérifie qu'elle
    # correspond exactement aux fichiers du dossier Public.
    FunctionsToExport    = @(
        'Get-TBContext'
        'Initialize-TBToolbox'
        'Invoke-TBChange'
        'Invoke-TBDataQuery'
        'Get-TBDemoData'
        'Get-TBLog'
        'Set-TBLogConfig'
        'Write-TBLog'
        'Get-TBTrainingScenario'
        'Start-TBTraining'
    )
    CmdletsToExport      = @()
    VariablesToExport    = @()
    AliasesToExport      = @()

    PrivateData          = @{
        PSData = @{
            Tags         = @('Administration', 'Audit', 'EntraID', 'Azure', 'Exchange', 'Toolbox')
            LicenseUri   = 'https://github.com/Zardrilokis/PowerShell/blob/main/LICENSE'
            ProjectUri   = 'https://github.com/Zardrilokis/PowerShell'
            ReleaseNotes = 'Voir CHANGELOG.md'
        }
    }
}
