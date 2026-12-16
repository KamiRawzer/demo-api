Lancer Jenkins dans GitHub Codespaces (plan B sans Docker local)

1. Sur https://github.com/KamiRawzer/demo-api : bouton Code > Codespaces > Create codespace on main.
2. Dans le terminal du Codespace :
     cd jenkins
     export JENKINS_ADMIN_PASSWORD='choisis-un-mot-de-passe'
     docker compose up -d --build
3. Onglet PORTS : ouvrir le port 8080 (Jenkins), se connecter avec admin / le mot de passe choisi.
4. Ajouter le credential dockerhub-creds (Username with password : utilisateur Docker Hub + token).
