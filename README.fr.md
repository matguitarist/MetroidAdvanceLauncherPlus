# Metroid Advance Launcher Plus

Un lanceur natif pour Mac Apple silicon qui compile et lance
[MetroidFusionRecomp](https://github.com/Zaxaerith/MetroidFusionRecomp), un portage natif de Metroid Fusion,
à partir de votre propre ROM, directement sur votre Mac.

**[Télécharger Metroid Advance Launcher Plus](https://github.com/matguitarist/MetroidAdvanceLauncherPlus/releases/latest/download/MetroidAdvanceLauncherPlus.dmg)** (macOS 26 ou plus récent, Apple silicon)

Il vous faut votre propre copie de Metroid Fusion (USA). Metroid Advance Launcher Plus ne télécharge, ne copie et ne
distribue jamais la ROM, un BIOS ni aucune image de Nintendo, et ne contient aucun fichier du jeu : il récupère
le code source libre du jeu sur GitHub, génère le jeu à partir de votre ROM sur votre Mac et l’y compile.
Aucun fichier BIOS n’est nécessaire.

La compilation demande les Command Line Tools gratuits d’Apple ; Metroid Advance Launcher Plus propose de les installer.
Il récupère tout le reste lui-même, épinglé et vérifié : CMake et Ninja depuis leurs publications, SDL2 et
FreeType compilés depuis leurs sources. Homebrew n’est pas nécessaire. La première compilation prend environ deux minutes.

## Compiler le lanceur

```zsh
./build.sh --open     # compile, signe et installe ~/Applications/MetroidAdvanceLauncherPlus.app
swift test            # tests unitaires
```

## Crédits et licence

Metroid Advance Launcher Plus est sous licence MIT (voir `LICENSE`).

[MetroidFusionRecomp](https://github.com/Zaxaerith/MetroidFusionRecomp) est de Zaxaerith (MIT pour ses propres
fichiers), construit sur le framework [gbarecomp](https://github.com/mstan/gbarecomp) de mstan, sous
[licence PolyForm Noncommercial 1.0.0](https://polyformproject.org/licenses/noncommercial/1.0.0/).
Il s’appuie sur la [décompilation de Metroid Fusion](https://github.com/metroidret/mf). Metroid Advance Launcher Plus
reste gratuit.

Non officiel et indépendant : sans lien avec Nintendo ni avec les auteurs de ces projets.
