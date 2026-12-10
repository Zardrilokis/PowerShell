function Get-TBReferenceDate {
    <#
    .SYNOPSIS
        Renvoie la date « maintenant » utilisée par les audits (date réelle, ou date figée en démo).

    .DESCRIPTION
        Les audits calculent des durées (jours d'inactivité, ancienneté d'un correctif, durée
        d'une session...). En mode Normal, la référence est la date du jour.
        En mode Demo / Training, la référence est la date figée Demo.ReferenceDate de la
        configuration : les jeux factices restent ainsi cohérents (mêmes anomalies, mêmes
        résultats) quelle que soit la date à laquelle la démonstration ou la formation a lieu.
        Si Demo.ReferenceDate est vide, la date du jour est utilisée dans tous les modes.

    .PARAMETER Mode
        Force le mode à prendre en compte au lieu de celui du contexte (utile pour les tests).
        Exemple : -Mode Demo

    .EXAMPLE
        Get-TBReferenceDate

        En mode Normal : la date du jour. En mode Demo : la date figée de la configuration.

    .EXAMPLE
        Get-TBReferenceDate -Mode Normal

        Renvoie toujours la date du jour.

    .OUTPUTS
        System.DateTime

    .NOTES
        Dépendances
          Consomme :
            - ConvertTo-TBDateTime : lit la date figée Demo.ReferenceDate de la configuration.
    #>
    [CmdletBinding()]
    [OutputType([datetime])]
    param(
        [Parameter()]
        [ValidateSet('Normal', 'Demo', 'Training')]
        [string]$Mode
    )

    $context = $script:TBContext
    if (-not $Mode -and $context) { $Mode = $context.Mode }

    if (($Mode -eq 'Demo' -or $Mode -eq 'Training') -and $context -and $context.Config) {
        $demoConfig = $context.Config['Demo']
        if ($demoConfig -and $demoConfig['ReferenceDate']) {
            $fixed = ConvertTo-TBDateTime -Value $demoConfig['ReferenceDate']
            if ($fixed) { return $fixed }
        }
    }
    Get-Date
}
