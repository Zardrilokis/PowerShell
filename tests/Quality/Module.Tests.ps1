#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.5.0' }
<#
    Contrôle de la structure du module : manifeste, exports, règle « une fonction par fichier ».
#>

BeforeDiscovery {
    $repoRoot = Split-Path -Path (Split-Path -Path $PSScriptRoot -Parent) -Parent
    Import-Module -Name (Join-Path $repoRoot 'build/ITAdminToolbox.DevTools.psm1') -Force
    $functions = @(Get-TBSourceFunction -ModulePath (Join-Path $repoRoot 'src/ITAdminToolbox'))
}

BeforeAll {
    . (Join-Path -Path $PSScriptRoot -ChildPath '../TestHelpers.ps1')
}

Describe 'Manifeste du module' {
    It 'est valide' {
        { Test-ModuleManifest -Path $script:ManifestPath -ErrorAction Stop } | Should -Not -Throw
    }

    It 'exporte exactement les fonctions du dossier Public' {
        $manifest = Import-PowerShellDataFile -Path $script:ManifestPath
        $publicFiles = Get-ChildItem -Path (Join-Path $script:ModuleRoot 'Public') -Filter '*.ps1' -Recurse | ForEach-Object { $_.BaseName }
        ($manifest.FunctionsToExport | Sort-Object) | Should -Be ($publicFiles | Sort-Object)
    }

    It 's''importe sans erreur et n''exporte aucune fonction interne' {
        Import-Module -Name $script:ManifestPath -Force -ErrorAction Stop
        $exported = (Get-Module -Name ITAdminToolbox).ExportedFunctions.Keys
        $privateFiles = Get-ChildItem -Path (Join-Path $script:ModuleRoot 'Private') -Filter '*.ps1' -Recurse | ForEach-Object { $_.BaseName }
        foreach ($name in $privateFiles) {
            $exported | Should -Not -Contain $name
        }
    }
}

Describe 'Fichier de <_.Name>' -ForEach $functions {
    It 'porte le nom de la fonction et n''en contient qu''une' {
        $_.FileName | Should -Be $_.Name
        $_.FileCount | Should -Be 1
        $_.ParseErrors | Should -Be 0
    }

    It 'utilise le préfixe TB et un verbe approuvé' {
        $_.Name | Should -Match '^[A-Za-z]+-TB[A-Za-z]+$'
        (Get-Verb).Verb | Should -Contain ($_.Name -split '-')[0]
    }
}
