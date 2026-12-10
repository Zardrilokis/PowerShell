# Modes Démo et Formation

## Mode Démo

```powershell
Initialize-TBToolbox -Mode Demo
```

Les fonctions métier lisent leurs données via `Invoke-TBDataQuery` : en mode `Demo` (et
`Training`), le bloc `-LiveScript` n'est **jamais** exécuté et le jeu factice correspondant est
renvoyé. Aucune connexion, aucun module Microsoft requis : idéal pour une démonstration
commerciale, un poste de formation, les tests et les captures de documentation.

### Jeux de données factices

`src/ITAdminToolbox/Data/Demo/<Domaine>.<Objet>.json` : tableau JSON d'objets reprenant les
noms de propriétés des cmdlets réelles (Graph, Exchange, Az) pour que le code métier soit
identique dans les deux modes. Tenant fictif `contoso.demo`.

| Jeu | Contenu | Anomalies volontaires (pour les audits) |
|---|---|---|
| `EntraID.Users` | 13 utilisateurs | comptes désactivés, sans licence, sans MFA, invité inactif |
| `EntraID.Groups` | 4 groupes | groupe sans propriétaire, groupe vide |
| `ExchangeOnline.Mailboxes` | 14 boîtes | transfert externe, quota presque atteint |
| `Azure.ResourceGroups` | 4 groupes de ressources | groupe sans tag, groupe vide |
| `ActiveDirectory.Users` | 14 utilisateurs | inactif, jamais connecté, expiré, expire bientôt, mot de passe expiré, verrouillé, mot de passe sans expiration, fiche incomplète dans `CN=Users` |
| `ActiveDirectory.Computers` | 10 ordinateurs | inactif, désactivé, sans description, Windows 7 dans `CN=Computers`, Server 2012 R2 |
| `ActiveDirectory.Groups` | 8 groupes | boucle d'imbrication, membre inconnu (FSP), groupe vide, groupe sans gestionnaire |
| `ActiveDirectory.LockoutEvents` | 5 événements 4740 | verrouillages répétés depuis un mobile |
| `Endpoint.ComputerInventory` | 6 machines | disque presque plein, pas de redémarrage, correctifs anciens, machine injoignable |
| `Endpoint.LoggedOnUsers` | 6 sessions | session en double, sessions RDP, machine injoignable |
| `Endpoint.LocalGroupMembers` | 17 appartenances | utilisateur nominatif et compte local hors liste blanche |

### Date de référence figée

Les audits calculent des durées (jours d'inactivité, ancienneté d'un correctif...). En mode
`Demo` / `Training`, « aujourd'hui » vaut `Demo.ReferenceDate` de la configuration
(`2026-12-10 09:00` par défaut) : les mêmes anomalies ressortent quelle que soit la date de
la démonstration. Mettre `ReferenceDate = ''` pour utiliser la date du jour.

Un test vérifie que les jeux ne contiennent que des domaines `.demo` / `.example` (garde-fou
contre l'introduction de données réelles de client). Un autre jeu peut être utilisé via la
configuration `Demo.DataPath` ou `Get-TBDemoData -Path`.

## Mode Formation

```powershell
Get-TBTrainingScenario                    # liste des scénarios
Start-TBTraining -Id '01-Decouverte'      # parcours guidé (aussi : 02-AuditAD, 03-AuditPoste)
Get-TBLog -Mode Training                  # relecture par le formateur
```

Le mode `Training` utilise les données factices ; le mode précédent est restauré à la fin.
`-NonInteractive` déroule tout sans pause (démonstration projetée, tests).

### Format d'un scénario (`Data/Training/<Id>.psd1`)

```powershell
@{
    Id = '02-AuditEntra'; Title = 'Auditer les comptes Entra ID'; Level = 'Intermédiaire'
    Description = '...'; DurationMinutes = 20
    Steps = @(
        @{
            Title       = 'Repérer les comptes désactivés'
            Instruction = 'Consigne affichée au stagiaire.'
            Hint        = 'Indice affiché sur demande [i].'
            Command     = 'Commande de démonstration exécutée sur les données factices'
            Explanation = 'Ce qu''il faut retenir.'
            Question    = 'Question facultative ?'; Choices = @('A', 'B', 'C'); Answer = '2'
        }
    )
}
```

Chaque scénario livré est exécuté par les tests Pester (`-NonInteractive`, zéro erreur exigée).
