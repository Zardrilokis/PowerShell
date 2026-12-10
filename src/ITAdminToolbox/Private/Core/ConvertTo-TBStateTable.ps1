function ConvertTo-TBStateTable {
    <#
    .SYNOPSIS
        Normalise un état (hashtable ou objet) en dictionnaire ordonné propriété -> valeur.

    .DESCRIPTION
        Les blocs GetState d'Invoke-TBChange peuvent renvoyer une table de hachage, un objet
        PowerShell (PSCustomObject, objet Graph, objet Exchange...) ou $null. Cette fonction
        produit une représentation uniforme pour la comparaison avant/après.
        Si plusieurs objets sont fournis, seul le premier est pris en compte.

    .PARAMETER InputObject
        État à normaliser. Exemple : @{ Department = 'IT'; Enabled = $true }
        ou le résultat de Get-MgUser -UserId 'jdupont@contoso.com' -Property Department.

    .PARAMETER Property
        Limite la table aux propriétés listées (les autres sont ignorées). Facultatif.
        Exemple : 'Department', 'JobTitle'

    .EXAMPLE
        ConvertTo-TBStateTable -InputObject ([pscustomobject]@{ Department = 'IT'; City = 'Lyon' })

        Renvoie [ordered]@{ City = 'Lyon'; Department = 'IT' } (clés triées).

    .EXAMPLE
        ConvertTo-TBStateTable -InputObject @{ Department = 'IT'; City = 'Lyon' } -Property 'Department'

        Renvoie [ordered]@{ Department = 'IT' }.

    .OUTPUTS
        System.Collections.Specialized.OrderedDictionary

    .NOTES
        Dépendances
          Consomme :
            - (aucune)
    #>
    [CmdletBinding()]
    [OutputType([System.Collections.Specialized.OrderedDictionary])]
    param(
        [Parameter()]
        [AllowNull()]
        [object]$InputObject,

        [Parameter()]
        [string[]]$Property
    )

    $table = [ordered]@{}
    if ($null -eq $InputObject) {
        return $table
    }

    $item = @($InputObject)[0]
    $raw = @{}
    if ($item -is [System.Collections.IDictionary]) {
        foreach ($key in $item.Keys) { $raw[[string]$key] = $item[$key] }
    }
    else {
        foreach ($prop in $item.PSObject.Properties) { $raw[$prop.Name] = $prop.Value }
    }

    foreach ($key in ($raw.Keys | Sort-Object)) {
        if (-not $Property -or $Property -contains $key) {
            $table[$key] = $raw[$key]
        }
    }
    return $table
}
