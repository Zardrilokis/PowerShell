function Remove-TBOldLog {
    <#
    .SYNOPSIS
        Supprime les fichiers de log plus anciens que la durée de rétention.

    .DESCRIPTION
        Parcourt le dossier de logs et supprime les fichiers ITAdminToolbox_*.jsonl dont la
        date de dernière modification dépasse RetentionDays jours. Ne supprime jamais
        d'autres fichiers. RetentionDays = 0 désactive la purge.
        Prend en charge -WhatIf / -Confirm.

    .PARAMETER Path
        Dossier des logs. Exemple : "$env:LOCALAPPDATA\ITAdminToolbox\Logs"

    .PARAMETER RetentionDays
        Nombre de jours de conservation. 0 = aucune suppression. Exemple : 30

    .EXAMPLE
        Remove-TBOldLog -Path 'C:\Temp\Logs' -RetentionDays 30

        Supprime les logs de plus de 30 jours dans C:\Temp\Logs.

    .EXAMPLE
        Remove-TBOldLog -Path 'C:\Temp\Logs' -RetentionDays 7 -WhatIf

        Affiche les fichiers qui seraient supprimés sans les supprimer.

    .OUTPUTS
        Aucune.

    .NOTES
        Dépendances
          Consomme :
            - Write-TBLog : trace chaque suppression (niveau Debug, composant Logging).
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [Parameter(Mandatory)]
        [string]$Path,

        [Parameter(Mandatory)]
        [ValidateRange(0, 3650)]
        [int]$RetentionDays
    )

    if ($RetentionDays -eq 0 -or -not (Test-Path -LiteralPath $Path -PathType Container)) {
        return
    }

    $limit = (Get-Date).AddDays(-$RetentionDays)
    $oldFiles = Get-ChildItem -LiteralPath $Path -Filter 'ITAdminToolbox_*.jsonl' -File |
        Where-Object { $_.LastWriteTime -lt $limit }

    foreach ($file in $oldFiles) {
        if ($PSCmdlet.ShouldProcess($file.FullName, 'Supprimer le fichier de log expiré')) {
            Remove-Item -LiteralPath $file.FullName -Force -ErrorAction SilentlyContinue
            Write-TBLog -Message "Log expiré supprimé : $($file.Name)" -Level Debug -Component 'Logging'
        }
    }
}
