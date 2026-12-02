# Form app: React + FastAPI + RDS PostgreSQL on EKS

## 0. Read the Terraform in this order (terraform/)
| File | Question it answers |
|---|---|
| 01-providers | Which tools, and where is state kept? |
| 02-variables | What can I change? |
| 03-vpc | Where does everything live? |
| 04-security-groups | Who can connect to Jenkins, the EKS API and the database? |
| 05-rds | Where is the form data stored? |
| 06-ecr | Where are the images stored? |
| 07-iam | Who is allowed to do what? |
| 08-eks | Where does the app run? |
| 09-load-balancer | How do users get in? |
| 10-jenkins | Who builds and deploys? |
| 11-monitoring | How do I know something broke? |
| 12-outputs | What values do I need afterwards? |

The numbers are for reading only. Terraform loads all .tf files together and works out the creation
order from references (such as aws_vpc.main.id) and depends_on.

## 1. Request flow
    Browser
      -> ALB (public subnets)
           /      -> frontend pods (nginx + React build)   [private subnets]
           /api/* -> backend pods (FastAPI)                [private subnets]
                        -> RDS PostgreSQL :5432            [database subnets, no internet route]
                        -> Secrets Manager (DB password, via EKS Pod Identity)

React runs in the user's browser. nginx only serves its files; the browser then calls /api on the same ALB.
The ALB forwards to pods directly, not through the frontend.

## 2. Delivery flow
    git push -> Jenkins: scan source -> check backend -> build images -> scan images
             -> push to ECR -> kubectl apply to EKS -> rollout check (rollback on failure)

## 3. Who creates what
| Tool | Creates | How often |
|---|---|---|
| Terraform | VPC, NAT, security groups, EKS, RDS, ECR, Jenkins EC2, IAM, load balancer controller, CloudWatch | when infra changes |
| apply-platform.sh | namespace, service account, config, network policies, Ingress | once (and when these change) |
| Controller | the ALB, listeners and target groups, from the Ingress | automatic |
| Jenkins | images, Deployments, Services, HPA, PDB | every commit |

## 4. Security layers
- Subnets: only the ALB and NAT are public. Nodes, pods, Jenkins and RDS have no public IP.
- RDS: security group allows 5432 only from the EKS cluster security group (used by the nodes, so shared by their pods). Encrypted at rest; TLS verified by the app.
- Password: generated and rotated by RDS in Secrets Manager. Not in Git, images or Terraform state.
- IAM: backend pod can read one secret. Jenkins can push to two repos and edit only the "app" namespace.
- EKS API: private, plus public access limited to your IP. Pods: non-root, read-only filesystem, no capabilities.
- NetworkPolicy: inbound to app pods only from the public subnets (where the ALB is). Outbound is not restricted.
- Jenkins: zero inbound rules; access through SSM. IMDSv2, encrypted disk.
- Audit: VPC flow logs and EKS control plane logs in CloudWatch.

## 5. Merge your code
- frontend/: copy in package.json, package-lock.json, src/, public/, index.html (Vite), vite.config.js.
  Keep my Dockerfile and nginx.conf. Call the API with relative URLs (see api-example.js).
  Create React App: set BUILD_DIR to "build" (Dockerfile ARG or --build-arg).
- backend/: the .py files are a STARTER. Save a copy of them, then:
  - database.py: keep the starter's (rename imports in your code if needed)
  - models.py: use yours, importing Base from database
  - main.py: use yours, but add the /api prefix, /health and /ready
  - requirements.txt: add your packages. The starter uses psycopg 3, not psycopg2
- Your form fields must match your Pydantic schema and model.

## 6. Run it
Laptop tools: Terraform >= 1.11, AWS CLI v2 (configured), kubectl, jq, envsubst, Session Manager plugin.
Cost warning: EKS control plane, 2 nodes, NAT, ALB, RDS and a t3.large bill while they exist. Destroy after practice.

    cd terraform/bootstrap
    terraform init && terraform apply

    cd ..
    cp terraform.tfvars.example terraform.tfvars      # set my_ip and alert_email
    terraform init -backend-config="bucket=<state_bucket output>"
    terraform fmt -check ; terraform validate
    terraform plan -out=tfplan
    terraform apply tfplan

    cd ..
    ./k8s/apply-platform.sh
    git init, commit, push to your Git repository

Open Jenkins (give the install script several minutes first):

    aws ssm start-session --region ap-south-1 --target <jenkins_instance_id> \
      --document-name AWS-StartPortForwardingSession \
      --parameters '{"portNumber":["8080"],"localPortNumber":["8080"]}'

- Browse http://localhost:8080
- First password: start a normal session (same command without the last two options), then
- Install suggested plugins, plus "Timestamper" if missing
- New item -> Pipeline -> "Pipeline script from SCM" -> your repo (add a read-only Git credential if private)
- Click "Build Now" once; polling works after that

Verify:

    kubectl -n app get pods,svc,ingress,hpa
    kubectl -n app logs deploy/backend
    curl -X POST http://<ALB-DNS>/api/submissions -H 'Content-Type: application/json' \
      -d '{"name":"Test","email":"test@example.com","message":"hello"}'     # expect {"id":1}

Pods exist only after the first Jenkins build; until then the ALB has no healthy backends.

## 7. Monitoring
Confirm the SNS email. See CloudWatch -> Container Insights (dashboards) and Alarms.
Logs: /aws/containerinsights/formapp-eks/application, /aws/eks/formapp-eks/cluster,
/aws/rds/instance/formapp-postgres/postgresql, /formapp/vpc-flow-logs.
After the ALB exists, set enable_alb_alarms = true in terraform.tfvars and apply again.

## 8. Troubleshooting
| Symptom | Check |
|---|---|
| No ALB address | kubectl -n app describe ingress formapp ; kubectl -n kube-system logs deploy/aws-load-balancer-controller |
| Backend not Ready | pod logs; DB config in ConfigMap; RDS security group; Pod Identity association |
| AccessDenied reading secret | restart backend pods: kubectl -n app rollout restart deploy/backend |
| 404 on /api | your routes lack the /api prefix |
| ImagePullBackOff | image tag exists in ECR? |
| Trivy fails the build | upgrade the reported package or base image; do not just disable the gate |
| Tool missing on Jenkins | on the server: sudo cat /var/log/cloud-init-output.log |
| First build can't roll back | normal: there is no earlier version yet |

## 9. Destroy (order matters)
    kubectl -n app delete ingress formapp     # removes the ALB first
    # wait until the ALB is gone in the EC2 console; set enable_alb_alarms = false
    cd terraform && terraform destroy
The state bucket is separate; empty and delete it by hand if you no longer need it.

## 10. Before calling it production
- HTTPS with ACM and a domain. Until then form data travels unencrypted: use test data only.
- AWS WAF and rate limiting; authentication if the API should not be public.
- A separate low-privilege database user (the lab app uses the RDS master user).
- In the Terraform: RDS multi_az and deletion_protection on, a final snapshot, one NAT per zone,
  and ECR force_delete off.
- Alembic migrations, pinned dependency and base image versions, real tests.
- Ephemeral Jenkins agents, Jenkins backups and regular updates.
