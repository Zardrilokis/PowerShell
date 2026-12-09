# Journalisation

## Format

Un fichier par jour, `ITAdminToolbox_yyyyMMdd.jsonl`, une entrée JSON par ligne :

```json
{"Timestamp":"2026-12-09T18:42:10.1234567+01:00","Level":"Warning","Component":"EntraID",
 "Function":"Get-TBEntraUserAudit","Location":"Get-TBEntraUserAudit.ps1:42",
 "Message":"Utilisateur sans licence","SessionId":"3f9a1c2b7d4e","Mode":"Normal",
 "Data":{"UserPrincipalName":"julie.martin@contoso.demo"},"Error":null}
```

Le format JSON Lines se lit avec `Get-TBLog`, mais aussi avec n'importe quel outil (Excel via
Power Query, `jq`, un SIEM...).

Dossier par défaut : `%LOCALAPPDATA%\ITAdminToolbox\Logs` (Linux/macOS :
`~/.local/share/ITAdminToolbox/Logs`), rétention 30 jours, modifiables dans la configuration.

## Niveaux

`Debug` < `Verbose` < `Info` < `Warning` < `Error` < `Critical` (`None` = rien).
Deux seuils indépendants : console (défaut `Warning`) et fichier (défaut `Info`).

## Filtrer

```powershell
Get-TBLog -MinimumLevel Warning -Since (Get-Date).AddHours(-2)
Get-TBLog -Component 'Exchange*' -Level Error, Critical
Get-TBLog -SessionId (Get-TBContext -Property SessionId)
Get-TBLog -FunctionName 'Invoke-TBChange' -Pattern 'Modified'
Get-TBLog -Mode Training            # parcours d'un stagiaire
Get-TBLog -Path 'C:\Clients\Contoso\Logs' -Last 50
```

## Déboguer

```powershell
Set-TBLogConfig -ConsoleLevel Debug -FileLevel Debug   # tout voir pendant le diagnostic
# ... reproduire le problème ...
Get-TBLog -SessionId (Get-TBContext -Property SessionId) -MinimumLevel Debug |
    Format-Table Timestamp, Level, Function, Location, Message
Set-TBLogConfig -ConsoleLevel Warning -FileLevel Info  # retour à la normale
```

Chaque entrée indique la fonction appelante et la ligne (`Location`) ; les erreurs passées
avec `-ErrorRecord` conservent le type d'exception et la pile d'appels (`Error.ScriptStackTrace`).

## Robustesse

- Écriture en ajout avec 5 tentatives si le fichier est verrouillé (plusieurs sessions).
- Lecture en partage : on peut lire pendant qu'une autre session écrit.
- Un échec d'écriture produit un avertissement, jamais une erreur bloquante.
- Lignes corrompues ignorées à la lecture (visibles avec `-Verbose`).
