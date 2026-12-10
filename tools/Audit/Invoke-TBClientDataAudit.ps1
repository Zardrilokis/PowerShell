#Requires -Version 5.1
<#
.SYNOPSIS
    Audite un dossier en LECTURE SEULE pour y repérer des résidus de données clientes,
    sans jamais recopier les valeurs trouvées.

.DESCRIPTION
    Invoke-TBClientDataAudit parcourt récursivement un dossier source (par exemple
    D:\Scripting\PowerShell\Clients) et recherche des motifs
    caractéristiques de données clientes : adresses e-mail / UPN, noms de tenant
    (*.onmicrosoft.com, *.sharepoint.com), adresses IPv4, identifiants (TenantId,
    ClientId, SubscriptionId...), mots de passe ou secrets en clair, chaînes de
    connexion, DN LDAP, chemins UNC, FQDN internes, noms de clients.

    Garanties de sécurité :
      * Les fichiers source sont ouverts uniquement avec FileAccess.Read
        (aucune écriture, aucun renommage, aucune suppression dans la source).
      * Le rapport ne contient JAMAIS la valeur trouvée : seulement le fichier, la
        ligne, la colonne, le type de donnée, la longueur, une empreinte courte
        (SHA-256 tronqué, pour regrouper les occurrences identiques) et une
        proposition de remplacement générique.
      * Le dossier de sortie doit se trouver sous une racine autorisée
        (-AllowedOutputRoot) et jamais sous le dossier source : sinon le script s'arrête.

    Formats traités :
      * Texte (ps1, psm1, psd1, csv, txt, sql, log, cmd, bat, ini, reg, json, xml...) : ligne par ligne.
      * Office OpenXML (docx, xlsx, pptx, pptm, vsdx) : lecture des parties XML internes.
      * Archives .zip (et .pbix) : liste des entrées et analyse des entrées texte.
      * Modèles Outlook (.oft/.msg) : analyse des chaînes ASCII / UTF-16 du binaire.
      * Coffres et clés (.kdbx, .key, .pfx, .pem...) : signalés sans être ouverts.
      * Archives .rar/.7z, PDF, images, exécutables : signalés « non inspectés ».

    Dépendances : aucune dépendance externe. Fonctions internes au script :
      Write-AuditLog      <- utilisée par toutes les autres fonctions (journal filtrable).
      Test-AuditOutputPath <- appelée une fois au démarrage (protection de la source).
      Get-AuditRule       <- fournit les règles à Find-AuditMatch.
      Find-AuditMatch     <- appelée par Read-AuditTextStream, Read-AuditOpenXml,
                             Read-AuditZip et Read-AuditBinary pour chaque ligne / bloc.
      Read-Audit*         <- appelées par la boucle principale selon l'extension.

.PARAMETER SourcePath
    Dossier à auditer en lecture seule.
    Exemple : -SourcePath 'D:\Scripting\PowerShell\Clients'

.PARAMETER OutputPath
    Dossier où écrire le rapport (CSV + Markdown + journal). Créé s'il n'existe pas.
    Exemple : -OutputPath 'D:\Scripting\Projets\IT-Admin-Tool\Audits\2026-12-09'

.PARAMETER AllowedOutputRoot
    Racines sous lesquelles l'écriture du rapport est autorisée.
    Par défaut : la racine du projet (deux niveaux au-dessus de tools\Audit).
    Exemple : -AllowedOutputRoot 'D:\Scripting\Projets\IT-Admin-Tool'

.PARAMETER ClientKeyword
    Noms de clients à rechercher dans le contenu. Par défaut : noms des sous-dossiers
    de premier niveau de SourcePath (ils ne sont jamais écrits dans le rapport,
    seule la catégorie « Nom de client » apparaît).
    Exemple : -ClientKeyword 'Contoso','Fabrikam'

.PARAMETER AllowedValuePattern
    Expressions régulières de valeurs considérées comme génériques (non signalées).
    Exemple : -AllowedValuePattern 'contoso','fabrikam','example\.(com|org)'

.PARAMETER MaxFileSizeMB
    Taille maximale (Mo) d'un fichier ou d'une entrée d'archive analysé(e). Au-delà,
    le fichier est signalé « non inspecté (trop volumineux) ».
    Exemple : -MaxFileSizeMB 50

