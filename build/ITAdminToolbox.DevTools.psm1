#Requires -Version 5.1
<#
    Outils de développement (non livrés avec le module) : analyse statique des sources.
    Utilisé par :
      - tests/Quality/*.Tests.ps1        : contrôle de l'aide et des dépendances déclarées ;
      - tools/New-TBDocumentation.ps1    : génération de la référence et du graphe de dépendances.
#>

Set-StrictMode -Version Latest

function Get-TBDeclaredDependency {
    <#
    .SYNOPSIS
        Extrait les dépendances déclarées dans la section .NOTES d'une aide.

    .DESCRIPTION
        Format attendu dans .NOTES (voir docs/conventions.md) :
            Dépendances
              Consomme :
                - Nom-Fonction : comment / pourquoi elle est utilisée.
                - (aucune)
        Renvoie un objet par fonction consommée (Name, Description).

    .PARAMETER Notes
        Texte de la section .NOTES. Exemple : $ast.GetHelpContent().Notes

    .EXAMPLE
        Get-TBDeclaredDependency -Notes $help.Notes
    #>
    [CmdletBinding()]
    param(
        [Parameter()]
        [AllowNull()]
        [AllowEmptyString()]
        [string]$Notes
    )

    if (-not $Notes) { return }
    $inSection = $false
    foreach ($line in ($Notes -split "`r?`n")) {
        if ($line -match '^\s*Consomme\s*:') { $inSection = $true; continue }
        if ($line -match '^\s*Consomm\S*\s+par\s*:') { $inSection = $false; continue }
        if ($inSection -and $line -match '^\s*-\s*([A-Za-z]+-[A-Za-z0-9]+)\s*:?\s*(.*)$') {
            [pscustomobject]@{ Name = $Matches[1]; Description = $Matches[2].Trim() }
        }
    }
}

function Get-TBSourceFunction {
    <#
    .SYNOPSIS
        Analyse (AST) toutes les fonctions du module : aide, paramètres, appels internes.

    .DESCRIPTION
        Pour chaque fichier Public\**\*.ps1 et Private\**\*.ps1, renvoie un objet décrivant la
        fonction : Name, Visibility, File, Help (CommentHelpInfo), Parameters, Calls (fonctions
        du module réellement appelées, hors elle-même) et Declared (dépendances déclarées).

    .PARAMETER ModulePath
        Dossier du module. Exemple : 'src/ITAdminToolbox'

    .EXAMPLE
        Get-TBSourceFunction -ModulePath 'src/ITAdminToolbox' | Format-Table Name, Visibility, Calls
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$ModulePath
    )

    $items = foreach ($visibility in 'Public', 'Private') {
        $folder = Join-Path -Path $ModulePath -ChildPath $visibility
        if (-not (Test-Path -LiteralPath $folder)) { continue }
        foreach ($file in (Get-ChildItem -LiteralPath $folder -Filter '*.ps1' -Recurse -File)) {
            $tokens = $null
            $parseErrors = $null
            $ast = [System.Management.Automation.Language.Parser]::ParseFile($file.FullName, [ref]$tokens, [ref]$parseErrors)
            $functions = @($ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $false))
            foreach ($function in $functions) {
                [pscustomobject]@{
                    Name        = $function.Name
                    Visibility  = $visibility
                    Domain      = $file.Directory.Name
                    File        = $file.FullName
                    FileName    = $file.BaseName
                    FileCount   = $functions.Count
                    ParseErrors = @($parseErrors).Count
                    Ast         = $function
                    Help        = $function.GetHelpContent()
                    Parameters  = @(if ($function.Body.ParamBlock) { $function.Body.ParamBlock.Parameters | ForEach-Object { $_.Name.VariablePath.UserPath } })
                    Calls       = @()
                    Declared    = @()
                }
            }
        }
    }

    $names = @($items | ForEach-Object { $_.Name })
    foreach ($item in $items) {
        $commands = $item.Ast.Body.FindAll({ param($n) $n -is [System.Management.Automation.Language.CommandAst] }, $true)
        $item.Calls = @($commands | ForEach-Object { $_.GetCommandName() } |
                Where-Object { $_ -and $names -contains $_ -and $_ -ne $item.Name } | Sort-Object -Unique)
        $notes = $null
        if ($item.Help) { $notes = $item.Help.Notes }
        $item.Declared = @(Get-TBDeclaredDependency -Notes $notes)
        $item
    }
}

function Get-TBDependencyGraph {
    <#
    .SYNOPSIS
        Construit la liste des arêtes « appelant -> appelé » entre fonctions du module.

    .PARAMETER ModulePath
        Dossier du module. Exemple : 'src/ITAdminToolbox'

    .EXAMPLE
        Get-TBDependencyGraph -ModulePath 'src/ITAdminToolbox'
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$ModulePath
    )

    $functions = @(Get-TBSourceFunction -ModulePath $ModulePath)
    foreach ($function in $functions) {
        foreach ($callee in $function.Calls) {
            $declared = $function.Declared | Where-Object { $_.Name -eq $callee } | Select-Object -First 1
            [pscustomobject]@{
                Caller      = $function.Name
                Callee      = $callee
                Description = $(if ($declared) { $declared.Description } else { '' })
            }
        }
    }
}

function ConvertTo-TBMermaidGraph {
    <#
    .SYNOPSIS
        Convertit les fonctions et arêtes en diagramme Mermaid (rendu natif sur GitHub).

    .PARAMETER Function
        Fonctions issues de Get-TBSourceFunction.

    .PARAMETER Edge
        Arêtes issues de Get-TBDependencyGraph.

    .EXAMPLE
        ConvertTo-TBMermaidGraph -Function $functions -Edge $edges
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [object[]]$Function,

        [Parameter()]
        [object[]]$Edge
    )

    $lines = New-Object -TypeName System.Collections.Generic.List[string]
    $lines.Add('```mermaid')
    $lines.Add('flowchart LR')
    foreach ($group in ($Function | Group-Object -Property Visibility)) {
        $lines.Add("  subgraph $($group.Name)")
        foreach ($f in $group.Group) {
            $id = $f.Name -replace '-', '_'
            $lines.Add("    $id[""$($f.Name)""]")
        }
        $lines.Add('  end')
    }
    foreach ($e in @($Edge)) {
        if ($null -eq $e) { continue }
        $lines.Add(('  {0} --> {1}' -f ($e.Caller -replace '-', '_'), ($e.Callee -replace '-', '_')))
    }
    $lines.Add('```')
    return ($lines -join "`n")
}

Export-ModuleMember -Function Get-TBDeclaredDependency, Get-TBSourceFunction, Get-TBDependencyGraph, ConvertTo-TBMermaidGraph
