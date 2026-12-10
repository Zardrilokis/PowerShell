# Catalogue des fonctions

Correspondance entre les familles d'anciens scripts de missions (inventaire de décembre 2026,
document privé non publié) et les fonctions du module. Les anciens scripts servent uniquement
d'inspiration : chaque fonction est **réécrite** (aucune copie de code client ou tiers), en
lecture seule d'abord, avec aide complète, données factices et tests.

Légende de l'état : ✅ livré · 🔜 tranche suivante · 🗄️ abandonné (obsolète).

## Socle et rapports

| Famille d'anciens scripts | Fonction | Version | État |
|---|---|---|---|
| Exports CSV / HTML maison, mise en forme de tableaux | `Export-TBReport` | 0.2.0 | ✅ |
| Connexions aux services (Graph, Exchange Online, PnP) | `Connect-TB*` | — | 🔜 |

## Active Directory (lecture seule)

| Famille d'anciens scripts | Fonction | Version | État |
|---|---|---|---|
| Comptes inactifs, comptes externes, comptes ou mots de passe expirés | `Get-TBADInactiveAccount` | 0.2.0 | ✅ |
| Recherche de la source d'un verrouillage (événement 4740 sur le PDC) | `Get-TBADLockout` | 0.2.0 | ✅ |
| Export des membres de groupes, groupes imbriqués | `Get-TBADGroupMember` | 0.2.0 | ✅ |
| Contrôle des fiches (description, service, OU par défaut, OS obsolètes) | `Test-TBADObjectCompliance` + `Config/Rules/ActiveDirectory.Compliance.psd1` | 0.2.0 | ✅ |
| Création / désactivation de comptes (onboarding / offboarding) | `New-TBADUser`, `Disable-TBADAccount` via `Invoke-TBChange` | — | 🔜 |

## Postes de travail et serveurs (CIM)

| Famille d'anciens scripts | Fonction | Version | État |
|---|---|---|---|
| Inventaire matériel / OS / disques / correctifs (WMI) | `Get-TBComputerInventory` | 0.2.0 | ✅ |
| « Qui est connecté ? » (console, RDP) | `Get-TBLoggedOnUser` | 0.2.0 | ✅ |
| Administrateurs locaux, groupes locaux | `Get-TBLocalGroupMember` | 0.2.0 | ✅ |
| Diagnostic DNS avant action | `Test-TBDnsRecord` | — | 🔜 |

## Cloud (tranche suivante, après validation)

| Famille d'anciens scripts | Fonction prévue | Module cible |
|---|---|---|
| Permissions de boîtes et de calendriers, statistiques de boîtes | `Get-TBMailboxPermission`, `Get-TBCalendarPermission`, `Get-TBMailboxStatistic` | ExchangeOnlineManagement v3 |
| État MFA, licences, invités (anciens scripts MSOnline / AzureAD) | `Get-TBMfaStatus`, `Get-TBLicenseReport`, `Get-TBGuestReport` | Microsoft.Graph |
| Inventaires Teams / SharePoint | `Get-TBTeamsInventory`, `Get-TBSiteInventory` | MicrosoftTeams, PnP.PowerShell |

## Abandonné

| Famille | Raison |
|---|---|
| Lotus Notes / Domino, outils de migration associés | Technologie retirée |
| Clients FTP en ligne de commande | Remplacés par Posh-SSH / WinSCP si besoin |
| Conversion de jetons logiciels | Hors périmètre (manipulation de secrets) |
| Cmdlets MSOnline / AzureAD | Modules retirés par Microsoft, remplacés par Microsoft Graph |

## Dépendances internes des nouvelles fonctions

```text
Export-TBReport ............ Write-TBLog
Get-TBADInactiveAccount .... Get-TBADObject, Get-TBReferenceDate, Write-TBLog
Get-TBADLockout ............ Get-TBADObject, Invoke-TBDataQuery, ConvertTo-TBDateTime, Get-TBReferenceDate, Write-TBLog
Get-TBADGroupMember ........ Get-TBADObject, Write-TBLog
Test-TBADObjectCompliance .. Get-TBADObject, Test-TBRuleCondition, Get-TBReferenceDate, Write-TBLog
Get-TBComputerInventory .... Invoke-TBDataQuery, Open-TBCimSession, ConvertTo-TBDateTime, Get-TBReferenceDate, Write-TBLog
Get-TBLoggedOnUser ......... Invoke-TBDataQuery, Open-TBCimSession, ConvertTo-TBDateTime, Get-TBReferenceDate, Write-TBLog
Get-TBLocalGroupMember ..... Invoke-TBDataQuery, Open-TBCimSession, Write-TBLog
Get-TBADObject (privée) .... Invoke-TBDataQuery, ConvertTo-TBDateTime, Write-TBLog
```

Le détail (« Consomme : ») figure dans la section `.NOTES` de chaque fonction ; un test Pester
vérifie qu'il correspond au code.
