# Scénario de formation : audit des postes de travail et serveurs en lecture seule.
# Format décrit dans docs/modes-demo-formation.md. Les commandes s'exécutent en mode
# Training (jeux Data/Demo/Endpoint.*.json) : aucune connexion CIM à une machine réelle.
@{
    Id              = '03-AuditPoste'
    Title           = 'Audit des postes de travail'
    Description     = 'Inventaire matériel et logiciel, sessions ouvertes et administrateurs locaux.'
    Level           = 'Intermédiaire'
    DurationMinutes = 20

    Steps           = @(
        @{
            Title       = 'Inventorier le parc'
            Instruction = 'Lancez l''inventaire CIM des machines et repérez les alertes.'
            Hint        = 'Get-TBComputerInventory ; sans -ComputerName, toutes les machines factices sont lues.'
            Command     = 'Get-TBComputerInventory | Format-Table ComputerName, Status, OSCaption, UptimeDays, MinDiskFreePercent, Alerts -AutoSize'
            Explanation = 'Une machine injoignable apparaît avec son statut : l''audit continue sur les autres.'
            Question    = 'Quelle machine a le disque le plus plein ?'
            Choices     = @('PC-PAR-0042', 'SRV-FIC-01', 'PC-LYO-0007')
            Answer      = '2'
        }
        @{
            Title       = 'Savoir qui est connecté'
            Instruction = 'Avant une intervention, vérifiez les sessions ouvertes (console et bureau à distance).'
            Hint        = 'Get-TBLoggedOnUser -ComputerName ...'
            Command     = 'Get-TBLoggedOnUser -ComputerName SRV-RDS-01, PC-LYO-0007 | Format-Table ComputerName, UserName, SessionType, LogonTime, DurationHours -AutoSize'
            Explanation = 'Les doublons de session (même utilisateur, même type) sont regroupés : seule la plus récente est gardée.'
        }
        @{
            Title       = 'Contrôler les administrateurs locaux'
            Instruction = 'Comparez le groupe Administrateurs local à la liste attendue.'
            Hint        = '-ExpectedMember accepte des jokers ; Compliant = False signale un membre inattendu.'
            Command     = 'Get-TBLocalGroupMember -ExpectedMember ''*\Administrateur'', ''CONTOSO\Admins du domaine'', ''CONTOSO\GG-Admins-Postes'' | Where-Object Compliant -eq $false | Format-Table ComputerName, Member, MemberType, IsLocal -AutoSize'
            Explanation = 'Un utilisateur nominatif administrateur de son poste est un écart classique à remonter au client.'
            Question    = 'Quel compte du domaine est administrateur local alors qu''il ne devrait pas ?'
            Choices     = @('CONTOSO\marc.bernard', 'CONTOSO\GG-Admins-Postes', 'CONTOSO\Admins du domaine')
            Answer      = '1'
        }
    )
}
