#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.5.0' }
<#
    Contrôle qualité de la documentation intégrée (comment-based help) de TOUTES les fonctions
    du module (publiques et internes). Règles (docs/conventions.md) :
      - SYNOPSIS, DESCRIPTION et au moins un EXAMPLE ;
      - chaque paramètre est décrit (.PARAMETER) ;
      - chaque paramètre est illustré dans au moins un exemple (-NomParametre) ;
      - une section .NOTES « Dépendances / Consomme : » est présente.
#>

BeforeDiscovery {
    $repoRoot = Split-Path -Path (Split-Path -Path $PSScriptRoot -Parent) -Parent
    Import-Module -Name (Join-Path $repoRoot 'build/ITAdminToolbox.DevTools.psm1') -Force
    $functions = @(Get-TBSourceFunction -ModulePath (Join-Path $repoRoot 'src/ITAdminToolbox'))
}

Describe 'Aide de <_.Name> (<_.Visibility>)' -ForEach $functions {
    BeforeAll {
        $function = $_
        $help = $function.Help
    }

    It 'possède une aide intégrée' {
        $help | Should -Not -BeNullOrEmpty
    }

    It 'possède un SYNOPSIS et une DESCRIPTION' {
        $help.Synopsis | Should -Not -BeNullOrEmpty
        $help.Description | Should -Not -BeNullOrEmpty
    }

    It 'possède au moins un EXAMPLE' {
        @($help.Examples).Count | Should -BeGreaterThan 0
    }

    It 'décrit chaque paramètre' {
        foreach ($parameter in $function.Parameters) {
            $help.Parameters.Keys | Should -Contain $parameter.ToUpperInvariant() -Because "le paramètre -$parameter doit avoir une section .PARAMETER"
            $help.Parameters[$parameter.ToUpperInvariant()] | Should -Not -BeNullOrEmpty
        }
    }

    It 'illustre chaque paramètre dans un exemple' {
        $allExamples = $help.Examples -join "`n"
        foreach ($parameter in $function.Parameters) {
            $allExamples | Should -Match "-$parameter\b" -Because "le paramètre -$parameter doit apparaître dans au moins un .EXAMPLE"
        }
    }

    It 'déclare ses dépendances dans .NOTES' {
        $help.Notes | Should -Match 'Consomme\s*:' -Because 'la section .NOTES doit contenir « Dépendances / Consomme : »'
    }
}
