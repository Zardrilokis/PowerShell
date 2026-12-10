#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.5.0' }
<#
    Tests du domaine ActiveDirectory en mode Demo (annuaire fictif contoso.demo).
    La date de référence est figée (Demo.ReferenceDate = 2026-12-10 09:00) : les résultats
    attendus ci-dessous ne dépendent pas de la date d'exécution des tests.
#>

BeforeAll {
    . (Join-Path -Path $PSScriptRoot -ChildPath '../TestHelpers.ps1')
    Import-TBTestModule -LogPath (Join-Path -Path $TestDrive -ChildPath 'ad') -Mode Demo
}

Describe 'Get-TBReferenceDate (mode Demo)' {
    It 'renvoie la date figée de la configuration' {
        InModuleScope ITAdminToolbox {
            (Get-TBReferenceDate).ToString('yyyy-MM-dd HH:mm') | Should -Be '2026-12-10 09:00'
        }
    }

    It 'renvoie la date du jour en mode Normal forcé' {
        InModuleScope ITAdminToolbox {
            (Get-TBReferenceDate -Mode Normal).Date | Should -Be (Get-Date).Date
        }
    }
}

Describe 'Test-TBRuleCondition' {
    It 'évalue <Operator> correctement' -ForEach @(
        @{ Operator = 'NotEmpty'; Value = $null; Expected = $true }
        @{ Operator = 'Empty'; Value = $null; Expected = $false }
        @{ Operator = 'Equals'; Value = 'it'; Expected = $true }
        @{ Operator = 'NotEquals'; Value = 'IT'; Expected = $false }
        @{ Operator = 'Match'; Value = '^I'; Expected = $true }
        @{ Operator = 'NotMatch'; Value = '^I'; Expected = $false }
        @{ Operator = 'In'; Value = @('RH', 'IT'); Expected = $true }
        @{ Operator = 'NotIn'; Value = @('RH', 'IT'); Expected = $false }
    ) {
        InModuleScope ITAdminToolbox -Parameters $_ {
            $object = [pscustomobject]@{ Department = 'IT' }
            Test-TBRuleCondition -InputObject $object -Property 'Department' -Operator $Operator -Value $Value | Should -Be $Expected
        }
    }

    It 'considère une propriété absente comme vide' {
        InModuleScope ITAdminToolbox {
            Test-TBRuleCondition -InputObject ([pscustomobject]@{}) -Property 'Inexistante' -Operator 'Empty' | Should -BeTrue
        }
    }

    It 'compare les dates avec OlderThanDays / NewerThanDays' {
        InModuleScope ITAdminToolbox {
            $reference = [datetime]'2026-12-10'
            $object = [pscustomobject]@{ LastLogonDate = [datetime]'2026-11-01' }
            Test-TBRuleCondition -InputObject $object -Property 'LastLogonDate' -Operator 'OlderThanDays' -Value 30 -ReferenceDate $reference | Should -BeTrue
            Test-TBRuleCondition -InputObject $object -Property 'LastLogonDate' -Operator 'NewerThanDays' -Value 30 -ReferenceDate $reference | Should -BeFalse
        }
    }
}

Describe 'Get-TBADObject' {
    It 'normalise les dates et filtre par SearchBase' {
        InModuleScope ITAdminToolbox {
            $users = @(Get-TBADObject -ObjectType User -SearchBase 'OU=Prestataires,DC=contoso,DC=demo')
            $users.SamAccountName | Should -Be @('ext.paul.lefevre', 'ext.nina.roux')
            $users[0].AccountExpirationDate | Should -BeOfType [datetime]
        }
    }

    It 'renvoie toujours une liste de membres pour les groupes' {
        InModuleScope ITAdminToolbox {
            $empty = Get-TBADObject -ObjectType Group | Where-Object Name -eq 'GG-Projet-Ancien'
            @($empty.Members).Count | Should -Be 0
        }
    }
}

