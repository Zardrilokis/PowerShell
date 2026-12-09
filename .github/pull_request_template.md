## Objet

<!-- Ce que fait la PR et pourquoi. Lier l'issue : Closes #<num> -->

## Avant / Après

**Avant** : <!-- état de départ (fonctionnement, fichiers, comportement) -->

**Après** : <!-- état obtenu -->

| Élément | Statut |
|---|---|
| <!-- fichier ou fonction --> | Ajouté / Modifié / Supprimé / **Non modifié (volontairement)** |

## Vérifications

- [ ] `./build.ps1 -Task Analyze, Test` passe en local
- [ ] Aide complète, chaque paramètre illustré par un exemple
- [ ] Dépendances déclarées dans `.NOTES > Consomme`
- [ ] Journalisation (`Write-TBLog -Component <Domaine>`)
- [ ] Lecture via `Invoke-TBDataQuery` + jeu factice si nouvelles données
- [ ] Modifications via `Invoke-TBChange` (avant / après)
- [ ] `CHANGELOG.md` mis à jour
