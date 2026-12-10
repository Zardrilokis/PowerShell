# Scénario de formation : prise en main du socle de la Toolbox.
# Format décrit dans docs/modes-demo-formation.md. Les commandes s'exécutent en mode
# Training (données factices) : aucune connexion à un tenant réel.
@{
    Id              = '01-Decouverte'
    Title           = 'Découverte de la Toolbox'
    Description     = 'Contexte, données factices, journalisation et modification avec avant/après.'
    Level           = 'Débutant'
    DurationMinutes = 15

    Steps           = @(
        @{
            Title       = 'Vérifier le contexte'
            Instruction = 'Avant toute action chez un client, vérifiez le mode et la session en cours.'
            Hint        = 'Get-TBContext renvoie le mode, la session et le dossier des logs.'
            Command     = 'Get-TBContext | Select-Object Mode, SessionId, ModuleVersion | Format-List'
            Explanation = 'En mode Training ou Demo, aucune commande ne touche un vrai tenant.'
            Question    = 'Dans quel mode toutes les requêtes interrogent-elles le vrai tenant ?'
            Choices     = @('Demo', 'Training', 'Normal')
            Answer      = '3'
        }
        @{
            Title       = 'Explorer les données factices'
            Instruction = 'Listez les jeux de données disponibles puis affichez quelques utilisateurs.'
            Hint        = 'Get-TBDemoData -ListAvailable, puis Get-TBDemoData -Dataset <nom>.'
            Command     = "Get-TBDemoData -ListAvailable | Format-Table Dataset, ItemCount -AutoSize; Get-TBDemoData -Dataset 'EntraID.Users' | Select-Object -First 5 DisplayName, Department, AccountEnabled | Format-Table -AutoSize"
            Explanation = 'Les jeux factices simulent le tenant fictif contoso.demo.'
        }
        @{
            Title       = 'Interroger comme une vraie fonction métier'
            Instruction = 'Utilisez Invoke-TBDataQuery : en mode Training, la requête réelle n''est pas exécutée.'
            Hint        = 'Le bloc LiveScript ne sera exécuté qu''en mode Normal.'
            Command     = 'Invoke-TBDataQuery -Dataset ''EntraID.Users'' -LiveScript { throw ''Jamais exécuté en formation'' } | Where-Object AccountEnabled -eq $false | Select-Object DisplayName, UserPrincipalName | Format-Table -AutoSize'
            Explanation = 'Toute fonction métier construite sur Invoke-TBDataQuery fonctionne en démo et en formation.'
        }
        @{
            Title       = 'Journaliser et filtrer'
            Instruction = 'Écrivez une entrée de log, puis retrouvez-la avec un filtre.'
            Hint        = 'Write-TBLog -Component ..., puis Get-TBLog -Component ...'
            Command     = "Write-TBLog -Message 'Exercice de formation' -Level Warning -Component 'Formation'; Get-TBLog -Component 'Formation' -Last 3 | Format-Table Timestamp, Level, Component, Message -AutoSize"
            Explanation = 'Filtres utiles : -MinimumLevel, -Component, -SessionId, -Since, -Pattern.'
            Question    = 'Quel paramètre de Get-TBLog renvoie Warning, Error et Critical ?'
            Choices     = @('-Level Warning', '-MinimumLevel Warning', '-Pattern Warning')
            Answer      = '2'
        }
        @{
            Title       = 'Modifier avec un état avant / après'
            Instruction = 'Changez le service d''un utilisateur factice avec Invoke-TBChange et lisez le rapport.'
            Hint        = 'GetState capture l''état, Change applique la modification.'
            Command     = '$user = @{ UserPrincipalName = ''julie.martin@contoso.demo''; Department = ''IT'' }; Invoke-TBChange -Target ''julie.martin@contoso.demo'' -GetState { $user.Clone() } -Change { $user.Department = ''Finance'' } -Component ''Formation'' | Select-Object Target, Status, Modified, Unchanged | Format-List'
            Explanation = 'Le rapport confirme ce qui a été modifié (Modified) et ce qui ne l''a pas été (Unchanged).'
        }
    )
}