Describe 'Get-TBADInactiveAccount' {
    BeforeAll {
        $script:inactive = @(Get-TBADInactiveAccount)
    }

    It 'signale les cinq comptes attendus' {
        $script:inactive.SamAccountName | Sort-Object | Should -Be @('emma.lambert', 'ext.nina.roux', 'ext.paul.lefevre', 'sophie.durand', 'thomas.petit')
    }

    It 'qualifie chaque constat' {
        ($script:inactive | Where-Object SamAccountName -eq 'sophie.durand').Findings | Should -BeLike 'Inactif depuis 16? jours'
        ($script:inactive | Where-Object SamAccountName -eq 'thomas.petit').Findings | Should -Be 'Jamais connecté'
        ($script:inactive | Where-Object SamAccountName -eq 'ext.paul.lefevre').Findings | Should -Be 'Compte expiré'
        ($script:inactive | Where-Object SamAccountName -eq 'ext.nina.roux').Findings | Should -BeLike 'Expire dans * jours'
        ($script:inactive | Where-Object SamAccountName -eq 'emma.lambert').Findings | Should -Be 'Mot de passe expiré'
    }

    It 'ignore les comptes désactivés sauf avec -IncludeDisabled' {
        $script:inactive.SamAccountName | Should -Not -Contain 'claire.moreau'
        (Get-TBADInactiveAccount -IncludeDisabled).SamAccountName | Should -Contain 'claire.moreau'
    }

    It 'audite les ordinateurs avec -ObjectType Computer' {
        $computers = @(Get-TBADInactiveAccount -ObjectType Computer -IncludeDisabled)
        $computers.SamAccountName | Sort-Object | Should -Be @('PC-LYO-0012$', 'PC-PAR-0050$')
        $computers[0].PSObject.TypeNames[0] | Should -Be 'ITAdminToolbox.ADAccountFinding'
    }

    It 'désactive le signalement des expirations proches avec -ExpiringWithinDays 0' {
        (Get-TBADInactiveAccount -ExpiringWithinDays 0).SamAccountName | Should -Not -Contain 'ext.nina.roux'
    }
}

Describe 'Get-TBADLockout' {
    BeforeAll {
        $script:lockouts = @(Get-TBADLockout)
    }

    It 'place en tête le compte verrouillé avec ses sources' {
        $marc = $script:lockouts[0]
        $marc.SamAccountName | Should -Be 'marc.bernard'
        $marc.LockedOut | Should -BeTrue
        $marc.LockoutCount | Should -Be 3
        $marc.Sources | Should -Be 'MOBILE-MBERNARD, PC-PAR-0043'
    }

    It 'liste un verrouillage récent même si le compte est déverrouillé' {
        $hugo = $script:lockouts | Where-Object SamAccountName -eq 'hugo.fontaine'
        $hugo.LockedOut | Should -BeFalse
        $hugo.LockoutCount | Should -Be 1
    }

    It 'ignore les événements hors de la fenêtre -Hours' {
        $script:lockouts.SamAccountName | Should -Not -Contain 'julie.martin'
        (Get-TBADLockout -Hours 240).SamAccountName | Should -Contain 'julie.martin'
    }

    It 'filtre sur -Identity' {
        @(Get-TBADLockout -Identity 'HUGO.FONTAINE').SamAccountName | Should -Be @('hugo.fontaine')
    }
}

Describe 'Get-TBADGroupMember' {
    It 'liste les membres directs' {
        $members = @(Get-TBADGroupMember -Identity 'GG-Finance')
        $members.Count | Should -Be 3
        ($members | Where-Object ObjectClass -eq 'group').MemberName | Should -Be 'GG-Finance-Externes'
    }

    It 'développe les groupes imbriqués et signale le membre inconnu' {
        $members = @(Get-TBADGroupMember -Identity 'GG-Finance' -Recurse)
        $members.Count | Should -Be 6
        $unknown = $members | Where-Object ObjectClass -eq 'inconnu'
        $unknown.Depth | Should -Be 2
        $unknown.Via | Should -Be 'GG-Finance-Externes'
    }

    It 'détecte la boucle d''imbrication sans tourner indéfiniment' {
        $members = @(Get-TBADGroupMember -Identity 'Admins du domaine' -Recurse -WarningVariable loopWarnings -WarningAction SilentlyContinue)
        $members.Count | Should -Be 7
        @($loopWarnings).Count | Should -Be 1
        ($members | Where-Object SamAccountName -eq 'hugo.fontaine').Via | Should -Be 'GG-Admins-Delegues > GG-Support-N2'
    }

    It 'avertit si le groupe est introuvable' {
        $result = Get-TBADGroupMember -Identity 'Groupe-Inexistant' -WarningVariable notFound -WarningAction SilentlyContinue
        $result | Should -BeNullOrEmpty
        @($notFound).Count | Should -Be 1
    }
}

