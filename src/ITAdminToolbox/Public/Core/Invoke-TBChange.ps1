function Invoke-TBChange {
    <#
    .SYNOPSIS
        Applique une modification en capturant l'état AVANT et APRÈS, puis confirme ce qui a changé.

    .DESCRIPTION
        Brique obligatoire pour toute fonction métier qui modifie quelque chose chez un client
        (utilisateur Entra ID, boîte aux lettres, groupe, ressource Azure...). Déroulement :
          1. exécute GetState et mémorise l'état AVANT ;
          2. si confirmé (-WhatIf / -Confirm respectés), exécute Change ;
          3. exécute de nouveau GetState pour l'état APRÈS (même si Change a échoué, afin de
             détecter une modification partielle) ;
          4. compare les deux états propriété par propriété ;
          5. journalise le résultat et renvoie un rapport.

        Statut du rapport (codes stables, utilisables dans les scripts) :
          - Modified    : au moins une propriété a changé ;
          - NotModified : Change s'est exécuté sans erreur mais rien n'a changé ;
          - Failed      : Change a levé une erreur (voir Error et Modified pour un éventuel partiel) ;
          - Simulated   : exécution avec -WhatIf, rien n'a été appliqué.

    .PARAMETER Target
        Description lisible de la cible, reprise dans les logs et le rapport.
        Exemple : -Target 'Utilisateur jdupont@contoso.com'

    .PARAMETER GetState
        Bloc de script qui renvoie l'état de la cible (hashtable ou objet). Appelé avant et après.
        Exemple : -GetState { Get-MgUser -UserId 'jdupont@contoso.com' -Property Department, JobTitle }

    .PARAMETER Change
        Bloc de script qui applique la modification.
        Exemple : -Change { Update-MgUser -UserId 'jdupont@contoso.com' -Department 'Finance' }

    .PARAMETER Property
        Limite la comparaison à certaines propriétés (utile quand GetState renvoie un objet
        riche dont certaines propriétés changent en permanence, comme une date de dernière
        connexion).
        Exemple : -Property 'Department', 'JobTitle'

    .PARAMETER Component
        Composant inscrit dans les logs (permet le filtrage avec Get-TBLog -Component).
        Par défaut 'Change'. Exemple : -Component 'EntraID'

    .EXAMPLE
        $user = @{ Department = 'IT' }
        Invoke-TBChange -Target 'Utilisateur démo' -GetState { $user.Clone() } -Change { $user.Department = 'Finance' }

        Status = Modified ; Modified = Department ; Before/After montrent IT puis Finance.

    .EXAMPLE
        Invoke-TBChange -Target 'Utilisateur jdupont@contoso.com' -GetState { Get-MgUser -UserId 'jdupont@contoso.com' -Property Department, JobTitle } -Change { Update-MgUser -UserId 'jdupont@contoso.com' -Department 'Finance' } -Property 'Department', 'JobTitle' -Component 'EntraID'

        Modification réelle d'un utilisateur Entra ID ; seules Department et JobTitle sont comparées,
        les logs sont classés sous le composant EntraID.

    .EXAMPLE
        Invoke-TBChange -Target 'Boîte partagée Compta' -GetState { Get-Mailbox 'Compta' | Select-Object ProhibitSendQuota } -Change { Set-Mailbox 'Compta' -ProhibitSendQuota 50GB } -WhatIf

        Simulation : capture l'état actuel, n'applique rien, Status = Simulated.

    .OUTPUTS
        ITAdminToolbox.ChangeReport

    .NOTES
        Dépendances
          Consomme :
            - Compare-TBState : calcule les propriétés modifiées / inchangées entre avant et après.
            - Write-TBLog : journalise l'état avant, le résultat et les erreurs (composant fourni).
    #>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'Medium')]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$Target,

        [Parameter(Mandatory)]
        [scriptblock]$GetState,

        [Parameter(Mandatory)]
        [scriptblock]$Change,

        [Parameter()]
        [string[]]$Property,

        [Parameter()]
        [string]$Component = 'Change'
    )

    $before = & $GetState
    Write-TBLog -Message "Avant modification : $Target" -Level Debug -Component $Component -Data @{
        Before = (ConvertTo-Json -InputObject $before -Compress -Depth 4)
    }

    $status = $null
    $errorRecord = $null

    if ($PSCmdlet.ShouldProcess($Target, 'Appliquer la modification')) {
        try {
            $null = & $Change
        }
        catch {
            $errorRecord = $_
            $status = 'Failed'
        }
        $after = & $GetState
    }
    else {
        $after = $before
        $status = 'Simulated'
    }

    $comparison = Compare-TBState -Before $before -After $after -Property $Property

    if (-not $status) {
        if ($comparison.Modified.Count -gt 0) { $status = 'Modified' } else { $status = 'NotModified' }
    }

    $report = [pscustomobject]@{
        PSTypeName = 'ITAdminToolbox.ChangeReport'
        Timestamp  = Get-Date
        Target     = $Target
        Status     = $status
        Modified   = $comparison.Modified
        Unchanged  = $comparison.Unchanged
        Changes    = $comparison.Changes
        Before     = $before
        After      = $after
        Error      = $(if ($errorRecord) { $errorRecord.Exception.Message } else { $null })
        SessionId  = $script:TBContext.SessionId
        Mode       = $script:TBContext.Mode
    }

    $summary = 'Modifié : {0} | Inchangé : {1}' -f ($comparison.Modified -join ', '), ($comparison.Unchanged -join ', ')
    $logData = @{ Status = $status; Modified = $comparison.Modified; Unchanged = $comparison.Unchanged }
    switch ($status) {
        'Failed' {
            Write-TBLog -Message "Échec de la modification de $Target. $summary" -Level Error -Component $Component -Data $logData -ErrorRecord $errorRecord
        }
        'Simulated' {
            Write-TBLog -Message "Simulation (WhatIf) sur $Target : aucune modification appliquée." -Level Info -Component $Component -Data $logData
        }
        default {
            Write-TBLog -Message "Modification de $Target : $status. $summary" -Level Info -Component $Component -Data $logData
        }
    }

    return $report
}
