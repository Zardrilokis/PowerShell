# Règles de conformité Active Directory (Test-TBADObjectCompliance).
# Règles DÉCLARATIVES : uniquement des données, aucun code. Pour un client, copier ce fichier,
# l'adapter (conventions de nommage, OU attendues...) et le passer avec -RulePath.
#
# Champs d'une règle :
#   Id          : identifiant unique (affiché dans les rapports).
#   Title       : ce que la règle vérifie.
#   ObjectType  : User, Computer ou Group.
#   Severity    : Info, Warning ou Error.
#   Property / Operator / Value : condition qui doit être VRAIE pour être conforme
#                 (opérateurs : NotEmpty, Empty, Equals, NotEquals, Match, NotMatch, In, NotIn,
#                  OlderThanDays, NewerThanDays).
#   AppliesTo   : (facultatif) condition de même forme qui restreint les objets concernés.
#   Remediation : action conseillée en cas d'écart.
@{
    Rules = @(
        @{
            Id          = 'AD-USR-001'
            Title       = 'Description renseignée (utilisateur actif)'
            ObjectType  = 'User'
            Severity    = 'Warning'
            Property    = 'Description'
            Operator    = 'NotEmpty'
            AppliesTo   = @{ Property = 'Enabled'; Operator = 'Equals'; Value = $true }
            Remediation = 'Renseigner la fonction ou le motif du compte dans Description.'
        }
        @{
            Id          = 'AD-USR-002'
            Title       = 'Service renseigné (utilisateur actif)'
            ObjectType  = 'User'
            Severity    = 'Info'
            Property    = 'Department'
            Operator    = 'NotEmpty'
            AppliesTo   = @{ Property = 'Enabled'; Operator = 'Equals'; Value = $true }
            Remediation = 'Renseigner Department (utilisé par les listes dynamiques et la synchronisation Entra ID).'
        }
        @{
            Id          = 'AD-USR-003'
            Title       = 'Mot de passe soumis à expiration'
            ObjectType  = 'User'
            Severity    = 'Warning'
            Property    = 'PasswordNeverExpires'
            Operator    = 'Equals'
            Value       = $false
            AppliesTo   = @{ Property = 'Enabled'; Operator = 'Equals'; Value = $true }
            Remediation = 'Retirer « Le mot de passe n''expire jamais » ou convertir le compte de service en gMSA.'
        }
        @{
            Id          = 'AD-USR-004'
            Title       = 'Utilisateur rangé dans une OU (pas dans le conteneur Users par défaut)'
            ObjectType  = 'User'
            Severity    = 'Warning'
            Property    = 'DistinguishedName'
            Operator    = 'NotMatch'
            Value       = '^CN=[^,]+,CN=Users,DC='
            Remediation = 'Déplacer le compte dans l''OU prévue : les GPO ne s''appliquent pas au conteneur Users.'
        }
        @{
            Id          = 'AD-CMP-001'
            Title       = 'Description renseignée (ordinateur actif)'
            ObjectType  = 'Computer'
            Severity    = 'Warning'
            Property    = 'Description'
            Operator    = 'NotEmpty'
            AppliesTo   = @{ Property = 'Enabled'; Operator = 'Equals'; Value = $true }
            Remediation = 'Renseigner l''utilisateur principal ou le rôle de la machine dans Description.'
        }
        @{
            Id          = 'AD-CMP-002'
            Title       = 'Ordinateur rangé dans une OU (pas dans le conteneur Computers par défaut)'
            ObjectType  = 'Computer'
            Severity    = 'Warning'
            Property    = 'DistinguishedName'
            Operator    = 'NotMatch'
            Value       = '^CN=[^,]+,CN=Computers,DC='
            Remediation = 'Déplacer l''ordinateur dans l''OU prévue (et rediriger le conteneur par défaut avec redircmp).'
        }
        @{
            Id          = 'AD-CMP-003'
            Title       = 'Système d''exploitation encore supporté'
            ObjectType  = 'Computer'
            Severity    = 'Error'
            Property    = 'OperatingSystem'
            Operator    = 'NotMatch'
            Value       = 'Windows (XP|Vista|7|8|8\.1)\b|Server (2003|2008|2012)'
            AppliesTo   = @{ Property = 'Enabled'; Operator = 'Equals'; Value = $true }
            Remediation = 'Planifier la migration ou l''isolement de la machine (plus de correctifs de sécurité).'
        }
        @{
            Id          = 'AD-GRP-001'
            Title       = 'Description renseignée (groupe)'
            ObjectType  = 'Group'
            Severity    = 'Info'
            Property    = 'Description'
            Operator    = 'NotEmpty'
            Remediation = 'Décrire l''usage du groupe (ressource, application, droits donnés).'
        }
        @{
            Id          = 'AD-GRP-002'
            Title       = 'Responsable désigné (groupe de sécurité)'
            ObjectType  = 'Group'
            Severity    = 'Warning'
            Property    = 'ManagedBy'
            Operator    = 'NotEmpty'
            AppliesTo   = @{ Property = 'GroupCategory'; Operator = 'Equals'; Value = 'Security' }
            Remediation = 'Renseigner ManagedBy : la personne qui valide les demandes d''accès.'
        }
        @{
            Id          = 'AD-GRP-003'
            Title       = 'Groupe non vide'
            ObjectType  = 'Group'
            Severity    = 'Info'
            Property    = 'Members'
            Operator    = 'NotEmpty'
            Remediation = 'Supprimer le groupe s''il n''est plus utilisé (vérifier ACL et GPO avant).'
        }
    )
}