.PARAMETER LogLevel
    Niveau minimal du journal : Debug, Info, Warning, Error.
    Exemple : -LogLevel Debug

.EXAMPLE
    .\Invoke-TBClientDataAudit.ps1 -SourcePath 'D:\Scripting\PowerShell\Clients' `
        -OutputPath 'D:\Scripting\Projets\IT-Admin-Tool\Audits\2026-12-09'

    Audit standard ; rapport dans Audits\2026-12-09.

.EXAMPLE
    .\Invoke-TBClientDataAudit.ps1 -SourcePath .\Clients -OutputPath ..\Projets\IT-Admin-Tool\Audits\test -LogLevel Debug -MaxFileSizeMB 5

    Audit détaillé, en ignorant les fichiers de plus de 5 Mo.

.OUTPUTS
    PSCustomObject résumant l'audit (nombre de fichiers, d'occurrences, chemins des rapports).

.NOTES
    Projet : ITAdminToolbox — audit annuel des données clients résiduelles (référence : 18 novembre).
    Le script ne modifie rien dans la source : c'est Thomas qui applique les remplacements.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [ValidateScript({ Test-Path -LiteralPath $_ -PathType Container })]
    [string]$SourcePath,

    [Parameter(Mandatory)]
    [string]$OutputPath,

    [string[]]$AllowedOutputRoot = @((Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '..\..')).ProviderPath),

    [string[]]$ClientKeyword,

    [string[]]$AllowedValuePattern = @(
        'contoso', 'fabrikam', 'northwind', 'adatum', 'example\.(com|org|net)', '\bexample\b',
        '@microsoft\.com$', '^schemas\.', 'powershellgallery', 'github\.com', 'w3\.org', 'openxmlformats'
    ),

    [ValidateRange(1, 1024)]
    [int]$MaxFileSizeMB = 20,

    [ValidateSet('Debug', 'Info', 'Warning', 'Error')]
    [string]$LogLevel = 'Info'
)

# Paramètres exposés aux fonctions internes (portée script)
$script:AllowedValuePattern = $AllowedValuePattern
$script:MinLogLevel = $LogLevel

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.IO.Compression
Add-Type -AssemblyName System.IO.Compression.FileSystem

#region Journalisation -------------------------------------------------------------
$script:LogLevels = @{ Debug = 0; Info = 1; Warning = 2; Error = 3 }
$script:LogFile = $null

function Write-AuditLog {
    <#
    .SYNOPSIS
        Écrit une entrée de journal filtrable (niveau + composant) dans la console et le fichier.
    .PARAMETER Message
        Texte du message. Ne doit JAMAIS contenir de valeur client.
        Exemple : -Message 'Analyse de 1749 fichiers'
    .PARAMETER Level
        Debug, Info, Warning ou Error. Exemple : -Level Warning
    .PARAMETER Component
        Composant émetteur, pour filtrer le journal. Exemple : -Component 'Zip'
    .EXAMPLE
        Write-AuditLog -Message 'Démarrage' -Level Info -Component 'Main'
    #>
    param(
        [Parameter(Mandatory)][string]$Message,
        [ValidateSet('Debug', 'Info', 'Warning', 'Error')][string]$Level = 'Info',
        [string]$Component = 'Main'
    )
    if ($script:LogLevels[$Level] -lt $script:LogLevels[$script:MinLogLevel]) { return }
    $line = '{0:yyyy-MM-dd HH:mm:ss}|{1,-7}|{2,-8}|{3}' -f (Get-Date), $Level, $Component, $Message
    if ($script:LogFile) { Add-Content -LiteralPath $script:LogFile -Value $line -Encoding UTF8 }
    switch ($Level) {
        'Error' { Write-Warning $line }
        'Warning' { Write-Warning $line }
        'Debug' { Write-Verbose $line }
        default { Write-Host $line }
    }
}
#endregion

#region Garde-fous ------------------------------------------------------------------
function Test-AuditOutputPath {
    <#
    .SYNOPSIS
        Vérifie que le dossier de sortie est sous une racine autorisée et hors de la source.
    .PARAMETER Output
        Dossier de sortie demandé. Exemple : -Output 'D:\...\IT-Admin-Tool\Audits\2026'
    .PARAMETER Source
        Dossier source en lecture seule. Exemple : -Source 'D:\...\PowerShell\Clients'
    .PARAMETER AllowedRoot
        Racines autorisées. Exemple : -AllowedRoot 'D:\...\IT-Admin-Tool'
    .EXAMPLE
        Test-AuditOutputPath -Output $OutputPath -Source $SourcePath -AllowedRoot $AllowedOutputRoot
    #>
    param([string]$Output, [string]$Source, [string[]]$AllowedRoot)
    $sep = [IO.Path]::DirectorySeparatorChar
    $out = [IO.Path]::GetFullPath($Output).TrimEnd($sep) + $sep
    $src = [IO.Path]::GetFullPath($Source).TrimEnd($sep) + $sep
    # La source est protégée, ainsi que son dossier parent (le dépôt de données complet).
    $srcParent = [IO.Path]::GetFullPath((Join-Path $Source '..')).TrimEnd($sep) + $sep
    foreach ($protected in @($src, $srcParent)) {
        if ($out.StartsWith($protected, [StringComparison]::OrdinalIgnoreCase)) {
            throw "Écriture refusée : le dossier de sortie '$Output' est dans la source en lecture seule."
        }
    }
    $ok = $false
    foreach ($root in $AllowedRoot) {
        $r = [IO.Path]::GetFullPath($root).TrimEnd($sep) + $sep
        if ($out.StartsWith($r, [StringComparison]::OrdinalIgnoreCase)) { $ok = $true }
    }
    if (-not $ok) { throw "Écriture refusée : '$Output' n'est sous aucune racine autorisée ($($AllowedRoot -join ', '))." }
    return $out.TrimEnd($sep)
}
#endregion

#region Règles de détection ---------------------------------------------------------
function Get-AuditRule {
    <#
    .SYNOPSIS
        Retourne la liste des règles (type, expression régulière, confiance, remplacement proposé).
    .PARAMETER Keyword
        Noms de clients à rechercher en plus des motifs génériques. Exemple : -Keyword 'Contoso'
    .EXAMPLE
        $rules = Get-AuditRule -Keyword 'Contoso','Fabrikam'
    #>
    param([string[]]$Keyword)
    $o = [Text.RegularExpressions.RegexOptions]'IgnoreCase, Compiled'
    $rules = [Collections.Generic.List[object]]::new()
    $add = {
        param($Type, $Pattern, $Confidence, $Proposal, $Group = 0)
        $rules.Add([pscustomobject]@{ Type = $Type; Regex = [regex]::new($Pattern, $o); Confidence = $Confidence; Proposal = $Proposal; Group = $Group })
    }
    & $add 'Clé privée'                '-----BEGIN (?:RSA |EC |OPENSSH |ENCRYPTED )?PRIVATE KEY-----' 'Haute' 'Supprimer la clé ; utiliser un certificat de test ou un coffre (SecretManagement)'
    & $add 'Mot de passe en clair (SecureString)' 'ConvertTo-SecureString\s+(?:-String\s+)?["'']([^"''$]{3,})["'']\s+-AsPlainText' 'Haute' 'Read-Host -AsSecureString ou Get-Secret -Name ''<NomDuSecret>''' 1
    & $add 'Mot de passe / secret en clair' '(?:password|passwd|pwd|mdp|motdepasse|secret|client_?secret|apikey|api_key|accesstoken|token)\w*\s*[=:]\s*["'']([^"''$\s][^"''$]{2,})["'']' 'Haute' '''<MotDePasse>'' ou Get-Secret -Name ''<NomDuSecret>''' 1
    & $add 'Paramètre -Password en clair' '-(?:Password|Pwd|ClientSecret|Secret)\s+["'']([^"''$]{3,})["'']' 'Haute' '-Password (Read-Host -AsSecureString)' 1
    & $add 'Chaîne de connexion (secret)' '(?:AccountKey|SharedAccessKey|SharedAccessSignature|Password|Pwd)=([^;"''\s]{4,})' 'Haute' 'AccountKey=<CléDeCompte> ; Password=<MotDePasse>' 1
    & $add 'Empreinte de certificat'   '(?:thumbprint|CertificateThumbprint)\s*[=:]?\s*["'']?([0-9A-F]{40})\b' 'Moyenne' '0000000000000000000000000000000000000000' 1
    & $add 'Identifiant Azure (Tenant/App/Subscription/Object)' '(?:tenant|client|app(?:lication)?|subscription|object|directory)[\s_-]*id\W{0,6}([0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12})' 'Haute' '00000000-0000-0000-0000-000000000000' 1
    & $add 'Tenant Microsoft 365 (onmicrosoft)' '\b([a-z0-9-]+)\.(?:mail\.)?onmicrosoft\.com\b' 'Haute' 'contoso.onmicrosoft.com' 1
    & $add 'Tenant SharePoint / OneDrive' '\b([a-z0-9-]+?)(?:-admin|-my)?\.sharepoint\.com\b' 'Haute' 'https://contoso.sharepoint.com' 1
    & $add 'Adresse e-mail / UPN'      '\b[A-Z0-9._%+''-]+@[A-Z0-9.-]+\.[A-Z]{2,}\b' 'Haute' 'prenom.nom@contoso.com'
    & $add 'DN LDAP (domaine AD)'      '(?:\b(?:OU|CN)=[^,;"'']+,)*\bDC=[^,;"''\s]+(?:,\s*DC=[^,;"''\s]+)+' 'Haute' 'OU=Utilisateurs,DC=contoso,DC=local'
    & $add 'Chemin UNC (serveur/partage)' '(?<![\\\w])\\\\(?![.?]\\)[A-Z0-9][A-Z0-9._-]{1,62}\\[^\s"''<>|*?]+' 'Moyenne' '\\SRV-FICHIERS01\Partage'
    & $add 'FQDN interne'              '\b[a-z0-9][a-z0-9-]*(?:\.[a-z0-9-]+)*\.(?:local|lan|corp|intra|intranet|internal|priv|ad)\b' 'Moyenne' 'srv01.contoso.local'
    & $add 'Adresse IPv4'              '(?<![\d.])(?:(?:25[0-5]|2[0-4]\d|1\d\d|[1-9]?\d)\.){3}(?:25[0-5]|2[0-4]\d|1\d\d|[1-9]?\d)(?![\d.])' 'Moyenne' '192.0.2.10 (plage de documentation RFC 5737)'
    foreach ($k in ($Keyword | Where-Object { $_ -and $_.Length -ge 3 } | Sort-Object -Unique)) {
        # Nom de client : on retire les séparateurs pour reconnaître aussi « Total Combustible » / « Total_Combustible ».
        $parts = ($k -split '[-_ ]+') | Where-Object { $_.Length -ge 3 -and $_ -notmatch '^(SA|TS|ED|Dev|Scripts|France|MS|Labs)$' }
        foreach ($p in $parts) {
            & $add 'Nom de client' ('(?<![A-Za-z])' + [regex]::Escape($p) + '(?![a-z])') 'Moyenne' 'Contoso (ou Fabrikam)'
        }
    }
    return $rules
}

function Find-AuditMatch {
    <#
    .SYNOPSIS
        Applique les règles à un texte et retourne les occurrences SANS leur valeur.
    .PARAMETER Text
        Texte à analyser (une ligne ou un bloc). Exemple : -Text $line
    .PARAMETER File
        Chemin relatif du fichier pour le rapport. Exemple : -File 'Clarins\Module.psm1'
    .PARAMETER Location
        Emplacement dans le fichier (ligne, partie XML, entrée d'archive). Exemple : -Location 'Ligne 12'
    .PARAMETER Line
        Numéro de ligne (0 si sans objet). Exemple : -Line 12
    .EXAMPLE
        Find-AuditMatch -Text 'user@client.fr' -File 'a.ps1' -Location 'Ligne 1' -Line 1
    #>
    param([string]$Text, [string]$File, [string]$Location, [int]$Line)
    if ([string]::IsNullOrWhiteSpace($Text)) { return }
    $sha = [Security.Cryptography.SHA256]::Create()
    $taken = [Collections.Generic.List[object]]::new()   # évite qu'une même zone soit comptée par deux règles
    foreach ($r in $script:Rules) {
        foreach ($m in $r.Regex.Matches($Text)) {
            $g = $m.Groups[$r.Group]
            $value = $g.Value
            if ([string]::IsNullOrEmpty($value)) { continue }
            # Valeurs génériques / éditeurs autorisées
            $skip = $false
            foreach ($a in $script:AllowedValuePattern) { if ($m.Value -match $a) { $skip = $true; break } }
            if ($skip) { continue }
            if ($r.Type -eq 'Adresse IPv4') {
                if ($value -match '^(127\.|0\.|255\.|192\.0\.2\.|198\.51\.100\.|203\.0\.113\.)' -or $value -match '\.0\.0\.0$' -or $value -match '^\d\.\d+\.\d+\.\d+$' -and $Text -match '(?i)version|\bv\d') { continue }
            }
            if ($r.Type -eq 'Mot de passe / secret en clair' -and $value -match '^(\*+|x+|<.*>|\$.*|password|motdepasse|changeme)$') { continue }
            if ($r.Type -eq 'Adresse e-mail / UPN' -and $value -match '@(?:[\w-]+\.)?(?:onmicrosoft\.com|sharepoint\.com)$') {
                # l'occurrence tenant sera déjà signalée par la règle dédiée, on garde quand même l'UPN.
            }
            $overlap = $false
            foreach ($t in $taken) { if ($m.Index -lt $t[1] -and ($m.Index + $m.Length) -gt $t[0] -and $t[2] -ne 'Nom de client' -and $r.Type -ne 'Nom de client') { $overlap = $true; break } }
            if ($overlap) { continue }
            $taken.Add(@($m.Index, ($m.Index + $m.Length), $r.Type))
            $hash = ($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($value.ToLowerInvariant())) | Select-Object -First 4 | ForEach-Object { $_.ToString('x2') }) -join ''
            [pscustomobject]@{
                Fichier     = $File
                Emplacement = $Location
                Ligne       = $Line
                Colonne     = $g.Index + 1
                Type        = $r.Type
                Confiance   = $r.Confidence
                Longueur    = $value.Length
                Empreinte   = $hash
                Proposition = $r.Proposal
            }
        }
    }
}
#endregion

#region Lecteurs (lecture seule) ----------------------------------------------------
function Open-AuditReadOnly {
    <#
    .SYNOPSIS
        Ouvre un fichier en lecture seule stricte (FileAccess.Read, partage lecture/écriture).
    .PARAMETER Path
        Chemin complet du fichier. Exemple : -Path 'D:\...\Clients\a.ps1'
    .EXAMPLE
        $fs = Open-AuditReadOnly -Path $file.FullName
    #>
    param([string]$Path)
    [IO.File]::Open($Path, [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]::ReadWrite)
}

function Read-AuditTextStream {
    <#
    .SYNOPSIS
        Analyse un flux texte ligne par ligne (encodage détecté via BOM, UTF-8 par défaut).
    .PARAMETER Stream
        Flux ouvert en lecture. Exemple : -Stream $fs
    .PARAMETER File
        Chemin relatif pour le rapport. Exemple : -File 'Clarins\a.ps1'
    .PARAMETER Prefix
        Préfixe d'emplacement (entrée d'archive). Exemple : -Prefix 'scripts/a.ps1 > '
    .EXAMPLE
        Read-AuditTextStream -Stream $fs -File 'a.ps1'
    #>
    param([IO.Stream]$Stream, [string]$File, [string]$Prefix = '')
    $reader = [IO.StreamReader]::new($Stream, [Text.Encoding]::UTF8, $true)
    try {
        $n = 0
        while ($null -ne ($l = $reader.ReadLine())) {
            $n++
            Find-AuditMatch -Text $l -File $File -Location ("{0}Ligne {1}" -f $Prefix, $n) -Line $n
        }
    } finally { $reader.Dispose() }
}

function Read-AuditOpenXml {
    <#
    .SYNOPSIS
        Analyse les parties XML d'un document Office (docx, xlsx, pptx, vsdx) sans l'ouvrir dans Office.
    .PARAMETER Stream
        Flux du document. Exemple : -Stream $fs
    .PARAMETER File
        Chemin relatif pour le rapport. Exemple : -File 'Chanel\Doc.docx'
    .PARAMETER Prefix
        Préfixe d'emplacement. Exemple : -Prefix 'archive.zip > '
    .EXAMPLE
        Read-AuditOpenXml -Stream $fs -File 'Doc.docx'
    #>
    param([IO.Stream]$Stream, [string]$File, [string]$Prefix = '')
    $zip = [IO.Compression.ZipArchive]::new($Stream, [IO.Compression.ZipArchiveMode]::Read, $true)
    try {
        foreach ($e in $zip.Entries) {
            if ($e.FullName -notmatch '\.(xml|rels)$' -or $e.Length -gt $MaxFileSizeMB * 1MB) { continue }
            $sr = [IO.StreamReader]::new($e.Open())
            try { $xml = $sr.ReadToEnd() } finally { $sr.Dispose() }
            # paragraphes / cellules / formes -> une « ligne » logique chacun
            $blocks = [regex]::Split($xml, '</(?:w:p|a:p|si|c|row|Shape|Relationship)>')
            $b = 0
            foreach ($blk in $blocks) {
                $b++
                $text = [regex]::Replace($blk, '<[^>]+>', ' ')
                if ($e.FullName -match '\.rels$') { $text = $blk }
                Find-AuditMatch -Text ([Net.WebUtility]::HtmlDecode($text)) -File $File -Location ("{0}{1} (bloc {2})" -f $Prefix, $e.FullName, $b) -Line 0
            }
        }
        # Métadonnées (auteur, société) déjà couvertes par docProps/*.xml
    } finally { $zip.Dispose() }
}

function Read-AuditBinary {
    <#
    .SYNOPSIS
        Extrait les chaînes lisibles (ASCII et UTF-16) d'un binaire (.oft, .msg) et les analyse.
    .PARAMETER Stream
        Flux du fichier. Exemple : -Stream $fs
    .PARAMETER File
        Chemin relatif. Exemple : -File 'SAFRAN\Template.oft'
    .EXAMPLE
        Read-AuditBinary -Stream $fs -File 'Template.oft'
    #>
    param([IO.Stream]$Stream, [string]$File)
    $ms = [IO.MemoryStream]::new(); $Stream.CopyTo($ms); $bytes = $ms.ToArray(); $ms.Dispose()
    $ascii = [Text.Encoding]::GetEncoding(28591).GetString($bytes)
    $utf16 = [Text.Encoding]::Unicode.GetString($bytes)
    $i = 0
    foreach ($chunk in @($ascii, $utf16)) {
        $i++
        $enc = if ($i -eq 1) { 'ASCII' } else { 'UTF-16' }
        foreach ($m in [regex]::Matches($chunk, '[\x20-\x7E\u00C0-\u00FF]{6,}')) {
            Find-AuditMatch -Text $m.Value -File $File -Location ("Chaîne {0} à l'octet ~{1}" -f $enc, ($m.Index * $i)) -Line 0
        }
    }
}

function Read-AuditZip {
    <#
    .SYNOPSIS
        Liste et analyse le contenu d'une archive .zip / .pbix sans l'extraire sur disque.
    .PARAMETER Stream
        Flux de l'archive. Exemple : -Stream $fs
    .PARAMETER File
        Chemin relatif. Exemple : -File 'Chanel\SQL.zip'
    .EXAMPLE
        Read-AuditZip -Stream $fs -File 'SQL.zip'
    #>
    param([IO.Stream]$Stream, [string]$File)
    $zip = [IO.Compression.ZipArchive]::new($Stream, [IO.Compression.ZipArchiveMode]::Read, $true)
    try {
        foreach ($e in $zip.Entries) {
            if ($e.FullName.EndsWith('/')) { continue }
            $pfx = "$($e.FullName) > "
            # Le nom d'entrée lui-même peut contenir un nom de client / un e-mail
            Find-AuditMatch -Text $e.FullName -File $File -Location ("{0}(nom de l'entrée)" -f $pfx) -Line 0
            $ext = [IO.Path]::GetExtension($e.FullName).ToLowerInvariant()
            if ($e.Length -gt $MaxFileSizeMB * 1MB) { $script:Skipped.Add([pscustomobject]@{ Fichier = "$File > $($e.FullName)"; Raison = 'Entrée trop volumineuse' }); continue }
            if ($script:TextExt -contains $ext) {
                $s = $e.Open(); try { Read-AuditTextStream -Stream $s -File $File -Prefix $pfx } finally { $s.Dispose() }
            } elseif ($script:OpenXmlExt -contains $ext) {
                $ms = [IO.MemoryStream]::new(); $s = $e.Open(); try { $s.CopyTo($ms) } finally { $s.Dispose() }
                $ms.Position = 0; try { Read-AuditOpenXml -Stream $ms -File $File -Prefix $pfx } catch { Write-AuditLog "Entrée Office illisible : $File > $($e.FullName)" Warning 'Zip' } finally { $ms.Dispose() }
            } elseif ($script:SensitiveExt -contains $ext) {
                $script:Findings.Add([pscustomobject]@{ Fichier = $File; Emplacement = "$($e.FullName)"; Ligne = 0; Colonne = 0; Type = 'Coffre / clé / certificat dans une archive'; Confiance = 'Haute'; Longueur = $e.Length; Empreinte = ''; Proposition = 'Retirer le fichier de l''archive' })
            } elseif ($ext -in '.zip', '.rar', '.7z') {
                $script:Skipped.Add([pscustomobject]@{ Fichier = "$File > $($e.FullName)"; Raison = 'Archive imbriquée non inspectée' })
            }
        }
    } finally { $zip.Dispose() }
}
#endregion

#region Programme principal ---------------------------------------------------------
$OutputPath = Test-AuditOutputPath -Output $OutputPath -Source $SourcePath -AllowedRoot $AllowedOutputRoot
$null = New-Item -ItemType Directory -Path $OutputPath -Force
$stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
$script:LogFile = Join-Path $OutputPath "audit-$stamp.log"
$SourcePath = (Resolve-Path -LiteralPath $SourcePath).ProviderPath

if (-not $ClientKeyword) {
    $ClientKeyword = Get-ChildItem -LiteralPath $SourcePath -Directory | Select-Object -ExpandProperty Name
}
$script:Rules = Get-AuditRule -Keyword $ClientKeyword
$script:Findings = [Collections.Generic.List[object]]::new()
$script:Skipped = [Collections.Generic.List[object]]::new()
$script:TextExt = '.ps1', '.psm1', '.psd1', '.ps1xml', '.csv', '.txt', '.sql', '.log', '.cmd', '.bat', '.ini', '.reg', '.json', '.xml', '.config', '.url', '.lng', '.hlf', '.md', '.html', '.htm', '.yml', '.yaml', '.vbs', '.py', '.sh', '.inf', '.cfg'
$script:OpenXmlExt = '.docx', '.docm', '.xlsx', '.xlsm', '.pptx', '.pptm', '.vsdx', '.dotx', '.potx'
$script:SensitiveExt = '.kdbx', '.kdb', '.key', '.pfx', '.p12', '.pem', '.cer', '.crt', '.ppk', '.jks', '.publishsettings', '.rdp'
$binaryScanExt = '.oft', '.msg'
$zipExt = '.zip', '.pbix'

Write-AuditLog "Audit en lecture seule de '$SourcePath' (règles : $($script:Rules.Count))" Info 'Main'
$files = @(Get-ChildItem -LiteralPath $SourcePath -Recurse -File -Force -ErrorAction SilentlyContinue)
Write-AuditLog "$($files.Count) fichiers à examiner" Info 'Main'
$i = 0
foreach ($f in $files) {
    $i++
    $rel = $f.FullName.Substring($SourcePath.Length).TrimStart('\', '/')
    $ext = $f.Extension.ToLowerInvariant()
    if ($i % 100 -eq 0) { Write-AuditLog "$i / $($files.Count) fichiers examinés" Info 'Main' }
    Write-AuditLog "Analyse : $rel" Debug 'File'
    if ($script:SensitiveExt -contains $ext) {
        $script:Findings.Add([pscustomobject]@{ Fichier = $rel; Emplacement = 'Fichier entier (non ouvert)'; Ligne = 0; Colonne = 0; Type = 'Coffre / clé / certificat'; Confiance = 'Haute'; Longueur = $f.Length; Empreinte = ''; Proposition = 'Retirer le fichier du dossier (le conserver hors des sources, dans un coffre dédié)' })
        continue
    }
    if ($f.Length -gt $MaxFileSizeMB * 1MB -and $zipExt -notcontains $ext) {
        $script:Skipped.Add([pscustomobject]@{ Fichier = $rel; Raison = "Trop volumineux ($([math]::Round($f.Length/1MB,1)) Mo)" }); continue
    }
    try {
        $fs = Open-AuditReadOnly -Path $f.FullName
        try {
            if ($script:TextExt -contains $ext) { Read-AuditTextStream -Stream $fs -File $rel | ForEach-Object { $script:Findings.Add($_) } }
            elseif ($script:OpenXmlExt -contains $ext) { Read-AuditOpenXml -Stream $fs -File $rel | ForEach-Object { $script:Findings.Add($_) } }
            elseif ($binaryScanExt -contains $ext) { Read-AuditBinary -Stream $fs -File $rel | ForEach-Object { $script:Findings.Add($_) } }
            elseif ($zipExt -contains $ext) { Read-AuditZip -Stream $fs -File $rel | ForEach-Object { $script:Findings.Add($_) } }
            else {
                # Le nom du fichier peut lui-même trahir un client ; le contenu n'est pas inspecté.
                $script:Skipped.Add([pscustomobject]@{ Fichier = $rel; Raison = "Format non inspecté ($ext)" })
            }
        } finally { $fs.Dispose() }
    } catch {
        Write-AuditLog "Lecture impossible : $rel ($($_.Exception.GetType().Name))" Warning 'File'
        $script:Skipped.Add([pscustomobject]@{ Fichier = $rel; Raison = "Erreur de lecture ($($_.Exception.GetType().Name))" })
    }
}

# Rapports : aucune valeur client, uniquement les emplacements.
$csv = Join-Path $OutputPath "audit-donnees-clients-$stamp.csv"
$skippedCsv = Join-Path $OutputPath "audit-non-inspectes-$stamp.csv"
$md = Join-Path $OutputPath "audit-donnees-clients-$stamp.md"
$script:Findings | Sort-Object Fichier, Ligne, Colonne | Export-Csv -LiteralPath $csv -NoTypeInformation -Delimiter ';' -Encoding UTF8
$script:Skipped | Sort-Object Fichier | Export-Csv -LiteralPath $skippedCsv -NoTypeInformation -Delimiter ';' -Encoding UTF8

$sb = [Text.StringBuilder]::new()
[void]$sb.AppendLine("# Audit des données clients résiduelles — $(Get-Date -Format 'dd/MM/yyyy HH:mm')")
[void]$sb.AppendLine('')
[void]$sb.AppendLine("Source (lecture seule) : ``$SourcePath``  ")
[void]$sb.AppendLine("Fichiers examinés : $($files.Count) — occurrences : $($script:Findings.Count) — fichiers concernés : $(@($script:Findings | Select-Object -ExpandProperty Fichier -Unique).Count) — non inspectés : $($script:Skipped.Count)")
[void]$sb.AppendLine('')
[void]$sb.AppendLine('Aucune valeur trouvée n''est reproduite ici. L''empreinte (SHA-256 tronqué) permet de regrouper les occurrences d''une même valeur.')
[void]$sb.AppendLine('')
[void]$sb.AppendLine('## Synthèse par type')
[void]$sb.AppendLine('')
[void]$sb.AppendLine('| Type | Occurrences | Fichiers | Remplacement proposé |')
[void]$sb.AppendLine('|---|---:|---:|---|')
foreach ($g in ($script:Findings | Group-Object Type | Sort-Object Count -Descending)) {
    [void]$sb.AppendLine("| $($g.Name) | $($g.Count) | $(@($g.Group.Fichier | Select-Object -Unique).Count) | $($g.Group[0].Proposition) |")
}
[void]$sb.AppendLine('')
[void]$sb.AppendLine('## Synthèse par fichier (50 premiers)')
[void]$sb.AppendLine('')
[void]$sb.AppendLine('| Fichier | Occurrences | Types |')
[void]$sb.AppendLine('|---|---:|---|')
foreach ($g in ($script:Findings | Group-Object Fichier | Sort-Object Count -Descending | Select-Object -First 50)) {
    $types = ($g.Group | Group-Object Type | ForEach-Object { "$($_.Name) ($($_.Count))" }) -join ', '
    [void]$sb.AppendLine("| ``$($g.Name)`` | $($g.Count) | $types |")
}
[void]$sb.AppendLine('')
[void]$sb.AppendLine("Détail complet (fichier, ligne, colonne, type, proposition) : ``$(Split-Path $csv -Leaf)``  ")
[void]$sb.AppendLine("Fichiers non inspectés : ``$(Split-Path $skippedCsv -Leaf)``")
Set-Content -LiteralPath $md -Value $sb.ToString() -Encoding UTF8

Write-AuditLog "Terminé : $($script:Findings.Count) occurrences, rapport '$md'" Info 'Main'
[pscustomobject]@{
    Source          = $SourcePath
    FichiersExamines = $files.Count
    Occurrences     = $script:Findings.Count
    NonInspectes    = $script:Skipped.Count
    RapportMarkdown = $md
    RapportCsv      = $csv
    Journal         = $script:LogFile
}
#endregion
