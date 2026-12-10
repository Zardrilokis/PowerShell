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

Un test vérifie que les jeux ne contiennent que des domaines `.demo` / `.example` (garde-fou
contre l'introduction de données réelles de client). Un autre jeu peut être utilisé via la
configuration `Demo.DataPath` ou `Get-TBDemoData -Path`.

## Mode Formation

```powershell
Get-TBTrainingScenario                    # liste des scénarios
Start-TBTraining -Id '01-Decouverte'      # parcours guidé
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
