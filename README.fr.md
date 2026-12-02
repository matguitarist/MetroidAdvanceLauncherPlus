# Metroid Advance Launcher Plus

Un lanceur natif pour Mac Apple silicon qui compile et lance les portages natifs des deux Metroid de la
Game Boy Advance, [MetroidFusionRecomp](https://github.com/Zaxaerith/MetroidFusionRecomp) et
[MetroidZeroMissionRecomp](https://github.com/Zaxaerith/MetroidZeroMissionRecomp), à partir de vos propres
ROM, directement sur votre Mac.

**[Télécharger Metroid Advance Launcher Plus](https://github.com/matguitarist/MetroidAdvanceLauncherPlus/releases/latest/download/MetroidAdvanceLauncherPlus.dmg)** (macOS 26 ou plus récent, Apple silicon)

Il vous faut votre propre copie de Metroid Fusion (USA), de Metroid: Zero Mission (USA), ou des deux. Metroid
Advance Launcher Plus ne télécharge, ne copie et ne distribue jamais de ROM, de BIOS ni aucune image de Nintendo,
et ne contient aucun fichier des jeux : il récupère le code source libre de chaque jeu sur GitHub, génère le
jeu à partir de votre ROM sur votre Mac et l’y compile. Aucun fichier BIOS n’est nécessaire.

La compilation demande les Command Line Tools gratuits d’Apple ; Metroid Advance Launcher Plus propose de les installer.
Il récupère tout le reste lui-même, épinglé et vérifié : CMake et Ninja depuis leurs publications, SDL2 et
FreeType compilés depuis leurs sources. Homebrew n’est pas nécessaire. Une première compilation prend environ trois minutes.

## Compiler le lanceur

```zsh
./build.sh --open     # compile, signe et installe ~/Applications/MetroidAdvanceLauncherPlus.app
swift test            # tests unitaires
```

## Crédits et licence

Metroid Advance Launcher Plus est sous licence MIT (voir `LICENSE`).

[MetroidFusionRecomp](https://github.com/Zaxaerith/MetroidFusionRecomp) et
[MetroidZeroMissionRecomp](https://github.com/Zaxaerith/MetroidZeroMissionRecomp) sont de Zaxaerith (MIT pour
leurs propres fichiers), construits sur le framework [gbarecomp](https://github.com/mstan/gbarecomp) de mstan,
sous [licence PolyForm Noncommercial 1.0.0](https://polyformproject.org/licenses/noncommercial/1.0.0/).
Ils s’appuient sur les décompilations de [Metroid Fusion](https://github.com/metroidret/mf) et de
[Metroid Zero Mission](https://github.com/metroidret/mzm). Metroid Advance Launcher Plus reste gratuit.

Non officiel et indépendant : sans lien avec Nintendo ni avec les auteurs de ces projets.
