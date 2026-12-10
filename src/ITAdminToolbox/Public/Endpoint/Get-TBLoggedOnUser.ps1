function Get-TBLoggedOnUser {
    <#
    .SYNOPSIS
        Indique qui est connecté sur un ou plusieurs ordinateurs, et comment (console ou bureau à distance).

    .DESCRIPTION
        Audit en lecture seule, par CIM (WinRM puis DCOM). Lit les sessions d'ouverture
        interactives (Win32_LogonSession : type 2 console, 10 bureau à distance, 11 console avec
        identifiants en cache) et le compte associé. Pour écarter les sessions fermées mais
        encore référencées par Windows, seuls les comptes propriétaires d'un processus
        explorer.exe sont conservés (sauf sur les serveurs sans bureau, où toutes les sessions
        sont gardées).
        À utiliser avant toute intervention sur un poste (redémarrage, prise en main,
        désinstallation) pour savoir si quelqu'un travaille dessus.
        Un ordinateur injoignable est renvoyé avec SessionType = « Injoignable ».

        Reprend et fusionne la dizaine de versions de l'ancien script « Who is connected »
        (registre distant + WMI remplacés par CIM).

    .PARAMETER ComputerName
        Ordinateur(s) à interroger. Accepte le pipeline (texte, ou objets avec DNSHostName).
        Par défaut : l'ordinateur local ; en mode Demo / Training, sans ce paramètre, toutes
        les sessions factices sont renvoyées.
        Exemple : -ComputerName 'PC-PAR-0042'

    .PARAMETER Credential
        Compte d'administration à utiliser. Vide = compte courant.
        Exemple : -Credential (Get-Credential 'CONTOSO\admin-poste')

    .EXAMPLE
        Get-TBLoggedOnUser -ComputerName 'PC-PAR-0042'

        Utilisateurs connectés sur le poste, avec le type de session et l'heure d'ouverture.

    .EXAMPLE
        Get-TBLoggedOnUser -ComputerName 'SRV-RDS-01', 'SRV-RDS-02' -Credential (Get-Credential 'CONTOSO\admin-srv') | Where-Object SessionType -eq 'Bureau à distance'

        Sessions RDP ouvertes sur deux serveurs de bureau à distance.

    .OUTPUTS
        ITAdminToolbox.LoggedOnUser

    .NOTES
        Dépendances
          Consomme :
            - Invoke-TBDataQuery : interroge les machines (réel) ou lit Endpoint.LoggedOnUsers (démo).
            - Open-TBCimSession : ouvre la session CIM (WinRM puis DCOM) en mode Normal.
            - ConvertTo-TBDateTime : uniformise l'heure d'ouverture de session.
            - Get-TBReferenceDate : calcule la durée des sessions (date figée en mode démo).
            - Write-TBLog : trace la requête et les machines injoignables (composant Endpoint).
    #>
    [CmdletBinding()]
    [OutputType('ITAdminToolbox.LoggedOnUser')]
    param(
        [Parameter(ValueFromPipeline, ValueFromPipelineByPropertyName)]
        [Alias('DNSHostName')]
        [string[]]$ComputerName,

        [Parameter()]
        [System.Management.Automation.PSCredential]
        [System.Management.Automation.Credential()]
        $Credential = [System.Management.Automation.PSCredential]::Empty
    )

    begin {
        $targets = New-Object -TypeName 'System.Collections.Generic.List[string]'
    }

    process {
        foreach ($name in $ComputerName) {
            if ($name) { $targets.Add($name) }
        }
    }

    end {
        $mode = $script:TBContext.Mode
        $isDemo = ($mode -eq 'Demo' -or $mode -eq 'Training')
        if ($targets.Count -eq 0 -and -not $isDemo) { $targets.Add($env:COMPUTERNAME) }
        Write-TBLog -Message "Sessions ouvertes sur $($targets.Count) ordinateur(s)" -Component 'Endpoint' -Data @{ Computers = ($targets -join ',') }

        # Interrogation réelle : exécutée uniquement en mode Normal.
        $liveScript = {
            param($Names, [System.Management.Automation.PSCredential]$Cred)
            foreach ($target in $Names) {
                $session = $null
                try {
                    $session = Open-TBCimSession -ComputerName $target -Credential $Cred
                    $owners = @{}
                    foreach ($process in @(Get-CimInstance -CimSession $session -ClassName Win32_Process -Filter "Name = 'explorer.exe'" -ErrorAction Stop)) {
                        $owner = Invoke-CimMethod -InputObject $process -MethodName GetOwner -ErrorAction SilentlyContinue
                        if ($owner -and $owner.User) { $owners[("$($owner.Domain)\$($owner.User)").ToLowerInvariant()] = $true }
                    }
                    $logons = @(Get-CimInstance -CimSession $session -ClassName Win32_LogonSession -Filter 'LogonType = 2 OR LogonType = 10 OR LogonType = 11' -ErrorAction Stop)
                    foreach ($logon in $logons) {
                        foreach ($account in @(Get-CimAssociatedInstance -InputObject $logon -ResultClassName Win32_Account -ErrorAction SilentlyContinue)) {
                            $userName = "$($account.Domain)\$($account.Name)"
                            if ($owners.Count -gt 0 -and -not $owners.ContainsKey($userName.ToLowerInvariant())) { continue }
                            [pscustomobject]@{
                                ComputerName = $target
                                UserName     = $userName
                                LogonType    = [int]$logon.LogonType
                                StartTime    = $logon.StartTime
                                Status       = 'OK'
                            }
                        }
                    }
                }
                catch {
                    [pscustomobject]@{ ComputerName = $target; UserName = $null; LogonType = $null; StartTime = $null; Status = "Injoignable : $($_.Exception.Message)" }
                }
                finally {
                    if ($session) { Remove-CimSession -CimSession $session -ErrorAction SilentlyContinue }
                }
            }
        }

        $raw = @(Invoke-TBDataQuery -Dataset 'Endpoint.LoggedOnUsers' -LiveScript $liveScript -ArgumentList $targets.ToArray(), $Credential)
        if ($isDemo -and $targets.Count -gt 0) {
            $wanted = @($targets | ForEach-Object { ($_ -split '\.')[0].ToUpperInvariant() })
            $raw = @($raw | Where-Object { $wanted -contains ([string]$_.ComputerName).ToUpperInvariant() })
        }

        $typeLabels = @{ 2 = 'Console'; 10 = 'Bureau à distance'; 11 = 'Console (identifiants en cache)' }
        $now = Get-TBReferenceDate
        $seen = @{}
        foreach ($item in ($raw | Where-Object { $_ } | Sort-Object -Property StartTime -Descending)) {
            if ($item.Status -ne 'OK') {
                Write-TBLog -Message "$($item.ComputerName) : $($item.Status)" -Level Warning -Component 'Endpoint'
                [pscustomobject]@{
                    PSTypeName = 'ITAdminToolbox.LoggedOnUser'; ComputerName = $item.ComputerName; UserName = $null
                    SessionType = 'Injoignable'; LogonTime = $null; DurationHours = $null; Status = $item.Status
                }
                continue
            }

            $type = 'Autre'
            if ($null -ne $item.LogonType -and $typeLabels.ContainsKey([int]$item.LogonType)) { $type = $typeLabels[[int]$item.LogonType] }
            # Une ligne par utilisateur et par type de session (la plus récente).
            $key = ('{0}|{1}|{2}' -f $item.ComputerName, $item.UserName, $type).ToLowerInvariant()
            if ($seen.ContainsKey($key)) { continue }
            $seen[$key] = $true

            $logonTime = ConvertTo-TBDateTime -Value $item.StartTime
            $duration = $null
            if ($logonTime) { $duration = [math]::Round(($now - $logonTime).TotalHours, 1) }

            [pscustomobject]@{
                PSTypeName    = 'ITAdminToolbox.LoggedOnUser'
                ComputerName  = $item.ComputerName
                UserName      = $item.UserName
                SessionType   = $type
                LogonTime     = $logonTime
                DurationHours = $duration
                Status        = $item.Status
            }
        }
    }
}
