function Switch-TBContextMode {
    <#
    .SYNOPSIS
        Change le mode du contexte courant sans réinitialiser la session.

    .DESCRIPTION
        Modifie uniquement la propriété Mode du contexte (Normal, Demo, Training) en conservant
        l'identifiant de session et la configuration de journalisation. Utilisé pour basculer
        temporairement en mode formation puis revenir au mode précédent.
        Renvoie le mode précédent pour permettre sa restauration.

    .PARAMETER Mode
        Mode cible : Normal (données réelles), Demo (données factices) ou Training (formation,
        données factices).
        Exemple : 'Training'

    .EXAMPLE
        $previous = Switch-TBContextMode -Mode Training

        Bascule en mode formation et mémorise le mode précédent dans $previous.

    .OUTPUTS
        System.String

    .NOTES
        Dépendances
          Consomme :
            - Write-TBLog : trace le changement de mode (niveau Debug, composant Core).
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)]
        [ValidateSet('Normal', 'Demo', 'Training')]
        [string]$Mode
    )

    $previous = $script:TBContext.Mode
    $script:TBContext.Mode = $Mode
    Write-TBLog -Message "Changement de mode : $previous -> $Mode" -Level Debug -Component 'Core'
    return $previous
}
