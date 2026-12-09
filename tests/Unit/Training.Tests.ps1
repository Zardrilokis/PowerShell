#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.5.0' }
<#
    Tests du mode formation : Get-TBTrainingScenario, Start-TBTraining et validité des scénarios.
#>

BeforeDiscovery {
    . (Join-Path -Path $PSScriptRoot -ChildPath '../TestHelpers.ps1')
    $scenarioFiles = Get-ChildItem -Path (Join-Path -Path $script:ModuleRoot -ChildPath 'Data/Training') -Filter '*.psd1'
    $scenarioIds = $scenarioFiles | ForEach-Object { (Import-PowerShellDataFile -Path $_.FullName).Id }
}

BeforeAll {
    . (Join-Path -Path $PSScriptRoot -ChildPath '../TestHelpers.ps1')
    Import-TBTestModule -LogPath (Join-Path -Path $TestDrive -ChildPath 'training')
}

Describe 'Format des scénarios' {
    It '<_.Name> contient les clés obligatoires' -ForEach $scenarioFiles {
        $definition = Import-PowerShellDataFile -Path $_.FullName
        foreach ($key in 'Id', 'Title', 'Description', 'Level', 'DurationMinutes', 'Steps') {
            $definition.ContainsKey($key) | Should -BeTrue -Because "la clé $key est obligatoire"
        }
        foreach ($step in $definition.Steps) {
            $step['Title'] | Should -Not -BeNullOrEmpty
            $step['Instruction'] | Should -Not -BeNullOrEmpty
            if ($step['Question']) {
                @($step['Choices']).Count | Should -BeGreaterThan 1
                [int]$step['Answer'] | Should -BeIn (1..@($step['Choices']).Count)
            }
        }
    }
}

Describe 'Get-TBTrainingScenario' {
    It 'liste les scénarios livrés' {
        $scenarios = @(Get-TBTrainingScenario)
        $scenarios.Id | Should -Contain '01-Decouverte'
        ($scenarios | Where-Object Id -eq '01-Decouverte').StepCount | Should -BeGreaterThan 0
    }

    It 'filtre par Id avec jokers' {
        Get-TBTrainingScenario -Id 'zzz*' | Should -BeNullOrEmpty
    }
}

Describe 'Start-TBTraining' {
    It 'déroule le scénario <_> sans erreur en mode non interactif et restaure le mode' -ForEach $scenarioIds {
        Mock -CommandName Write-Host -ModuleName ITAdminToolbox -MockWith { }
        $result = Start-TBTraining -Id $_ -NonInteractive
        $result.Errors | Should -Be 0
        $result.StepsCompleted | Should -Be $result.StepCount
        $result.Aborted | Should -BeFalse
        Get-TBContext -Property Mode | Should -Be 'Normal'
        @(Get-TBLog -Mode Training -Component 'Training') | Should -Not -BeNullOrEmpty
    }

    It 'permet de passer une étape puis de quitter en mode interactif' {
        Mock -CommandName Write-Host -ModuleName ITAdminToolbox -MockWith { }
        $script:answers = [System.Collections.Generic.Queue[string]]::new([string[]]@('s', 'q'))
        Mock -CommandName Read-Host -ModuleName ITAdminToolbox -MockWith { $script:answers.Dequeue() }
        $result = Start-TBTraining -Id '01-Decouverte'
        $result.StepsSkipped | Should -Be 1
        $result.Aborted | Should -BeTrue
        Get-TBContext -Property Mode | Should -Be 'Normal'
    }

    It 'compte les bonnes réponses aux questions' {
        Mock -CommandName Write-Host -ModuleName ITAdminToolbox -MockWith { }
        # Étape 1 : exécuter puis répondre 3 (bonne réponse) ; étape 2 : quitter.
        $script:answers = [System.Collections.Generic.Queue[string]]::new([string[]]@('', '3', 'q'))
        Mock -CommandName Read-Host -ModuleName ITAdminToolbox -MockWith { $script:answers.Dequeue() }
        $result = Start-TBTraining -Id '01-Decouverte'
        $result.Questions | Should -Be 1
        $result.CorrectAnswers | Should -Be 1
    }

    It 'échoue clairement si le scénario est inconnu' {
        { Start-TBTraining -Id 'inexistant' -NonInteractive } | Should -Throw '*introuvable*'
    }
}
