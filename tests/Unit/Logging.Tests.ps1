#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.5.0' }
<#
    Tests du système de journalisation : Write-TBLog, Get-TBLog, Set-TBLogConfig.
#>

BeforeAll {
    . (Join-Path -Path $PSScriptRoot -ChildPath '../TestHelpers.ps1')
}

Describe 'Write-TBLog' {
    BeforeEach {
        $logDir = Join-Path -Path $TestDrive -ChildPath ([guid]::NewGuid().ToString('N'))
        Import-TBTestModule -LogPath $logDir
    }

    It 'écrit une ligne JSON avec tous les champs attendus' {
        Write-TBLog -Message 'Bonjour' -Level Warning -Component 'Test' -Data @{ Cle = 'Valeur' }
        $file = Get-ChildItem -Path $logDir -Filter 'ITAdminToolbox_*.jsonl'
        $file | Should -HaveCount 1
        $entry = Get-Content -Path $file.FullName -Encoding UTF8 | Select-Object -Last 1 | ConvertFrom-Json
        $entry.Message | Should -Be 'Bonjour'
        $entry.Level | Should -Be 'Warning'
        $entry.Component | Should -Be 'Test'
        $entry.Data.Cle | Should -Be 'Valeur'
        $entry.SessionId | Should -Be (Get-TBContext -Property SessionId)
        $entry.Mode | Should -Be 'Normal'
    }

    It 'détecte la fonction appelante' {
        function Test-TBAppelant { Write-TBLog -Message 'depuis une fonction' -Component 'Test' }
        Test-TBAppelant
        (Get-TBLog -Pattern 'depuis une fonction').Function | Should -Be 'Test-TBAppelant'
    }

    It 'respecte le seuil FileLevel' {
        Set-TBLogConfig -FileLevel Warning
        Write-TBLog -Message 'trop bas' -Level Info -Component 'Seuil'
        Write-TBLog -Message 'assez haut' -Level Error -Component 'Seuil'
        $entries = @(Get-TBLog -Component 'Seuil')
        $entries | Should -HaveCount 1
        $entries[0].Message | Should -Be 'assez haut'
    }

    It 'détaille une erreur passée avec -ErrorRecord' {
        try { throw [System.InvalidOperationException]::new('boum') }
        catch { Write-TBLog -Message 'échec' -Level Error -Component 'Test' -ErrorRecord $_ }
        $entry = Get-TBLog -Level Error | Select-Object -Last 1
        $entry.Error.Message | Should -Be 'boum'
        $entry.Error.Type | Should -Be 'System.InvalidOperationException'
    }

    It 'n''écrit rien quand la journalisation fichier est désactivée' {
        Set-TBLogConfig -Enabled $false
        Write-TBLog -Message 'invisible' -Level Critical -Component 'Off'
        Set-TBLogConfig -Enabled $true
        Get-TBLog -Component 'Off' | Should -BeNullOrEmpty
    }

    It 'renvoie l''entrée avec -PassThru' {
        $entry = Write-TBLog -Message 'retour' -Level Debug -PassThru
        $entry.PSObject.TypeNames | Should -Contain 'ITAdminToolbox.LogEntry'
        $entry.Message | Should -Be 'retour'
    }

    It 'ne lève pas d''erreur si le dossier de logs devient inaccessible' {
        (Get-TBContext -Property Logging).Path = Join-Path -Path $TestDrive -ChildPath 'inexistant/sous/dossier'
        { Write-TBLog -Message 'perdu' -Level Error -WarningAction SilentlyContinue } | Should -Not -Throw
    }
}

Describe 'Get-TBLog' {
    BeforeAll {
        $logDir = Join-Path -Path $TestDrive -ChildPath 'filtres'
        Import-TBTestModule -LogPath $logDir
        Write-TBLog -Message 'debug entra' -Level Debug -Component 'EntraID'
        Write-TBLog -Message 'info exchange' -Level Info -Component 'ExchangeOnline'
        Write-TBLog -Message 'warning exchange licence' -Level Warning -Component 'ExchangeOnPrem'
        Write-TBLog -Message 'erreur azure' -Level Error -Component 'Azure'
        Write-TBLog -Message 'critique entra' -Level Critical -Component 'EntraID'
        # Ligne corrompue : doit être ignorée.
        $file = Get-ChildItem -Path $logDir -Filter '*.jsonl' | Select-Object -First 1
        Add-Content -Path $file.FullName -Value '{ ceci n''est pas du JSON'
    }

    It 'filtre par niveau exact' {
        (Get-TBLog -Level Error, Critical).Message |
            Should -Be @('erreur azure', 'critique entra')
    }

    It 'filtre par niveau minimum' {
        @(Get-TBLog -MinimumLevel Warning | Where-Object Component -ne 'Logging') | Should -HaveCount 3
    }

    It 'filtre par composant avec jokers' {
        @(Get-TBLog -Component 'Exchange*') | Should -HaveCount 2
    }

    It 'filtre par motif dans le message' {
        (Get-TBLog -Pattern 'licence').Component | Should -Be 'ExchangeOnPrem'
    }

    It 'filtre par session et par mode' {
        $session = Get-TBContext -Property SessionId
        @(Get-TBLog -SessionId $session -Mode Normal -Component 'EntraID') | Should -HaveCount 2
        Get-TBLog -SessionId 'inconnue' | Should -BeNullOrEmpty
        Get-TBLog -Mode Demo | Should -BeNullOrEmpty
    }

    It 'filtre par période' {
        Get-TBLog -Since (Get-Date).AddMinutes(5) | Should -BeNullOrEmpty
        @(Get-TBLog -Until (Get-Date).AddMinutes(5) -Component 'Azure') | Should -HaveCount 1
    }

    It 'limite aux N dernières entrées' {
        (Get-TBLog -Last 1).Message | Should -Be 'critique entra'
    }

    It 'filtre par fonction émettrice' {
        @(Get-TBLog -FunctionName 'Set-TBLogConfig') | Should -Not -BeNullOrEmpty
    }

    It 'accepte un fichier précis via -Path' {
        $file = Get-ChildItem -Path $logDir -Filter '*.jsonl' | Select-Object -First 1
        @(Get-TBLog -Path $file.FullName -Component 'Azure') | Should -HaveCount 1
    }

    It 'avertit si le chemin n''existe pas' {
        Get-TBLog -Path (Join-Path $TestDrive 'absent') -WarningVariable warn -WarningAction SilentlyContinue | Should -BeNullOrEmpty
        $warn | Should -Not -BeNullOrEmpty
    }
}

Describe 'Set-TBLogConfig' {
    BeforeEach {
        Import-TBTestModule -LogPath (Join-Path -Path $TestDrive -ChildPath 'config')
    }

    It 'modifie les seuils et renvoie la configuration avec -PassThru' {
        $config = Set-TBLogConfig -ConsoleLevel Error -FileLevel Verbose -PassThru
        $config.ConsoleLevel | Should -Be 'Error'
        $config.FileLevel | Should -Be 'Verbose'
    }

    It 'crée et utilise un nouveau dossier de logs' {
        $newDir = Join-Path -Path $TestDrive -ChildPath 'nouveau'
        Set-TBLogConfig -Path $newDir
        Write-TBLog -Message 'ailleurs' -Level Error
        Get-ChildItem -Path $newDir -Filter '*.jsonl' | Should -Not -BeNullOrEmpty
    }

    It 'ne modifie rien avec -WhatIf' {
        Set-TBLogConfig -ConsoleLevel Critical -WhatIf
        (Get-TBContext -Property Logging).ConsoleLevel | Should -Be 'None'
    }
}
