function Get-TBADInactiveAccount {
    <#
    .SYNOPSIS
        Liste les comptes Active Directory inactifs, jamais utilisés, expirés ou sur le point d'expirer.

    .DESCRIPTION
        Audit en lecture seule (aucune modification). Pour chaque compte (utilisateur et/ou
        ordinateur), la fonction relève les constats suivants :
          - « Inactif depuis N jours »   : dernière connexion plus ancienne que -InactiveDays ;
          - « Jamais connecté »          : aucune connexion et compte créé avant -InactiveDays ;
          - « Compte expiré »            : date d'expiration dépassée (le compte reste actif) ;
          - « Expire dans N jours »      : expiration dans les -ExpiringWithinDays prochains jours ;
          - « Mot de passe expiré »      : utilisateurs uniquement.
        Seuls les comptes ayant au moins un constat sont renvoyés. Les comptes désactivés sont
        ignorés sauf avec -IncludeDisabled.

        La date de dernière connexion est LastLogonDate (attribut lastLogonTimestamp, répliqué
        entre contrôleurs mais avec un décalage pouvant aller jusqu'à 14 jours) : utilisez un
        seuil d'au moins 30 jours. Reprend et fusionne les anciens scripts de comptes externes
        inactifs, de comptes expirés et de mots de passe expirés.

    .PARAMETER ObjectType
        Types de comptes à auditer : User, Computer ou les deux. Par défaut : User.
        Exemple : -ObjectType User, Computer

    .PARAMETER InactiveDays
        Nombre de jours sans connexion au-delà duquel un compte est considéré inactif (1 à 3650).
        Par défaut : 90. Exemple : -InactiveDays 60

    .PARAMETER ExpiringWithinDays
        Fenêtre (en jours) pour signaler les comptes qui vont expirer. 0 = ne pas signaler.
        Par défaut : 14. Exemple : -ExpiringWithinDays 30

    .PARAMETER IncludeDisabled
        Inclut les comptes désactivés dans l'audit.
        Exemple : -IncludeDisabled

    .PARAMETER Server
        Contrôleur de domaine ou domaine à interroger. Vide = domaine courant.
        Exemple : -Server 'dc01.contoso.demo'

    .PARAMETER SearchBase
        OU à auditer (sous-OU comprises). Vide = tout le domaine.
        Exemple : -SearchBase 'OU=Prestataires,DC=contoso,DC=demo'

    .PARAMETER Credential
        Compte utilisé pour lire l'annuaire. Vide = compte courant.
        Exemple : -Credential (Get-Credential 'CONTOSO\audit')

    .EXAMPLE
        Get-TBADInactiveAccount

        Utilisateurs actifs sans connexion depuis 90 jours, expirés ou expirant sous 14 jours.

    .EXAMPLE
        Get-TBADInactiveAccount -ObjectType User, Computer -InactiveDays 60 -IncludeDisabled

        Utilisateurs et ordinateurs (y compris désactivés) inactifs depuis 60 jours.

    .EXAMPLE
        Get-TBADInactiveAccount -SearchBase 'OU=Prestataires,DC=contoso,DC=demo' -ExpiringWithinDays 30 -Server 'dc01.contoso.demo' -Credential (Get-Credential 'CONTOSO\audit')

        Prestataires dont le compte expire dans le mois, avec un compte d'audit dédié.

    .EXAMPLE
        Get-TBADInactiveAccount | Export-TBReport -Path '.\Rapports\comptes-inactifs.html'

        Produit le rapport HTML à remettre au client.

    .OUTPUTS
        ITAdminToolbox.ADAccountFinding

    .NOTES
        Dépendances
          Consomme :
            - Get-TBADObject : lit les utilisateurs / ordinateurs (réels ou factices).
            - Get-TBReferenceDate : date « aujourd'hui » (figée en mode démo).
            - Write-TBLog : trace le début et le résultat de l'audit (composant ActiveDirectory).
    #>
    [CmdletBinding()]
    [OutputType('ITAdminToolbox.ADAccountFinding')]
    param(
        [Parameter()]
        [ValidateSet('User', 'Computer')]
        [string[]]$ObjectType = @('User'),

        [Parameter()]
        [ValidateRange(1, 3650)]
        [int]$InactiveDays = 90,

        [Parameter()]
        [ValidateRange(0, 3650)]
        [int]$ExpiringWithinDays = 14,

        [Parameter()]
        [switch]$IncludeDisabled,

        [Parameter()]
        [string]$Server,

        [Parameter()]
        [string]$SearchBase,

        [Parameter()]
        [System.Management.Automation.PSCredential]
        [System.Management.Automation.Credential()]
        $Credential = [System.Management.Automation.PSCredential]::Empty
    )

    $now = Get-TBReferenceDate
    $threshold = $now.AddDays(-$InactiveDays)
    Write-TBLog -Message "Audit des comptes inactifs (seuil $InactiveDays jours)" -Component 'ActiveDirectory' -Data @{
        ObjectType = ($ObjectType -join ','); SearchBase = $SearchBase; IncludeDisabled = [bool]$IncludeDisabled
    }

    $found = 0
    foreach ($type in $ObjectType) {
        foreach ($account in (Get-TBADObject -ObjectType $type -Server $Server -SearchBase $SearchBase -Credential $Credential)) {
            if (-not $account.Enabled -and -not $IncludeDisabled) { continue }

            $findings = New-Object -TypeName 'System.Collections.Generic.List[string]'
            $daysInactive = $null
            if ($account.LastLogonDate) {
                $daysInactive = [int][math]::Floor(($now - $account.LastLogonDate).TotalDays)
                if ($account.LastLogonDate -lt $threshold) { $findings.Add("Inactif depuis $daysInactive jours") }
            }
            elseif ($account.WhenCreated -and $account.WhenCreated -lt $threshold) {
                $findings.Add('Jamais connecté')
            }

            $expiration = $null
            if ($type -eq 'User') {
                $expiration = $account.AccountExpirationDate
                if ($expiration) {
                    if ($expiration -le $now) {
                        $findings.Add('Compte expiré')
                    }
                    elseif ($ExpiringWithinDays -gt 0 -and $expiration -le $now.AddDays($ExpiringWithinDays)) {
                        $findings.Add("Expire dans $([int][math]::Ceiling(($expiration - $now).TotalDays)) jours")
                    }
                }
                if ($account.PasswordExpired) { $findings.Add('Mot de passe expiré') }
            }

            if ($findings.Count -eq 0) { continue }
            $found++

            $displayName = $account.Name
            if ($type -eq 'User' -and $account.DisplayName) { $displayName = $account.DisplayName }

            [pscustomobject]@{
                PSTypeName            = 'ITAdminToolbox.ADAccountFinding'
                ObjectType            = $type
                SamAccountName        = $account.SamAccountName
                Name                  = $displayName
                Enabled               = [bool]$account.Enabled
                LastLogonDate         = $account.LastLogonDate
                DaysInactive          = $daysInactive
                AccountExpirationDate = $expiration
                Findings              = ($findings -join ' ; ')
                DistinguishedName     = $account.DistinguishedName
            }
        }
    }

    Write-TBLog -Message "$found compte(s) à traiter" -Component 'ActiveDirectory'
}
