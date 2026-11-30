# CompassBench

Banc d'essai de précision du compas iPhone, **séparé** de Smoke Signal. Il mesure
quelle gestuelle et quel traitement réduisent le plus l'erreur d'azimut, en
enregistrant les données brutes des capteurs et en décidant hors ligne.

Voir [PLAN.md](PLAN.md) pour l'approche complète.

## Structure

- `CompassBench/Core/` — maths pures (géodésie, statistiques circulaires, cône).
  Testées par `swift test`.
- `CompassBench/App/` — app SwiftUI iOS 17 : enregistrement des capteurs, interface.
- `Tests/` — tests du coeur.
- `analysis/compass_analysis.py` — analyse hors ligne (stdlib). Auto-test :
  `python3 analysis/compass_analysis.py --self-test`.
- `.github/workflows/ci.yml` — `swift test` + auto-test de l'analyse sur macOS.

## Utilisation

1. Compiler et installer l'app (Mac ou CI + sideload).
2. Au premier lancement, les réglages (⚙︎) s'ouvrent : choisir une cible
   cartographiée éloignée, le soleil, ou un azimut connu.
3. L'écran principal est la caméra plein écran avec un réticule central et un
   zoom 1×/2×/5×. Lancer l'essai, puis suivre les phases annoncées par un bip et
   une vibration : départ (bras le long du corps), mouvement guidé par un point
   animé, puis visée immobile sur la cible. La barre du bas montre la durée de
   chaque phase.
4. Enregistrer les 30 essais, puis exporter le JSON depuis les réglages.
5. `python3 analysis/compass_analysis.py trials.json`.

## Limites

- `headingAccuracy` est l'auto-estimation de l'iPhone, pas une vérité : seule la
  comparaison à une référence indépendante révèle le biais.
- Cinq essais par méthode suffisent pour un écart net, pas pour une conclusion fine.
- La référence d'azimut doit être indépendante du téléphone.
