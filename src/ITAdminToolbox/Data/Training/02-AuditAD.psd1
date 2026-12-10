# Scénario de formation : audit Active Directory en lecture seule.
# Format décrit dans docs/modes-demo-formation.md. Les commandes s'exécutent en mode
# Training sur l'annuaire fictif contoso.demo (jeux Data/Demo/ActiveDirectory.*.json) :
# aucune connexion à un contrôleur de domaine réel. Date de référence figée : Demo.ReferenceDate.
@{
    Id              = '02-AuditAD'
    Title           = 'Audit Active Directory'
    Description     = 'Comptes inactifs, verrouillages, membres de groupes sensibles, conformité des fiches et rapport client.'
    Level           = 'Intermédiaire'
    DurationMinutes = 25

    Steps           = @(
        @{
            Title       = 'Repérer les comptes inactifs ou expirés'
            Instruction = 'Listez les utilisateurs actifs sans connexion depuis 90 jours, expirés ou qui vont expirer.'
            Hint        = 'Get-TBADInactiveAccount, seuil réglable avec -InactiveDays.'
            Command     = 'Get-TBADInactiveAccount | Format-Table SamAccountName, DaysInactive, Findings -AutoSize'
            Explanation = 'LastLogonDate est répliqué avec un retard possible de 14 jours : gardez un seuil d''au moins 30 jours.'
            Question    = 'Quel compte est signalé « Jamais connecté » ?'
            Choices     = @('sophie.durand', 'thomas.petit', 'ext.nina.roux')
            Answer      = '2'
        }
        @{
            Title       = 'Diagnostiquer un verrouillage'
            Instruction = 'Un utilisateur appelle : son compte se verrouille sans cesse. Trouvez la machine source.'
            Hint        = 'Get-TBADLockout lit les événements 4740 du PDC ; la colonne Sources donne la machine appelante.'
            Command     = 'Get-TBADLockout -Hours 24 | Format-Table SamAccountName, LockedOut, LockoutCount, LastLockout, Sources -AutoSize'
            Explanation = 'Un téléphone avec un ancien mot de passe est une cause classique de verrouillages répétés.'
            Question    = 'Quelle source revient le plus souvent pour marc.bernard ?'
            Choices     = @('PC-PAR-0043', 'MOBILE-MBERNARD', 'SRV-RDS-01')
            Answer      = '2'
        }
        @{
            Title       = 'Qui est vraiment administrateur du domaine ?'
            Instruction = 'Développez récursivement le groupe « Admins du domaine » et observez les groupes imbriqués.'
            Hint        = 'Get-TBADGroupMember -Recurse ; la colonne Via montre le chemin d''imbrication.'
            Command     = 'Get-TBADGroupMember -Identity ''Admins du domaine'' -Recurse -WarningAction SilentlyContinue | Format-Table MemberName, ObjectClass, Depth, Via -AutoSize'
            Explanation = 'Une boucle d''imbrication (GG-Admins-Delegues <-> GG-Support-N2) est détectée et signalée sans bloquer l''audit.'
            Question    = 'Par quel chemin hugo.fontaine devient-il administrateur du domaine ?'
            Choices     = @('Il est membre direct', 'Via GG-Admins-Delegues puis GG-Support-N2', 'Via GG-Admins-Postes')
            Answer      = '2'
        }
        @{
            Title       = 'Contrôler la conformité des fiches'
            Instruction = 'Appliquez les règles déclaratives (Config/Rules/ActiveDirectory.Compliance.psd1) à partir du niveau Warning.'
            Hint        = 'Test-TBADObjectCompliance -MinimumSeverity Warning ; -RuleId filtre les règles.'
            Command     = 'Test-TBADObjectCompliance -MinimumSeverity Warning | Format-Table RuleId, Severity, ObjectType, Name, Title -AutoSize'
            Explanation = 'Les règles sont des données : un client peut fournir son propre fichier avec -RulePath.'
            Question    = 'Quelle règle signale un système d''exploitation plus supporté ?'
            Choices     = @('AD-CMP-002', 'AD-CMP-003', 'AD-USR-004')
            Answer      = '2'
        }
        @{
            Title       = 'Produire le rapport client'
            Instruction = 'Exportez les constats de conformité en HTML dans un dossier temporaire.'
            Hint        = 'Export-TBReport déduit le format de l''extension ; un bandeau signale les données factices.'
            Command     = 'Test-TBADObjectCompliance | Export-TBReport -Path (Join-Path ([System.IO.Path]::GetTempPath()) ''formation-conformite-ad.html'') -Title ''Conformité AD (formation)'' | Select-Object Name, Length'
            Explanation = 'Le même rapport existe en Csv, Json et Excel (module ImportExcel).'
        }
    )
}
