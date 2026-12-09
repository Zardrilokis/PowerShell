function Start-TBTraining {
    <#
    .SYNOPSIS
        Lance un scénario de formation guidé sur les données factices.

    .DESCRIPTION
        Fait passer la Toolbox en mode Training (données factices, aucune connexion réelle),
        puis déroule les étapes du scénario : titre, consigne, commande de démonstration
        exécutée et commentée, question de validation facultative. Le mode précédent est
        restauré à la fin, même en cas d'interruption.

        En mode interactif, à chaque étape :
          [Entrée] exécuter la commande, [i] afficher l'indice, [s] passer l'étape, [q] quitter.

        Toutes les actions sont journalisées (Mode = Training) : le formateur peut ensuite
        relire le parcours du stagiaire avec Get-TBLog -Mode Training.

    .PARAMETER Id
        Identifiant du scénario (voir Get-TBTrainingScenario). Exemple : -Id '01-Decouverte'

    .PARAMETER Path
        Dossier des scénarios, prioritaire sur le contexte.
        Exemple : -Path 'C:\Formation\Scenarios'

    .PARAMETER NonInteractive
        Déroule toutes les étapes sans pause ni question (démonstration projetée, tests
        automatisés, génération de documentation). Exemple : -NonInteractive

    .EXAMPLE
        Start-TBTraining -Id '01-Decouverte'

        Lance le scénario de découverte en mode guidé.

    .EXAMPLE
        Start-TBTraining -Id '01-Decouverte' -NonInteractive

        Déroule le scénario d'une traite (par exemple pour une démonstration projetée).

    .EXAMPLE
        Start-TBTraining -Id 'Audit-*' -Path 'C:\Formation\Scenarios'

        Lance le premier scénario « Audit-* » d'un dossier de formation personnalisé.

    .OUTPUTS
        ITAdminToolbox.TrainingResult

    .NOTES
        Dépendances
          Consomme :
            - Get-TBTrainingScenario : charge la définition du scénario.
            - Switch-TBContextMode : passe en mode Training puis restaure le mode précédent.
            - Write-TBLog : journalise le début, chaque étape, les erreurs et la fin (composant Training).
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingWriteHost', '', Justification = 'Interface de formation en console.')]
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Ne modifie que le mode de la session, restauré à la fin.')]
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory, Position = 0)]
        [string]$Id,

        [Parameter()]
        [string]$Path,

        [Parameter()]
        [switch]$NonInteractive
    )

    $scenario = Get-TBTrainingScenario -Id $Id -Path $Path | Select-Object -First 1
    if (-not $scenario) {
        throw "Scénario de formation '$Id' introuvable. Utilisez Get-TBTrainingScenario pour la liste."
    }

    $previousMode = Switch-TBContextMode -Mode 'Training'
    Write-TBLog -Message "Début du scénario '$($scenario.Id)'" -Level Info -Component 'Training' -Data @{ Scenario = $scenario.Id }

    $completed = 0
    $skipped = 0
    $errors = 0
    $questions = 0
    $correct = 0
    $aborted = $false

    try {
        Write-Host ''
        Write-Host ('=' * 70) -ForegroundColor DarkCyan
        Write-Host " FORMATION : $($scenario.Title)" -ForegroundColor Cyan
        if ($scenario.Description) { Write-Host " $($scenario.Description)" -ForegroundColor Gray }
        Write-Host ('=' * 70) -ForegroundColor DarkCyan

        $index = 0
        foreach ($step in $scenario.Steps) {
            $index++
            Write-Host ''
            Write-Host ("[Étape {0}/{1}] {2}" -f $index, $scenario.StepCount, $step['Title']) -ForegroundColor Yellow
            if ($step['Instruction']) { Write-Host "  Consigne : $($step['Instruction'])" }

            # Choix de l'action (interactif) : exécuter, indice, passer, quitter.
            $action = 'run'
            if (-not $NonInteractive) {
                $decided = $false
                while (-not $decided) {
                    $answer = Read-Host '  [Entrée] exécuter | [i] indice | [s] passer | [q] quitter'
                    switch ($answer) {
                        'i' {
                            if ($step['Hint']) { Write-Host "  Indice : $($step['Hint'])" -ForegroundColor DarkYellow }
                            else { Write-Host '  Pas d''indice pour cette étape.' -ForegroundColor DarkGray }
                        }
                        's' { $action = 'skip'; $decided = $true }
                        'q' { $action = 'quit'; $decided = $true }
                        default { $action = 'run'; $decided = $true }
                    }
                }
            }

            if ($action -eq 'quit') {
                $aborted = $true
                Write-TBLog -Message "Scénario interrompu à l'étape $index" -Level Info -Component 'Training'
                break
            }
            if ($action -eq 'skip') {
                $skipped++
                Write-TBLog -Message "Étape $index passée : $($step['Title'])" -Level Info -Component 'Training'
                continue
            }

            if ($step['Command']) {
                Write-Host "  PS> $($step['Command'])" -ForegroundColor Green
                try {
                    # Les commandes proviennent des fichiers de scénario de la Toolbox (données de confiance).
                    $output = & ([scriptblock]::Create($step['Command'])) 2>&1 | Out-String -Width 120
                    Write-Host $output.TrimEnd()
                }
                catch {
                    $errors++
                    Write-Host "  Erreur : $($_.Exception.Message)" -ForegroundColor Red
                    Write-TBLog -Message "Erreur à l'étape $index" -Level Warning -Component 'Training' -ErrorRecord $_
                }
            }
            if ($step['Explanation']) { Write-Host "  À retenir : $($step['Explanation'])" -ForegroundColor Cyan }

            if ($step['Question'] -and -not $NonInteractive) {
                $questions++
                Write-Host "  Question : $($step['Question'])" -ForegroundColor Magenta
                $choiceIndex = 0
                foreach ($choice in @($step['Choices'])) {
                    $choiceIndex++
                    Write-Host "    $choiceIndex. $choice"
                }
                $reply = Read-Host '  Votre réponse (numéro)'
                if ([string]$reply -eq [string]$step['Answer']) {
                    $correct++
                    Write-Host '  Bonne réponse.' -ForegroundColor Green
                }
                else {
                    Write-Host "  Réponse attendue : $($step['Answer'])" -ForegroundColor Red
                }
            }

            $completed++
            Write-TBLog -Message "Étape $index terminée : $($step['Title'])" -Level Info -Component 'Training'
        }
    }
    finally {
        $null = Switch-TBContextMode -Mode $previousMode
        Write-TBLog -Message "Fin du scénario '$($scenario.Id)'" -Level Info -Component 'Training' -Data @{
            Completed = $completed; Skipped = $skipped; Errors = $errors; Aborted = $aborted
        }
    }

    [pscustomobject]@{
        PSTypeName     = 'ITAdminToolbox.TrainingResult'
        ScenarioId     = $scenario.Id
        Title          = $scenario.Title
        StepCount      = $scenario.StepCount
        StepsCompleted = $completed
        StepsSkipped   = $skipped
        Errors         = $errors
        Aborted        = $aborted
        Questions      = $questions
        CorrectAnswers = $correct
    }
}
