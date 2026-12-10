function Open-TBCimSession {
    <#
    .SYNOPSIS
        Ouvre une session CIM vers un ordinateur, en WinRM puis en DCOM si WinRM ne répond pas.

    .DESCRIPTION
        Remplace les anciens appels Get-WmiObject -ComputerName (obsolètes, absents de
        PowerShell 7). Essaie d'abord WS-Management (WinRM, port 5985/5986), protocole par
        défaut des serveurs récents, puis DCOM (RPC 135 + ports dynamiques), souvent le seul
        ouvert sur les postes de travail. Lève une erreur explicite si aucun ne répond.
        La session doit être fermée par l'appelant (Remove-CimSession).

    .PARAMETER ComputerName
        Ordinateur cible (nom NetBIOS, FQDN ou adresse IP).
        Exemple : -ComputerName 'PC-PAR-0042'

    .PARAMETER Credential
        Compte à utiliser. Vide = compte courant.
        Exemple : -Credential (Get-Credential 'CONTOSO\admin-poste')

    .EXAMPLE
        $session = Open-TBCimSession -ComputerName 'PC-PAR-0042'
        Get-CimInstance -CimSession $session -ClassName Win32_OperatingSystem
        Remove-CimSession -CimSession $session

        Interroge un poste quel que soit le protocole ouvert.

    .EXAMPLE
        Open-TBCimSession -ComputerName 'SRV-FIC-01' -Credential (Get-Credential 'CONTOSO\admin-srv')

        Session avec un compte d'administration dédié.

    .OUTPUTS
        Microsoft.Management.Infrastructure.CimSession

    .NOTES
        Dépendances
          Consomme :
            - Write-TBLog : trace le protocole retenu ou l'échec (composant Endpoint).
    #>
    [CmdletBinding()]
    [OutputType('Microsoft.Management.Infrastructure.CimSession')]
    param(
        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$ComputerName,

        [Parameter()]
        [System.Management.Automation.PSCredential]
        [System.Management.Automation.Credential()]
        $Credential = [System.Management.Automation.PSCredential]::Empty
    )

    $base = @{ ComputerName = $ComputerName; ErrorAction = 'Stop' }
    if ($Credential -ne [System.Management.Automation.PSCredential]::Empty) { $base['Credential'] = $Credential }

    try {
        $session = New-CimSession @base -SessionOption (New-CimSessionOption -Protocol Wsman)
        Write-TBLog -Message "Session CIM WinRM ouverte vers $ComputerName" -Level Debug -Component 'Endpoint'
        return $session
    }
    catch {
        Write-TBLog -Message "WinRM indisponible sur $ComputerName, essai en DCOM" -Level Debug -Component 'Endpoint'
    }

    try {
        $session = New-CimSession @base -SessionOption (New-CimSessionOption -Protocol Dcom)
        Write-TBLog -Message "Session CIM DCOM ouverte vers $ComputerName" -Level Debug -Component 'Endpoint'
        return $session
    }
    catch {
        Write-TBLog -Message "Ordinateur injoignable en CIM : $ComputerName" -Level Warning -Component 'Endpoint' -ErrorRecord $_
        throw "Ordinateur injoignable (WinRM et DCOM) : $ComputerName. $($_.Exception.Message)"
    }
}
