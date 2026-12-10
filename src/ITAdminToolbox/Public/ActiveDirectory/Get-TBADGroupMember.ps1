function Get-TBADGroupMember {
    <#
    .SYNOPSIS
        Liste les membres d'un ou plusieurs groupes Active Directory, directs ou imbriqués.

    .DESCRIPTION
        Audit en lecture seule. Pour chaque groupe demandé, renvoie un objet par membre avec son
        type (user, computer, group, inconnu), son état (activé ou non), la profondeur
        d'imbrication (1 = membre direct) et le chemin des groupes traversés (Via).
        Avec -Recurse, les groupes membres sont parcourus jusqu'au bout : un même utilisateur
        peut alors apparaître plusieurs fois s'il est membre par plusieurs chemins (c'est
        justement ce qu'on cherche à voir lors d'une revue des droits). Les boucles
        d'imbrication (A membre de B membre de A) sont détectées, signalées et ne bloquent pas.
        Un membre qui n'est ni un utilisateur, ni un ordinateur, ni un groupe du domaine
        (compte d'un domaine approuvé, objet supprimé) est renvoyé avec le type « inconnu ».

        Reprend et fusionne les anciens scripts de membres de groupes (multi-domaines,
        imbrication, comptage) ; l'export Excel se fait désormais avec Export-TBReport.

    .PARAMETER Identity
        Groupe(s) à lister : nom, SamAccountName ou DN.
        Exemple : -Identity 'Admins du domaine', 'GG-Finance'

    .PARAMETER Recurse
        Parcourt aussi les groupes imbriqués.
        Exemple : -Recurse

    .PARAMETER Server
        Contrôleur de domaine ou domaine à interroger. Vide = domaine courant.
        Exemple : -Server 'dc01.contoso.demo'

    .PARAMETER Credential
        Compte utilisé pour lire l'annuaire. Vide = compte courant.
        Exemple : -Credential (Get-Credential 'CONTOSO\audit')

    .EXAMPLE
        Get-TBADGroupMember -Identity 'Admins du domaine'

        Membres directs du groupe Admins du domaine.

    .EXAMPLE
        Get-TBADGroupMember -Identity 'Admins du domaine', 'GG-Finance' -Recurse | Where-Object ObjectClass -eq 'user'

        Tous les utilisateurs ayant ces droits, y compris par imbrication.

    .EXAMPLE
        Get-TBADGroupMember -Identity 'GG-Finance' -Recurse -Server 'dc01.contoso.demo' -Credential (Get-Credential 'CONTOSO\audit') | Export-TBReport -Path '.\membres-finance.xlsx'

        Revue des droits exportée dans Excel (module ImportExcel requis pour le format xlsx).

    .OUTPUTS
        ITAdminToolbox.ADGroupMember

    .NOTES
        Dépendances
          Consomme :
            - Get-TBADObject : lit les groupes, utilisateurs et ordinateurs (réels ou factices).
            - Write-TBLog : trace l'audit, les groupes introuvables et les boucles (composant ActiveDirectory).
    #>
    [CmdletBinding()]
    [OutputType('ITAdminToolbox.ADGroupMember')]
    param(
        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string[]]$Identity,

        [Parameter()]
        [switch]$Recurse,

        [Parameter()]
        [string]$Server,

        [Parameter()]
        [System.Management.Automation.PSCredential]
        [System.Management.Automation.Credential()]
        $Credential = [System.Management.Automation.PSCredential]::Empty
    )

    Write-TBLog -Message "Membres de groupes : $($Identity -join ', ')" -Component 'ActiveDirectory' -Data @{ Recurse = [bool]$Recurse }

    # Index DN -> objet (clé en minuscules) pour résoudre les membres sans requête supplémentaire.
    $byDn = @{}
    $groups = @(Get-TBADObject -ObjectType Group -Server $Server -Credential $Credential)
    foreach ($group in $groups) { $byDn[$group.DistinguishedName.ToLowerInvariant()] = [pscustomobject]@{ Class = 'group'; Object = $group } }
    foreach ($type in 'User', 'Computer') {
        foreach ($item in (Get-TBADObject -ObjectType $type -Server $Server -Credential $Credential)) {
            $byDn[$item.DistinguishedName.ToLowerInvariant()] = [pscustomobject]@{ Class = $type.ToLowerInvariant(); Object = $item }
        }
    }

    $total = 0
    foreach ($name in $Identity) {
        $root = $groups | Where-Object { $_.Name -eq $name -or $_.SamAccountName -eq $name -or $_.DistinguishedName -eq $name } | Select-Object -First 1
        if (-not $root) {
            Write-TBLog -Message "Groupe introuvable : $name" -Level Warning -Component 'ActiveDirectory'
            Write-Warning "Groupe introuvable : $name"
            continue
        }

        # Parcours en profondeur avec une pile explicite (pas de fonction imbriquée).
        $stack = New-Object -TypeName 'System.Collections.Stack'
        $stack.Push([pscustomobject]@{ Group = $root; Depth = 1; Chain = @($root.DistinguishedName.ToLowerInvariant()); Via = @() })
        while ($stack.Count -gt 0) {
            $current = $stack.Pop()
            foreach ($memberDn in @($current.Group.Members)) {
                $key = ([string]$memberDn).ToLowerInvariant()
                $entry = $null
                if ($byDn.ContainsKey($key)) { $entry = $byDn[$key] }

                $class = 'inconnu'; $memberName = ([string]$memberDn -replace '^CN=([^,]+),.*$', '$1'); $sam = $null; $enabled = $null
                if ($entry) {
                    $class = $entry.Class
                    $memberName = $entry.Object.Name
                    $sam = $entry.Object.SamAccountName
                    if ($entry.Object.PSObject.Properties['Enabled']) { $enabled = [bool]$entry.Object.Enabled }
                }

                $total++
                [pscustomobject]@{
                    PSTypeName        = 'ITAdminToolbox.ADGroupMember'
                    Group             = $root.Name
                    MemberName        = $memberName
                    SamAccountName    = $sam
                    ObjectClass       = $class
                    Enabled           = $enabled
                    Depth             = $current.Depth
                    Via               = (@($current.Via) -join ' > ')
                    DistinguishedName = [string]$memberDn
                }

                if ($Recurse -and $class -eq 'group') {
                    if ($current.Chain -contains $key) {
                        Write-TBLog -Message "Boucle d'imbrication : $($entry.Object.Name) dans $($root.Name)" -Level Warning -Component 'ActiveDirectory'
                        Write-Warning "Boucle d'imbrication détectée : le groupe $($entry.Object.Name) se contient lui-même (via $($root.Name))."
                        continue
                    }
                    $stack.Push([pscustomobject]@{
                            Group = $entry.Object
                            Depth = $current.Depth + 1
                            Chain = @($current.Chain) + $key
                            Via   = @($current.Via) + $entry.Object.Name
                        })
                }
            }
        }
    }

    Write-TBLog -Message "$total appartenance(s) listée(s)" -Component 'ActiveDirectory'
}
