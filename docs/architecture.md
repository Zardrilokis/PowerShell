# Architecture

## Principes

- **Un module, des domaines.** `src/ITAdminToolbox` est l'unique module livré. Chaque domaine
  métier (EntraID, ExchangeOnline, ExchangeOnPrem, Azure, ActiveDirectory, Intune, Audit...)
  est un sous-dossier de `Public/` et/ou `Private/`. Ajouter un domaine ne demande aucune
  modification du chargeur.
- **Un point de passage par responsabilité** : `Write-TBLog` pour tracer, `Invoke-TBDataQuery`
  pour lire, `Invoke-TBChange` pour modifier. C'est ce qui rend les modes démo / formation, les
  logs et l'avant/après automatiques pour toutes les fonctions métier.
- **Aucune dépendance externe au runtime** pour le socle : il fonctionne hors ligne, sur un
  poste client verrouillé, sous Windows PowerShell 5.1 comme PowerShell 7. Les modules
  Microsoft (Microsoft.Graph, ExchangeOnlineManagement, Az) ne seront requis que par les
  fonctions métier qui les utilisent, et uniquement en mode Normal.

## Chargement

`ITAdminToolbox.psm1` dot-source `Private/**/*.ps1` puis `Public/**/*.ps1`, initialise le
contexte par défaut (`Initialize-TBToolbox`, configuration `ITADMINTOOLBOX_CONFIG` si définie),
puis exporte les fonctions de `Public/`. Le manifeste liste explicitement `FunctionsToExport`
(un test vérifie la cohérence).

## Contexte et modes

`Initialize-TBToolbox` crée l'objet de contexte (`Get-TBContext`) :

| Propriété | Rôle |
|---|---|
| `SessionId` | Identifiant de session inscrit dans chaque log (filtrage d'une intervention) |
| `Mode` | `Normal` (vrais services), `Demo` (données factices), `Training` (formation) |
| `Logging` | Seuils console / fichier, dossier, rétention |
| `DemoDataPath`, `TrainingPath` | Dossiers des données factices et des scénarios |
| `Config` | Configuration fusionnée (défaut + client) |

## Configuration

`Config/ITAdminToolbox.config.psd1` contient les valeurs par défaut. Pour un client, créer un
fichier ne contenant que les clés à changer :

```powershell
# C:\Clients\Contoso\toolbox.config.psd1
@{ Logging = @{ Path = 'C:\Clients\Contoso\Logs'; FileLevel = 'Debug' } }
```

puis `Initialize-TBToolbox -ConfigPath 'C:\Clients\Contoso\toolbox.config.psd1'`.

## Graphe des dépendances

Voir [dependencies.md](dependencies.md) (généré). Vue d'ensemble du socle :

```mermaid
flowchart LR
  Metier["Fonctions métier (à venir)"] --> Invoke-TBDataQuery
  Metier --> Invoke-TBChange
  Metier --> Write-TBLog
  Invoke-TBDataQuery --> Get-TBDemoData
  Invoke-TBChange --> Compare-TBState --> ConvertTo-TBStateTable
  Initialize-TBToolbox --> Import-TBConfig --> Merge-TBHashtable
  Initialize-TBToolbox --> Remove-TBOldLog
  Start-TBTraining --> Get-TBTrainingScenario
  Start-TBTraining --> Switch-TBContextMode
  Write-TBLog --> Get-TBLogLevelValue
  Get-TBLog --> Get-TBLogLevelValue
```
