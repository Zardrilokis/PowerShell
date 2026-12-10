# Règles PSScriptAnalyzer appliquées par build.ps1 -Task Analyze (et la CI).
@{
    Severity     = @('Error', 'Warning')
    ExcludeRules = @(
        # Outil console : l'affichage coloré passe volontairement par Write-Host
        # (justifié fonction par fonction via SuppressMessageAttribute quand c'est possible).
        'PSAvoidUsingWriteHost'
    )
    # Compatibilité Windows PowerShell 5.1 / PowerShell 7 : vérifiée par l'exécution des tests
    # Pester sur les deux moteurs en CI (la règle PSUseCompatibleSyntax plante sous Linux).
}
