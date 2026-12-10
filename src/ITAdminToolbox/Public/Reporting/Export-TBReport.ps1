function Export-TBReport {
    <#
    .SYNOPSIS
        Exporte les résultats d'un audit dans un fichier CSV, HTML, JSON ou Excel.

    .DESCRIPTION
        Point de sortie commun de toutes les fonctions d'audit (remplace les anciennes
        fonctions Out-Excel et la création de classeurs par COM Excel, lente et dépendante
        d'Office). Reçoit les objets par le pipeline puis écrit le fichier :
          - Csv   : séparateur « ; » par défaut et encodage UTF-8 avec BOM, pour une ouverture
                    directe dans Excel en français ;
          - Html  : page autonome (aucune ressource externe) avec titre, date, mode, nombre de
                    lignes ; bandeau « DONNÉES FACTICES » en mode Demo / Training ;
          - Json  : objets d'origine (profondeur 6), pour un traitement ultérieur ;
          - Excel : classeur .xlsx via le module ImportExcel s'il est installé (dépendance
                    facultative), sinon une erreur explicite indique comment l'installer.
        Le format est déduit de l'extension du fichier si -Format n'est pas précisé.
        Pour CSV, HTML et Excel, les valeurs multiples (listes) sont jointes par « ; » et les
        dates écrites au format AAAA-MM-JJ HH:mm. Le dossier de destination est créé si besoin.
        Renvoie le fichier créé (FileInfo).

    .PARAMETER InputObject
        Objets à exporter (en général reçus par le pipeline).
        Exemple : -InputObject (Get-TBADInactiveAccount)

    .PARAMETER Path
        Fichier à créer (écrasé s'il existe).
        Exemple : -Path '.\Rapports\comptes-inactifs.html'

    .PARAMETER Format
        Csv, Html, Json ou Excel. Par défaut : déduit de l'extension (.csv, .html/.htm, .json,
        .xlsx), Csv sinon.
        Exemple : -Format Html

    .PARAMETER Title
        Titre du rapport (page HTML, nom de la feuille Excel). Par défaut : « Rapport ITAdminToolbox ».
        Exemple : -Title 'Comptes inactifs - Contoso'

    .PARAMETER Delimiter
        Séparateur des fichiers CSV. Par défaut : « ; ».
        Exemple : -Delimiter ','

    .EXAMPLE
        Get-TBADInactiveAccount | Export-TBReport -Path '.\Rapports\comptes-inactifs.html' -Title 'Comptes inactifs - Contoso'

        Rapport HTML prêt à remettre au client.

    .EXAMPLE
        Export-TBReport -InputObject (Get-TBComputerInventory -ComputerName 'PC-PAR-0042') -Path '.\inventaire.txt' -Format Csv -Delimiter ','

        Export CSV avec des virgules (outil tiers), quel que soit le nom du fichier.

    .EXAMPLE
        Get-TBADGroupMember -Identity 'GG-Finance' -Recurse | Export-TBReport -Path '.\membres.json'

        Export JSON des objets complets.

    .OUTPUTS
        System.IO.FileInfo

    .NOTES
        Dépendances
          Consomme :
            - Write-TBLog : trace le fichier produit ou l'absence de données (composant Reporting).
    #>
    [CmdletBinding()]
    [OutputType([System.IO.FileInfo])]
    param(
        [Parameter(Mandatory, ValueFromPipeline)]
        [AllowNull()]
        [object]$InputObject,

        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$Path,

        [Parameter()]
        [ValidateSet('Csv', 'Html', 'Json', 'Excel')]
        [string]$Format,

        [Parameter()]
        [ValidateNotNullOrEmpty()]
        [string]$Title = 'Rapport ITAdminToolbox',

        [Parameter()]
        [ValidateLength(1, 1)]
        [string]$Delimiter = ';'
    )

    begin {
        $items = New-Object -TypeName 'System.Collections.Generic.List[object]'
    }

    process {
        foreach ($item in @($InputObject)) {
            if ($null -ne $item) { $items.Add($item) }
        }
    }

    end {
        if ($items.Count -eq 0) {
            Write-TBLog -Message "Aucune donnée à exporter vers $Path" -Level Warning -Component 'Reporting'
            Write-Warning "Aucune donnée à exporter : le fichier '$Path' n'a pas été créé."
            return
        }

        $fullPath = $PSCmdlet.GetUnresolvedProviderPathFromPSPath($Path)
        if (-not $Format) {
            switch -Regex ([System.IO.Path]::GetExtension($fullPath).ToLowerInvariant()) {
                '^\.html?$' { $Format = 'Html' }
                '^\.json$' { $Format = 'Json' }
                '^\.xlsx$' { $Format = 'Excel' }
                default { $Format = 'Csv' }
            }
        }
        $directory = Split-Path -Path $fullPath -Parent
        if ($directory -and -not (Test-Path -LiteralPath $directory)) {
            $null = New-Item -Path $directory -ItemType Directory -Force
        }

        # Mise à plat pour les formats tabulaires : listes jointes, dates lisibles.
        $flat = New-Object -TypeName 'System.Collections.Generic.List[object]'
        if ($Format -ne 'Json') {
            foreach ($item in $items) {
                $row = [ordered]@{}
                foreach ($property in $item.PSObject.Properties) {
                    if ($property.MemberType -notlike '*Property') { continue }
                    $value = $property.Value
                    if ($value -is [datetime]) {
                        $value = $value.ToString('yyyy-MM-dd HH:mm')
                    }
                    elseif ($value -is [System.Management.Automation.PSCustomObject]) {
                        # Objet imbriqué unique : écrit en « clé=valeur, clé=valeur ».
                        $value = (@($value.PSObject.Properties | ForEach-Object { '{0}={1}' -f $_.Name, $_.Value }) -join ', ')
                    }
                    elseif ($value -is [System.Collections.IEnumerable] -and $value -isnot [string]) {
                        $value = (@($value | ForEach-Object {
                                    if ($_ -is [System.Management.Automation.PSCustomObject]) {
                                        (@($_.PSObject.Properties | ForEach-Object { '{0}={1}' -f $_.Name, $_.Value }) -join ', ')
                                    }
                                    else { [string]$_ }
                                }) -join '; ')
                    }
                    $row[$property.Name] = $value
                }
                $flat.Add([pscustomobject]$row)
            }
        }

        $utf8Bom = New-Object -TypeName 'System.Text.UTF8Encoding' -ArgumentList $true
        $context = $script:TBContext
        $mode = 'Normal'
        if ($context) { $mode = $context.Mode }

        switch ($Format) {
            'Csv' {
                $lines = @($flat | ConvertTo-Csv -NoTypeInformation -Delimiter $Delimiter)
                [System.IO.File]::WriteAllLines($fullPath, [string[]]$lines, $utf8Bom)
            }
            'Json' {
                $json = ConvertTo-Json -InputObject @($items.ToArray()) -Depth 6
                [System.IO.File]::WriteAllText($fullPath, $json, $utf8Bom)
            }
            'Html' {
                $encode = { param($text) [System.Net.WebUtility]::HtmlEncode([string]$text) }
                $table = ($flat | ConvertTo-Html -Fragment) -join [Environment]::NewLine
                $banner = ''
                if ($mode -eq 'Demo' -or $mode -eq 'Training') {
                    $banner = '<p class="demo">DONNÉES FACTICES : rapport produit en mode ' + (& $encode $mode) + ', aucun système réel interrogé.</p>'
                }
                $sessionId = ''
                if ($context) { $sessionId = $context.SessionId }
                $html = @"
<!DOCTYPE html>
<html lang="fr">
<head>
<meta charset="utf-8">
<title>$(& $encode $Title)</title>
<style>
body { font-family: Segoe UI, Arial, sans-serif; font-size: 13px; margin: 24px; color: #1f2933; }
h1 { font-size: 20px; margin-bottom: 4px; }
.meta { color: #52606d; margin-top: 0; }
.demo { background: #fff3c4; border: 1px solid #f0b429; padding: 8px 12px; font-weight: 600; }
table { border-collapse: collapse; width: 100%; }
th { background: #243b53; color: #fff; text-align: left; padding: 6px 8px; position: sticky; top: 0; }
td { border-bottom: 1px solid #d9e2ec; padding: 5px 8px; vertical-align: top; }
tr:nth-child(even) td { background: #f5f7fa; }
</style>
</head>
<body>
<h1>$(& $encode $Title)</h1>
<p class="meta">Généré le $((Get-Date).ToString('yyyy-MM-dd HH:mm')) - $($items.Count) ligne(s) - mode $(& $encode $mode) - session $(& $encode $sessionId)</p>
$banner
$table
</body>
</html>
"@
                [System.IO.File]::WriteAllText($fullPath, $html, $utf8Bom)
            }
            'Excel' {
                if (-not (Get-Command -Name 'Export-Excel' -ErrorAction SilentlyContinue)) {
                    throw "Le format Excel nécessite le module ImportExcel (Install-Module ImportExcel -Scope CurrentUser). Sinon, utilisez -Format Csv."
                }
                $sheet = ($Title -replace '[\[\]\*\?/\\:]', ' ')
                if ($sheet.Length -gt 31) { $sheet = $sheet.Substring(0, 31) }
                if (Test-Path -LiteralPath $fullPath) { Remove-Item -LiteralPath $fullPath -Force }
                $null = $flat | Export-Excel -Path $fullPath -WorksheetName $sheet -AutoSize -FreezeTopRow -BoldTopRow -AutoFilter
            }
        }

        Write-TBLog -Message "Rapport $Format écrit : $fullPath ($($items.Count) ligne(s))" -Component 'Reporting'
        Get-Item -LiteralPath $fullPath
    }
}
