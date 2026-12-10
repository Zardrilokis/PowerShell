function Get-TBADLockout {
    <#
    .SYNOPSIS
        Liste les comptes verrouillés et l'origine des verrouillages (poste ou serveur source).

    .DESCRIPTION
        Audit en lecture seule. Combine deux sources :
          - les comptes actuellement verrouillés (attribut LockedOut) ;
          - les événements 4740 « Un compte d'utilisateur a été verrouillé » du journal Sécurité
            de l'émulateur PDC, sur les -Hours dernières heures. Chaque événement indique le
            poste ou serveur d'où viennent les mauvais mots de passe (CallerComputerName).
        Renvoie un objet par compte : verrouillé maintenant ou non, nombre de verrouillages
        sur la période, date du dernier, liste des sources. C'est la première question à se
        poser avant de déverrouiller un compte (un téléphone ou un service avec un ancien mot
        de passe reverrouillera le compte aussitôt).

        En mode Normal, la lecture du journal Sécurité du PDC demande des droits de lecture
        des journaux (groupe « Lecteurs des journaux d'événements » ou administrateur).
        Reprend et fusionne les anciens scripts de suivi des verrouillages.

    .PARAMETER Identity
        Limite l'audit à un ou plusieurs comptes (SamAccountName). Vide = tous les comptes.
        Exemple : -Identity 'julie.martin', 'marc.bernard'

    .PARAMETER Hours
        Période d'analyse des événements, en heures (1 à 720). Par défaut : 24.
        Exemple : -Hours 72

    .PARAMETER Server
        Contrôleur de domaine ou domaine à interroger (l'émulateur PDC est déterminé
        automatiquement). Vide = domaine courant.
        Exemple : -Server 'contoso.demo'

    .PARAMETER Credential
        Compte utilisé pour lire l'annuaire et le journal Sécurité. Vide = compte courant.
        Exemple : -Credential (Get-Credential 'CONTOSO\audit')

    .EXAMPLE
        Get-TBADLockout

        Comptes verrouillés maintenant ou dans les dernières 24 heures, avec leurs sources.

    .EXAMPLE
        Get-TBADLockout -Identity 'julie.martin' -Hours 72

        Historique de verrouillage de Julie Martin sur 3 jours.

    .EXAMPLE
        Get-TBADLockout -Server 'contoso.demo' -Credential (Get-Credential 'CONTOSO\audit') | Export-TBReport -Path '.\verrouillages.csv'

        Exporte les verrouillages du domaine en CSV avec un compte d'audit.

    .OUTPUTS
        ITAdminToolbox.ADLockout

    .NOTES
        Dépendances
          Consomme :
            - Get-TBADObject : lit les utilisateurs et leur état de verrouillage.
            - Invoke-TBDataQuery : lit les événements 4740 (réels ou factices ActiveDirectory.LockoutEvents).
            - ConvertTo-TBDateTime : uniformise la date des événements.
            - Get-TBReferenceDate : début de la période analysée (date figée en mode démo).
            - Write-TBLog : trace l'audit et les erreurs de lecture du journal (composant ActiveDirectory).
    #>
    [CmdletBinding()]
    [OutputType('ITAdminToolbox.ADLockout')]
    param(
        [Parameter()]
        [string[]]$Identity,

        [Parameter()]
        [ValidateRange(1, 720)]
        [int]$Hours = 24,

        [Parameter()]
        [string]$Server,

        [Parameter()]
        [System.Management.Automation.PSCredential]
        [System.Management.Automation.Credential()]
        $Credential = [System.Management.Automation.PSCredential]::Empty
    )

    $since = (Get-TBReferenceDate).AddHours(-$Hours)
    Write-TBLog -Message "Audit des verrouillages depuis $($since.ToString('yyyy-MM-dd HH:mm'))" -Component 'ActiveDirectory' -Data @{ Identity = ($Identity -join ','); Hours = $Hours }

    $users = @{}
    foreach ($user in (Get-TBADObject -ObjectType User -Server $Server -Credential $Credential)) {
        $users[$user.SamAccountName.ToLowerInvariant()] = $user
    }

    # Événements 4740 du PDC : exécuté uniquement en mode Normal.
    $liveScript = {
        param($DcServer, [System.Management.Automation.PSCredential]$Cred, $Start)
        $domainQuery = @{}
        if ($DcServer) { $domainQuery['Server'] = $DcServer }
        if ($Cred -and $Cred -ne [System.Management.Automation.PSCredential]::Empty) { $domainQuery['Credential'] = $Cred }
        $pdc = (Get-ADDomain @domainQuery).PDCEmulator

        $eventQuery = @{
            ComputerName    = $pdc
            FilterHashtable = @{ LogName = 'Security'; Id = 4740; StartTime = $Start }
            ErrorAction     = 'Stop'
        }
        if ($domainQuery.ContainsKey('Credential')) { $eventQuery['Credential'] = $Cred }
        try {
            Get-WinEvent @eventQuery | ForEach-Object {
                [pscustomobject]@{
                    TimeCreated        = $_.TimeCreated
                    TargetUserName     = [string]$_.Properties[0].Value
                    CallerComputerName = [string]$_.Properties[1].Value
                    DomainController   = $_.MachineName
                }
            }
        }
        catch {
            # Aucun événement sur la période : ce n'est pas une erreur.
            if ($_.FullyQualifiedErrorId -notlike 'NoMatchingEventsFound*') { throw }
        }
    }

    $events = @()
    try {
        $events = @(Invoke-TBDataQuery -Dataset 'ActiveDirectory.LockoutEvents' -LiveScript $liveScript -ArgumentList $Server, $Credential, $since)
    }
    catch {
        Write-TBLog -Message 'Lecture des événements 4740 impossible : seuls les comptes verrouillés actuellement sont listés' -Level Error -Component 'ActiveDirectory' -ErrorRecord $_
        Write-Warning "Journal Sécurité du PDC illisible ($($_.Exception.Message)). Seuls les comptes actuellement verrouillés sont listés."
    }

    $byUser = @{}
    foreach ($lockEvent in $events) {
        if ($null -eq $lockEvent) { continue }
        $time = ConvertTo-TBDateTime -Value $lockEvent.TimeCreated
        if ($null -eq $time -or $time -lt $since) { continue }
        $key = ([string]$lockEvent.TargetUserName).ToLowerInvariant()
        if (-not $byUser.ContainsKey($key)) { $byUser[$key] = New-Object -TypeName 'System.Collections.Generic.List[object]' }
        $byUser[$key].Add([pscustomobject]@{ Time = $time; Source = $lockEvent.CallerComputerName; DomainController = $lockEvent.DomainController })
    }

    $candidates = @($users.Keys | Where-Object { $users[$_].LockedOut }) + @($byUser.Keys) | Sort-Object -Unique
    if ($Identity) {
        $wanted = @($Identity | ForEach-Object { $_.ToLowerInvariant() })
        $candidates = @($candidates | Where-Object { $wanted -contains $_ })
    }

    $results = foreach ($key in $candidates) {
        $user = $null
        if ($users.ContainsKey($key)) { $user = $users[$key] }
        $userEvents = @()
        if ($byUser.ContainsKey($key)) { $userEvents = @($byUser[$key] | Sort-Object -Property Time) }

        $lastLockout = $null
        if ($userEvents.Count -gt 0) { $lastLockout = $userEvents[-1].Time }

        [pscustomobject]@{
            PSTypeName        = 'ITAdminToolbox.ADLockout'
            SamAccountName    = $(if ($user) { $user.SamAccountName } else { $key })
            DisplayName       = $(if ($user) { $user.DisplayName } else { $null })
            Enabled           = $(if ($user) { [bool]$user.Enabled } else { $null })
            LockedOut         = $(if ($user) { [bool]$user.LockedOut } else { $null })
            LockoutCount      = $userEvents.Count
            LastLockout       = $lastLockout
            Sources           = (@($userEvents | ForEach-Object { $_.Source } | Where-Object { $_ } | Sort-Object -Unique) -join ', ')
            DomainControllers = (@($userEvents | ForEach-Object { $_.DomainController } | Where-Object { $_ } | Sort-Object -Unique) -join ', ')
        }
    }

    $results = @($results | Sort-Object -Property @{ Expression = 'LockedOut'; Descending = $true }, @{ Expression = 'LastLockout'; Descending = $true })
    Write-TBLog -Message "$($results.Count) compte(s) verrouillé(s) ou verrouillé(s) récemment" -Component 'ActiveDirectory'
    $results
}
