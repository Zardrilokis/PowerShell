#Requires -Version 5.1
<#
    ITAdminToolbox.psm1 : chargeur du module.

    Ordre de chargement (important, ne pas modifier sans mettre à jour docs/architecture.md) :
      1. Private\**\*.ps1  : fonctions internes (non exportées).
      2. Public\**\*.ps1   : fonctions exportées (une fonction par fichier, nom du fichier = nom de la fonction).
      3. Initialisation par défaut du contexte (mode Normal, configuration par défaut)
         via Initialize-TBToolbox, afin que la journalisation fonctionne dès l'import.

    Ajouter un nouveau domaine métier (EntraID, ExchangeOnline...) = créer un sous-dossier
    Public\<Domaine> et/ou Private\<Domaine>. Aucun changement n'est nécessaire ici.
#>

Set-StrictMode -Version Latest

# Racine du module : utilisée par les fonctions pour retrouver Config\ et Data\.
$script:ModuleRoot = $PSScriptRoot

# Contexte d'exécution (mode, session, configuration de log). Renseigné par Initialize-TBToolbox.
$script:TBContext = $null

$privateFiles = @(Get-ChildItem -Path (Join-Path -Path $PSScriptRoot -ChildPath 'Private') -Filter '*.ps1' -Recurse -ErrorAction SilentlyContinue)
$publicFiles = @(Get-ChildItem -Path (Join-Path -Path $PSScriptRoot -ChildPath 'Public') -Filter '*.ps1' -Recurse -ErrorAction SilentlyContinue)

foreach ($file in ($privateFiles + $publicFiles)) {
    try {
        . $file.FullName
    }
    catch {
        throw "ITAdminToolbox : échec du chargement de '$($file.FullName)' : $($_.Exception.Message)"
    }
}

# Initialisation par défaut : la configuration utilisateur peut être fournie via la variable
# d'environnement ITADMINTOOLBOX_CONFIG (chemin d'un .psd1). Un nouvel appel à
# Initialize-TBToolbox permet de changer de mode ou de configuration à tout moment.
try {
    if ($env:ITADMINTOOLBOX_CONFIG) {
        Initialize-TBToolbox -ConfigPath $env:ITADMINTOOLBOX_CONFIG
    }
    else {
        Initialize-TBToolbox
    }
}
catch {
    Write-Warning "ITAdminToolbox : initialisation par défaut impossible : $($_.Exception.Message)"
}

Export-ModuleMember -Function $publicFiles.BaseName
