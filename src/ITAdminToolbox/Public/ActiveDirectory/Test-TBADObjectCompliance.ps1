function Test-TBADObjectCompliance {
    <#
    .SYNOPSIS
        Contrôle la conformité des objets Active Directory à des règles déclaratives.

    .DESCRIPTION
        Audit en lecture seule. Les règles sont décrites dans un fichier .psd1 (données
        uniquement, aucun code) : propriété, opérateur, valeur attendue, sévérité, action
        conseillée et éventuellement une condition AppliesTo qui restreint les objets concernés.
        Le fichier par défaut Config\Rules\ActiveDirectory.Compliance.psd1 contient des règles
        génériques (description renseignée, OU par défaut, OS obsolète, groupe sans responsable,
        groupe vide...) ; pour un client, on le copie, on l'adapte et on le passe avec -RulePath.

        Renvoie un objet par écart (règle non respectée par un objet). Aucun objet = conforme.
        Reprend l'idée de l'ancien outil (contrôle des fiches AD) et des scripts de contrôle
        des descriptions, des OU et des attributs obligatoires.

    .PARAMETER RulePath
        Fichier de règles à utiliser. Par défaut : Config\Rules\ActiveDirectory.Compliance.psd1 du module.
        Exemple : -RulePath 'C:\Missions\Contoso\regles-ad.psd1'

    .PARAMETER RuleId
        Limite le contrôle à certaines règles (identifiants, caractères génériques acceptés).
        Exemple : -RuleId 'AD-CMP-*'

    .PARAMETER ObjectType
        Types d'objets à contrôler : User, Computer, Group. Par défaut : les trois.
        Exemple : -ObjectType Computer

    .PARAMETER MinimumSeverity
        Sévérité minimale des écarts renvoyés : Info, Warning ou Error. Par défaut : Info.
        Exemple : -MinimumSeverity Warning

    .PARAMETER Server
        Contrôleur de domaine ou domaine à interroger. Vide = domaine courant.
        Exemple : -Server 'dc01.contoso.demo'

    .PARAMETER SearchBase
        OU à contrôler (sous-OU comprises). Vide = tout le domaine.
        Exemple : -SearchBase 'OU=Paris,DC=contoso,DC=demo'

    .PARAMETER Credential
        Compte utilisé pour lire l'annuaire. Vide = compte courant.
        Exemple : -Credential (Get-Credential 'CONTOSO\audit')

    .EXAMPLE
        Test-TBADObjectCompliance

        Tous les écarts aux règles par défaut, sur tout le domaine.

    .EXAMPLE
        Test-TBADObjectCompliance -ObjectType Computer -MinimumSeverity Warning -SearchBase 'OU=Paris,DC=contoso,DC=demo'

        Écarts importants sur les ordinateurs de l'OU Paris.

    .EXAMPLE
        Test-TBADObjectCompliance -RulePath 'C:\Missions\Contoso\regles-ad.psd1' -RuleId 'AD-CMP-*' -Server 'dc01.contoso.demo' -Credential (Get-Credential 'CONTOSO\audit')

        Applique les règles « ordinateurs » adaptées au client, avec un compte d'audit.

    .EXAMPLE
        Test-TBADObjectCompliance | Group-Object RuleId | Sort-Object Count -Descending | Format-Table Name, Count

        Synthèse : nombre d'écarts par règle.

    .OUTPUTS
        ITAdminToolbox.ComplianceFinding

    .NOTES
        Dépendances
          Consomme :
            - Get-TBADObject : lit les objets à contrôler (réels ou factices).
            - Test-TBRuleCondition : évalue la condition de chaque règle et son AppliesTo.
            - Get-TBReferenceDate : date de référence des opérateurs OlderThanDays / NewerThanDays.
            - Write-TBLog : trace l'audit et le nombre d'écarts (composant ActiveDirectory).
    #>
    [CmdletBinding()]
    [OutputType('ITAdminToolbox.ComplianceFinding')]
    param(
        [Parameter()]
        [string]$RulePath,

        [Parameter()]
        [string[]]$RuleId,

        [Parameter()]
        [ValidateSet('User', 'Computer', 'Group')]
        [string[]]$ObjectType = @('User', 'Computer', 'Group'),

        [Parameter()]
        [ValidateSet('Info', 'Warning', 'Error')]
        [string]$MinimumSeverity = 'Info',

        [Parameter()]
        [string]$Server,

        [Parameter()]
        [string]$SearchBase,

        [Parameter()]
        [System.Management.Automation.PSCredential]
        [System.Management.Automation.Credential()]
        $Credential = [System.Management.Automation.PSCredential]::Empty
    )

    if (-not $RulePath) {
        $RulePath = Join-Path -Path $script:ModuleRoot -ChildPath 'Config/Rules/ActiveDirectory.Compliance.psd1'
    }
    if (-not (Test-Path -LiteralPath $RulePath -PathType Leaf)) {
        throw "Fichier de règles introuvable : '$RulePath'."
    }

    $severityRank = @{ Info = 1; Warning = 2; Error = 3 }
    $rules = @((Import-PowerShellDataFile -Path $RulePath).Rules)
    foreach ($rule in $rules) {
        foreach ($field in 'Id', 'ObjectType', 'Severity', 'Property', 'Operator') {
            if (-not $rule.ContainsKey($field)) { throw "Règle invalide dans '$RulePath' : champ '$field' manquant ($($rule['Id']))." }
        }
    }
    $rules = @($rules | Where-Object { $ObjectType -contains $_.ObjectType -and $severityRank[$_.Severity] -ge $severityRank[$MinimumSeverity] })
    if ($RuleId) {
        $rules = @($rules | Where-Object { $id = $_.Id; @($RuleId | Where-Object { $id -like $_ }).Count -gt 0 })
    }

    Write-TBLog -Message "Contrôle de conformité AD : $($rules.Count) règle(s)" -Component 'ActiveDirectory' -Data @{ RulePath = $RulePath; SearchBase = $SearchBase }
    $now = Get-TBReferenceDate
    $findingCount = 0

    foreach ($type in ($rules | ForEach-Object { $_.ObjectType } | Sort-Object -Unique)) {
        $typeRules = @($rules | Where-Object { $_.ObjectType -eq $type })
        foreach ($object in (Get-TBADObject -ObjectType $type -Server $Server -SearchBase $SearchBase -Credential $Credential)) {
            foreach ($rule in $typeRules) {
                if ($rule.ContainsKey('AppliesTo') -and $rule.AppliesTo) {
                    $scope = $rule.AppliesTo
                    if (-not (Test-TBRuleCondition -InputObject $object -Property $scope.Property -Operator $scope.Operator -Value $scope['Value'] -ReferenceDate $now)) {
                        continue
                    }
                }
                if (Test-TBRuleCondition -InputObject $object -Property $rule.Property -Operator $rule.Operator -Value $rule['Value'] -ReferenceDate $now) {
                    continue
                }

                $value = $null
                if ($object.PSObject.Properties[$rule.Property]) { $value = $object.PSObject.Properties[$rule.Property].Value }
                $findingCount++
                [pscustomobject]@{
                    PSTypeName        = 'ITAdminToolbox.ComplianceFinding'
                    RuleId            = $rule.Id
                    Severity          = $rule.Severity
                    Title             = $rule['Title']
                    ObjectType        = $type
                    Name              = $object.Name
                    Property          = $rule.Property
                    Value             = (@($value) -join '; ')
                    Remediation       = $rule['Remediation']
                    DistinguishedName = $object.DistinguishedName
                }
            }
        }
    }

    Write-TBLog -Message "$findingCount écart(s) de conformité" -Component 'ActiveDirectory'
}
