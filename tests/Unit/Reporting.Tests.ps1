#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.5.0' }
<#
    Tests de Export-TBReport (Csv, Html, Json, cas sans données) en mode Demo.
#>

BeforeAll {
    . (Join-Path -Path $PSScriptRoot -ChildPath '../TestHelpers.ps1')
    Import-TBTestModule -LogPath (Join-Path -Path $TestDrive -ChildPath 'reporting') -Mode Demo
    $script:rows = @(
        [pscustomobject]@{ Name = 'Julie Martin'; When = [datetime]'2026-12-10T08:05:00'; Groups = @('GG-Finance', 'GG-Support'); Detail = [pscustomobject]@{ Site = 'Paris' } }
        [pscustomobject]@{ Name = 'Léa Chevalier'; When = $null; Groups = @(); Detail = $null }
    )
}

Describe 'Export-TBReport' {
    It 'écrit un CSV UTF-8 avec BOM, délimiteur ; et valeurs mises à plat' {
        $path = Join-Path -Path $TestDrive -ChildPath 'rapport.csv'
        $file = $script:rows | Export-TBReport -Path $path
        $file | Should -BeOfType [System.IO.FileInfo]
        $bytes = [System.IO.File]::ReadAllBytes($path)
        $bytes[0..2] | Should -Be @(0xEF, 0xBB, 0xBF)
        $data = @(Import-Csv -LiteralPath $path -Delimiter ';' -Encoding UTF8)
        $data.Count | Should -Be 2
        $data[0].When | Should -Be '2026-12-10 08:05'
        $data[0].Groups | Should -Be 'GG-Finance; GG-Support'
        $data[0].Detail | Should -Be 'Site=Paris'
        $data[1].Name | Should -Be 'Léa Chevalier'
    }

    It 'accepte un autre délimiteur' {
        $path = Join-Path -Path $TestDrive -ChildPath 'rapport-virgule.csv'
        $null = $script:rows | Export-TBReport -Path $path -Delimiter ','
        @(Import-Csv -LiteralPath $path -Delimiter ',' -Encoding UTF8).Count | Should -Be 2
    }

    It 'produit un HTML autonome avec titre et bandeau DONNÉES FACTICES' {
        $path = Join-Path -Path $TestDrive -ChildPath 'rapport.html'
        $null = $script:rows | Export-TBReport -Path $path -Title 'Audit <test>'
        $html = [System.IO.File]::ReadAllText($path, [System.Text.Encoding]::UTF8)
        $html | Should -BeLike '*<title>Audit &lt;test&gt;</title>*'
        $html | Should -BeLike '*DONNÉES FACTICES*'
        $html | Should -BeLike '*Julie Martin*'
    }

    It 'écrit un JSON relisible' {
        $path = Join-Path -Path $TestDrive -ChildPath 'export.data'
        $null = $script:rows | Export-TBReport -Path $path -Format Json
        $json = [System.IO.File]::ReadAllText($path, [System.Text.Encoding]::UTF8) | ConvertFrom-Json
        @($json).Count | Should -Be 2
        @($json)[0].Name | Should -Be 'Julie Martin'
    }

    It 'écrit en CSV si l''extension est inconnue et que -Format est absent' {
        $path = Join-Path -Path $TestDrive -ChildPath 'rapport.txt'
        $null = $script:rows | Export-TBReport -Path $path
        @(Import-Csv -LiteralPath $path -Delimiter ';' -Encoding UTF8).Count | Should -Be 2
    }

    It 'crée le dossier de destination s''il n''existe pas' {
        $path = Join-Path -Path $TestDrive -ChildPath 'Rapports/Client/rapport.json'
        $null = $script:rows | Export-TBReport -Path $path
        $path | Should -Exist
    }

    It 'ne crée aucun fichier sans données' {
        $path = Join-Path -Path $TestDrive -ChildPath 'vide.csv'
        $result = @() | Export-TBReport -Path $path -WarningVariable emptyWarning -WarningAction SilentlyContinue
        $result | Should -BeNullOrEmpty
        $path | Should -Not -Exist
        @($emptyWarning).Count | Should -Be 1
    }

    It 'exporte la sortie d''un audit de bout en bout' {
        $path = Join-Path -Path $TestDrive -ChildPath 'inactifs.csv'
        $null = Get-TBADInactiveAccount | Export-TBReport -Path $path
        @(Import-Csv -LiteralPath $path -Delimiter ';' -Encoding UTF8).Count | Should -Be 5
    }
}
