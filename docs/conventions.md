# Conventions de code

Ces règles sont **vérifiées automatiquement** par `tests/Quality/` : une PR qui ne les respecte
pas échoue en CI.

## Nommage et fichiers

- `Verbe-TBNom` avec un verbe approuvé (`Get-Verb`) ; le préfixe `TB` évite les collisions
  avec les modules Microsoft.
- Une fonction par fichier, nom de fichier = nom de fonction.
- Publique → `Public/<Domaine>/`, ajoutée à `FunctionsToExport`. Interne → `Private/<Domaine>/`.

## Aide intégrée (comment-based help)

Placée au début du corps de la fonction, en français :

```powershell
function Get-TBExemple {
    <#
    .SYNOPSIS
        Une ligne : ce que fait la fonction.

    .DESCRIPTION
        Le détail : contexte d'utilisation, comportement, valeurs renvoyées, précautions.

    .PARAMETER Identity
        Ce que représente le paramètre, valeurs attendues, valeur par défaut.
        Exemple : -Identity 'julie.martin@contoso.demo'

    .EXAMPLE
        Get-TBExemple -Identity 'julie.martin@contoso.demo'

        Résultat attendu, expliqué.

    .OUTPUTS
        Type renvoyé.

    .NOTES
        Dépendances
          Consomme :
            - Invoke-TBDataQuery : lit l'utilisateur (réel ou factice selon le mode).
            - Write-TBLog : trace la requête (composant EntraID).
    #>
```

Règles contrôlées :

1. `SYNOPSIS`, `DESCRIPTION` et au moins un `EXAMPLE` ;
2. un `.PARAMETER` par paramètre, avec une ligne `Exemple :` ;
3. **chaque paramètre apparaît dans au moins un `.EXAMPLE`** ;
4. une section `.NOTES` avec `Consomme :`.

## Dépendances entre fonctions

- Dans `.NOTES`, la liste `Consomme :` contient **toutes et seulement** les fonctions du module
  appelées, chacune suivie de `: comment / pourquoi elle est utilisée`. `- (aucune)` sinon.
- Le test `Dependencies.Tests.ps1` compare cette liste à l'analyse du code (AST) : une
  dépendance oubliée ou obsolète fait échouer la CI.
- Le sens inverse (« consommée par ») est calculé et publié par `tools/New-TBDocumentation.ps1`
  dans `docs/dependencies.md` et dans chaque page de référence : il ne se maintient pas à la main.

## Modifications avant/après

Toute fonction qui modifie un système client utilise `Invoke-TBChange` :

```powershell
Invoke-TBChange -Target "Utilisateur $Identity" -Component 'EntraID' `
    -GetState { Get-MgUser -UserId $Identity -Property Department, JobTitle } `
    -Change   { Update-MgUser -UserId $Identity -Department $Department } `
    -Property 'Department', 'JobTitle'
```

Le rapport indique `Status` (`Modified`, `NotModified`, `Failed`, `Simulated`), `Modified`,
`Unchanged`, `Changes` (avant → après) et est journalisé. Les fonctions qui modifient
déclarent `SupportsShouldProcess` pour proposer `-WhatIf` / `-Confirm`.

## Journalisation

- `Write-TBLog -Component '<Domaine>'` au début et à la fin des traitements significatifs,
  `-Level Error -ErrorRecord $_` dans les `catch`.
- Jamais de secret (mot de passe, jeton, secret d'application) dans `-Message` ou `-Data`.

## Compatibilité

Windows PowerShell 5.1 et PowerShell 7 : pas d'opérateurs `??`, `?.`, `? :`, ni de
`ForEach-Object -Parallel`. `$IsWindows` n'existe pas en 5.1. Fichiers en UTF-8 avec BOM.
