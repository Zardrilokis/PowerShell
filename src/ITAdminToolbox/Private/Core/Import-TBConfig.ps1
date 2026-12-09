function Import-TBConfig {
    <#
    .SYNOPSIS
        Charge la configuration de la Toolbox (valeurs par défaut + surcharge éventuelle).

    .DESCRIPTION
        Lit le fichier de configuration par défaut du module (Config\ITAdminToolbox.config.psd1),
        puis, si un chemin est fourni, fusionne par-dessus le fichier de configuration utilisateur
        (typiquement un fichier par client). Seules les clés présentes dans le fichier utilisateur
        sont surchargées.

    .PARAMETER Path
        Chemin d'un fichier .psd1 de configuration utilisateur. Facultatif.
        Exemple : 'C:\Clients\Contoso\toolbox.config.psd1' contenant
        @{ Logging = @{ FileLevel = 'Debug' } }

    .EXAMPLE
        Import-TBConfig

        Renvoie la configuration par défaut du module.

    .EXAMPLE
        Import-TBConfig -Path 'C:\Clients\Contoso\toolbox.config.psd1'

        Renvoie la configuration par défaut surchargée par celle du client Contoso.

    .OUTPUTS
        System.Collections.Hashtable

    .NOTES
        Dépendances
          Consomme :
            - Merge-TBHashtable : fusionne la configuration utilisateur dans la configuration par défaut.
    #>
    [CmdletBinding()]
    [OutputType([hashtable])]
    param(
        [Parameter()]
        [string]$Path
    )

    $defaultPath = Join-Path -Path $script:ModuleRoot -ChildPath 'Config/ITAdminToolbox.config.psd1'
    $config = Import-PowerShellDataFile -Path $defaultPath

    if ($Path) {
        if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) {
            throw "Fichier de configuration introuvable : '$Path'."
        }
        $userConfig = Import-PowerShellDataFile -Path $Path
        $config = Merge-TBHashtable -Base $config -Override $userConfig
    }

    return $config
}
