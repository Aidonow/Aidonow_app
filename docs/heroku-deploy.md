# Déploiement Heroku

Note pour déployer AIdonow sur Heroku. Dans les commandes, remplace `trip-chatbot` par le nom de l'app Heroku si c'est une autre.

## Comment l'app tourne sur Heroku

- **Un seul dyno `web`** (un dyno = un serveur loué chez Heroku). Il n'y a pas de `Procfile` : Heroku lance `bin/rails server`, qui lit `config/puma.rb`.
- **Une seule base Postgres** (`DATABASE_URL`). Tout est dans cette base, y compris les tables Solid Cable (live updates) et Solid Queue (jobs).
- **Les jobs tournent dans le dyno web**, grâce à `SOLID_QUEUE_IN_PUMA=true`. Il n'y a pas de dyno worker.
  - `GenerateSuggestionsJob` : génère les suggestions avec l'IA (10 à 30 s).
  - `VoteDeadlineJob` : rafraîchit les pages ouvertes à la fin du vote.
  - Les jobs sont enregistrés en base, donc ils survivent aux redémarrages du dyno (au moins une fois par jour, et à chaque déploiement).

## Variables d'environnement

| Variable | Obligatoire | Rôle |
|---|---|---|
| `SOLID_QUEUE_IN_PUMA` | oui (`true`) | Lance Solid Queue dans Puma. Sans elle, **aucun job ne s'exécute** : les suggestions restent bloquées en « generating ». |
| `WEB_CONCURRENCY` | oui (`0`) | Puma en un seul process. Solid Queue tourne en threads dans ce process (`solid_queue_mode :async`) : avec des process en plus, le dyno Basic (512 Mo) dépasse sa mémoire (erreur R14) et les jobs plantent. |
| `OPENAI_API_KEY` | oui | Clé de l'API OpenAI. |
| `SECRET_KEY_BASE` ou `RAILS_MASTER_KEY` | oui (l'une des deux) | Clé secrète de Rails (sessions, cookies). Le buildpack Ruby de Heroku définit normalement `SECRET_KEY_BASE` tout seul. `RAILS_MASTER_KEY` n'est utile que pour lire `config/credentials.yml.enc`, que l'app n'utilise pas pour l'instant. |
| `GOOGLE_MAPS_API_KEY` | oui | Clé serveur Google : photos et positions des lieux (Places API New), trajets (Routes API), destinations du formulaire (Autocomplete). Sans restriction d'application. |
| `GOOGLE_MAPS_BROWSER_KEY` | non | Clé navigateur Google (Maps JavaScript API) pour la carte du plan. Restreinte aux référents HTTP : **ajouter le domaine Heroku** (`https://<app>.herokuapp.com/*`). Sans elle, pas de Map view. |
| `OPENAI_MODEL` | non | Modèle OpenAI (par défaut `gpt-5-mini`). |
| `OPENAI_REASONING_EFFORT` | non | Effort de raisonnement (par défaut `minimal`). |

Vérifier ce qui est défini :

```sh
heroku config -a trip-chatbot
```

## Déployer

```sh
git push heroku master                         # ou ta méthode de déploiement habituelle
heroku run rails db:migrate -a trip-chatbot    # à chaque déploiement qui ajoute une migration
heroku ps -a trip-chatbot                      # vérifier que le dyno web est « up »
```

Il n'y a pas de `release:` dans un Procfile, donc **les migrations ne se lancent pas toutes seules**. Pense à lancer `db:migrate` après le déploiement.

## Première mise en place de Solid Queue (une seule fois)

À faire **dans cet ordre**, pour que les tables existent quand le code qui les utilise est en ligne :

```sh
heroku config:set SOLID_QUEUE_IN_PUMA=true -a trip-chatbot
git push heroku master
heroku run rails db:migrate -a trip-chatbot    # crée les tables solid_queue_*
```

Les votes déjà ouverts avant ce déploiement perdent leur job de fin de vote : leurs pages ouvertes ne se rafraîchiront pas automatiquement à la fin du vote.

## Vérifier que les jobs tournent

```sh
heroku logs --tail -a trip-chatbot | grep -i solid
heroku run rails runner 'p SolidQueue::Process.pluck(:kind, :last_heartbeat_at)' -a trip-chatbot
heroku run rails runner 'p SolidQueue::FailedExecution.count' -a trip-chatbot
```

La deuxième commande doit lister un `Supervisor`, un `Worker` et un `Dispatcher` avec un heartbeat récent. La troisième doit renvoyer 0 (sinon, des jobs ont échoué).

Les jobs terminés sont effacés toutes les heures (`config/recurring.yml`).

## Plus tard : passer à un dyno worker séparé

Uniquement si le site devient lent pendant les générations, ou si le trafic augmente beaucoup. Il faudra alors :

1. Créer un `Procfile` :
   ```
   web: bundle exec puma -C config/puma.rb
   worker: bundle exec rails solid_queue:start
   release: bundle exec rails db:migrate
   ```
2. Retirer la variable : `heroku config:unset SOLID_QUEUE_IN_PUMA -a trip-chatbot`
3. Lancer le worker : `heroku ps:scale worker=1 -a trip-chatbot` (dyno facturé en plus)

## Seed de démo (3 événements)

Crée 4 membres (Jean, l'organisateur, et ses invités Daniel, Eve et Elyas) et 3 événements au plan décidé :

- **En cours** : « Paris Le Wagon », du jeudi 10/12/2026 09:00 au samedi 12/12 01:00. Vendredi 11/12 : Demo Day au campus Le Wagon (15:00-18:00), puis batch party au Point Éphémère (19:00-01:00).
- **Historique** : « London – 3 days » (13-15/11/2026) et « Aidonow Team – Saturday night » (samedi 5/12 : dîner au Servan, puis le Gossima Ping-Pong Bar).

Les dates sont fixes : « Paris Le Wagon » n'est « en cours » (badge *Now*) que du 10/12 09:00 au 12/12 01:00.

**Les vrais utilisateurs ne sont pas touchés** : en production, le seed supprime et recrée seulement les 3 invités de démo (`daniel@aidonow.test`, `eve@aidonow.test`, `elyas@aidonow.test`) et les 3 événements de démo de Jean, l'organisateur, dont le compte est `aido@aido.com`. Si ce compte existe déjà, il est gardé tel quel (nom, avatar et mot de passe), sinon il est créé au nom de Jean avec `SEED_PASSWORD`.

### Prérequis (une seule fois)

1. **Accès à l'app Heroku** : le propriétaire de l'app t'ajoute comme collaborateur :
   ```sh
   heroku access:add ton@email.com -a <app>      # lancé par le propriétaire
   ```
   (ou, si l'app est dans une Team Heroku : Dashboard → l'app → Access → Add collaborator)
2. **Heroku CLI** installé, puis `heroku login`.
3. Les variables Google sont définies (`heroku config -a <app>`) : sans `GOOGLE_MAPS_API_KEY`, pas de photos ni de trajets ; sans `GOOGLE_MAPS_BROWSER_KEY` (avec le domaine Heroku autorisé), pas de carte.
4. Les migrations sont à jour (la table `notifications` doit exister) :
   ```sh
   heroku run rails db:migrate -a <app>
   ```

### Lancer le seed

Le seed ne tourne en production **que** avec `SEED_DEMO=yes`, et demande un mot de passe pour les comptes de démo (`SEED_PASSWORD`, 8 caractères au moins : le site est public, pas de `password`).

```sh
heroku run 'SEED_DEMO=yes SEED_PASSWORD=<mot-de-passe> bin/rails db:seed' -a <app>
```

Il affiche les ids des 3 événements, par exemple `EVENT_ID=12,13,14`. Puis les photos et les vrais trajets (Google), **seulement pour ces événements** :

```sh
heroku run 'bin/rails suggestions:locate plans:routes EVENT_ID=12,13,14' -a <app>
```

Sans `EVENT_ID`, ces deux tâches traitent tous les voyages de la base (des requêtes Google facturées en plus).

### Se connecter

`aido@aido.com`, avec son mot de passe s'il existait déjà, sinon celui de `SEED_PASSWORD`. Relancer le seed remet les 3 événements à zéro (aucune notification). En local : Jean (organisateur) est `jean@aidonow.test`, Daniel est `daniel@aidonow.me`, mot de passe `password` pour tous.
