function Get-TBComputerInventory {
    <#
    .SYNOPSIS
        Inventaire matériel et système d'un ou plusieurs ordinateurs (OS, BIOS, CPU, mémoire, disques, IP, correctifs).

    .DESCRIPTION
        Audit en lecture seule, par CIM (WinRM puis DCOM). Pour chaque ordinateur, renvoie un
        objet : fabricant, modèle, numéro de série, version du BIOS, système et build, date
        d'installation, dernier démarrage et nombre de jours depuis (UptimeDays), processeur,
        mémoire, disques locaux (DiskSummary), plus faible pourcentage d'espace libre, adresses
        IPv4, dernier correctif installé et son ancienneté (HotfixAgeDays).
        Alerts résume ce qui mérite attention : disque sous le seuil -DiskFreeThresholdPercent,
        machine non redémarrée depuis plus de 30 jours, aucun correctif depuis plus de 60 jours.
        Un ordinateur injoignable est renvoyé avec Status = « Injoignable » (le traitement des
        autres continue).

        Reprend et fusionne les anciens scripts BIOS, Get-ComputerInfo, Get-Specs, Get-SystemInfo,
        version d'OS, ipconfig distant et liste des correctifs (WMI remplacé par CIM).

    .PARAMETER ComputerName
        Ordinateur(s) à inventorier. Accepte le pipeline (texte, ou objets avec une propriété
        DNSHostName comme ceux de Get-ADComputer). Par défaut : l'ordinateur local ; en mode
        Demo / Training, sans ce paramètre, tous les ordinateurs factices sont renvoyés.
        Exemple : -ComputerName 'PC-PAR-0042', 'SRV-FIC-01'

    .PARAMETER Credential
        Compte d'administration à utiliser. Vide = compte courant.
        Exemple : -Credential (Get-Credential 'CONTOSO\admin-poste')

    .PARAMETER DiskFreeThresholdPercent
        Seuil d'alerte d'espace libre sur un disque, en pourcentage (1 à 99). Par défaut : 10.
        Exemple : -DiskFreeThresholdPercent 15

    .EXAMPLE
        Get-TBComputerInventory

        Inventaire de l'ordinateur local.

    .EXAMPLE
        Get-TBComputerInventory -ComputerName 'PC-PAR-0042', 'SRV-FIC-01' -Credential (Get-Credential 'CONTOSO\admin-poste') -DiskFreeThresholdPercent 15

        Inventaire de deux machines avec un compte d'administration, alerte sous 15 % libres.

    .EXAMPLE
        'PC-PAR-0042', 'PC-LYO-0007' | Get-TBComputerInventory | Where-Object Alerts | Export-TBReport -Path '.\postes-a-traiter.html'

        Rapport des postes qui demandent une intervention.

    .OUTPUTS
        ITAdminToolbox.ComputerInventory

    .NOTES
        Dépendances
          Consomme :
            - Invoke-TBDataQuery : interroge les machines (réel) ou lit Endpoint.ComputerInventory (démo).
            - Open-TBCimSession : ouvre la session CIM (WinRM puis DCOM) en mode Normal.
            - ConvertTo-TBDateTime : uniformise les dates (démarrage, installation, correctif).
            - Get-TBReferenceDate : date de référence des durées (figée en mode démo).
            - Write-TBLog : trace l'inventaire et les machines injoignables (composant Endpoint).
    #>
    [CmdletBinding()]
    [OutputType('ITAdminToolbox.ComputerInventory')]
    param(
        [Parameter(ValueFromPipeline, ValueFromPipelineByPropertyName)]
        [Alias('DNSHostName')]
        [string[]]$ComputerName,

        [Parameter()]
        [System.Management.Automation.PSCredential]
        [System.Management.Automation.Credential()]
        $Credential = [System.Management.Automation.PSCredential]::Empty,

        [Parameter()]
        [ValidateRange(1, 99)]
        [int]$DiskFreeThresholdPercent = 10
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
        Write-TBLog -Message "Inventaire de $($targets.Count) ordinateur(s)" -Component 'Endpoint' -Data @{ Computers = ($targets -join ',') }

        # Interrogation réelle : exécutée uniquement en mode Normal.
        $liveScript = {
            param($Names, [System.Management.Automation.PSCredential]$Cred)
            foreach ($target in $Names) {
                $session = $null
                try {
                    $session = Open-TBCimSession -ComputerName $target -Credential $Cred
                    $system = Get-CimInstance -CimSession $session -ClassName Win32_ComputerSystem -ErrorAction Stop
                    $os = Get-CimInstance -CimSession $session -ClassName Win32_OperatingSystem -ErrorAction Stop
                    $bios = Get-CimInstance -CimSession $session -ClassName Win32_BIOS -ErrorAction Stop
                    $cpu = @(Get-CimInstance -CimSession $session -ClassName Win32_Processor -ErrorAction Stop)
                    $disks = @(Get-CimInstance -CimSession $session -ClassName Win32_LogicalDisk -Filter 'DriveType = 3' -ErrorAction Stop)
                    $nics = @(Get-CimInstance -CimSession $session -ClassName Win32_NetworkAdapterConfiguration -Filter 'IPEnabled = TRUE' -ErrorAction Stop)
                    $hotfix = Get-CimInstance -CimSession $session -ClassName Win32_QuickFixEngineering -ErrorAction SilentlyContinue |
                        Where-Object { $_.InstalledOn } | Sort-Object -Property InstalledOn -Descending | Select-Object -First 1

                    [pscustomobject]@{
                        ComputerName    = $system.Name
                        Domain          = $system.Domain
                        Manufacturer    = $system.Manufacturer
                        Model           = $system.Model
                        SerialNumber    = $bios.SerialNumber
                        BiosVersion     = $bios.SMBIOSBIOSVersion
                        OSCaption       = $os.Caption
                        OSVersion       = $os.Version
                        OSBuild         = $os.BuildNumber
                        OSInstallDate   = $os.InstallDate
                        LastBootUpTime  = $os.LastBootUpTime
                        CpuName         = $cpu[0].Name
                        CpuCores        = ($cpu | Measure-Object -Property NumberOfCores -Sum).Sum
                        MemoryGB        = [math]::Round($system.TotalPhysicalMemory / 1GB, 1)
                        Disks           = @($disks | ForEach-Object { [pscustomobject]@{ Drive = $_.DeviceID; SizeGB = [math]::Round($_.Size / 1GB, 1); FreeGB = [math]::Round($_.FreeSpace / 1GB, 1) } })
                        IPv4Addresses   = @($nics | ForEach-Object { $_.IPAddress } | Where-Object { $_ -match '^\d+\.\d+\.\d+\.\d+$' })
                        LastHotfixId    = $(if ($hotfix) { $hotfix.HotFixID } else { $null })
                        LastHotfixDate  = $(if ($hotfix) { $hotfix.InstalledOn } else { $null })
                        Status          = 'OK'
                    }
                }
                catch {
                    [pscustomobject]@{
                        ComputerName = $target; Domain = $null; Manufacturer = $null; Model = $null; SerialNumber = $null
                        BiosVersion = $null; OSCaption = $null; OSVersion = $null; OSBuild = $null; OSInstallDate = $null
                        LastBootUpTime = $null; CpuName = $null; CpuCores = $null; MemoryGB = $null; Disks = @()
                        IPv4Addresses = @(); LastHotfixId = $null; LastHotfixDate = $null
                        Status = "Injoignable : $($_.Exception.Message)"
                    }
                }
                finally {
                    if ($session) { Remove-CimSession -CimSession $session -ErrorAction SilentlyContinue }
                }
            }
        }

        $raw = @(Invoke-TBDataQuery -Dataset 'Endpoint.ComputerInventory' -LiveScript $liveScript -ArgumentList $targets.ToArray(), $Credential)
        if ($isDemo -and $targets.Count -gt 0) {
            $wanted = @($targets | ForEach-Object { ($_ -split '\.')[0].ToUpperInvariant() })
            $raw = @($raw | Where-Object { $wanted -contains ([string]$_.ComputerName).ToUpperInvariant() })
        }

        $now = Get-TBReferenceDate
        foreach ($item in $raw) {
            if ($null -eq $item) { continue }
            $lastBoot = ConvertTo-TBDateTime -Value $item.LastBootUpTime
            $hotfixDate = ConvertTo-TBDateTime -Value $item.LastHotfixDate

            $alerts = New-Object -TypeName 'System.Collections.Generic.List[string]'
            $minFree = $null
            $diskSummary = @()
            foreach ($disk in @($item.Disks)) {
                if ($null -eq $disk -or -not $disk.SizeGB) { continue }
                $freePercent = [math]::Round(100 * $disk.FreeGB / $disk.SizeGB, 1)
                $diskSummary += ('{0} {1}/{2} Go libres ({3} %)' -f $disk.Drive, $disk.FreeGB, $disk.SizeGB, $freePercent)
                if ($null -eq $minFree -or $freePercent -lt $minFree) { $minFree = $freePercent }
                if ($freePercent -lt $DiskFreeThresholdPercent) { $alerts.Add("Disque $($disk.Drive) : $freePercent % libres") }
            }

            $uptimeDays = $null
            if ($lastBoot) {
                $uptimeDays = [int][math]::Floor(($now - $lastBoot).TotalDays)
                if ($uptimeDays -gt 30) { $alerts.Add("Non redémarré depuis $uptimeDays jours") }
            }
            $hotfixAge = $null
            if ($hotfixDate) {
                $hotfixAge = [int][math]::Floor(($now - $hotfixDate).TotalDays)
                if ($hotfixAge -gt 60) { $alerts.Add("Aucun correctif depuis $hotfixAge jours") }
            }
            if ($item.Status -ne 'OK') {
                Write-TBLog -Message "$($item.ComputerName) : $($item.Status)" -Level Warning -Component 'Endpoint'
            }

            [pscustomobject]@{
                PSTypeName         = 'ITAdminToolbox.ComputerInventory'
                ComputerName       = $item.ComputerName
                Status             = $item.Status
                Domain             = $item.Domain
                Manufacturer       = $item.Manufacturer
                Model              = $item.Model
                SerialNumber       = $item.SerialNumber
                BiosVersion        = $item.BiosVersion
                OSCaption          = $item.OSCaption
                OSVersion          = $item.OSVersion
                OSBuild            = $item.OSBuild
                OSInstallDate      = ConvertTo-TBDateTime -Value $item.OSInstallDate
                LastBootUpTime     = $lastBoot
                UptimeDays         = $uptimeDays
                CpuName            = $item.CpuName
                CpuCores           = $item.CpuCores
                MemoryGB           = $item.MemoryGB
                DiskSummary        = ($diskSummary -join ' | ')
                MinDiskFreePercent = $minFree
                IPv4Addresses      = (@($item.IPv4Addresses) -join ', ')
                LastHotfixId       = $item.LastHotfixId
                LastHotfixDate     = $hotfixDate
                HotfixAgeDays      = $hotfixAge
                Alerts             = ($alerts -join ' ; ')
            }
        }
    }
}
