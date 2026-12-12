// Build -> Trivy scan -> push to ECR -> deploy to EKS (ui service)
// AWS access comes from LabInstanceProfile: no AWS keys stored in Jenkins or Git.
pipeline {
  agent any

  triggers { githubPush() }

  options {
    disableConcurrentBuilds()
    timeout(time: 40, unit: 'MINUTES')
  }

  environment {
    AWS_REGION  = 'us-east-1'
    AWS_ACCOUNT = sh(script: 'aws sts get-caller-identity --query Account --output text', returnStdout: true).trim()
    REGISTRY    = "${AWS_ACCOUNT}.dkr.ecr.${AWS_REGION}.amazonaws.com"
    IMAGE       = "${REGISTRY}/retail-ui:${BUILD_NUMBER}"
  }

  stages {
    stage('Build Docker Image') {
      steps { sh 'docker build -t "$IMAGE" src/ui' }
    }

    stage('Trivy Security Scan') {
      steps {
        sh 'trivy image --scanners vuln --severity HIGH,CRITICAL --exit-code 0 --no-progress "$IMAGE" | tee trivy-report.txt'
      }
    }

    stage('Push to Amazon ECR') {
      steps {
        sh '''
          aws ecr get-login-password --region "$AWS_REGION" | docker login --username AWS --password-stdin "$REGISTRY"
          docker push "$IMAGE"
        '''
      }
    }

    stage('Deploy to Amazon EKS') {
      steps {
        withCredentials([file(credentialsId: 'eks-kubeconfig', variable: 'KUBECONFIG')]) {
          sh '''
            kubectl set image deployment/ui ui="$IMAGE" -n retail
            if ! kubectl rollout status deployment/ui -n retail --timeout=300s; then
              kubectl rollout undo deployment/ui -n retail
              exit 1
            fi
          '''
        }
      }
    }
  }

  post {
    always {
      archiveArtifacts artifacts: 'trivy-report.txt', allowEmptyArchive: true
      sh 'docker image prune -af --filter "until=24h" || true'
      deleteDir()
    }
  }
}
