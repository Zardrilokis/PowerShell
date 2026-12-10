# Génération de la documentation

```powershell
./build.ps1 -Task Docs                                   # version du manifeste
./tools/New-TBDocumentation.ps1 -CaptureFormat Text, Html, Png   # avec images (Windows)
```

Produit `docs/versions/<version>/` :

- `index.md` : sommaire (fonctions publiques, internes, captures) ;
- `reference/<Fonction>.md` : aide complète + « consomme » / « consommée par » ;
- `dependencies.md` : graphe Mermaid (rendu par GitHub) et tableau ;
- `captures/` : sorties console des commandes de [`captures.psd1`](captures.psd1), exécutées
  en **mode Démo** (texte, HTML, PNG sous Windows).

Et met à jour `docs/dependencies.md` et `docs/versions/README.md`.

## Processus par version

1. Incrémenter `ModuleVersion` dans le manifeste et compléter `CHANGELOG.md`.
2. Ajouter dans `docs/captures.psd1` les écrans des nouvelles fonctions.
3. `./build.ps1 -Task Docs` puis commiter `docs/versions/<version>/` dans la PR de release.

La CI génère aussi la documentation (avec PNG, sur Windows) et la publie comme artefact
`documentation` de chaque exécution.
