pipeline {
  agent any

  options {
    disableConcurrentBuilds()
    timeout(time: 45, unit: 'MINUTES')
    timestamps()
  }

  // Private Jenkins cannot receive GitHub webhooks, so it polls
  triggers { pollSCM('H/5 * * * *') }

  environment {
    AWS_REGION = 'ap-south-1'
    CLUSTER    = 'formapp-eks'
    PROJECT    = 'formapp'
    KUBECONFIG = "${WORKSPACE}/.kubeconfig"
  }

  stages {
    stage('Checkout') {
      steps {
        checkout scm
        script {
          def sha = sh(script: 'git rev-parse --short HEAD', returnStdout: true).trim()
          def account = sh(script: 'aws sts get-caller-identity --query Account --output text', returnStdout: true).trim()
          env.TAG = "${sha}-${env.BUILD_NUMBER}"
          env.REGISTRY = "${account}.dkr.ecr.${env.AWS_REGION}.amazonaws.com"
          env.BACKEND_IMAGE = "${env.REGISTRY}/${env.PROJECT}/backend:${env.TAG}"
          env.FRONTEND_IMAGE = "${env.REGISTRY}/${env.PROJECT}/frontend:${env.TAG}"
        }
      }
    }

    stage('Scan source') {
      steps {
        // Dependencies and leaked secrets: these FAIL the build
        sh 'trivy fs --scanners vuln,secret --severity HIGH,CRITICAL --ignore-unfixed --exit-code 1 .'
        // Terraform / Dockerfile / Kubernetes misconfigurations: report only at first
        sh 'trivy config --severity HIGH,CRITICAL --exit-code 0 .'
      }
    }

    stage('Test backend') {
      steps {
        // Syntax check. Add pytest here once you have tests.
        sh 'docker run --rm -v "$WORKSPACE/backend:/src:ro" python:3.13-slim python -c "import ast,pathlib; [ast.parse(p.read_text(), str(p)) for p in pathlib.Path(\'/src\').rglob(\'*.py\')]"'
      }
    }

    stage('Build images') {
      steps {
        // The React production build runs inside the frontend Dockerfile.
        // Create React App users: add  --build-arg BUILD_DIR=build
        sh 'DOCKER_BUILDKIT=1 docker build --pull -t "$BACKEND_IMAGE" backend'
        sh 'DOCKER_BUILDKIT=1 docker build --pull -t "$FRONTEND_IMAGE" frontend'
      }
    }

    stage('Scan images') {
      steps {
        sh 'trivy image --severity HIGH,CRITICAL --ignore-unfixed  "$BACKEND_IMAGE"'
        sh 'trivy image --severity HIGH,CRITICAL --ignore-unfixed  "$FRONTEND_IMAGE"'
      }
    }

    stage('Push to ECR') {
      steps {
        sh 'aws ecr get-login-password --region "$AWS_REGION" | docker login --username AWS --password-stdin "$REGISTRY"'
        sh 'docker push "$BACKEND_IMAGE"'
        sh 'docker push "$FRONTEND_IMAGE"'
      }
    }

    stage('Deploy to EKS') {
      steps {
        sh 'aws eks update-kubeconfig --region "$AWS_REGION" --name "$CLUSTER"'
        sh 'kubectl create namespace app --dry-run=client -o yaml | kubectl apply -f -'
        sh 'sed -e "s|BACKEND_IMAGE|$BACKEND_IMAGE|" -e "s|FRONTEND_IMAGE|$FRONTEND_IMAGE|" k8s/app.yaml | kubectl apply -f -'
        script {
          try {
            sh 'kubectl -n app rollout status deployment/backend --timeout=180s'
            sh 'kubectl -n app rollout status deployment/frontend --timeout=180s'
          } catch (err) {
            sh 'kubectl -n app rollout undo deployment/backend || true'
            sh 'kubectl -n app rollout undo deployment/frontend || true'
            throw err
          }
        }
      }
    }
  }

  post {
    always {
      sh 'docker logout "$REGISTRY" || true'
      sh 'docker image rm "$BACKEND_IMAGE" "$FRONTEND_IMAGE" || true'
      sh 'rm -f "$KUBECONFIG"'
    }
  }
}
