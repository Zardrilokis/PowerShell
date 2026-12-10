function Get-TBLogLevelValue {
    <#
    .SYNOPSIS
        Convertit un niveau de log textuel en valeur numérique comparable.

    .DESCRIPTION
        Ordre des niveaux : Debug (0) < Verbose (1) < Info (2) < Warning (3) < Error (4)
        < Critical (5). 'None' (100) sert de seuil pour ne rien afficher / écrire.
        Une entrée est émise si sa valeur est supérieure ou égale à celle du seuil configuré.

    .PARAMETER Level
        Niveau à convertir. Exemple : 'Warning' (renvoie 3).

    .EXAMPLE
        Get-TBLogLevelValue -Level 'Warning'

        Renvoie 3.

    .OUTPUTS
        System.Int32

    .NOTES
        Dépendances
          Consomme :
            - (aucune)
    #>
    [CmdletBinding()]
    [OutputType([int])]
    param(
        [Parameter(Mandatory, Position = 0)]
        [ValidateSet('Debug', 'Verbose', 'Info', 'Warning', 'Error', 'Critical', 'None')]
        [string]$Level
    )

    switch ($Level) {
        'Debug' { 0 }
        'Verbose' { 1 }
        'Info' { 2 }
        'Warning' { 3 }
        'Error' { 4 }
        'Critical' { 5 }
        'None' { 100 }
    }
}
