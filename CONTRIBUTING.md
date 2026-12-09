# Contribuer à la Toolbox

## 1. Workflow GitHub

1. **Issue** : toute évolution part d'une issue (modèles *Bug* / *Fonctionnalité*).
2. **Branche** depuis `main` : `feature/<num-issue>-<sujet>`, `fix/<num-issue>-<sujet>`,
   `docs/<sujet>`. Jamais de commit direct sur `main`.
3. **Développement** avec les conventions ci-dessous, tests compris.
4. **Vérification locale** : `./build.ps1 -Task Analyze, Test`.
5. **Pull request** vers `main` avec le modèle (section *Avant / Après* obligatoire),
   liée à l'issue (`Closes #12`).
6. **CI verte** (analyse + tests PS 5.1 / PS 7 Windows / PS 7 Linux) et relecture, puis merge.
7. **Release** : incrément de `ModuleVersion`, `CHANGELOG.md`, génération de la doc de la
   version (`./build.ps1 -Task Docs`), tag `vX.Y.Z`.

## 2. Règle « avant / après »

Avant toute modification, on fige l'état de départ ; après, on confirme ce qui a été modifié
**et ce qui ne l'a pas été** :

- **Dans le code** : toute fonction qui modifie un système client passe par `Invoke-TBChange`
  (état avant, modification, état après, rapport `Modified` / `Unchanged`, journalisation).
- **Dans les PR** : la section *Avant / Après* du modèle de PR liste l'état initial, l'état
  final, les fichiers modifiés, ajoutés, supprimés et ce qui a volontairement été laissé intact.

## 3. Conventions de code

Détail et exemples : [docs/conventions.md](docs/conventions.md).

- Une fonction par fichier, nom du fichier = nom de la fonction, préfixe `TB`, verbe approuvé.
- Aide complète (`.SYNOPSIS`, `.DESCRIPTION`, `.PARAMETER` pour chaque paramètre avec un
  exemple de valeur, `.EXAMPLE` couvrant chaque paramètre, `.OUTPUTS`, `.NOTES`).
- Dépendances déclarées dans `.NOTES` (`Consomme : - Fonction : comment elle est utilisée`).
- Journalisation via `Write-TBLog` avec un `-Component` correspondant au domaine.
- Lecture des données via `Invoke-TBDataQuery` (fonctionne en démo / formation) + jeu factice
  `Data/Demo/<Domaine>.<Objet>.json`.
- Compatible Windows PowerShell 5.1 **et** PowerShell 7 (pas de `??`, `?:`, `-Parallel`...).
- Fichiers `.ps1/.psm1/.psd1` encodés en **UTF-8 avec BOM** (accents sous PS 5.1).

Pour démarrer une fonction conforme : `./tools/New-TBFunction.ps1 -Name Get-TBXxx -Domain EntraID`.

## 4. Tests

- `tests/Unit/<Domaine>/` : comportement des fonctions (Pester 5, données factices, `$TestDrive`).
- `tests/Quality/` : contrôles automatiques qui font échouer la CI si l'aide est incomplète,
  si un paramètre n'a pas d'exemple, si les dépendances déclarées ne correspondent pas au code
  ou si le manifeste n'exporte pas exactement le dossier `Public`.
- Relancer uniquement un fichier : `./build.ps1 -Task Test -TestPath tests/Unit/Logging.Tests.ps1`.
