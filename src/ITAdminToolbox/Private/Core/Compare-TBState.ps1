function Compare-TBState {
    <#
    .SYNOPSIS
        Compare un état avant et un état après, propriété par propriété.

    .DESCRIPTION
        Normalise les deux états, puis compare chaque propriété (union des deux côtés).
        La comparaison se fait sur la sérialisation JSON compacte des valeurs, ce qui gère
        correctement les tableaux et objets imbriqués (profondeur 4).
        Renvoie un objet avec les listes Changes (détail), Modified et Unchanged (noms).

    .PARAMETER Before
        État avant modification (hashtable ou objet).
        Exemple : @{ Department = 'IT'; City = 'Lyon' }

    .PARAMETER After
        État après modification (hashtable ou objet).
        Exemple : @{ Department = 'Finance'; City = 'Lyon' }

    .PARAMETER Property
        Limite la comparaison aux propriétés listées. Facultatif.
        Exemple : 'Department'

    .EXAMPLE
        Compare-TBState -Before @{ Department = 'IT'; City = 'Lyon' } -After @{ Department = 'Finance'; City = 'Lyon' }

        Modified = Department ; Unchanged = City ; Changes contient Department IT -> Finance.

    .EXAMPLE
        Compare-TBState -Before $avant -After $apres -Property 'Department', 'JobTitle'

        Ne compare que Department et JobTitle.

    .OUTPUTS
        System.Management.Automation.PSCustomObject

    .NOTES
        Dépendances
          Consomme :
            - ConvertTo-TBStateTable : normalise Before et After avant comparaison.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter()]
        [AllowNull()]
        [object]$Before,

        [Parameter()]
        [AllowNull()]
        [object]$After,

        [Parameter()]
        [string[]]$Property
    )

    $beforeTable = ConvertTo-TBStateTable -InputObject $Before -Property $Property
    $afterTable = ConvertTo-TBStateTable -InputObject $After -Property $Property

    $names = @($beforeTable.Keys) + @($afterTable.Keys) | Sort-Object -Unique
    $changes = New-Object -TypeName System.Collections.Generic.List[object]
    $modified = New-Object -TypeName System.Collections.Generic.List[string]
    $unchanged = New-Object -TypeName System.Collections.Generic.List[string]

    foreach ($name in $names) {
        $oldValue = if ($beforeTable.Contains($name)) { $beforeTable[$name] } else { $null }
        $newValue = if ($afterTable.Contains($name)) { $afterTable[$name] } else { $null }
        $oldJson = ConvertTo-Json -InputObject $oldValue -Compress -Depth 4
        $newJson = ConvertTo-Json -InputObject $newValue -Compress -Depth 4

        if ($oldJson -ceq $newJson) {
            $unchanged.Add($name)
        }
        else {
            $modified.Add($name)
            $changes.Add([pscustomobject]@{
                    Property = $name
                    Before   = $oldValue
                    After    = $newValue
                })
        }
    }

    [pscustomobject]@{
        Changes   = $changes.ToArray()
        Modified  = $modified.ToArray()
        Unchanged = $unchanged.ToArray()
    }
}