Describe 'Test-TBADObjectCompliance' {
    BeforeAll {
        $script:findings = @(Test-TBADObjectCompliance)
    }

    It 'détecte les écarts attendus' -ForEach @(
        @{ RuleId = 'AD-USR-001'; Name = 'Luc Garnier' }
        @{ RuleId = 'AD-USR-003'; Name = 'svc-backup' }
        @{ RuleId = 'AD-USR-004'; Name = 'Administrateur' }
        @{ RuleId = 'AD-CMP-001'; Name = 'PC-PAR-0043' }
        @{ RuleId = 'AD-CMP-002'; Name = 'PC-PAR-0099' }
        @{ RuleId = 'AD-CMP-003'; Name = 'SRV-OLD-01' }
        @{ RuleId = 'AD-GRP-002'; Name = 'GG-Admins-Postes' }
        @{ RuleId = 'AD-GRP-003'; Name = 'GG-Projet-Ancien' }
    ) {
        $script:findings | Where-Object { $_.RuleId -eq $RuleId -and $_.Name -eq $Name } | Should -Not -BeNullOrEmpty
    }

    It 'n''applique pas une règle hors de son périmètre (AppliesTo)' {
        # La liste de distribution n'a pas de gestionnaire mais AD-GRP-002 ne vise que les groupes de sécurité.
        $script:findings | Where-Object { $_.RuleId -eq 'AD-GRP-002' -and $_.Name -eq 'DL-Agence-Lyon' } | Should -BeNullOrEmpty
        # Le compte désactivé n'est pas contrôlé par AD-USR-001.
        $script:findings | Where-Object { $_.RuleId -like 'AD-USR-00[123]' -and $_.Name -eq 'Claire Moreau' } | Should -BeNullOrEmpty
    }

    It 'filtre par sévérité minimale et par RuleId' {
        $errors = @(Test-TBADObjectCompliance -MinimumSeverity Error)
        $errors.RuleId | Sort-Object -Unique | Should -Be @('AD-CMP-003')
        $errors.Name | Sort-Object | Should -Be @('PC-PAR-0099', 'SRV-OLD-01')
        @(Test-TBADObjectCompliance -RuleId 'AD-GRP-*' -ObjectType Group).RuleId | ForEach-Object { $_ | Should -BeLike 'AD-GRP-*' }
    }

    It 'accepte un fichier de règles client' {
        $rulePath = Join-Path -Path $TestDrive -ChildPath 'regles-client.psd1'
        Set-Content -LiteralPath $rulePath -Encoding UTF8 -Value @'
@{ Rules = @(
    @{ Id = 'CLI-001'; Title = 'Titre obligatoire'; ObjectType = 'User'; Severity = 'Warning'; Property = 'Title'; Operator = 'NotEmpty' }
) }
'@
        $custom = @(Test-TBADObjectCompliance -RulePath $rulePath)
        $custom | Should -Not -BeNullOrEmpty
        $custom.RuleId | Sort-Object -Unique | Should -Be @('CLI-001')
    }

    It 'refuse un fichier de règles incomplet' {
        $rulePath = Join-Path -Path $TestDrive -ChildPath 'regles-invalides.psd1'
        Set-Content -LiteralPath $rulePath -Encoding UTF8 -Value "@{ Rules = @( @{ Id = 'X'; ObjectType = 'User' } ) }"
        { Test-TBADObjectCompliance -RulePath $rulePath } | Should -Throw '*manquant*'
    }
}
