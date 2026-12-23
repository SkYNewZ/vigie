# AGENTS.md

This file provides guidance to coding agents (Claude Code, Codex) working in this repository.

Sessions Claude Code, Codex et Antigravity affichées en petits plongeurs sur l'écran du Mac. Présentation et sources de données : `README.md`.

- `core/` : couche de données, JavaScript sans dépendance (`node:test`), `GET /api/snapshot` sur 127.0.0.1:4777.
- `app/` : l'app macOS, SwiftPM avec les Command Line Tools seuls (pas d'Xcode, aucun paquet tiers).
- `arena/`, `panel/`, `wall/`, `scene/` : essais abandonnés, à garder tels quels. `npm test` couvre aussi `wall/`.

## Vérifier

`make verify` à la racine : tests Node, tests Swift, style Swift. À lancer avant de conclure ou de commiter.

À ne lancer que si l'utilisateur est d'accord, car son écran est concerné :
- `make -C app check` : 10 s à l'écran. Échec rare et de cause inconnue (2 fois sur 21) : relancer une fois et le signaler.
- `make -C app install` : remplace et relance l'app en service. Une modification de `app/` n'est visible qu'après.

Un seul test :

```bash
node --test --test-name-pattern='worktree belongs' core/core.test.mjs
cd app && swift test -Xswiftc -plugin-path -Xswiftc /Library/Developer/CommandLineTools/usr/lib/swift/host/plugins/testing --filter depthTellsTheState
```

Données de démo : `PORT=4791 npm run demo` (4777 est pris par l'app en service). Laisser ce serveur tourner pour `make -C app shots`, qui réécrit `app/shots/` et refuse les vraies sessions. `VIGIE_PORT=4791` branche une autre copie de l'app dessus.

## Architecture

```
~/.claude, ~/.codex, données d'Antigravity (agy), métadonnées de l'app Claude
  -> core/ : Collector -> /api/snapshot
  -> app/ : Feed (1 fois par seconde) -> Snapshot -> Casting -> Resident -> Overlay -> DiverLayer
```

- `core/transcript.mjs` lit les JSONL de façon incrémentale (`TranscriptReader`) ; `core/codex.mjs` et `core/antigravity.mjs` réutilisent ce lecteur avec leur propre analyseur. `core/snapshot.mjs` fusionne les trois et décide de l'état Claude dans `stateOf`, puis `core/t3.mjs` rattache les agents délégués par T3 Code à leur session parente (sans plongeur à eux).
- L'état (`needs_you`, `working`, `background`, `unread`, `idle`, `unknown`) est un contrat entre `core/` et `app/Sources/VigieCore/Snapshot.swift`. Un nouvel état ou champ se change des deux côtés, et dans `core/demo.mjs`.
- `VigieCore` : logique pure, seule partie couverte par `swift test`. La cible `Vigie` (fenêtres, dessin) n'est vérifiée que par `--check` et `--render`.
- L'app réutilise un serveur déjà présent sur le port, sinon elle lance `core/server.mjs` comme processus enfant. Une modification de `core/` n'est donc visible qu'après un redémarrage de ce serveur.
- Clics : la fenêtre de `Overlay` laisse tout passer ; `Catcher`, petite fenêtre à la forme du plongeur, ne se glisse sous le pointeur que sur un plongeur déjà écarté (ou figé, si les données sont perdues). Au premier contact, il s'écarte et rien n'arrête le clic.
- Animation : `Clips` précalcule les images, Core Animation les fait défiler. Pas de redessin à chaque image dans l'app (cible : moins de 3 % de CPU avec 10 plongeurs).

## Règles

- Ne pas déplacer ce dossier : l'app installée lance `core/server.mjs` d'ici.
- `~/.claude`, `~/.codex` et les données d'Antigravity et de T3 Code (`~/.gemini`, `~/.t3`) : lecture seule. Pas de hook, pas de changement dans `~/.claude/settings.json`.
- Interface discrète : pas de page web, d'icône de barre de menus, de grande fenêtre ni de prise du clavier.
- Titres de sessions privés : images et exemples avec les données de `npm run demo` seulement.
- Textes affichés en français, code en anglais.
