function Invoke-TBDataQuery {
    <#
    .SYNOPSIS
        Exécute une requête de lecture réelle, ou renvoie les données factices en mode Démo / Formation.

    .DESCRIPTION
        Point de passage unique des fonctions métier pour LIRE des données. Selon le mode du
        contexte :
          - Normal          : exécute LiveScript (Get-MgUser, Get-Mailbox, Get-AzResource...) ;
          - Demo / Training : n'exécute PAS LiveScript et renvoie le jeu factice Dataset via
                              Get-TBDemoData.
        Ainsi, toute fonction métier écrite avec Invoke-TBDataQuery fonctionne automatiquement
        en mode démo et en mode formation, sans connexion au tenant du client.

    .PARAMETER Dataset
        Nom du jeu de données factices correspondant (fichier Data\Demo\<Dataset>.json).
        Convention : <Domaine>.<Objet>. Exemple : -Dataset 'EntraID.Users'

    .PARAMETER LiveScript
        Bloc de script exécuté en mode Normal pour obtenir les vraies données.
        Exemple : -LiveScript { Get-MgUser -All -Property DisplayName, UserPrincipalName }

    .PARAMETER ArgumentList
        Arguments positionnels transmis à LiveScript (récupérés via param() ou $args).
        Exemple : -ArgumentList 'contoso.com'

    .EXAMPLE
        Invoke-TBDataQuery -Dataset 'EntraID.Users' -LiveScript { Get-MgUser -All }

        En mode Normal : appelle Microsoft Graph. En mode Demo : renvoie les utilisateurs factices.

    .EXAMPLE
        Invoke-TBDataQuery -Dataset 'ExchangeOnline.Mailboxes' -LiveScript { param($domain) Get-Mailbox -ResultSize Unlimited | Where-Object PrimarySmtpAddress -like "*@$domain" } -ArgumentList 'contoso.com'

        Passe le domaine en argument au bloc de script réel.

    .OUTPUTS
        System.Object

    .NOTES
        Dépendances
          Consomme :
            - Get-TBDemoData : fournit le jeu factice en mode Demo / Training.
            - Write-TBLog : trace la source utilisée (niveau Debug, composant DataQuery).
    #>
    [CmdletBinding()]
    [OutputType([object])]
    param(
        [Parameter(Mandatory)]
        [ValidatePattern('^[\w\.-]+$')]
        [string]$Dataset,

        [Parameter(Mandatory)]
        [scriptblock]$LiveScript,

        [Parameter()]
        [object[]]$ArgumentList
    )

    $mode = $script:TBContext.Mode
    if ($mode -eq 'Demo' -or $mode -eq 'Training') {
        Write-TBLog -Message "Lecture du jeu factice '$Dataset' (mode $mode)" -Level Debug -Component 'DataQuery'
        Get-TBDemoData -Dataset $Dataset
        return
    }

    Write-TBLog -Message "Requête réelle pour '$Dataset'" -Level Debug -Component 'DataQuery'
    if ($ArgumentList) {
        & $LiveScript @ArgumentList
    }
    else {
        & $LiveScript
    }
}
