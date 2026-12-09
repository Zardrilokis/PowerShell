#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.5.0' }
<#
    Contrôle des dépendances entre fonctions : la liste « Consomme : » de .NOTES doit
    correspondre EXACTEMENT aux fonctions du module réellement appelées (analyse AST).
    Le graphe inverse (« consommé par ») est généré par tools/New-TBDocumentation.ps1.
#>

BeforeDiscovery {
    $repoRoot = Split-Path -Path (Split-Path -Path $PSScriptRoot -Parent) -Parent
    Import-Module -Name (Join-Path $repoRoot 'build/ITAdminToolbox.DevTools.psm1') -Force
    $functions = @(Get-TBSourceFunction -ModulePath (Join-Path $repoRoot 'src/ITAdminToolbox'))
}

Describe 'Dépendances de <_.Name>' -ForEach $functions {
    BeforeAll {
        $function = $_
    }

    It 'déclare toutes les fonctions qu''elle appelle' {
        $declared = @($function.Declared | ForEach-Object { $_.Name })
        foreach ($call in $function.Calls) {
            $declared | Should -Contain $call -Because "$($function.Name) appelle $call : l'ajouter dans .NOTES > Consomme"
        }
    }

    It 'ne déclare que des fonctions réellement appelées' {
        foreach ($item in $function.Declared) {
            $function.Calls | Should -Contain $item.Name -Because "$($function.Name) n'appelle plus $($item.Name) : le retirer de .NOTES > Consomme"
        }
    }

    It 'explique comment chaque dépendance est utilisée' {
        foreach ($item in $function.Declared) {
            $item.Description | Should -Not -BeNullOrEmpty -Because "indiquer après « $($item.Name) : » comment la fonction est utilisée"
        }
    }
}
