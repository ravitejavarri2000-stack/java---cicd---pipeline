pipeline {
    agent { label 'java-docker' }
    options {
        disableConcurrentBuilds()
        skipDefaultCheckout()
        timeout(time: 30, unit: 'MINUTES')
    }
    triggers { pollSCM('H/5 * * * *') }
    parameters {
        choice(name: 'TARGET', choices: ['local', 'ecs'], description: 'Use local for the zero-cost deployment.')
        booleanParam(name: 'DEMO_BAD_RELEASE', defaultValue: false, description: 'Verify local rollback after one successful deployment.')
    }
    stages {
        stage('Checkout') {
            steps {
                checkout scm
                script { env.REVISION = sh(script: 'git rev-parse HEAD', returnStdout: true).trim() }
            }
        }
        stage('Test and package') {
            steps {
                sh 'mvn -B clean verify'
                archiveArtifacts artifacts: 'target/release-api.jar', fingerprint: true
            }
            post {
                always { junit testResults: 'target/surefire-reports/TEST-*.xml', allowEmptyResults: true }
            }
        }
        stage('SonarQube quality gate') {
            steps {
                withCredentials([string(credentialsId: 'sonar-token', variable: 'SONAR_TOKEN')]) {
                    sh 'mvn -B org.sonarsource.scanner.maven:sonar-maven-plugin:5.2.0.4988:sonar -Dsonar.qualitygate.wait=true -Dsonar.qualitygate.timeout=300'
                }
            }
        }
        stage('Build and publish image') {
            steps {
                script {
                    if (params.TARGET == 'ecs' && params.DEMO_BAD_RELEASE) {
                        error('The rollback demo is available only on the local deployment.')
                    }
                    if (!env.GHCR_IMAGE && params.TARGET == 'local') {
                        error('Set GHCR_IMAGE to ghcr.io/<owner>/java-cicd-pipeline.')
                    }
                    if (!env.ECR_IMAGE && params.TARGET == 'ecs') {
                        error('Set ECR_IMAGE to the full ECR repository URI.')
                    }
                    env.IMAGE = (params.TARGET == 'ecs' ? env.ECR_IMAGE : env.GHCR_IMAGE) + ':' + env.REVISION
                    if (params.TARGET == 'ecs') {
                        sh 'bash scripts/publish-image.sh ecs'
                    } else {
                        withCredentials([usernamePassword(credentialsId: 'ghcr', usernameVariable: 'GHCR_USER', passwordVariable: 'GHCR_TOKEN')]) {
                            sh 'bash scripts/publish-image.sh ghcr'
                        }
                    }
                }
            }
        }
        stage('Deploy and verify') {
            steps {
                script {
                    if (params.TARGET == 'ecs') {
                        sh 'bash scripts/deploy-ecs.sh "$IMAGE"'
                    } else {
                        withEnv(["SIMULATE_BAD_RELEASE=${params.DEMO_BAD_RELEASE}"]) {
                            sh 'bash scripts/deploy-local.sh "$IMAGE" "$SIMULATE_BAD_RELEASE"'
                        }
                    }
                }
            }
        }
    }
}
