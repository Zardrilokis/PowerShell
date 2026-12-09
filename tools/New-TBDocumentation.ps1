#Requires -Version 5.1
<#
.SYNOPSIS
    Génère la documentation de la Toolbox pour une version : référence des fonctions,
    graphe des dépendances et captures automatisées (exécutées en mode Démo).

.DESCRIPTION
    Produit dans docs/versions/<Version>/ :
      - index.md                  : sommaire de la version (fonctions, captures) ;
      - reference/<Fonction>.md   : aide de chaque fonction (synopsis, syntaxe, paramètres,
                                    exemples, « consomme » et « consommé par ») ;
      - dependencies.md           : graphe Mermaid + tableau des dépendances entre fonctions ;
      - captures/<Nom>.txt|.html|.png : sortie console des commandes listées dans
                                    docs/captures.psd1, exécutées en mode Démo (données factices).
    Met aussi à jour docs/dependencies.md (dernière version) et docs/versions/README.md (liste
    des versions documentées).

    Les captures sont produites en texte et HTML sur toutes les plateformes ; le format PNG
    (image) n'est disponible que sous Windows (System.Drawing).

.PARAMETER Version
    Version documentée. Défaut : ModuleVersion du manifeste.
    Exemple : -Version '0.2.0'

.PARAMETER OutputRoot
    Dossier racine des versions documentées. Défaut : docs/versions.
    Exemple : -OutputRoot 'C:\Temp\DocToolbox'

.PARAMETER CaptureDefinition
    Fichier .psd1 listant les captures (Name, Title, Command). Défaut : docs/captures.psd1.
    Exemple : -CaptureDefinition 'docs/captures-formation.psd1'

.PARAMETER CaptureFormat
    Formats des captures : Text, Html, Png (Windows uniquement). Défaut : Text, Html.
    Exemple : -CaptureFormat Text, Html, Png

.PARAMETER SkipCapture
    Ne génère que la référence et les dépendances, sans exécuter de commande.
    Exemple : -SkipCapture

.EXAMPLE
    ./tools/New-TBDocumentation.ps1

    Documente la version du manifeste dans docs/versions/<version>.

.EXAMPLE
    ./tools/New-TBDocumentation.ps1 -Version '0.2.0-preview' -CaptureFormat Text, Html, Png

    Documente une préversion avec des captures PNG (sous Windows).

.EXAMPLE
    ./tools/New-TBDocumentation.ps1 -OutputRoot 'C:\Temp\DocToolbox' -CaptureDefinition 'docs/captures-formation.psd1' -SkipCapture

    Génère uniquement la référence dans un dossier temporaire.

.NOTES
    Dépend de build/ITAdminToolbox.DevTools.psm1 (analyse AST) et du module src/ITAdminToolbox.
