#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.5.0' }
<#
    Tests du domaine Endpoint (postes et serveurs) en mode Demo : aucune connexion CIM.
    Date de référence figée : Demo.ReferenceDate = 2026-12-10 09:00.
#>

BeforeAll {
    . (Join-Path -Path $PSScriptRoot -ChildPath '../TestHelpers.ps1')
    Import-TBTestModule -LogPath (Join-Path -Path $TestDrive -ChildPath 'endpoint') -Mode Demo
}

Describe 'Get-TBComputerInventory' {
    BeforeAll {
        $script:inventory = @(Get-TBComputerInventory)
    }

    It 'renvoie toutes les machines factices sans -ComputerName' {
        $script:inventory.Count | Should -Be 6
        $script:inventory[0].PSObject.TypeNames[0] | Should -Be 'ITAdminToolbox.ComputerInventory'
    }

    It 'lève une alerte disque sous le seuil' {
        ($script:inventory | Where-Object ComputerName -eq 'SRV-FIC-01').Alerts | Should -BeLike '*Disque D:*'
        ($script:inventory | Where-Object ComputerName -eq 'PC-PAR-0043').Alerts | Should -BeLike '*Disque C:*'
        ($script:inventory | Where-Object ComputerName -eq 'PC-PAR-0042').Alerts | Should -BeNullOrEmpty
    }

    It 'lève les alertes de redémarrage et de correctifs' {
        ($script:inventory | Where-Object ComputerName -eq 'PC-LYO-0007').Alerts | Should -BeLike '*Non redémarré*'
        ($script:inventory | Where-Object ComputerName -eq 'SRV-RDS-01').Alerts | Should -BeLike '*Aucun correctif*'
    }

    It 'conserve une machine injoignable avec son statut' {
        ($script:inventory | Where-Object ComputerName -eq 'PC-PAR-0099').Status | Should -BeLike 'Injoignable*'
    }

    It 'filtre par nom (FQDN accepté) et par le pipeline' {
        @(Get-TBComputerInventory -ComputerName 'pc-par-0042.contoso.demo').ComputerName | Should -Be @('PC-PAR-0042')
        @([pscustomobject]@{ DNSHostName = 'SRV-FIC-01' } | Get-TBComputerInventory).ComputerName | Should -Be @('SRV-FIC-01')
    }

    It 'respecte -DiskFreeThresholdPercent' {
        (Get-TBComputerInventory -ComputerName 'PC-PAR-0043' -DiskFreeThresholdPercent 5).Alerts | Should -Not -BeLike '*Disque*'
    }
}

Describe 'Get-TBLoggedOnUser' {
    BeforeAll {
        $script:sessions = @(Get-TBLoggedOnUser)
    }

    It 'dédoublonne les sessions du même utilisateur' {
        @($script:sessions | Where-Object UserName -eq 'CONTOSO\hugo.fontaine').Count | Should -Be 1
        $script:sessions.Count | Should -Be 5
    }

    It 'traduit le type de session' {
        ($script:sessions | Where-Object UserName -eq 'CONTOSO\julie.martin').SessionType | Should -Be 'Console'
        ($script:sessions | Where-Object { $_.ComputerName -eq 'SRV-RDS-01' -and $_.UserName -eq 'CONTOSO\lea.chevalier' }).SessionType | Should -Be 'Bureau à distance'
        ($script:sessions | Where-Object { $_.ComputerName -eq 'PC-LYO-0007' }).SessionType | Should -Be 'Console (identifiants en cache)'
    }

    It 'calcule la durée de session depuis la date de référence' {
        ($script:sessions | Where-Object UserName -eq 'CONTOSO\julie.martin').DurationHours | Should -Be 1
    }

    It 'signale une machine injoignable' {
        ($script:sessions | Where-Object ComputerName -eq 'PC-PAR-0099').SessionType | Should -Be 'Injoignable'
    }

    It 'filtre par -ComputerName' {
        @(Get-TBLoggedOnUser -ComputerName 'SRV-RDS-01').UserName | Sort-Object | Should -Be @('CONTOSO\hugo.fontaine', 'CONTOSO\lea.chevalier')
    }
}

Describe 'Get-TBLocalGroupMember' {
    It 'lit le groupe Administrateurs par défaut' {
        $members = @(Get-TBLocalGroupMember)
        $members.Count | Should -Be 15
        $members | Where-Object Status -eq 'OK' | ForEach-Object { $_.Group | Should -Be 'Administrateurs' }
        $members | ForEach-Object { $_.Compliant | Should -BeNullOrEmpty }
    }

    It 'signale les membres hors liste blanche' {
        $expected = '*\Administrateur', 'CONTOSO\Admins du domaine', 'CONTOSO\GG-Admins-Postes'
        $nonCompliant = @(Get-TBLocalGroupMember -ExpectedMember $expected | Where-Object Compliant -eq $false)
        $nonCompliant.Member | Sort-Object | Should -Be @('CONTOSO\marc.bernard', 'PC-LYO-0007\support')
    }

    It 'lit un autre groupe local avec -GroupSid' {
        $rdp = @(Get-TBLocalGroupMember -ComputerName 'SRV-RDS-01' -GroupSid 'S-1-5-32-555')
        $rdp.Member | Should -Contain 'CONTOSO\Utilisateurs du domaine'
        $rdp.Count | Should -Be 2
    }

    It 'refuse un SID qui n''est pas un groupe local intégré' {
        { Get-TBLocalGroupMember -GroupSid 'S-1-5-21-1-2-3-512' } | Should -Throw
    }
}
