function Get-TBLocalGroupMember {
    <#
    .SYNOPSIS
        Liste les membres d'un groupe local (Administrateurs par défaut) et les compare à une liste attendue.

    .DESCRIPTION
        Audit en lecture seule, par CIM (WinRM puis DCOM). Le groupe est désigné par son SID
        bien connu, ce qui fonctionne quelle que soit la langue de Windows
        (S-1-5-32-544 = Administrateurs / Administrators, S-1-5-32-555 = Utilisateurs du
        Bureau à distance, S-1-5-32-545 = Utilisateurs).
        Avec -ExpectedMember (liste blanche, caractères génériques acceptés), chaque membre est
        marqué Compliant = $true ou $false : on repère immédiatement les droits
        d'administration accordés hors procédure. Sans liste, Compliant vaut $null.
        Un ordinateur injoignable est renvoyé avec Status = « Injoignable ».

        Reprend et fusionne les nombreuses versions des anciens scripts PowerShell et VBS de
        liste des administrateurs locaux, et l'idée de liste blanche de l'ancien outil.

    .PARAMETER ComputerName
        Ordinateur(s) à interroger. Accepte le pipeline (texte, ou objets avec DNSHostName).
        Par défaut : l'ordinateur local ; en mode Demo / Training, sans ce paramètre, tous les
        ordinateurs factices sont renvoyés.
        Exemple : -ComputerName 'PC-PAR-0042'

    .PARAMETER GroupSid
        SID bien connu du groupe local. Par défaut : S-1-5-32-544 (Administrateurs).
        Exemple : -GroupSid 'S-1-5-32-555'

    .PARAMETER ExpectedMember
        Membres autorisés, au format DOMAINE\nom ou ORDINATEUR\nom ; caractères génériques
        acceptés (* pour le compte Administrateur local de chaque poste, par exemple).
        Exemple : -ExpectedMember '*\Administrateur', 'CONTOSO\Admins du domaine', 'CONTOSO\GG-Admins-Postes'

    .PARAMETER Credential
        Compte d'administration à utiliser. Vide = compte courant.
        Exemple : -Credential (Get-Credential 'CONTOSO\admin-poste')

    .EXAMPLE
        Get-TBLocalGroupMember -ComputerName 'PC-PAR-0042'

        Administrateurs locaux du poste.

    .EXAMPLE
        Get-TBLocalGroupMember -ComputerName 'PC-PAR-0042', 'PC-LYO-0007' -ExpectedMember '*\Administrateur', 'CONTOSO\Admins du domaine' | Where-Object Compliant -eq $false

        Administrateurs locaux non prévus par la liste blanche.

    .EXAMPLE
        Get-TBLocalGroupMember -ComputerName 'SRV-RDS-01' -GroupSid 'S-1-5-32-555' -Credential (Get-Credential 'CONTOSO\admin-srv')

        Qui peut ouvrir une session bureau à distance sur le serveur.

    .OUTPUTS
        ITAdminToolbox.LocalGroupMember

    .NOTES
        Dépendances
          Consomme :
            - Invoke-TBDataQuery : interroge les machines (réel) ou lit Endpoint.LocalGroupMembers (démo).
            - Open-TBCimSession : ouvre la session CIM (WinRM puis DCOM) en mode Normal.
            - Write-TBLog : trace la requête, les écarts et les machines injoignables (composant Endpoint).
    #>
    [CmdletBinding()]
    [OutputType('ITAdminToolbox.LocalGroupMember')]
    param(
        [Parameter(ValueFromPipeline, ValueFromPipelineByPropertyName)]
        [Alias('DNSHostName')]
        [string[]]$ComputerName,

        [Parameter()]
        [ValidatePattern('^S-1-5-32-\d+$')]
        [string]$GroupSid = 'S-1-5-32-544',

        [Parameter()]
        [string[]]$ExpectedMember,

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
        Write-TBLog -Message "Membres du groupe local $GroupSid sur $($targets.Count) ordinateur(s)" -Component 'Endpoint' -Data @{ Computers = ($targets -join ','); Expected = ($ExpectedMember -join ',') }

        # Interrogation réelle : exécutée uniquement en mode Normal.
        $liveScript = {
            param($Names, $Sid, [System.Management.Automation.PSCredential]$Cred)
            $typeLabels = @{ Win32_UserAccount = 'Utilisateur'; Win32_Group = 'Groupe'; Win32_SystemAccount = 'Système' }
            foreach ($target in $Names) {
                $session = $null
                try {
                    $session = Open-TBCimSession -ComputerName $target -Credential $Cred
                    $group = Get-CimInstance -CimSession $session -ClassName Win32_Group -Filter "LocalAccount = TRUE AND SID = '$Sid'" -ErrorAction Stop
                    if (-not $group) { throw "Groupe local $Sid absent" }
                    foreach ($member in @(Get-CimAssociatedInstance -InputObject $group -Association Win32_GroupUser -ErrorAction Stop)) {
                        $class = $member.CimClass.CimClassName
                        $memberType = $class
                        if ($typeLabels.ContainsKey($class)) { $memberType = $typeLabels[$class] }
                        [pscustomobject]@{
                            ComputerName = $target
                            Group        = $group.Name
                            GroupSid     = $Sid
                            Member       = "$($member.Domain)\$($member.Name)"
                            MemberType   = $memberType
                            MemberSid    = $member.SID
                            IsLocal      = [bool]$member.LocalAccount
                            Status       = 'OK'
                        }
                    }
                }
                catch {
                    [pscustomobject]@{ ComputerName = $target; Group = $null; GroupSid = $Sid; Member = $null; MemberType = $null; MemberSid = $null; IsLocal = $null; Status = "Injoignable : $($_.Exception.Message)" }
                }
                finally {
                    if ($session) { Remove-CimSession -CimSession $session -ErrorAction SilentlyContinue }
                }
            }
        }

        $raw = @(Invoke-TBDataQuery -Dataset 'Endpoint.LocalGroupMembers' -LiveScript $liveScript -ArgumentList $targets.ToArray(), $GroupSid, $Credential)
        $raw = @($raw | Where-Object { $_ -and $_.GroupSid -eq $GroupSid })
        if ($isDemo -and $targets.Count -gt 0) {
            $wanted = @($targets | ForEach-Object { ($_ -split '\.')[0].ToUpperInvariant() })
            $raw = @($raw | Where-Object { $wanted -contains ([string]$_.ComputerName).ToUpperInvariant() })
        }

        $nonCompliant = 0
        foreach ($item in $raw) {
            if ($item.Status -ne 'OK') {
                Write-TBLog -Message "$($item.ComputerName) : $($item.Status)" -Level Warning -Component 'Endpoint'
            }
            $compliant = $null
            if ($ExpectedMember -and $item.Member) {
                $memberName = [string]$item.Member
                $compliant = @($ExpectedMember | Where-Object { $memberName -like $_ }).Count -gt 0
                if (-not $compliant) { $nonCompliant++ }
            }
            [pscustomobject]@{
                PSTypeName   = 'ITAdminToolbox.LocalGroupMember'
                ComputerName = $item.ComputerName
                Group        = $item.Group
                Member       = $item.Member
                MemberType   = $item.MemberType
                IsLocal      = $item.IsLocal
                Compliant    = $compliant
                MemberSid    = $item.MemberSid
                Status       = $item.Status
            }
        }
        if ($ExpectedMember) {
            Write-TBLog -Message "$nonCompliant membre(s) hors liste blanche" -Component 'Endpoint' -Level $(if ($nonCompliant -gt 0) { 'Warning' } else { 'Info' })
        }
    }
}
