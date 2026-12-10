function Test-TBRuleCondition {
    <#
    .SYNOPSIS
        Évalue une condition déclarative (propriété, opérateur, valeur) sur un objet.

    .DESCRIPTION
        Moteur commun des règles d'audit déclarées dans les fichiers Config\Rules\*.psd1.
        Une condition ne contient que des données (pas de code) : elle peut donc être écrite
        ou adaptée par un consultant sans toucher au module.
        Opérateurs disponibles :
          - NotEmpty / Empty       : valeur renseignée (texte non vide, collection non vide) ou non ;
          - Equals / NotEquals     : égalité (insensible à la casse) ;
          - Match / NotMatch       : expression régulière (insensible à la casse) ;
          - In / NotIn             : valeur présente ou non dans la liste Value ;
          - OlderThanDays          : date plus ancienne que Value jours avant la date de référence ;
          - NewerThanDays          : date plus récente que Value jours avant la date de référence.
        Une propriété absente de l'objet est traitée comme une valeur vide.

    .PARAMETER InputObject
        Objet à tester (utilisateur, ordinateur, groupe...).
        Exemple : -InputObject $user

    .PARAMETER Property
        Nom de la propriété à lire sur l'objet.
        Exemple : -Property 'Description'

    .PARAMETER Operator
        Opérateur de comparaison (voir la description).
        Exemple : -Operator 'Match'

    .PARAMETER Value
        Valeur de comparaison (inutile pour NotEmpty / Empty ; nombre de jours pour
        OlderThanDays / NewerThanDays ; liste pour In / NotIn).
        Exemple : -Value '^SRV-'

    .PARAMETER ReferenceDate
        Date de référence des opérateurs OlderThanDays / NewerThanDays. Par défaut : maintenant.
        Exemple : -ReferenceDate (Get-Date '2026-12-10')

    .EXAMPLE
        Test-TBRuleCondition -InputObject $user -Property 'Description' -Operator 'NotEmpty'

        $true si la description de l'utilisateur est renseignée.

    .EXAMPLE
        Test-TBRuleCondition -InputObject $computer -Property 'LastLogonDate' -Operator 'OlderThanDays' -Value 90 -ReferenceDate (Get-Date '2026-12-10')

        $true si la dernière connexion de l'ordinateur date de plus de 90 jours au 10/12/2026.

    .EXAMPLE
        Test-TBRuleCondition -InputObject $computer -Property 'Name' -Operator 'Match' -Value '^(PC|SRV)-'

        $true si le nom respecte la convention de nommage.

    .OUTPUTS
        System.Boolean

    .NOTES
        Dépendances
          Consomme :
            - ConvertTo-TBDateTime : convertit les dates des opérateurs OlderThanDays / NewerThanDays.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory)]
        [AllowNull()]
        [object]$InputObject,

        [Parameter(Mandatory)]
        [string]$Property,

        [Parameter(Mandatory)]
        [ValidateSet('NotEmpty', 'Empty', 'Equals', 'NotEquals', 'Match', 'NotMatch', 'In', 'NotIn', 'OlderThanDays', 'NewerThanDays')]
        [string]$Operator,

        [Parameter()]
        [AllowNull()]
        [object]$Value,

        [Parameter()]
        [datetime]$ReferenceDate = (Get-Date)
    )

    $actual = $null
    if ($null -ne $InputObject) {
        if ($InputObject -is [System.Collections.IDictionary]) {
            if ($InputObject.Contains($Property)) { $actual = $InputObject[$Property] }
        }
        elseif ($InputObject.PSObject.Properties[$Property]) {
            $actual = $InputObject.PSObject.Properties[$Property].Value
        }
    }

    # Valeur « renseignée » : texte non vide ou collection contenant au moins un élément non vide.
    $isFilled = $false
    if ($null -ne $actual) {
        if ($actual -is [string]) {
            $isFilled = -not [string]::IsNullOrWhiteSpace($actual)
        }
        elseif ($actual -is [System.Collections.IEnumerable]) {
            $isFilled = @($actual | Where-Object { $null -ne $_ -and "$_" -ne '' }).Count -gt 0
        }
        else {
            $isFilled = $true
        }
    }

    switch ($Operator) {
        'NotEmpty' { return $isFilled }
        'Empty' { return (-not $isFilled) }
        'Equals' { return ("$actual" -eq "$Value") }
        'NotEquals' { return ("$actual" -ne "$Value") }
        'Match' { return ($isFilled -and ("$actual" -match [string]$Value)) }
        'NotMatch' { return (-not ($isFilled -and ("$actual" -match [string]$Value))) }
        'In' { return (@($Value) -contains "$actual") }
        'NotIn' { return (@($Value) -notcontains "$actual") }
        'OlderThanDays' {
            $date = ConvertTo-TBDateTime -Value $actual
            return ($null -ne $date -and $date -lt $ReferenceDate.AddDays(-[double]$Value))
        }
        'NewerThanDays' {
            $date = ConvertTo-TBDateTime -Value $actual
            return ($null -ne $date -and $date -ge $ReferenceDate.AddDays(-[double]$Value))
        }
    }
}
