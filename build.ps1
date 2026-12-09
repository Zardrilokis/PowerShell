#Requires -Version 5.1
<#
.SYNOPSIS
    Script de build de la Toolbox : installation des outils, analyse, tests, documentation.

.DESCRIPTION
    Point d'entrée unique pour les développeurs et la CI (GitHub Actions) :
      - Bootstrap : installe Pester (>= 5.5) et PSScriptAnalyzer pour l'utilisateur courant ;
      - Analyze   : analyse statique (build/PSScriptAnalyzerSettings.psd1), échoue s'il y a des écarts ;
      - Test      : exécute tous les tests Pester de tests/ (avec couverture de code) ;
      - Docs      : génère la documentation de la version courante (tools/New-TBDocumentation.ps1) ;
      - All       : Analyze + Test + Docs.

.PARAMETER Task
    Tâche(s) à exécuter, dans l'ordre donné.
    Exemple : -Task Analyze, Test

.PARAMETER CI
    Mode intégration continue : écrit les résultats de tests (NUnit XML) et la couverture
    (JaCoCo) dans out/ et renvoie un code de sortie non nul en cas d'échec.
    Exemple : -CI

.PARAMETER TestPath
    Restreint les tests à un fichier ou dossier (pour relancer uniquement ce qui échoue).
    Exemple : -TestPath tests/Unit/Logging.Tests.ps1

.EXAMPLE
    ./build.ps1 -Task Bootstrap

    Installe les outils de développement (une seule fois par poste).

.EXAMPLE
    ./build.ps1 -Task Analyze, Test

    Vérifie le code puis lance tous les tests.

.EXAMPLE
    ./build.ps1 -Task Test -TestPath tests/Unit/Logging.Tests.ps1

    Relance uniquement les tests de journalisation.

.EXAMPLE
    ./build.ps1 -Task All -CI

    Chaîne complète telle qu'exécutée par GitHub Actions.
#>
[CmdletBinding()]
param(
    [Parameter(Position = 0)]
    [ValidateSet('Bootstrap', 'Analyze', 'Test', 'Docs', 'All')]
    [string[]]$Task = @('Test'),

    [Parameter()]
    [switch]$CI,

    [Parameter()]
    [string]$TestPath
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

$repoRoot = $PSScriptRoot
$outDir = Join-Path -Path $repoRoot -ChildPath 'out'
if ($Task -contains 'All') { $Task = @('Analyze', 'Test', 'Docs') }

function Invoke-BootstrapTask {
    # Windows PowerShell 5.1 : TLS 1.2 et fournisseur NuGet nécessaires pour la PowerShell Gallery.
    if ($PSVersionTable.PSVersion.Major -lt 6) {
        [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
        if (-not (Get-PackageProvider -Name NuGet -ListAvailable -ErrorAction SilentlyContinue)) {
            Install-PackageProvider -Name NuGet -MinimumVersion 2.8.5.201 -Scope CurrentUser -Force | Out-Null
        }
    }
    $requirements = @(
        @{ Name = 'Pester'; MinimumVersion = '5.5.0' }
        @{ Name = 'PSScriptAnalyzer'; MinimumVersion = '1.21.0' }
    )
    foreach ($requirement in $requirements) {
        $installed = Get-Module -Name $requirement.Name -ListAvailable |
            Where-Object { $_.Version -ge [version]$requirement.MinimumVersion }
        if ($installed) {
            Write-Host "[Bootstrap] $($requirement.Name) déjà présent." -ForegroundColor DarkGray
            continue
        }
        Write-Host "[Bootstrap] Installation de $($requirement.Name) >= $($requirement.MinimumVersion)..." -ForegroundColor Cyan
        Install-Module -Name $requirement.Name -MinimumVersion $requirement.MinimumVersion -Scope CurrentUser -Force -SkipPublisherCheck -AllowClobber -Repository PSGallery
    }
}

function Invoke-AnalyzeTask {
    Import-Module -Name PSScriptAnalyzer -ErrorAction Stop
    $settings = Join-Path -Path $repoRoot -ChildPath 'build/PSScriptAnalyzerSettings.psd1'
    $findings = foreach ($folder in 'src', 'tools', 'build') {
        Invoke-ScriptAnalyzer -Path (Join-Path -Path $repoRoot -ChildPath $folder) -Recurse -Settings $settings
    }
    $findings += Invoke-ScriptAnalyzer -Path (Join-Path -Path $repoRoot -ChildPath 'build.ps1') -Settings $settings
    $findings = @($findings | Where-Object { $_ })
    if ($findings.Count -gt 0) {
        $findings | Format-Table -Property Severity, RuleName, ScriptName, Line, Message -AutoSize -Wrap | Out-String -Width 200 | Write-Host
        throw "[Analyze] $($findings.Count) écart(s) PSScriptAnalyzer."
    }
    Write-Host '[Analyze] Aucun écart.' -ForegroundColor Green
}

function Invoke-TestTask {
    Import-Module -Name Pester -MinimumVersion 5.5.0 -ErrorAction Stop
    $configuration = New-PesterConfiguration
    $configuration.Run.Path = $(if ($TestPath) { $TestPath } else { Join-Path -Path $repoRoot -ChildPath 'tests' })
    $configuration.Run.PassThru = $true
    $configuration.Output.Verbosity = 'Detailed'
    $configuration.CodeCoverage.Enabled = $true
    $configuration.CodeCoverage.Path = @(Get-ChildItem -Path (Join-Path $repoRoot 'src') -Filter '*.ps1' -Recurse | ForEach-Object { $_.FullName })
    if ($CI) {
        $null = New-Item -Path $outDir -ItemType Directory -Force
        $configuration.TestResult.Enabled = $true
        $configuration.TestResult.OutputPath = Join-Path -Path $outDir -ChildPath 'testResults.xml'
        $configuration.CodeCoverage.OutputPath = Join-Path -Path $outDir -ChildPath 'coverage.xml'
    }
    else {
        $configuration.CodeCoverage.Enabled = $false
    }
    $result = Invoke-Pester -Configuration $configuration
    if ($result.FailedCount -gt 0 -or $result.Result -ne 'Passed') {
        throw "[Test] $($result.FailedCount) test(s) en échec."
    }
}

function Invoke-DocsTask {
    & (Join-Path -Path $repoRoot -ChildPath 'tools/New-TBDocumentation.ps1')
}

foreach ($name in $Task) {
    Write-Host "=== $name ===" -ForegroundColor Cyan
    switch ($name) {
        'Bootstrap' { Invoke-BootstrapTask }
        'Analyze' { Invoke-AnalyzeTask }
        'Test' { Invoke-TestTask }
        'Docs' { Invoke-DocsTask }
    }
}
