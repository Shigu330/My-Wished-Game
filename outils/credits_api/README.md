# Crédits API Claude

jonathan a **200 $ par mois** de crédits API Claude inclus dans son forfait. Ce module les fait servir à tout le projet, sans jamais dépasser le barème qu'il a validé le 01/12/2026 (P-92).

**Règle : tout appel à l'API Claude dans le projet passe par ce module.** Il vérifie l'enveloppe de l'usage avant l'appel, note le coût réel après, et s'arrête tout seul quand le plafond est atteint. Il n'utilise que la bibliothèque standard de Python : rien à installer.

## Barème (`bareme.json`)

| Usage | Clé | Plafond par mois | Modèle |
|---|---|---|---|
| ★ Contrôle qualité de l'Atelier IA | `controle_atelier` | 50 $ | Sonnet 5.5 |
| ★ Vérification des captures à chaque PR | `verif_captures` | 40 $ | Sonnet 5.5 |
| Textes du jeu (Codex, objets, dialogues secondaires) | `textes_jeu` | 25 $ | Opus 5.5 |
| Traduction anglaise du jeu (en lots, moitié prix) | `traduction_jeu` | 25 $ | Opus 5.5 |
| Analyse des parties de jonathan | `analyse_parties` | 10 $ | Sonnet 5.5 |
| Prompts de l'Atelier traduits en anglais | `prompts_atelier` | 5 $ | Haiku 5.5 |
| Réserve, seulement pour les usages ★ | | 40 $ | |
| **Arrêt global** (marge de 5 $ jamais dépensée) | | **195 $** | |

- Quand une enveloppe est vide, cet usage s'arrête. Les autres continuent.
- Les deux usages ★ puisent ensuite dans la réserve commune, pour que le plus utile ne s'arrête pas en fin de mois.
- La période va du 1er au 1er du mois suivant (`jour_renouvellement`).
- Avant chaque appel, le module **réserve** le pire cas (toute l'entrée écrite en cache, toute la sortie utilisée, au tarif le plus cher si le repli automatique peut changer de modèle). La vérification et la réservation se font en un seul geste, sous un verrou de fichier : même avec des appels en parallèle (plusieurs fils, l'Atelier et un script en même temps), le plafond ne peut pas être dépassé. Après la réponse, le coût réel remplace la réservation ; si l'appel échoue, elle est annulée. Une réservation restée sans suite (processus tué) cesse de compter au bout d'une heure.
- Pour un lot (Message Batches), réserver avant l'envoi avec `reserver(usage, estimation)`, puis passer l'identifiant à `enregistrer(..., lot=True, reservation=id)` à la récupération, ou à `annuler(id)`.
- Changer un chiffre, c'est changer une ligne de `bareme.json`, après l'accord de jonathan.

## Créer la clé API (une seule fois, par jonathan)

1. Ouvrir la console Claude, https://platform.claude.com, et se connecter avec le même compte que Claude.
2. Vérifier en haut à gauche qu'on est sur l'organisation « jonathan's Individual Org » : c'est elle qui porte les 200 $.
3. Aller dans **Settings › API keys**, puis cliquer **Create key**. La nommer `pacte-de-cendre`.
4. Copier la clé (elle commence par `sk-ant-`). Elle ne s'affiche qu'une fois.
5. Sur le PC, l'enregistrer sans la montrer à personne : ouvrir PowerShell, coller cette ligne, faire Entrée, puis coller la clé :

   ```powershell
   $c = Read-Host "Colle ta clé API" -AsSecureString; $d = "$HOME\.pacte_de_cendre\credits_api"; New-Item -ItemType Directory -Force $d | Out-Null; Set-Content -NoNewline "$d\cle_api.txt" ([System.Net.NetworkCredential]::new("", $c).Password.Trim())
   ```

   Le script `enregistrer_cle.ps1` de ce dossier fait la même chose, avec une vérification en plus.
6. Facultatif, comme deuxième sécurité : dans **Settings › Limits** de la console, mettre une limite de dépense mensuelle de 195 $ si la page le propose.

**La clé ne va jamais dans le dépôt, dans un message ou dans une capture.** Le module la lit dans `ANTHROPIC_API_KEY`, sinon dans `%USERPROFILE%\.pacte_de_cendre\credits_api\cle_api.txt`. Il ne l'écrit jamais dans le journal. Pour la vérification des PR sur GitHub, elle ira dans un **secret** du dépôt (`ANTHROPIC_API_KEY`), au moment de brancher cet usage.

## Utilisation (Python)