#>
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingWriteHost', '', Justification = 'Script de génération interactif.')]
[CmdletBinding()]
param(
    [Parameter()]
    [string]$Version,

    [Parameter()]
    [string]$OutputRoot,

    [Parameter()]
    [string]$CaptureDefinition,

    [Parameter()]
    [ValidateSet('Text', 'Html', 'Png')]
    [string[]]$CaptureFormat = @('Text', 'Html'),

    [Parameter()]
    [switch]$SkipCapture
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

$repoRoot = Split-Path -Path $PSScriptRoot -Parent
$modulePath = Join-Path -Path $repoRoot -ChildPath 'src/ITAdminToolbox'
$manifestPath = Join-Path -Path $modulePath -ChildPath 'ITAdminToolbox.psd1'
if (-not $Version) { $Version = (Import-PowerShellDataFile -Path $manifestPath).ModuleVersion }
if (-not $OutputRoot) { $OutputRoot = Join-Path -Path $repoRoot -ChildPath 'docs/versions' }
if (-not $CaptureDefinition) { $CaptureDefinition = Join-Path -Path $repoRoot -ChildPath 'docs/captures.psd1' }

$versionDir = Join-Path -Path $OutputRoot -ChildPath $Version
$referenceDir = Join-Path -Path $versionDir -ChildPath 'reference'
$captureDir = Join-Path -Path $versionDir -ChildPath 'captures'
foreach ($dir in $versionDir, $referenceDir) {
    $null = New-Item -Path $dir -ItemType Directory -Force
}

$utf8 = New-Object -TypeName System.Text.UTF8Encoding -ArgumentList $false
function Write-DocFile {
    param([string]$Path, [string[]]$Content)
    [System.IO.File]::WriteAllText($Path, (($Content -join "`n") + "`n"), $utf8)
}

Write-Host "Documentation de la version $Version -> $versionDir" -ForegroundColor Cyan

# --- 1. Analyse des sources (AST) -------------------------------------------------------
Import-Module -Name (Join-Path -Path $repoRoot -ChildPath 'build/ITAdminToolbox.DevTools.psm1') -Force
$functions = @(Get-TBSourceFunction -ModulePath $modulePath | Sort-Object -Property Visibility, Name -Descending:$false)
$edges = @(Get-TBDependencyGraph -ModulePath $modulePath)

# Module importé en mode Démo, logs isolés dans un dossier temporaire.
$tempLogs = Join-Path -Path ([System.IO.Path]::GetTempPath()) -ChildPath ("ITAdminToolbox-doc-{0}" -f [guid]::NewGuid().ToString('N'))
Import-Module -Name $manifestPath -Force
Initialize-TBToolbox -Mode Demo -LogPath $tempLogs
Set-TBLogConfig -ConsoleLevel None

# --- 2. Référence des fonctions ----------------------------------------------------------
foreach ($function in $functions) {
    $help = $function.Help
    $lines = New-Object -TypeName System.Collections.Generic.List[string]
    $lines.Add("# $($function.Name)")
    $lines.Add('')
    $lines.Add("> Version $Version · $($function.Visibility) · domaine ``$($function.Domain)``")
    $lines.Add('')
    if ($help) {
        $lines.Add('## Synopsis'); $lines.Add(''); $lines.Add($help.Synopsis.Trim()); $lines.Add('')
        if ($function.Visibility -eq 'Public') {
            $syntax = (Get-Command -Name $function.Name -Syntax | Out-String).Trim()
            $lines.Add('## Syntaxe'); $lines.Add(''); $lines.Add('```powershell'); $lines.Add($syntax); $lines.Add('```'); $lines.Add('')
        }
        $lines.Add('## Description'); $lines.Add(''); $lines.Add($help.Description.Trim()); $lines.Add('')
        if ($function.Parameters.Count -gt 0) {
            $lines.Add('## Paramètres'); $lines.Add('')
            foreach ($parameter in $function.Parameters) {
                $text = $help.Parameters[$parameter.ToUpperInvariant()]
                $lines.Add("### -$parameter"); $lines.Add('')
                if ($text) { $lines.Add($text.Trim()) }
                $lines.Add('')
            }
        }
        $lines.Add('## Exemples'); $lines.Add('')
        $exampleIndex = 0
        foreach ($example in $help.Examples) {
            $exampleIndex++
            $exampleLines = @($example.Trim() -split "`r?`n")
            $lines.Add("### Exemple $exampleIndex"); $lines.Add('')
            $lines.Add('```powershell'); $lines.Add($exampleLines[0].Trim()); $lines.Add('```')
            if ($exampleLines.Count -gt 1) { $lines.Add(''); $lines.Add((($exampleLines | Select-Object -Skip 1) -join "`n").Trim()) }
            $lines.Add('')
        }
    }

    $lines.Add('## Dépendances'); $lines.Add('')
    $lines.Add('**Consomme :**'); $lines.Add('')
    if ($function.Declared.Count -eq 0) { $lines.Add('- (aucune)') }
    foreach ($item in $function.Declared) { $lines.Add("- [$($item.Name)]($($item.Name).md) : $($item.Description)") }
    $lines.Add('')
    $lines.Add('**Consommée par :**'); $lines.Add('')
    $consumers = @($edges | Where-Object { $_.Callee -eq $function.Name })
    if ($consumers.Count -eq 0) { $lines.Add('- (aucune fonction du module)') }
    foreach ($edge in $consumers) { $lines.Add("- [$($edge.Caller)]($($edge.Caller).md) : $($edge.Description)") }

    Write-DocFile -Path (Join-Path -Path $referenceDir -ChildPath "$($function.Name).md") -Content $lines
}
Write-Host "  Référence : $($functions.Count) fonction(s)." -ForegroundColor Green

# --- 3. Dépendances ----------------------------------------------------------------------
$dependencyLines = @(
    "# Dépendances entre fonctions (version $Version)"
    ''
    'Généré par `tools/New-TBDocumentation.ps1` à partir de l''analyse du code (AST) et des'
    'sections `.NOTES > Consomme` (contrôlées par `tests/Quality/Dependencies.Tests.ps1`).'
    'Une flèche A --> B signifie « A consomme (appelle) B ».'
    ''
    (ConvertTo-TBMermaidGraph -Function $functions -Edge $edges)
    ''
    '| Fonction | Consomme | Comment |'
    '|---|---|---|'
)
foreach ($edge in ($edges | Sort-Object -Property Caller, Callee)) {
    $dependencyLines += "| $($edge.Caller) | $($edge.Callee) | $($edge.Description) |"
}
Write-DocFile -Path (Join-Path -Path $versionDir -ChildPath 'dependencies.md') -Content $dependencyLines
Write-DocFile -Path (Join-Path -Path $repoRoot -ChildPath 'docs/dependencies.md') -Content $dependencyLines
Write-Host "  Dépendances : $($edges.Count) lien(s)." -ForegroundColor Green

# --- 4. Captures automatisées (mode Démo) -----------------------------------------------
$captures = @()
if (-not $SkipCapture -and (Test-Path -LiteralPath $CaptureDefinition)) {
    $null = New-Item -Path $captureDir -ItemType Directory -Force
    $definition = Import-PowerShellDataFile -Path $CaptureDefinition
    $canPng = ($PSVersionTable.PSVersion.Major -lt 6) -or ((Get-Variable -Name IsWindows -ValueOnly -ErrorAction SilentlyContinue) -eq $true)

    foreach ($capture in $definition.Captures) {
        Write-Host "  Capture : $($capture.Name)" -ForegroundColor DarkGray
        try {
            $output = & ([scriptblock]::Create($capture.Command)) *>&1 | Out-String -Width 110
        }
        catch {
            $output = "ERREUR : $($_.Exception.Message)"
            Write-Warning "Capture '$($capture.Name)' en erreur : $($_.Exception.Message)"
        }
        $text = "PS> $($capture.Command)`n$($output.TrimEnd())"
        $files = @()

        if ($CaptureFormat -contains 'Text') {
            Write-DocFile -Path (Join-Path $captureDir "$($capture.Name).txt") -Content $text
            $files += "$($capture.Name).txt"
        }
        if ($CaptureFormat -contains 'Html') {
            $encoded = [System.Net.WebUtility]::HtmlEncode($text)
            $html = @(
                '<!DOCTYPE html>'
                "<html lang=""fr""><head><meta charset=""utf-8""><title>$([System.Net.WebUtility]::HtmlEncode($capture.Title))</title>"
                '<style>body{margin:0;background:#012456;}pre{margin:0;padding:16px;color:#eeedf0;font:14px Consolas,"Cascadia Mono",monospace;white-space:pre;}</style>'
                "</head><body><pre>$encoded</pre></body></html>"
            )
            Write-DocFile -Path (Join-Path $captureDir "$($capture.Name).html") -Content $html
            $files += "$($capture.Name).html"
        }
        if ($CaptureFormat -contains 'Png') {
            if (-not $canPng) {
                Write-Warning 'Captures PNG disponibles uniquement sous Windows : ignorées.'
            }
            else {
                try {
                    Add-Type -AssemblyName System.Drawing
                    $font = New-Object -TypeName System.Drawing.Font -ArgumentList 'Consolas', 11
                    $textLines = $text -split "`n"
                    $probe = New-Object -TypeName System.Drawing.Bitmap -ArgumentList 1, 1
                    $graphics = [System.Drawing.Graphics]::FromImage($probe)
                    $lineHeight = [int][math]::Ceiling($font.GetHeight($graphics))
                    $width = 40
                    foreach ($textLine in $textLines) { $width = [math]::Max($width, [int]$graphics.MeasureString($textLine, $font).Width) }
                    $graphics.Dispose(); $probe.Dispose()
                    $bitmap = New-Object -TypeName System.Drawing.Bitmap -ArgumentList ($width + 32), ($lineHeight * $textLines.Count + 32)
                    $graphics = [System.Drawing.Graphics]::FromImage($bitmap)
                    $graphics.Clear([System.Drawing.Color]::FromArgb(1, 36, 86))
                    $brush = New-Object -TypeName System.Drawing.SolidBrush -ArgumentList ([System.Drawing.Color]::FromArgb(238, 237, 240))
                    for ($i = 0; $i -lt $textLines.Count; $i++) { $graphics.DrawString($textLines[$i], $font, $brush, 16, (16 + $i * $lineHeight)) }
                    $bitmap.Save((Join-Path $captureDir "$($capture.Name).png"), [System.Drawing.Imaging.ImageFormat]::Png)
                    $graphics.Dispose(); $bitmap.Dispose(); $brush.Dispose(); $font.Dispose()
                    $files += "$($capture.Name).png"
                }
                catch {
                    Write-Warning "Capture PNG '$($capture.Name)' impossible : $($_.Exception.Message)"
                }
            }
        }
        $captures += [pscustomobject]@{ Name = $capture.Name; Title = $capture.Title; Files = $files }
    }
    Write-Host "  Captures : $($captures.Count)." -ForegroundColor Green
}

# --- 5. Index de la version et liste des versions ---------------------------------------
$index = @(
    "# ITAdminToolbox $Version"
    ''
    "Documentation générée le $((Get-Date).ToString('yyyy-MM-dd HH:mm')) par ``tools/New-TBDocumentation.ps1``."
    ''
    '- [Dépendances entre fonctions](dependencies.md)'
    ''
    '## Fonctions publiques'
    ''
)
$index += $functions | Where-Object Visibility -eq 'Public' | ForEach-Object { "- [$($_.Name)](reference/$($_.Name).md) : $($_.Help.Synopsis.Trim())" }
$index += @('', '## Fonctions internes', '')
$index += $functions | Where-Object Visibility -eq 'Private' | ForEach-Object { "- [$($_.Name)](reference/$($_.Name).md) : $($_.Help.Synopsis.Trim())" }
if ($captures.Count -gt 0) {
    $index += @('', '## Captures (mode Démo)', '')
    foreach ($capture in $captures) {
        $index += "### $($capture.Title)"
        $index += ''
        if ($capture.Files -contains "$($capture.Name).png") { $index += "![$($capture.Title)](captures/$($capture.Name).png)"; $index += '' }
        $links = $capture.Files | ForEach-Object { "[$_](captures/$_)" }
        $index += "Fichiers : $($links -join ' · ')"
        $index += ''
    }
}
Write-DocFile -Path (Join-Path -Path $versionDir -ChildPath 'index.md') -Content $index

$versions = Get-ChildItem -LiteralPath $OutputRoot -Directory | Sort-Object -Property Name -Descending
$versionList = @('# Versions documentées', '', 'Généré par `tools/New-TBDocumentation.ps1`.', '')
$versionList += $versions | ForEach-Object { "- [$($_.Name)]($($_.Name)/index.md)" }
Write-DocFile -Path (Join-Path -Path $OutputRoot -ChildPath 'README.md') -Content $versionList

Remove-Item -LiteralPath $tempLogs -Recurse -Force -ErrorAction SilentlyContinue
Write-Host "Documentation générée : $(Join-Path $versionDir 'index.md')" -ForegroundColor Cyan
