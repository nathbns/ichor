<p align="center"><img src="brand/icon.svg" width="160" alt=""></p>

# Ichor

Ce qu'il te reste de tes abonnements d'IA, dans la barre des menus du Mac.
Chaque limite est une fiole en caractères : elle est pleine quand elle repart, et se vide quand tu t'en sers.
Clique une fiole : une courbe montre comment elle est descendue, et où mène ton rythme.

<p align="center"><img src="brand/board.png" width="720" alt="Le tableau de bord, en sombre et en clair"></p>

<p align="center"><a href="https://ichor.ben-soussan.com/">ichor.ben-soussan.com</a></p>

## Ce qu'elle fait

- **Tes limites** : session, semaine, mois, par modèle. Le `<` à droite d'une fiole marque où tu en serais à un rythme régulier.
- **Une phrase** qui dit si ça tiendra, et sinon quand ce sera vide.
- **Une page par limite** (clique une fiole) : la courbe depuis le départ, et où mène ton rythme.
- **La dépense** de Claude Code et de Codex au prix de l'API, par jour, mois, modèle et dossier.
- **Les pannes** de Claude, OpenAI, GitHub Copilot et Cursor.
- **Des alertes** quand il reste peu et quand ça repart, avec un programme à toi en plus si tu veux (`hook`).
- **90 outils** : 5 reconnus sans rien faire (Claude, Codex, Copilot, OpenCode Go, Cursor) et 85 à ajouter avec leur clé.

Vert : ça va. Orange : moins de 25 %. Rouge : moins de 10 %.
Le vert se change dans les réglages : sept potions toutes prêtes, ou la couleur de ton choix.

## L'installer

```sh
curl -fsSL https://ichor.ben-soussan.com/install.sh | sh
```

Il faut macOS 15 et une puce Apple. La même ligne met à jour, et `| sh -s -- uninstall` retire tout sauf tes réglages.
L'app n'est pas signée par Apple : prise avec un navigateur, macOS refuserait de l'ouvrir. Depuis le Terminal, elle s'ouvre.

Pour la construire, il faut [Blood](https://github.com/anomalyco/blood) :

```sh
blood run pack.main               # construit out/Ichor.app
blood run pack.main -- install    # et la copie dans /Applications, avec la commande `ichor`
blood run pack.main -- zip        # et prépare ce que le site fait télécharger
```

## En ligne de commande

```sh
ichor status [--json]    # ce qui reste
ichor costs [--json]     # la dépense
ichor tools              # les outils à ajouter, et ce qu'il leur faut
ichor key zai            # garde une clé, lue sur l'entrée standard
```

## Tes données

- Les sessions des outils sont lues, jamais modifiées ni renouvelées. Chacune ne part que chez son propre service.
- Les clés que tu saisis sont dans `~/.config/ichor/keys`, que toi seul peux lire. Elles n'y sont pas chiffrées.
- Chaque outil ajouté est interrogé dans un processus à part, à sa propre adresse. Un renvoi vers un autre site n'est pas suivi.
- Rien n'est envoyé ailleurs : ni compte, ni statistiques.

## Y travailler

```sh
blood check && blood test      # le code et ses tests
blood run shots.main           # une image de chaque page dans out/shots
```

| Dossier | |
|---|---|
| `app/` | l'application, en Blood |
| `mac/` | ce que seul macOS sait faire, en Objective-C |
| `tools/` | fabrique `Ichor.app` |
| `fonts/` | OpenMono, et `make.py` qui l'allège |
| `brand/` | le logo, et `logo.py` qui le dessine |
| `docs/` | le site, et `install.sh` |

Pour ajouter un outil : une ligne dans `app/tools.blood`, une fonction dans un des `app/ask_*.blood`, et une réponse inventée dans `app/samples.txt`, que les tests relisent.

## Merci

Les prix des modèles viennent de [models.dev](https://models.dev). La police est [OpenMono](https://openmono.com) d'Anomaly (licence OFL, dans `fonts/OFL.txt`).
