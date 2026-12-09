#Requires -Version 5.1
<#
.SYNOPSIS
    Crée le squelette d'une nouvelle fonction conforme aux conventions (aide, logs, test).

.DESCRIPTION
    Génère :
      - src/ITAdminToolbox/<Public|Private>/<Domaine>/<Nom>.ps1 : fonction avec aide complète à
        compléter (SYNOPSIS, DESCRIPTION, PARAMETER, EXAMPLE, NOTES > Dépendances), journalisation
        Write-TBLog et lecture via Invoke-TBDataQuery (compatibles modes Démo / Formation) ;
      - tests/Unit/<Domaine>/<Nom>.Tests.ps1 : test Pester de départ.
    Pour une fonction publique, rappelle d'ajouter le nom dans FunctionsToExport du manifeste
    (un test Pester le vérifie). Aucun fichier existant n'est écrasé.

.PARAMETER Name
    Nom de la fonction, au format Verbe-TBNom avec un verbe approuvé (Get-Verb).
    Exemple : -Name 'Get-TBEntraUserAudit'

.PARAMETER Domain
    Domaine fonctionnel = sous-dossier (Core, EntraID, ExchangeOnline, ExchangeOnPrem, Azure...).
    Exemple : -Domain 'EntraID'

.PARAMETER Visibility
    Public (exportée) ou Private (interne). Défaut : Public.
    Exemple : -Visibility Private

.PARAMETER Synopsis
    Résumé d'une ligne inséré dans l'aide. Exemple : -Synopsis 'Audite les comptes Entra ID inactifs.'

.EXAMPLE
    ./tools/New-TBFunction.ps1 -Name 'Get-TBEntraUserAudit' -Domain 'EntraID' -Synopsis 'Audite les comptes Entra ID inactifs.'

    Crée la fonction publique et son test.

.EXAMPLE
    ./tools/New-TBFunction.ps1 -Name 'ConvertTo-TBMailboxReport' -Domain 'ExchangeOnline' -Visibility Private

    Crée une fonction interne du domaine ExchangeOnline.
#>
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingWriteHost', '', Justification = 'Outil de développement interactif.')]
[CmdletBinding(SupportsShouldProcess)]
param(
    [Parameter(Mandatory)]
    [ValidatePattern('^[A-Za-z]+-TB[A-Za-z0-9]+$')]
    [string]$Name,

    [Parameter(Mandatory)]
    [ValidatePattern('^[A-Za-z0-9]+$')]
    [string]$Domain,

    [Parameter()]
    [ValidateSet('Public', 'Private')]
    [string]$Visibility = 'Public',

    [Parameter()]
    [string]$Synopsis = 'TODO : résumé en une ligne.'
)

$ErrorActionPreference = 'Stop'
$verb = ($Name -split '-')[0]
if ((Get-Verb).Verb -notcontains $verb) {
    throw "Le verbe '$verb' n'est pas approuvé. Voir Get-Verb."
}

$repoRoot = Split-Path -Path $PSScriptRoot -Parent
$functionPath = Join-Path -Path $repoRoot -ChildPath "src/ITAdminToolbox/$Visibility/$Domain/$Name.ps1"
$testPath = Join-Path -Path $repoRoot -ChildPath "tests/Unit/$Domain/$Name.Tests.ps1"
foreach ($path in $functionPath, $testPath) {
    if (Test-Path -LiteralPath $path) { throw "Le fichier existe déjà : $path" }
}

$functionTemplate = @"
function $Name {
    <#
    .SYNOPSIS
        $Synopsis

    .DESCRIPTION
        TODO : ce que fait la fonction, dans quel contexte l'utiliser, ce qu'elle renvoie.
        Lecture des données via Invoke-TBDataQuery (compatible modes Démo et Formation).

    .PARAMETER Identity
        TODO : description du paramètre et valeurs attendues.
        Exemple : -Identity 'julie.martin@contoso.demo'

    .EXAMPLE
        $Name -Identity 'julie.martin@contoso.demo'

        TODO : résultat attendu.

    .OUTPUTS
        System.Management.Automation.PSCustomObject

    .NOTES
        Dépendances
          Consomme :
            - Invoke-TBDataQuery : lit les données réelles ou factices selon le mode.
            - Write-TBLog : trace l'exécution (composant $Domain).
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [string]`$Identity
    )

    Write-TBLog -Message "Début de $Name pour `$Identity" -Level Info -Component '$Domain'

    # TODO : remplacer Dataset et LiveScript ; ajouter le jeu factice Data/Demo/<Dataset>.json.
    `$items = Invoke-TBDataQuery -Dataset '$Domain.TODO' -LiveScript { throw 'TODO : requête réelle' }

    `$items
}
"@

$testTemplate = @"
#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.5.0' }

BeforeAll {
    . (Join-Path -Path `$PSScriptRoot -ChildPath '../../TestHelpers.ps1')
    Import-TBTestModule -LogPath (Join-Path -Path `$TestDrive -ChildPath 'logs') -Mode Demo
}

Describe '$Name' {
    It 'TODO : décrire le comportement attendu' -Skip {
        # Exemple : `$result = $Name -Identity 'julie.martin@contoso.demo'
        # `$result | Should -Not -BeNullOrEmpty
    }
}
"@

$bom = New-Object -TypeName System.Text.UTF8Encoding -ArgumentList $true
foreach ($item in @(@{ Path = $functionPath; Content = $functionTemplate }, @{ Path = $testPath; Content = $testTemplate })) {
    if ($PSCmdlet.ShouldProcess($item.Path, 'Créer le fichier')) {
        $null = New-Item -Path (Split-Path -Path $item.Path -Parent) -ItemType Directory -Force
        [System.IO.File]::WriteAllText($item.Path, $item.Content, $bom)
        Write-Host "Créé : $($item.Path)" -ForegroundColor Green
    }
}

if ($Visibility -eq 'Public') {
    Write-Host "À faire : ajouter '$Name' dans FunctionsToExport de src/ITAdminToolbox/ITAdminToolbox.psd1." -ForegroundColor Yellow
}
Write-Host 'Ensuite : compléter l''aide, le test, puis ./build.ps1 -Task Analyze, Test' -ForegroundColor Yellow
