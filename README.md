# PowerShell Toolbox pour Admin & Ingénieur IT

Toolbox PowerShell (module `ITAdminToolbox`) destinée à centraliser l'administration et l'audit
d'un écosystème client : Entra ID, Azure, Exchange on-premise / online, etc.

> **État : socle (v0.1.0).** Le cœur technique est en place (journalisation, modes démo et
> formation, modifications avec état avant/après, tests, CI, documentation). Les modules
> métier (Entra ID, Exchange, Azure...) seront ajoutés domaine par domaine.

## Démarrage rapide

```powershell
# Depuis la racine du dépôt (Windows PowerShell 5.1 ou PowerShell 7+)
Import-Module ./src/ITAdminToolbox/ITAdminToolbox.psd1

Initialize-TBToolbox -Mode Demo          # données factices, aucune connexion
Get-TBDemoData -ListAvailable            # jeux de données disponibles
Get-TBLog -MinimumLevel Warning -Last 20 # logs filtrés
Start-TBTraining -Id '01-Decouverte'     # formation guidée
```

## Ce que fournit le socle

| Besoin | Fonction(s) | Documentation |
|---|---|---|
| Contexte, modes Normal / Demo / Training | `Initialize-TBToolbox`, `Get-TBContext` | [architecture](docs/architecture.md) |
| Journalisation robuste et filtrable | `Write-TBLog`, `Get-TBLog`, `Set-TBLogConfig` | [journalisation](docs/journalisation.md) |
| Modification avec avant / après confirmé | `Invoke-TBChange` | [conventions](docs/conventions.md#modifications-avantaprès) |
| Lecture réelle ou factice selon le mode | `Invoke-TBDataQuery`, `Get-TBDemoData` | [modes démo et formation](docs/modes-demo-formation.md) |
| Formation avant d'aller en clientèle | `Get-TBTrainingScenario`, `Start-TBTraining` | [modes démo et formation](docs/modes-demo-formation.md) |
| Documentation versionnée + captures | `tools/New-TBDocumentation.ps1` | [génération de la doc](docs/generation-documentation.md) |
| Tests Pester, analyse, CI | `build.ps1`, `.github/workflows/ci.yml` | [CONTRIBUTING](CONTRIBUTING.md) |

## Arborescence

```text
.
├── build.ps1                      # Bootstrap | Analyze | Test | Docs | All
├── build/                         # Outils de dev (analyse AST, règles PSScriptAnalyzer)
├── src/ITAdminToolbox/            # Le module livré
│   ├── ITAdminToolbox.psd1/.psm1  # Manifeste et chargeur
│   ├── Config/                    # Configuration par défaut (surchargée par client)
│   ├── Data/Demo/                 # Jeux de données factices (tenant fictif contoso.demo)
│   ├── Data/Training/             # Scénarios de formation
│   ├── Public/<Domaine>/          # Fonctions exportées (une par fichier)
│   └── Private/<Domaine>/         # Fonctions internes
├── tests/Unit/                    # Tests Pester fonctionnels
├── tests/Quality/                 # Contrôles : aide, dépendances, structure du module
├── tools/                         # New-TBDocumentation.ps1, New-TBFunction.ps1
└── docs/                          # Documentation + versions générées
```

## Contribuer

Le workflow (issues, branches, PR, état avant/après) et les conventions de code sont décrits
dans [CONTRIBUTING.md](CONTRIBUTING.md).

## Licence

GPL-3.0, voir [LICENSE](LICENSE).
