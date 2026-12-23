# Vigie

De petits plongeurs vivent sur l'écran, par-dessus toutes les applis. Chacun est une session Claude Code, Codex ou Antigravity.

![Dix plongeurs de démonstration sur un bureau](app/shots/desk.png)

## Installer

Il faut macOS 26, les Command Line Tools avec Swift 6.2 (`xcode-select --install`) et Node.js 22.13 ou plus.

```bash
git clone https://github.com/SkYNewZ/vigie.git
cd vigie
make -C app install
```

L'app est compilée sur ton Mac, copiée dans `/Applications`, puis ouverte. Elle lit `core/` dans le dossier cloné : garde ce dossier et ne le déplace pas. Si tu le déplaces ou si tu désinstalles la version de Node utilisée, relance `make -C app install`.

Pour ouvrir Vigie avec le Mac :

```bash
cp app/Support/fr.skynewz.vigie.login.plist ~/Library/LaunchAgents/
```

Pour arrêter ce démarrage automatique, supprime ce fichier.

Pour essayer sans installer : `make -C app run`.

## Lire les plongeurs

| Pose | Ce que ça veut dire |
|---|---|
| Carte, ardoise, scooter, longue-vue, baguette, marteau | il lit, écrit, exécute, cherche sur le web, délègue, utilise un autre outil |
| Parachute orange, il fait signe | il t'attend |
| Il brandit une trouvaille | il a fini, à lire |
| Assis près d'un chronomètre | tâche en arrière-plan |
| Endormi dans un hamac | disponible |

Scaphandrier à casque de cuivre : Codex. Plongeur moderne : Claude. Casque bulle et propulseur dorsal : Antigravity. Petits poissons : sous-agents.
Survol : il s’écarte et libère ce qu’il cachait. Pour lui parler, suis-le avec la souris : bulle, clic pour ouvrir la session, clic droit pour masquer une heure ou quitter.

## Développer

Tout vérifier : `make verify` (tests Node, tests Swift, style Swift). Sur l’écran, 10 s, souris simulée : `make -C app check`.

Essais gardés, non utilisés : `arena/` (trois idées de personnages), `panel/`, `wall/`, `scene/`.

## D'où viennent les données

Lecture seule, sans hook ni réglage modifié. Tout est lu à un seul endroit, `core/` :

| Source | Ce qu'on en tire |
|---|---|
| `~/.claude/sessions/*.json` | sessions vivantes, `busy` / `idle` / `waiting` |
| `~/.claude/projects/**/<session>.jsonl` | action en cours, question, plan, activité |
| commandes lancées en arrière-plan et moniteurs, dans le même fichier | état « tâche en arrière-plan » de Claude |
| `…/subagents/*.meta.json` | sous-agents et leur état |
| `~/Library/Application Support/Claude/claude-code-sessions` | titre, lu ou non lu, lien vers l'app |
| `~/.codex/state_*.sqlite`, `sessions/`, `thread-writer-locks/` | fils Codex chargés, action, demande d'autorisation, sous-agents |
| `~/.codex/.codex-global-state.sqlite` | fils Codex non lus dans l'app |
| `lsof`, fichiers ouverts par `agy` | sessions Antigravity vivantes, lancées dans le terminal ou par T3 Code |
| `conversation_summaries.db`, `conversations/*.db`, `brain/**/transcript.jsonl` de ces sessions | titre, état, demande d'autorisation, action, sous-agents |
| `~/.t3/userdata/statev2.sqlite` | agents délégués par T3 Code, rattachés à la session qui les a lancés |

Logo : pris dans le dépôt du projet (icône, favicon ou logo). Pour en imposer un, dépose `logos/<nom-du-projet>.svg` ou `.png` ici.

Limite Codex : une commande que tu viens d'autoriser reste affichée « T'attend » jusqu'à ce qu'elle se termine.
Limites Antigravity : seul `agy` est suivi, pas l'éditeur. Rien n'indique si un résultat a été lu, donc pas de pose « fini, à lire », et un clic n'ouvre rien.

Ces formats ne sont pas documentés : une mise à jour de Claude, de Codex, d'Antigravity ou de T3 Code peut les changer. Un statut non reconnu s'affiche « État inconnu ».

Les sessions cloud ou SSH n'apparaissent pas. Le serveur n'écoute que sur 127.0.0.1.

## Licence

[MIT](LICENSE)
