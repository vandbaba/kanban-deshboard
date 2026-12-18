
pipeline {
    agent any

    options {
        timestamps()
        disableConcurrentBuilds()
        skipDefaultCheckout(true)
    }

    environment {
        IMAGE_REPO = 'hubpritamd/kanban-dashboard'
        APP_CONTAINER = 'kanban-prod'
        APP_PORT = '8082'
    }

    stages {

        stage('Checkout') {
            steps {
                checkout scm
            }
        }

        stage('Build Docker Image') {
            steps {
                script {
                    env.IMAGE_TAG = "build-${env.BUILD_NUMBER}"
                }

                sh '''
                    echo "Building ${IMAGE_REPO}:${IMAGE_TAG}"
                    docker build -t "${IMAGE_REPO}:${IMAGE_TAG}" .
                '''
            }
        }

        stage('Push to Docker Hub') {
            steps {
                withCredentials([
                    usernamePassword(
                        credentialsId: 'dockerhub-creds',
                        usernameVariable: 'DOCKER_USER',
                        passwordVariable: 'DOCKER_PASS'
                    )
                ]) {
                    sh '''
                        set +x
                        set -e

                        cleanup() {
                            docker logout >/dev/null 2>&1 || true
                        }
                        trap cleanup EXIT

                        echo "$DOCKER_PASS" | docker login \
                            -u "$DOCKER_USER" --password-stdin

                        docker push "${IMAGE_REPO}:${IMAGE_TAG}"
                    '''
                }
            }
        }

        stage('Deploy and Health Check') {
            steps {
                sh '''
                    set -eu

                    IMAGE="${IMAGE_REPO}:${IMAGE_TAG}"
                    BACKUP="kanban-backup-${BUILD_NUMBER}"

                    rollback() {
                        echo "Deployment failed. Restoring previous container."

                        docker rm -f "$APP_CONTAINER" >/dev/null 2>&1 || true

                        if docker container inspect "$BACKUP" >/dev/null 2>&1; then
                            docker rename "$BACKUP" "$APP_CONTAINER"
                            docker start "$APP_CONTAINER"
                        fi
                    }

                    # Preserve the current production container.
                    if docker container inspect "$APP_CONTAINER" >/dev/null 2>&1; then
                        docker rename "$APP_CONTAINER" "$BACKUP"
                        docker stop "$BACKUP"
                    fi

                    # Start the new version.
                    if ! docker run -d \
                        --name "$APP_CONTAINER" \
                        --restart unless-stopped \
                        -p "${APP_PORT}:8080" \
                        --memory=256m \
                        --cpus=0.5 \
                        "$IMAGE"; then
                        rollback
                        exit 1
                    fi

                    # Wait for Docker health check.
                    STATUS="starting"
                    i=0

                    while [ "$i" -lt 30 ]; do
                        STATUS=$(docker inspect "$APP_CONTAINER" \
                            --format='{{.State.Health.Status}}' 2>/dev/null || echo missing)

                        if [ "$STATUS" = "healthy" ]; then
                            break
                        fi

                        if [ "$STATUS" = "unhealthy" ] || [ "$STATUS" = "missing" ]; then
                            break
                        fi

                        sleep 2
                        i=$((i + 1))
                    done

                    # Verify HTTP response.
                    if [ "$STATUS" != "healthy" ] || \
                       ! curl -fsS -o /dev/null "http://127.0.0.1:${APP_PORT}/"; then
                        rollback
                        exit 1
                    fi

                    echo "New application deployment is healthy."

                    # Remove old container only after successful validation.
                    if docker container inspect "$BACKUP" >/dev/null 2>&1; then
                        docker rm "$BACKUP"
                    fi
                '''
            }
        }
    }

    post {
        always {
            sh 'docker logout >/dev/null 2>&1 || true'
        }

        success {
            echo 'CI/CD pipeline completed successfully!'
        }

        failure {
            echo 'CI/CD pipeline failed. Check the console output.'
        }
    }
}
