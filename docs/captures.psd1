# Captures automatisées de la documentation (tools/New-TBDocumentation.ps1).
# Chaque commande est exécutée en mode Démo (données factices) : ne jamais y mettre
# de commande qui se connecte à un vrai tenant. Ajouter une entrée par écran à documenter.
@{
    Captures = @(
        @{
            Name    = '01-contexte'
            Title   = 'Contexte de la Toolbox'
            Command = 'Get-TBContext | Select-Object Mode, ModuleVersion, DemoDataPath | Format-List'
        }
        @{
            Name    = '02-jeux-factices'
            Title   = 'Jeux de données factices disponibles'
            Command = 'Get-TBDemoData -ListAvailable | Format-Table Dataset, ItemCount -AutoSize'
        }
        @{
            Name    = '03-requete-demo'
            Title   = 'Requête métier en mode Démo'
            Command = 'Invoke-TBDataQuery -Dataset ''EntraID.Users'' -LiveScript { Get-MgUser -All } | Select-Object -First 6 DisplayName, Department, AccountEnabled | Format-Table -AutoSize'
        }
        @{
            Name    = '04-avant-apres'
            Title   = 'Modification avec état avant / après'
            Command = '$user = @{ Department = ''IT''; City = ''Lyon'' }; Invoke-TBChange -Target ''julie.martin@contoso.demo'' -GetState { $user.Clone() } -Change { $user.Department = ''Finance'' } -Component ''EntraID'''
        }
        @{
            Name    = '05-logs-filtres'
            Title   = 'Lecture filtrée des logs'
            Command = 'Write-TBLog -Message ''Utilisateur sans licence'' -Level Warning -Component ''EntraID''; Get-TBLog -MinimumLevel Info -Component ''EntraID'' | Format-Table -AutoSize'
        }
    )
}
