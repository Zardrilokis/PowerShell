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
        @{
            Name    = '06-ad-comptes-inactifs'
            Title   = 'AD : comptes inactifs, expirés ou à expirer'
            Command = 'Get-TBADInactiveAccount | Format-Table SamAccountName, DaysInactive, Findings -AutoSize'
        }
        @{
            Name    = '07-ad-verrouillages'
            Title   = 'AD : verrouillages et machines sources'
            Command = 'Get-TBADLockout | Format-Table SamAccountName, LockedOut, LockoutCount, LastLockout, Sources -AutoSize'
        }
        @{
            Name    = '08-ad-membres-recursifs'
            Title   = 'AD : membres effectifs d''un groupe sensible'
            Command = 'Get-TBADGroupMember -Identity ''Admins du domaine'' -Recurse -WarningAction SilentlyContinue | Format-Table MemberName, ObjectClass, Depth, Via -AutoSize'
        }
        @{
            Name    = '09-ad-conformite'
            Title   = 'AD : conformité des fiches'
            Command = 'Test-TBADObjectCompliance -MinimumSeverity Warning | Format-Table RuleId, Severity, ObjectType, Name, Title -AutoSize'
        }
        @{
            Name    = '10-poste-inventaire'
            Title   = 'Postes : inventaire et alertes'
            Command = 'Get-TBComputerInventory | Format-Table ComputerName, Status, OSCaption, UptimeDays, MinDiskFreePercent, Alerts -AutoSize'
        }
        @{
            Name    = '11-poste-sessions'
            Title   = 'Postes : utilisateurs connectés'
            Command = 'Get-TBLoggedOnUser | Format-Table ComputerName, UserName, SessionType, LogonTime, DurationHours -AutoSize'
        }
        @{
            Name    = '12-poste-admins-locaux'
            Title   = 'Postes : administrateurs locaux hors liste blanche'
            Command = 'Get-TBLocalGroupMember -ExpectedMember ''*\Administrateur'', ''CONTOSO\Admins du domaine'', ''CONTOSO\GG-Admins-Postes'' | Format-Table ComputerName, Member, MemberType, Compliant -AutoSize'
        }
    )
}
