function Merge-TBHashtable {
    <#
    .SYNOPSIS
        Fusionne récursivement deux tables de hachage (la surcharge gagne).

    .DESCRIPTION
        Renvoie une NOUVELLE table de hachage contenant toutes les clés de Base, dont les
        valeurs sont remplacées par celles d'Override lorsque la clé existe des deux côtés.
        Lorsque les deux valeurs sont elles-mêmes des tables de hachage, la fusion est
        récursive (permet de ne surcharger qu'une seule clé d'une section de configuration).
        Les tables d'origine ne sont jamais modifiées.

    .PARAMETER Base
        Table de référence (par exemple la configuration par défaut du module).
        Exemple : @{ Logging = @{ FileLevel = 'Info'; ConsoleLevel = 'Warning' } }

    .PARAMETER Override
        Table dont les valeurs remplacent celles de Base (par exemple la configuration client).
        Peut être $null ou vide : Base est alors simplement copiée.
        Exemple : @{ Logging = @{ FileLevel = 'Debug' } }

    .EXAMPLE
        Merge-TBHashtable -Base @{ Logging = @{ FileLevel = 'Info'; ConsoleLevel = 'Warning' } } -Override @{ Logging = @{ FileLevel = 'Debug' } }

        Renvoie @{ Logging = @{ FileLevel = 'Debug'; ConsoleLevel = 'Warning' } } :
        seule la clé FileLevel est surchargée, ConsoleLevel est conservée.

    .EXAMPLE
        Merge-TBHashtable -Base @{ A = 1 } -Override $null

        Renvoie une copie de Base : @{ A = 1 }.

    .OUTPUTS
        System.Collections.Hashtable

    .NOTES
        Dépendances
          Consomme :
            - (aucune) — l'appel récursif à elle-même n'est pas compté comme dépendance.
    #>
    [CmdletBinding()]
    [OutputType([hashtable])]
    param(
        [Parameter(Mandatory)]
        [hashtable]$Base,

        [Parameter()]
        [AllowNull()]
        [hashtable]$Override
    )

    $result = @{}
    foreach ($key in $Base.Keys) {
        $result[$key] = $Base[$key]
    }

    if ($null -eq $Override) {
        return $result
    }

    foreach ($key in $Override.Keys) {
        if ($result.ContainsKey($key) -and $result[$key] -is [hashtable] -and $Override[$key] -is [hashtable]) {
            # Fusion récursive : on ne remplace que les clés fournies dans la sous-table.
            $result[$key] = Merge-TBHashtable -Base $result[$key] -Override $Override[$key]
        }
        else {
            $result[$key] = $Override[$key]
        }
    }

    return $result
}
