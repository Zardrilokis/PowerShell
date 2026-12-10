function Get-TBContext {
    <#
    .SYNOPSIS
        Renvoie le contexte courant de la Toolbox (mode, session, logs, chemins).

    .DESCRIPTION
        Permet de vérifier dans quel mode on travaille (Normal / Demo / Training) avant
        toute action, de connaître l'identifiant de session à utiliser pour filtrer les logs,
        et de retrouver le dossier des logs et des données factices.

    .PARAMETER Property
        Renvoie uniquement la valeur de la propriété demandée au lieu de l'objet complet.
        Valeurs : SessionId, Mode, StartedAt, ModuleVersion, ConfigPath, DemoDataPath,
        TrainingPath, Logging, Config.
        Exemple : -Property Mode

    .EXAMPLE
        Get-TBContext

        Affiche le contexte complet.

    .EXAMPLE
        Get-TBContext -Property Mode

        Renvoie 'Normal', 'Demo' ou 'Training'.

    .EXAMPLE
        Get-TBLog -SessionId (Get-TBContext -Property SessionId)

        Affiche uniquement les logs de la session en cours.

    .OUTPUTS
        ITAdminToolbox.Context, ou la valeur de la propriété demandée.

    .NOTES
        Dépendances
          Consomme :
            - (aucune) — lit l'état du module créé par Initialize-TBToolbox.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Position = 0)]
        [ValidateSet('SessionId', 'Mode', 'StartedAt', 'ModuleVersion', 'ConfigPath', 'DemoDataPath', 'TrainingPath', 'Logging', 'Config')]
        [string]$Property
    )

    if ($null -eq $script:TBContext) {
        throw "La Toolbox n'est pas initialisée. Exécutez Initialize-TBToolbox."
    }

    if ($Property) {
        return $script:TBContext.$Property
    }
    return $script:TBContext
}
