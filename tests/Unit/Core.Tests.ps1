#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.5.0' }
<#
    Tests du cœur : Initialize-TBToolbox, Get-TBContext, Invoke-TBChange, Invoke-TBDataQuery
    et fonctions internes associées (Merge-TBHashtable, Compare-TBState).
#>

BeforeAll {
    . (Join-Path -Path $PSScriptRoot -ChildPath '../TestHelpers.ps1')
}

Describe 'Initialize-TBToolbox / Get-TBContext' {
    BeforeEach {
        Import-TBTestModule -LogPath (Join-Path -Path $TestDrive -ChildPath 'init')
    }

    It 'initialise le mode demandé et crée une nouvelle session' {
        $before = Get-TBContext -Property SessionId
        $ctx = Initialize-TBToolbox -Mode Demo -LogPath (Join-Path $TestDrive 'init') -PassThru
        $ctx.Mode | Should -Be 'Demo'
        $ctx.SessionId | Should -Not -Be $before
        Get-TBContext -Property Mode | Should -Be 'Demo'
    }

    It 'crée le dossier de logs demandé' {
        $dir = Join-Path -Path $TestDrive -ChildPath 'nouveau/dossier'
        Initialize-TBToolbox -LogPath $dir
        Test-Path -Path $dir | Should -BeTrue
        (Get-TBContext).Logging.Path | Should -Be $dir
    }

    It 'applique une configuration client par-dessus la configuration par défaut' {
        $configFile = Join-Path -Path $TestDrive -ChildPath 'client.config.psd1'
        Set-Content -Path $configFile -Value "@{ General = @{ DefaultMode = 'Demo' }; Logging = @{ FileLevel = 'Debug' } }"
        $ctx = Initialize-TBToolbox -ConfigPath $configFile -LogPath (Join-Path $TestDrive 'init') -PassThru
        $ctx.Mode | Should -Be 'Demo'
        $ctx.Logging.FileLevel | Should -Be 'Debug'
        # Clé non surchargée : valeur par défaut conservée.
        $ctx.Logging.ConsoleLevel | Should -Be 'Warning'
    }

    It 'échoue clairement si le fichier de configuration est absent' {
        { Initialize-TBToolbox -ConfigPath (Join-Path $TestDrive 'absent.psd1') } | Should -Throw '*introuvable*'
    }

    It 'purge les logs plus anciens que la rétention' {
        $dir = Join-Path -Path $TestDrive -ChildPath 'purge'
        $null = New-Item -Path $dir -ItemType Directory -Force
        $old = New-Item -Path (Join-Path $dir 'ITAdminToolbox_20200101.jsonl') -ItemType File
        $old.LastWriteTime = (Get-Date).AddDays(-400)
        $other = New-Item -Path (Join-Path $dir 'autre-fichier.txt') -ItemType File
        $other.LastWriteTime = (Get-Date).AddDays(-400)
        Initialize-TBToolbox -LogPath $dir
        Test-Path -Path $old.FullName | Should -BeFalse
        Test-Path -Path $other.FullName | Should -BeTrue
    }

    It 'Get-TBContext -Property renvoie une seule valeur' {
        Get-TBContext -Property Mode | Should -Be 'Normal'
    }
}

Describe 'Merge-TBHashtable (interne)' {
    It 'fusionne récursivement sans modifier les tables d''origine' {
        InModuleScope ITAdminToolbox {
            $base = @{ Logging = @{ FileLevel = 'Info'; ConsoleLevel = 'Warning' }; A = 1 }
            $result = Merge-TBHashtable -Base $base -Override @{ Logging = @{ FileLevel = 'Debug' } }
            $result.Logging.FileLevel | Should -Be 'Debug'
            $result.Logging.ConsoleLevel | Should -Be 'Warning'
            $result.A | Should -Be 1
            $base.Logging.FileLevel | Should -Be 'Info'
        }
    }
}

