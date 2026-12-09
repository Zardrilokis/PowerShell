function Get-TBTrainingScenario {
    <#
    .SYNOPSIS
        Liste les scénarios de formation disponibles.

    .DESCRIPTION
        Un scénario de formation est un fichier .psd1 dans Data\Training (ou le dossier
        Training.ScenarioPath de la configuration) qui décrit des étapes guidées : consigne,
        indice, commande de démonstration exécutée sur les données factices, explication et
        question de validation facultative. Voir docs/modes-demo-formation.md pour le format.

    .PARAMETER Id
        Identifiant du scénario, jokers acceptés. Défaut : '*' (tous).
        Exemple : -Id '01-*'

    .PARAMETER Path
        Dossier des scénarios, prioritaire sur le contexte.
        Exemple : -Path 'C:\Formation\Scenarios'

    .EXAMPLE
        Get-TBTrainingScenario

        Liste tous les scénarios (Id, Titre, Niveau, Durée, nombre d'étapes).

    .EXAMPLE
        Get-TBTrainingScenario -Id '01-*' -Path 'C:\Formation\Scenarios'

        Scénarios dont l'Id commence par 01- dans un dossier personnalisé.

    .OUTPUTS
        ITAdminToolbox.TrainingScenario

    .NOTES
        Dépendances
          Consomme :
            - Write-TBLog : signale un fichier de scénario invalide (niveau Warning, composant Training).
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Position = 0)]
        [string]$Id = '*',

        [Parameter()]
        [string]$Path
    )

    $directory = $Path
    if (-not $directory) { $directory = $script:TBContext.TrainingPath }
    if (-not (Test-Path -LiteralPath $directory -PathType Container)) {
        throw "Dossier des scénarios de formation introuvable : '$directory'."
    }

    foreach ($file in (Get-ChildItem -LiteralPath $directory -Filter '*.psd1' -File | Sort-Object -Property Name)) {
        try {
            $definition = Import-PowerShellDataFile -Path $file.FullName
        }
        catch {
            Write-TBLog -Message "Scénario illisible : $($file.Name)" -Level Warning -Component 'Training' -ErrorRecord $_
            continue
        }

        if ($definition['Id'] -notlike $Id) { continue }

        [pscustomobject]@{
            PSTypeName      = 'ITAdminToolbox.TrainingScenario'
            Id              = $definition['Id']
            Title           = $definition['Title']
            Level           = $definition['Level']
            DurationMinutes = $definition['DurationMinutes']
            StepCount       = @($definition['Steps']).Count
            Description     = $definition['Description']
            Steps           = @($definition['Steps'])
            Path            = $file.FullName
        }
    }
}
