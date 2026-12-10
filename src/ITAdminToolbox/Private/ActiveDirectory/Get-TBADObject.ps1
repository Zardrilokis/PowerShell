function Get-TBADObject {
    <#
    .SYNOPSIS
        Lit les utilisateurs, ordinateurs ou groupes Active Directory avec un jeu de propriétés fixe.

    .DESCRIPTION
        Point d'accès unique des fonctions d'audit Active Directory. Renvoie des objets dont les
        propriétés sont TOUJOURS les mêmes, en mode réel comme en mode démo :
          - User     : SamAccountName, Name, DisplayName, UserPrincipalName, Mail, Enabled,
                       LockedOut, LastLogonDate, PasswordLastSet, PasswordExpired,
                       PasswordNeverExpires, AccountExpirationDate, WhenCreated, Description,
                       Department, Title, DistinguishedName ;
          - Computer : Name, SamAccountName, DNSHostName, Enabled, OperatingSystem,
                       OperatingSystemVersion, LastLogonDate, PasswordLastSet, WhenCreated,
                       Description, ManagedBy, DistinguishedName ;
          - Group    : Name, SamAccountName, GroupScope, GroupCategory, Description, ManagedBy,
                       Members (DN des membres directs), WhenCreated, DistinguishedName.
        Les dates sont converties en [datetime] local. En mode Normal, le module ActiveDirectory
        (RSAT) est requis ; en mode Demo / Training, les jeux ActiveDirectory.<Type>s.json sont lus.
        Le filtre -SearchBase est aussi appliqué aux données factices.

    .PARAMETER ObjectType
        Type d'objet à lire : User, Computer ou Group.
        Exemple : -ObjectType Computer

    .PARAMETER Server
        Contrôleur de domaine ou domaine à interroger. Vide = domaine de l'ordinateur courant.
        Exemple : -Server 'dc01.contoso.demo'

    .PARAMETER SearchBase
        DN de l'OU à partir de laquelle chercher (sous-OU comprises). Vide = tout le domaine.
        Exemple : -SearchBase 'OU=Paris,DC=contoso,DC=demo'

    .PARAMETER Credential
        Compte à utiliser pour interroger l'annuaire. Vide = compte courant.
        Exemple : -Credential (Get-Credential 'CONTOSO\audit')

    .EXAMPLE
        Get-TBADObject -ObjectType User

        Tous les utilisateurs du domaine courant (ou du jeu factice en mode démo).

    .EXAMPLE
        Get-TBADObject -ObjectType Computer -Server 'dc01.contoso.demo' -SearchBase 'OU=Paris,DC=contoso,DC=demo' -Credential (Get-Credential 'CONTOSO\audit')

        Ordinateurs de l'OU Paris, lus sur un contrôleur précis avec un compte d'audit.

    .OUTPUTS
        System.Management.Automation.PSCustomObject

    .NOTES
        Dépendances
          Consomme :
            - Invoke-TBDataQuery : lit l'annuaire réel ou le jeu factice ActiveDirectory.<Type>s.
            - ConvertTo-TBDateTime : uniformise les dates (texte JSON ou [datetime]).
            - Write-TBLog : trace le nombre d'objets lus (composant ActiveDirectory).
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [ValidateSet('User', 'Computer', 'Group')]
        [string]$ObjectType,

        [Parameter()]
        [string]$Server,

        [Parameter()]
        [string]$SearchBase,

        [Parameter()]
        [System.Management.Automation.PSCredential]
        [System.Management.Automation.Credential()]
        $Credential = [System.Management.Automation.PSCredential]::Empty
    )

    $properties = @{
        User     = @('SamAccountName', 'Name', 'DisplayName', 'UserPrincipalName', 'Mail', 'Enabled', 'LockedOut', 'LastLogonDate', 'PasswordLastSet', 'PasswordExpired', 'PasswordNeverExpires', 'AccountExpirationDate', 'WhenCreated', 'Description', 'Department', 'Title', 'DistinguishedName')
        Computer = @('Name', 'SamAccountName', 'DNSHostName', 'Enabled', 'OperatingSystem', 'OperatingSystemVersion', 'LastLogonDate', 'PasswordLastSet', 'WhenCreated', 'Description', 'ManagedBy', 'DistinguishedName')
        Group    = @('Name', 'SamAccountName', 'GroupScope', 'GroupCategory', 'Description', 'ManagedBy', 'Members', 'WhenCreated', 'DistinguishedName')
    }
    $dateProperties = @('LastLogonDate', 'PasswordLastSet', 'AccountExpirationDate', 'WhenCreated')

    # Requête réelle : exécutée uniquement en mode Normal (Invoke-TBDataQuery).
    $liveScript = {
        param($Type, $PropertyList, $DcServer, $Base, [System.Management.Automation.PSCredential]$Cred)
        if (-not (Get-Command -Name 'Get-ADUser' -ErrorAction SilentlyContinue)) {
            throw "Le module ActiveDirectory (RSAT) est requis en mode Normal. Installez les outils RSAT ou utilisez le mode Demo."
        }
        $query = @{ Filter = '*' }
        if ($DcServer) { $query['Server'] = $DcServer }
        if ($Base) { $query['SearchBase'] = $Base }
        if ($Cred -and $Cred -ne [System.Management.Automation.PSCredential]::Empty) { $query['Credential'] = $Cred }

        switch ($Type) {
            'User' {
                Get-ADUser @query -Properties DisplayName, Mail, LockedOut, LastLogonDate, PasswordLastSet, PasswordExpired, PasswordNeverExpires, AccountExpirationDate, WhenCreated, Description, Department, Title |
                    Select-Object -Property $PropertyList
            }
            'Computer' {
                Get-ADComputer @query -Properties DNSHostName, OperatingSystem, OperatingSystemVersion, LastLogonDate, PasswordLastSet, WhenCreated, Description, ManagedBy |
                    Select-Object -Property $PropertyList
            }
            'Group' {
                $groupProperties = @($PropertyList | Where-Object { $_ -ne 'Members' }) + @{ Name = 'Members'; Expression = { @($_.Member) } }
                Get-ADGroup @query -Properties Description, ManagedBy, Member, WhenCreated |
                    Select-Object -Property $groupProperties
            }
        }
    }

    $items = @(Invoke-TBDataQuery -Dataset "ActiveDirectory.$($ObjectType)s" -LiveScript $liveScript -ArgumentList $ObjectType, $properties[$ObjectType], $Server, $SearchBase, $Credential)

    $count = 0
    foreach ($item in $items) {
        if ($null -eq $item) { continue }
        # Filtre d'OU appliqué aussi aux données factices (sans effet en réel : déjà filtré).
        if ($SearchBase -and ($item.DistinguishedName -notlike "*,$SearchBase") -and ($item.DistinguishedName -ne $SearchBase)) {
            continue
        }
        foreach ($name in $dateProperties) {
            if ($item.PSObject.Properties[$name]) {
                $item.$name = ConvertTo-TBDateTime -Value $item.$name
            }
        }
        if ($ObjectType -eq 'Group') {
            $item.Members = @($item.Members | Where-Object { $_ })
        }
        $count++
        $item
    }

    Write-TBLog -Message "$count objet(s) $ObjectType lus" -Level Debug -Component 'ActiveDirectory' -Data @{ Server = $Server; SearchBase = $SearchBase }
}
