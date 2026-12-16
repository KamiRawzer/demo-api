pipeline {
    agent any

    environment {
        REGISTRY   = 'docker.io'
        IMAGE_NAME = 'kamirawzer/demo-api'   // dépôt Docker Hub
        // IMAGE_TAG = <numéro de build>-<7 premiers caractères du commit>, calculé au stage Checkout
        npm_config_cache = "${WORKSPACE}/.npm"   // cache npm accessible à l'utilisateur jenkins dans le conteneur
    }

    options {
        timeout(time: 30, unit: 'MINUTES')
        buildDiscarder(logRotator(numToKeepStr: '15'))
        disableConcurrentBuilds()
        skipDefaultCheckout()
        timestamps()
    }

    stages {
        stage('Checkout') {
            steps {
                checkout scm   // réutilise la configuration SCM du job
                script {
                    def shortSha = sh(returnStdout: true, script: 'git rev-parse --short=7 HEAD').trim()
                    env.IMAGE_TAG = "${env.BUILD_NUMBER}-${shortSha}"
                }
                echo "Image : ${IMAGE_NAME}:${IMAGE_TAG} (branche ${env.BRANCH_NAME})"
            }
        }

        stage('Install') {
            agent {
                docker {
                    image 'node:22-alpine'
                    reuseNode true   // conteneur éphémère qui partage l'espace de travail
                }
            }
            steps {
                sh 'npm ci'
            }
        }

        // Bonus : lint et tests en parallèle (dépendances déjà installées dans l'espace de travail partagé)
        stage('Lint & Tests') {
            parallel {
                stage('Lint') {
                    agent {
                        docker {
                            image 'node:22-alpine'
                            reuseNode true
                        }
                    }
                    steps {
                        sh 'npm run lint'
                    }
                }
                stage('Tests') {
                    agent {
                        docker {
                            image 'node:22-alpine'
                            reuseNode true
                        }
                    }
                    environment {
                        JEST_JUNIT_OUTPUT_DIR  = 'reports'
                        JEST_JUNIT_OUTPUT_NAME = 'junit.xml'
                    }
                    steps {
                        sh 'npx jest --ci --coverage --reporters=default --reporters=jest-junit'
                    }
                    post {
                        always {
                            // publié même si un test échoue
                            junit allowEmptyResults: false, testResults: 'reports/junit.xml'
                        }
                    }
                }
            }
        }

        stage('Build image') {
            steps {
                sh 'docker build -t "$IMAGE_NAME:$IMAGE_TAG" .'
            }
        }

        stage('Scan sécurité') {
            steps {
                // --exit-code 1 : le pipeline échoue si une CVE CRITICAL (corrigeable) est trouvée
                sh '''
                    docker run --rm \
                      -v /var/run/docker.sock:/var/run/docker.sock \
                      -v trivy-cache:/root/.cache/ \
                      aquasec/trivy:latest image \
                      --severity CRITICAL --ignore-unfixed --exit-code 1 --no-progress \
                      "$IMAGE_NAME:$IMAGE_TAG"
                '''
            }
        }

        stage('Push') {
            when { branch 'main' }
            steps {
                withCredentials([usernamePassword(credentialsId: 'dockerhub-creds',
                                                  usernameVariable: 'DOCKER_USER',
                                                  passwordVariable: 'DOCKER_PASS')]) {
                    // guillemets simples : le secret n'est jamais interpolé par Groovy
                    sh 'echo "$DOCKER_PASS" | docker login "$REGISTRY" -u "$DOCKER_USER" --password-stdin'
                }
                sh '''
                    docker push "$IMAGE_NAME:$IMAGE_TAG"
                    docker tag  "$IMAGE_NAME:$IMAGE_TAG" "$IMAGE_NAME:latest"
                    docker push "$IMAGE_NAME:latest"
                '''
            }
        }

        stage('Déploiement recette') {
            when { branch 'main' }
            steps {
                sh '''
                    docker rm -f demo-api-recette || true
                    docker run -d --name demo-api-recette --restart unless-stopped \
                      -p 3001:3000 -e APP_VERSION="$IMAGE_TAG" \
                      "$IMAGE_NAME:$IMAGE_TAG"
                '''
            }
        }

        stage('Smoke test') {
            when { branch 'main' }
            steps {
                sh '''
                    for i in 1 2 3 4 5; do
                      if docker exec demo-api-recette wget -qO- http://127.0.0.1:3000/health; then
                        echo; echo "Smoke test OK (essai $i)"; exit 0
                      fi
                      echo "Essai $i/5 : service pas encore prêt, nouvel essai dans 3 s"
                      sleep 3
                    done
                    echo "Smoke test KO après 5 essais"; exit 1
                '''
            }
        }

        stage('Validation production') {
            when { branch 'main' }
            steps {
                timeout(time: 10, unit: 'MINUTES') {
                    input message: "Déployer ${IMAGE_NAME}:${IMAGE_TAG} en production ?", ok: 'Déployer'
                }
                echo "Déploiement production simulé de ${IMAGE_NAME}:${IMAGE_TAG}"
            }
        }
    }

    post {
        success {
            echo "SUCCÈS : ${env.JOB_NAME} #${env.BUILD_NUMBER} (${env.IMAGE_TAG}) est vert."
        }
        failure {
            echo "ÉCHEC : ${env.JOB_NAME} #${env.BUILD_NUMBER} a échoué, voir ${env.BUILD_URL}console"
        }
        always {
            sh 'docker logout "$REGISTRY" || true'
            cleanWs()
        }
    }
}
