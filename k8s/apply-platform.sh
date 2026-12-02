
#!/bin/bash
# Run from the project root after "terraform apply". Needs: terraform, aws, kubectl, jq, envsubst
set -euo pipefail
tf() { terraform -chdir=terraform output "$@"; }

export AWS_REGION=$(tf -raw region)
export DB_HOST=$(tf -raw db_host)
export DB_SECRET_ARN=$(tf -raw db_secret_arn)
export PUBLIC_CIDR_A=$(tf -json public_subnet_cidrs | jq -r '.[0]')
export PUBLIC_CIDR_B=$(tf -json public_subnet_cidrs | jq -r '.[1]')

aws eks update-kubeconfig --region "$AWS_REGION" --name "$(tf -raw cluster_name)"
envsubst < k8s/platform.yaml | kubectl apply -f -
