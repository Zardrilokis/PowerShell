function Get-TBDemoData {
    <#
    .SYNOPSIS
        Renvoie un jeu de données factices (mode démo / formation) ou la liste des jeux disponibles.

    .DESCRIPTION
        Les jeux factices sont des fichiers JSON (tableau d'objets) nommés <Domaine>.<Objet>.json
        dans Data\Demo (ou le dossier Demo.DataPath de la configuration). Ils simulent un tenant
        fictif « Contoso » pour les démonstrations, la formation, les tests et les captures
        de documentation, sans jamais se connecter à un vrai client.
        Invoke-TBDataQuery l'appelle automatiquement en mode Demo / Training ; on peut aussi
        l'appeler directement pour explorer les données.

    .PARAMETER Dataset
        Nom du jeu (nom du fichier sans .json). Exemple : -Dataset 'EntraID.Users'

    .PARAMETER ListAvailable
        Liste les jeux disponibles (nom, nombre d'éléments, chemin) au lieu de renvoyer des données.
        Exemple : -ListAvailable

    .PARAMETER Path
        Dossier contenant les jeux factices, prioritaire sur le contexte (par exemple un jeu
        préparé pour une formation particulière). Exemple : -Path 'C:\Formation\JeuxClientX'

    .EXAMPLE
        Get-TBDemoData -ListAvailable

        Liste les jeux factices disponibles.

    .EXAMPLE
        Get-TBDemoData -Dataset 'EntraID.Users' | Where-Object AccountEnabled -eq $false

        Utilisateurs factices désactivés.

    .EXAMPLE
        Get-TBDemoData -Dataset 'ExchangeOnline.Mailboxes' -Path 'C:\Formation\JeuxClientX'

        Lit le jeu de boîtes aux lettres depuis un dossier spécifique.

    .OUTPUTS
        System.Management.Automation.PSCustomObject

    .NOTES
        Dépendances
          Consomme :
            - Write-TBLog : trace le jeu lu (niveau Debug, composant Demo).
    #>
    [CmdletBinding(DefaultParameterSetName = 'Dataset')]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory, Position = 0, ParameterSetName = 'Dataset')]
        [ValidatePattern('^[\w\.-]+$')]
        [string]$Dataset,

        [Parameter(Mandatory, ParameterSetName = 'List')]
        [switch]$ListAvailable,

        [Parameter()]
        [string]$Path
    )

    $directory = $Path
    if (-not $directory) { $directory = $script:TBContext.DemoDataPath }
    if (-not (Test-Path -LiteralPath $directory -PathType Container)) {
        throw "Dossier de données factices introuvable : '$directory'."
    }

    if ($ListAvailable) {
        foreach ($file in (Get-ChildItem -LiteralPath $directory -Filter '*.json' -File | Sort-Object -Property Name)) {
            $items = Get-Content -LiteralPath $file.FullName -Raw -Encoding UTF8 | ConvertFrom-Json
            [pscustomobject]@{
                Dataset   = $file.BaseName
                ItemCount = @($items).Count
                Path      = $file.FullName
            }
        }
        return
    }

    $filePath = Join-Path -Path $directory -ChildPath "$Dataset.json"
    if (-not (Test-Path -LiteralPath $filePath -PathType Leaf)) {
        $available = (Get-ChildItem -LiteralPath $directory -Filter '*.json' -File | ForEach-Object { $_.BaseName }) -join ', '
        throw "Jeu de données factices '$Dataset' introuvable. Disponibles : $available"
    }

    Write-TBLog -Message "Lecture du jeu factice '$Dataset'" -Level Debug -Component 'Demo'
    $data = Get-Content -LiteralPath $filePath -Raw -Encoding UTF8 | ConvertFrom-Json
    # Énumération explicite : Windows PowerShell 5.1 renvoie un tableau JSON comme un seul objet.
    foreach ($item in $data) {
        $item
    }
}
