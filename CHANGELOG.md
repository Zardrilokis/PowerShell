# Journal des modifications

Format inspiré de [Keep a Changelog](https://keepachangelog.com/fr/1.1.0/), versions en
[SemVer](https://semver.org/lang/fr/). La version du manifeste pilote la documentation générée
(`docs/versions/<version>`).

## [Non publié]

## [0.2.0] - 2026-12-10

### Ajouté
- Rapports : `Export-TBReport` (Csv UTF-8 avec BOM, Html autonome avec bandeau « données
  factices », Json, Excel si ImportExcel est installé).
- Active Directory (lecture seule) : `Get-TBADInactiveAccount`, `Get-TBADLockout`,
  `Get-TBADGroupMember`, `Test-TBADObjectCompliance` avec règles déclaratives
  (`Config/Rules/ActiveDirectory.Compliance.psd1`).
- Postes de travail (CIM, WSMan puis DCOM) : `Get-TBComputerInventory`, `Get-TBLoggedOnUser`,
  `Get-TBLocalGroupMember`.
- Fonctions internes : `Get-TBADObject`, `Open-TBCimSession`, `Test-TBRuleCondition`,
  `ConvertTo-TBDateTime`, `Get-TBReferenceDate`.
- Configuration `Demo.ReferenceDate` (date figée des démonstrations).
- Jeux factices `ActiveDirectory.*` et `Endpoint.*`, scénarios de formation `02-AuditAD` et
  `03-AuditPoste`, catalogue des fonctions (`docs/catalogue.md`).

## [0.1.0] - 2026-12-09

### Ajouté
- Socle du module `ITAdminToolbox` : structure `Public/Private/<Domaine>`, chargeur, manifeste.
- Contexte et modes Normal / Demo / Training (`Initialize-TBToolbox`, `Get-TBContext`).
- Journalisation JSON Lines filtrable (`Write-TBLog`, `Get-TBLog`, `Set-TBLogConfig`).
- Modification avec état avant / après et rapport (`Invoke-TBChange`).
- Lecture réelle ou factice selon le mode (`Invoke-TBDataQuery`, `Get-TBDemoData`) et jeux
  factices Entra ID, Exchange Online, Azure.
- Mode formation (`Get-TBTrainingScenario`, `Start-TBTraining`) et scénario `01-Decouverte`.
- Tests Pester (unitaires + qualité de l'aide, des dépendances et de la structure).
- `build.ps1`, règles PSScriptAnalyzer, CI GitHub Actions (PS 5.1 et 7, Windows et Linux).
- Génération de documentation par version avec captures (`tools/New-TBDocumentation.ps1`).
- Générateur de squelette de fonction (`tools/New-TBFunction.ps1`).
