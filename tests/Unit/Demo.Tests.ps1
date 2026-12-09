#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.5.0' }
<#
    Tests du mode démo : Get-TBDemoData et validité des jeux de données factices.
#>

BeforeDiscovery {
    $demoFiles = Get-ChildItem -Path (Join-Path -Path $PSScriptRoot -ChildPath '../../src/ITAdminToolbox/Data/Demo') -Filter '*.json'
}

BeforeAll {
    . (Join-Path -Path $PSScriptRoot -ChildPath '../TestHelpers.ps1')
    Import-TBTestModule -LogPath (Join-Path -Path $TestDrive -ChildPath 'demo') -Mode Demo
}

Describe 'Jeux de données factices' {
    It '<_.Name> est un tableau JSON non vide et ne contient que des domaines fictifs' -ForEach $demoFiles {
        $content = Get-Content -Path $_.FullName -Raw -Encoding UTF8
        $items = @($content | ConvertFrom-Json)
        $items.Count | Should -BeGreaterThan 0
        # Garde-fou : aucune donnée réelle de client ne doit se glisser dans les jeux factices.
        $domains = [regex]::Matches($content, '@([A-Za-z0-9\.-]+)') | ForEach-Object { $_.Groups[1].Value } | Sort-Object -Unique
        foreach ($domain in $domains) {
            $domain | Should -Match '\.(demo|example)$'
        }
    }
}

Describe 'Get-TBDemoData' {
    It 'liste les jeux disponibles' {
        $list = @(Get-TBDemoData -ListAvailable)
        $list.Dataset | Should -Contain 'EntraID.Users'
        ($list | Where-Object Dataset -eq 'EntraID.Users').ItemCount | Should -BeGreaterThan 0
    }

    It 'renvoie chaque élément séparément dans le pipeline' {
        $users = @(Get-TBDemoData -Dataset 'EntraID.Users')
        $users.Count | Should -BeGreaterThan 1
        $users[0].DisplayName | Should -Not -BeNullOrEmpty
    }

    It 'conserve les caractères accentués' {
        (Get-TBDemoData -Dataset 'EntraID.Groups').DisplayName | Should -Contain 'Équipe Finance'
    }

    It 'indique les jeux disponibles quand le nom est inconnu' {
        { Get-TBDemoData -Dataset 'Inconnu.Jeu' } | Should -Throw '*Disponibles*EntraID.Users*'
    }

    It 'accepte un dossier personnalisé avec -Path' {
        $dir = Join-Path -Path $TestDrive -ChildPath 'jeux'
        $null = New-Item -Path $dir -ItemType Directory -Force
        Set-Content -Path (Join-Path $dir 'Test.Items.json') -Value '[{"Name":"a"},{"Name":"b"}]' -Encoding UTF8
        (Get-TBDemoData -Dataset 'Test.Items' -Path $dir).Name | Should -Be @('a', 'b')
    }
}
