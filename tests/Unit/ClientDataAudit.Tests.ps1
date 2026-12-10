<#
    Tests Pester de tools\Audit\Invoke-TBClientDataAudit.ps1.
    Vérifie : détection des types attendus, absence de toute valeur dans les rapports,
    refus d'écrire dans la source ou hors des racines autorisées.
#>
Describe 'Invoke-TBClientDataAudit' {
    BeforeAll {
        $script:Audit = Join-Path $PSScriptRoot '..\..\tools\Audit\Invoke-TBClientDataAudit.ps1'
        $script:Root = Join-Path ([IO.Path]::GetTempPath()) ("tbaudit-" + [guid]::NewGuid())
        $script:Src = Join-Path $Root 'data\Clients'
        $script:Out = Join-Path $Root 'out'
        $null = New-Item -ItemType Directory -Path (Join-Path $Src 'ClientFictif') -Force
        $null = New-Item -ItemType Directory -Path $Out -Force
        Set-Content -LiteralPath (Join-Path $Src 'ClientFictif\a.ps1') -Value @(
            '$u = "jean.dupont@client-fictif.fr"'
            '$ip = "10.20.30.40"'
            '$p = ConvertTo-SecureString "MotDePasseFictif1" -AsPlainText -Force'
            '$tenantId = "11111111-2222-3333-4444-555555555555"'
            '$exemple = "prenom.nom@contoso.com"'
        )
        $script:Result = & $Audit -SourcePath $Src -OutputPath (Join-Path $Out 'r') -AllowedOutputRoot $Out 6>$null
        $script:Rows = Import-Csv -LiteralPath $Result.RapportCsv -Delimiter ';'
    }
    AfterAll { Remove-Item -LiteralPath $Root -Recurse -Force -ErrorAction SilentlyContinue }

    It 'détecte e-mail, IP, mot de passe et identifiant de tenant' {
        $Rows.Type | Should -Contain 'Adresse e-mail / UPN'
        $Rows.Type | Should -Contain 'Adresse IPv4'
        $Rows.Type | Should -Contain 'Mot de passe en clair (SecureString)'
        $Rows.Type | Should -Contain 'Identifiant Azure (Tenant/App/Subscription/Object)'
    }
    It 'ignore les valeurs génériques (contoso)' {
        @($Rows | Where-Object Ligne -eq 5).Count | Should -Be 0
    }
    It 'ne recopie aucune valeur dans les rapports' {
        $all = Get-ChildItem -LiteralPath (Join-Path $Out 'r') -File | Get-Content -Raw
        foreach ($v in 'client-fictif.fr', '10.20.30.40', 'MotDePasseFictif1', '11111111-2222') {
            ($all -join "`n") | Should -Not -Match ([regex]::Escape($v))
        }
    }
    It 'refuse d''écrire dans la source' {
        { & $Audit -SourcePath $Src -OutputPath (Join-Path $Src 'rapport') -AllowedOutputRoot $Root 6>$null } | Should -Throw
    }
    It 'refuse d''écrire hors des racines autorisées' {
        { & $Audit -SourcePath $Src -OutputPath (Join-Path $Root 'ailleurs') -AllowedOutputRoot $Out 6>$null } | Should -Throw
    }
}
