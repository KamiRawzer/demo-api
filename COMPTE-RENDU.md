# Projet fil rouge CI/CD — Compte rendu

| Livrable | Valeur |
|---|---|
| L1 — Dépôt Git | https://github.com/KamiRawzer/demo-api (branche `main`, public) |
| L2 — Image publiée | Docker Hub `kamirawzer/demo-api` — tags `<build>-<commit>` (ex. `4-3eb42a1`, `6-2dd60fb`, `7-2f3b0a8`) et `latest` |
| L3 — Preuves | dossier [`preuves/`](preuves/) (index en fin de document) |
| Jenkins | Jenkins LTS 2.580.3 en conteneur, job Multibranch `demo-api`, credential `dockerhub-creds` |

## 1. Méthode de déclenchement retenue : interrogation périodique

Le job Multibranch `demo-api` scanne le dépôt **toutes les 5 minutes** (« Periodically if not otherwise run », capture g). Jenkins tourne en local (conteneur dans un GitHub Codespace) et n'est **pas joignable depuis Internet** : un webhook GitHub ne pourrait pas l'atteindre sans exposer Jenkins via un tunnel (ngrok, Cloudflare Tunnel), ce qui ajoute une dépendance externe et une surface d'attaque. L'interrogation périodique ne demande aucune ouverture réseau ; le délai de 5 minutes au maximum est acceptable pour un TP. Les builds #5, #6 et #7 de `main` et #1 de `feature/xyz` ont bien été lancés automatiquement (cause « Branch indexing », capture g3).

## 2. Réponses aux questions de réflexion

**1. Pourquoi le tag combine-t-il numéro de build et hash du commit ?**
Le hash relie l'image au **code exact** qui l'a produite (traçabilité, audit, retour arrière ciblé) ; le numéro de build la relie au **build Jenkins** (journaux, tests, scan) et rend le tag unique même si le même commit est reconstruit. Un tag comme `7-2f3b0a8` est donc immuable et reproductible, contrairement à `latest` qui change à chaque publication.

**2. Quand un test échoue, le rapport JUnit est-il publié ?**
Oui. Le stage Tests échoue (build #5 rouge, `1 failed, 1 passed`), les stages suivants sont ignorés, mais `junit` est appelé dans un bloc `post { always { … } }` du stage : il s'exécute quel que soit le résultat. Le rapport (capture e1) montre le test en échec et l'historique des tendances le fait apparaître (capture e).

**3. Pourquoi Push et Déploiement ne s'exécutent pas sur `feature/xyz` ni sur la PR ?**
Ces stages sont gardés par `when { branch 'main' }`. Sur une autre branche (ou une PR, dont le nom est `PR-n`), la condition est fausse : Jenkins les marque « skipped due to when conditional » (capture f3). Seul le code validé et fusionné dans `main` est publié et déployé ; les branches de travail sont seulement **vérifiées** (lint, tests, build, scan).

**4. Risque du montage de `/var/run/docker.sock` ; atténuation.**
Le socket donne un contrôle total du démon Docker, qui tourne en root : quiconque contrôle Jenkins (ou un Jenkinsfile malveillant) peut lancer un conteneur `--privileged` montant `/` de l'hôte, soit un **accès équivalent à root sur l'hôte**. Atténuations : agents de build dédiés et isolés (VM jetable) plutôt que le contrôleur ; Docker rootless ou un démon dédié (Docker-in-Docker, ce que fait notre Codespace) ; constructeurs sans démon (Kaniko, Buildah) ; limiter qui peut modifier les Jenkinsfile et exécuter des builds.

**5. Livraison continue ou déploiement continu ?**
**Livraison continue.** Chaque commit sur `main` est testé, scanné, publié et déployé automatiquement en **recette**, mais la mise en **production** passe par une porte d'approbation manuelle (`input`, stage « Validation production », captures x2 et x-build7). En déploiement continu, la production serait mise à jour sans intervention humaine.

## 3. Difficultés rencontrées et solutions

- **Pas de Docker sur le poste Windows** (virtualisation Windows non activée, droits administrateur requis). Solution : Jenkins dans un **GitHub Codespace** (`.devcontainer/` avec docker-in-docker) ; la configuration Jenkins est versionnée dans `jenkins/` (Configuration as Code : job, credentials, utilisateur).
- **Image du Codespace** : `base:ubuntu` pointe vers Ubuntu 26.04, non supporté par la feature docker-in-docker → image fixée sur `base:noble` (24.04).
- **Quota de l'API GitHub** : en accès anonyme (60 requêtes/h, adresse IP partagée) l'indexation était bloquée → source de branches **Git générique** (`git ls-remote`), sans API.
- **Scan Trivy bloquant (build #3)** : CVE **CRITICAL** dans `cross-spawn`, embarqué par **npm** dans `node:22-alpine` (capture x-trivy). npm est inutile à l'exécution : il est supprimé de l'image finale, ce qui réduit aussi la surface d'attaque. Le build #4 passe le scan. Cela démontre que le scan est bien bloquant.
- **Secrets** : le jeton Docker Hub n'apparaît ni dans le dépôt ni dans les journaux. Il est stocké comme secret Codespaces, injecté dans le credential Jenkins `dockerhub-creds` (Username with password), utilisé via `withCredentials` et `docker login --password-stdin`, et masqué (`****`) dans les journaux.
- **Bonus** : lint et tests exécutés en **parallèle** (stage `Lint & Tests`, branche `feature/xyz` puis PR #1 fusionnée). La notification Slack/e-mail n'a pas été réalisée (pas d'espace Slack ni de serveur SMTP disponible).

## 4. QCM

| Q1 | Q2 | Q3 | Q4 | Q5 | Q6 | Q7 | Q8 |
|---|---|---|---|---|---|---|---|
| c | b | c | b | b | b | c | c |

## 5. Index des preuves (`preuves/`)

| Réf. | Fichier | Contenu |
|---|---|---|
| (a) | `a-stage-view-build-main-vert.png` | Stage View de `main`, build #4 vert (tous les stages) |
| (b) | `b-test-result-junit.png`, `b2-…` | Page « Test Result » JUnit (2/2) |
| (c) | `c2`–`c4-docker-hub-web-*.png`, `c-docker-hub-tags.png` | Page Docker Hub : tag `latest` et tags `<build>-<commit>` (8-2bda597, 7-2f3b0a8, 6-2dd60fb, 4-3eb42a1) ; même liste via l'API Docker Hub |
| (d) | `d-curl-recette-3001.png`, `d2-…` | `curl http://localhost:3001/api/hello` sur la recette (version = tag) |
| (e) | `e-historique-rouge-puis-vert.png`, `e1`–`e4` | Historique #5 rouge puis #6 vert ; rapport JUnit publié malgré l'échec |
| (f) | `f-build-feature-xyz-stages-ignores.png`, `f2`–`f4` | Build `feature/xyz` sans Push/Déploiement ; pull request #1 |
| (g) | `g-config-declenchement-periodique.png`, `g2`, `g3` | Scan toutes les 5 min ; source Git + Jenkinsfile ; build lancé par « Branch indexing » |
| + | `x-*.png` | Credential `dockerhub-creds`, scan Trivy bloquant (#3), push Docker Hub, smoke test, validation production, Jenkinsfile, Dockerfile, dépôt |