Describe 'Compare-TBState (interne)' {
    It 'distingue propriétés modifiées et inchangées, y compris tableaux et ajouts' {
        InModuleScope ITAdminToolbox {
            $result = Compare-TBState -Before @{ A = 1; B = @(1, 2); C = 'x' } -After ([pscustomobject]@{ A = 1; B = @(1, 3); D = 'nouveau' })
            $result.Modified | Should -Be @('B', 'C', 'D')
            $result.Unchanged | Should -Be @('A')
        }
    }

    It 'limite la comparaison aux propriétés demandées' {
        InModuleScope ITAdminToolbox {
            $result = Compare-TBState -Before @{ A = 1; B = 2 } -After @{ A = 1; B = 3 } -Property 'A'
            $result.Modified | Should -BeNullOrEmpty
            $result.Unchanged | Should -Be @('A')
        }
    }
}

Describe 'Invoke-TBChange' {
    BeforeEach {
        Import-TBTestModule -LogPath (Join-Path -Path $TestDrive -ChildPath 'change')
        $script:state = @{ Department = 'IT'; City = 'Lyon' }
    }

    It 'renvoie Modified avec le détail avant / après' {
        $report = Invoke-TBChange -Target 'utilisateur' -GetState { $script:state.Clone() } -Change { $script:state.Department = 'Finance' }
        $report.Status | Should -Be 'Modified'
        $report.Modified | Should -Be @('Department')
        $report.Unchanged | Should -Be @('City')
        $report.Before.Department | Should -Be 'IT'
        $report.After.Department | Should -Be 'Finance'
        $report.Changes[0].Before | Should -Be 'IT'
        $report.Changes[0].After | Should -Be 'Finance'
    }

    It 'renvoie NotModified quand rien ne change' {
        $report = Invoke-TBChange -Target 'utilisateur' -GetState { $script:state.Clone() } -Change { $script:state.Department = 'IT' }
        $report.Status | Should -Be 'NotModified'
        $report.Modified | Should -BeNullOrEmpty
    }

    It 'renvoie Failed et détecte une modification partielle' {
        $report = Invoke-TBChange -Target 'utilisateur' -GetState { $script:state.Clone() } -Change {
            $script:state.City = 'Paris'
            throw 'échec au milieu'
        }
        $report.Status | Should -Be 'Failed'
        $report.Error | Should -Be 'échec au milieu'
        $report.Modified | Should -Be @('City')
        @(Get-TBLog -Level Error -FunctionName 'Invoke-TBChange') | Should -HaveCount 1
    }

    It 'n''applique rien avec -WhatIf (Simulated)' {
        $report = Invoke-TBChange -Target 'utilisateur' -GetState { $script:state.Clone() } -Change { $script:state.Department = 'Finance' } -WhatIf
        $report.Status | Should -Be 'Simulated'
        $script:state.Department | Should -Be 'IT'
    }

    It 'limite la comparaison avec -Property et journalise sous le composant donné' {
        $report = Invoke-TBChange -Target 'utilisateur' -GetState { $script:state.Clone() } -Change { $script:state.City = 'Nantes' } -Property 'Department' -Component 'EntraID'
        $report.Status | Should -Be 'NotModified'
        @(Get-TBLog -Component 'EntraID' -Level Info) | Should -HaveCount 1
    }
}

Describe 'Invoke-TBDataQuery' {
    BeforeEach {
        Import-TBTestModule -LogPath (Join-Path -Path $TestDrive -ChildPath 'query')
    }

    It 'exécute le bloc réel en mode Normal' {
        $result = Invoke-TBDataQuery -Dataset 'EntraID.Users' -LiveScript { 'réel' }
        $result | Should -Be 'réel'
    }

    It 'transmet ArgumentList au bloc réel' {
        Invoke-TBDataQuery -Dataset 'EntraID.Users' -LiveScript { param($a, $b) "$a-$b" } -ArgumentList 'x', 'y' | Should -Be 'x-y'
    }

    It 'renvoie les données factices sans exécuter le bloc réel en mode <_>' -ForEach 'Demo', 'Training' {
        Initialize-TBToolbox -Mode $_ -LogPath (Join-Path $TestDrive 'query')
        $result = @(Invoke-TBDataQuery -Dataset 'EntraID.Users' -LiveScript { throw 'ne doit pas être appelé' })
        $result.Count | Should -BeGreaterThan 0
        $result[0].UserPrincipalName | Should -Match '@contoso\.demo$'
    }
}
