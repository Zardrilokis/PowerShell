# Règles PSScriptAnalyzer appliquées par build.ps1 -Task Analyze (et la CI).
@{
    Severity     = @('Error', 'Warning')
    ExcludeRules = @(
        # Outil console : l'affichage coloré passe volontairement par Write-Host
        # (justifié fonction par fonction via SuppressMessageAttribute quand c'est possible).
        'PSAvoidUsingWriteHost'
    )
    Rules        = @{
        PSUseCompatibleSyntax = @{
            Enable         = $true
            # La Toolbox doit fonctionner sous Windows PowerShell 5.1 (Exchange on-premise) et PowerShell 7.
            TargetVersions = @('5.1', '7.2')
        }
    }
}