```python
import credits_api   # le dossier outils/ doit être dans sys.path

# Contrôle visuel : ne lève jamais d'exception.
v = credits_api.controle_visuel(["face.png", "dos.png"], "un sanglier massif au pelage brun")
# -> {"fait": True, "ok": False, "note": 5, "defauts": ["vue dos : une patte en trop"], "resume": "...", "cout": 0.012, "modele": "..."}
# -> {"fait": False, "raison": "Plafond atteint pour ..."}   (l'outil continue, contrôle noté « non fait »)

# Prompt français -> sujet anglais court : ne lève jamais d'exception.
t = credits_api.traduire_prompt("un blaireau trapu au pelage gris", "créature")   # {"fait": True, "texte_en": "..."}

# Appel libre pour un usage du barème : lève PlafondAtteint ou ApiAbsente.
r = credits_api.appeler("textes_jeu", "Écris la fiche de Codex de ...", system="...")
r.texte, r.cout, r.modele, r.arret

credits_api.disponible("controle_atelier")   # dollars encore utilisables
credits_api.rapport()                        # état de la période (dict, pour un tableau de bord)
credits_api.rapport_texte()                  # même chose, lisible
credits_api.enregistrer("traduction_jeu", modele, usage_api, lot=True)   # coût d'un lot récupéré plus tard
```

Chaque appel met en cache le début du message (`cache_control`), règle l'effort selon le barème et, sur Sonnet et Opus, active le repli automatique en cas de refus à tort d'un filtre de sécurité.

## Sans crédit API (P-109)

Chaque usage a un **mode** dans `bareme.json` (et `controle_visuel` / `traduire_prompt` acceptent `mode=` pour le remplacer) :

| Mode | Ce qui se passe | Coût |
|---|---|---|
| `api` | l'API Claude, dans les limites du barème | crédits |
| `local` | un modèle sur la carte graphique du PC, fourni par l'Atelier IA | gratuit |
| `auto` | l'API tant que l'enveloppe le permet (et qu'il y a une clé), puis le local | crédits, puis gratuit |
| `manuel` | la demande est mise de côté pour qu'une session Claude la traite avec le forfait | gratuit |
| `desactive` | rien | 0 |

Par défaut : `auto` pour le contrôle de l'Atelier, les captures de PR et les prompts ; `api` pour les textes, la traduction et les analyses.

- **Local** : l'Atelier branche son modèle au démarrage avec `credits_api.definir_fournisseur_local(controle_visuel=f1, traduire_prompt=f2)`. Chaque fonction reçoit les mêmes arguments nommés que la fonction publique et rend le même dictionnaire (`"modele"` = nom du modèle local, coût 0). Elle peut rendre `{"fait": False, "raison": "en file"}` : l'Atelier écrit le résultat plus tard, quand la carte est libre. Sans modèle branché, la réponse est « modèle local non installé ». Le modèle (vision libre, licence Apache 2.0 ou MIT) s'installe par le fil de l'Atelier.
- **Manuel** : la demande et une copie des images vont dans `manuel/attente/<id>/` du dossier local. `python -m credits_api manuel` les liste ; une session Claude les regarde, puis `credits_api.repondre_manuel(id, resultat)` range la réponse dans `manuel/faites/<id>/reponse.json` (lue par `reponse_manuelle(id)`).

## Ligne de commande (depuis `outils/`)

```
python -m credits_api rapport        # où en est le mois (--json pour le JSON)
python -m credits_api tester         # vérifie la clé avec un appel minuscule (< 0,001 $)
python -m credits_api arret          # coupe tous les appels tout de suite
python -m credits_api reprise        # les réautorise
python -m credits_api controle a.png b.png
python -m credits_api manuel         # demandes mises de côté, à traiter au forfait
```

## Mode sans réseau (tests)

`CREDITS_API_SIMULATION=1` : aucun appel réseau, des réponses factices, et un journal à part (`journal_simulation.jsonl`) qui ne compte pas dans le vrai mois. `CREDITS_API_DOSSIER` change le dossier local (clé, journal, fichier `ARRET`).

Tests : `cd outils && python -m unittest credits_api.tests.test_credits_api -v`. La vérification GitHub « Tests » les lance sur chaque PR.

## Fichiers locaux (hors dépôt)

Dans `%USERPROFILE%\.pacte_de_cendre\credits_api\` : `cle_api.txt` (la clé), `journal.jsonl` (une ligne par appel : date, usage, modèle, jetons, coût ; jamais le texte envoyé), `ARRET` (présent = tout est coupé).
