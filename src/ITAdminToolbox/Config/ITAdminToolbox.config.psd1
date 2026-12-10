# Configuration par défaut de la Toolbox.
# Ne pas modifier pour un client : créer un fichier .psd1 avec uniquement les clés à surcharger,
# puis Initialize-TBToolbox -ConfigPath <fichier> (ou variable d'environnement ITADMINTOOLBOX_CONFIG).
@{
    General  = @{
        # Mode au démarrage : Normal (production), Demo (données factices), Training (formation).
        DefaultMode = 'Normal'
    }

    Logging  = @{
        # Active/désactive l'écriture du fichier de log (la console reste pilotée par ConsoleLevel).
        Enabled       = $true
        # Niveaux : Debug, Verbose, Info, Warning, Error, Critical, None.
        ConsoleLevel  = 'Warning'
        FileLevel     = 'Info'
        # Dossier des logs. Vide = %LOCALAPPDATA%\ITAdminToolbox\Logs (Windows)
        # ou ~/.local/share/ITAdminToolbox/Logs (Linux/macOS).
        Path          = ''
        # Nombre de jours de conservation des fichiers de log (0 = pas de purge).
        RetentionDays = 30
    }

    Demo     = @{
        # Dossier des jeux de données factices. Vide = Data\Demo du module.
        DataPath      = ''
        # Date « aujourd'hui » utilisée par les audits en mode Demo / Training : les jeux
        # factices restent cohérents (mêmes anomalies) quelle que soit la date réelle.
        # Vide = date du jour.
        ReferenceDate = '2026-12-10T09:00:00'
    }

    Training = @{
        # Dossier des scénarios de formation. Vide = Data\Training du module.
        ScenarioPath = ''
    }
}
