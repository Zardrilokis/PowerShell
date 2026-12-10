function ConvertTo-TBDateTime {
    <#
    .SYNOPSIS
        Convertit une valeur (date, texte ISO 8601 ou vide) en date locale, ou $null.

    .DESCRIPTION
        Les données réelles (cmdlets ActiveDirectory, CIM) renvoient des [datetime], alors que les
        jeux factices JSON renvoient du texte ISO 8601 sous Windows PowerShell 5.1 et des
        [datetime] sous PowerShell 7. Cette fonction uniformise ces cas pour que le code métier
        compare toujours des dates locales, quel que soit le mode ou le moteur.
        Une valeur vide ou illisible renvoie $null (jamais d'exception).

    .PARAMETER Value
        Valeur à convertir : [datetime], texte ISO 8601 (« 2026-12-01T08:00:00Z ») ou $null.
        Exemple : -Value '2026-12-01T08:00:00Z'

    .EXAMPLE
        ConvertTo-TBDateTime -Value '2026-12-01T08:00:00Z'

        Renvoie le 1er décembre 2026 à 09:00 (heure de Paris).

    .EXAMPLE
        ConvertTo-TBDateTime -Value $null

        Renvoie $null.

    .OUTPUTS
        System.DateTime

    .NOTES
        Dépendances
          Consomme :
            - (aucune)
    #>
    [CmdletBinding()]
    [OutputType([datetime])]
    param(
        [Parameter(Position = 0)]
        [AllowNull()]
        [object]$Value
    )

    if ($null -eq $Value) { return $null }
    if ($Value -is [datetime]) {
        if ($Value.Kind -eq [System.DateTimeKind]::Utc) { return $Value.ToLocalTime() }
        return $Value
    }

    $text = [string]$Value
    if ([string]::IsNullOrWhiteSpace($text)) { return $null }

    $parsed = [datetime]::MinValue
    $styles = [System.Globalization.DateTimeStyles]::RoundtripKind
    if ([datetime]::TryParse($text, [System.Globalization.CultureInfo]::InvariantCulture, $styles, [ref]$parsed)) {
        if ($parsed.Kind -eq [System.DateTimeKind]::Utc) { return $parsed.ToLocalTime() }
        return $parsed
    }
    return $null
}
