# STEP 8: Kubernetes cluster
# Order: log group -> cluster -> networking add-ons -> nodes -> other add-ons

resource "aws_cloudwatch_log_group" "eks" {
  name              = "/aws/eks/${var.project}-eks/cluster"
  retention_in_days = 14
}

# ---------- 8.1 Control plane (managed by AWS) ----------
resource "aws_eks_cluster" "main" {
  name     = "${var.project}-eks"
  version  = "1.36"
  role_arn = aws_iam_role.eks_cluster.arn

  bootstrap_self_managed_addons = false # we add them ourselves below
  enabled_cluster_log_types     = ["api", "audit", "authenticator"]

  vpc_config {
    subnet_ids              = aws_subnet.private[*].id
    endpoint_private_access = true        # Jenkins and nodes use this
    endpoint_public_access  = true        # your laptop uses this
    public_access_cidrs     = [var.my_ip] # ...and only your IP
  }

  access_config {
    authentication_mode                         = "API"
    bootstrap_cluster_creator_admin_permissions = true # you become cluster admin
  }

  depends_on = [aws_iam_role_policy_attachment.eks_cluster, aws_cloudwatch_log_group.eks]
}

# ---------- 8.2 Add-ons needed BEFORE nodes start ----------
resource "aws_eks_addon" "vpc_cni" {
  cluster_name         = aws_eks_cluster.main.name
  addon_name           = "vpc-cni" # pod networking
  configuration_values = jsonencode({ enableNetworkPolicy = "true" })
}

resource "aws_eks_addon" "kube_proxy" {
  cluster_name = aws_eks_cluster.main.name
  addon_name   = "kube-proxy" # Kubernetes Service routing
}

resource "aws_eks_addon" "pod_identity" {
  cluster_name = aws_eks_cluster.main.name
  addon_name   = "eks-pod-identity-agent" # gives IAM roles to pods
}

# ---------- 8.3 Worker nodes (EC2 instances that run your pods) ----------
resource "aws_eks_node_group" "main" {
  cluster_name    = aws_eks_cluster.main.name
  node_group_name = "${var.project}-nodes"
  node_role_arn   = aws_iam_role.eks_node.arn
  subnet_ids      = aws_subnet.private[*].id
  ami_type        = "AL2023_x86_64_STANDARD"
  instance_types  = ["t3.medium"]

  scaling_config {
    min_size     = 2
    desired_size = 2
    max_size     = 3 # no node autoscaler is installed; change desired_size to scale
  }

  depends_on = [
    aws_eks_addon.vpc_cni,
    aws_eks_addon.kube_proxy,
    aws_eks_addon.pod_identity,
    aws_iam_role_policy_attachment.node_worker,
    aws_iam_role_policy_attachment.node_network,
    aws_iam_role_policy_attachment.node_ecr,
    aws_iam_role_policy_attachment.node_cloudwatch,
    aws_route_table_association.private,
    aws_route_table.private,
  ]
}

# ---------- 8.4 Add-ons that need running nodes ----------
resource "aws_eks_addon" "coredns" {
  cluster_name = aws_eks_cluster.main.name
  addon_name   = "coredns" # DNS inside the cluster
  depends_on   = [aws_eks_node_group.main]
}

resource "aws_eks_addon" "metrics_server" {
  cluster_name = aws_eks_cluster.main.name
  addon_name   = "metrics-server" # CPU numbers for pod autoscaling
  depends_on   = [aws_eks_node_group.main]
}

resource "aws_eks_addon" "cloudwatch" {
  cluster_name = aws_eks_cluster.main.name
  addon_name   = "amazon-cloudwatch-observability" # logs and metrics
  depends_on   = [aws_eks_node_group.main]
}

# ---------- 8.5 Connect IAM roles to Kubernetes service accounts ----------
resource "aws_eks_pod_identity_association" "backend" {
  cluster_name    = aws_eks_cluster.main.name
  namespace       = "app"
  service_account = "backend"
  role_arn        = aws_iam_role.backend_pod.arn
}

resource "aws_eks_pod_identity_association" "lb_controller" {
  cluster_name    = aws_eks_cluster.main.name
  namespace       = "kube-system"
  service_account = "aws-load-balancer-controller"
  role_arn        = aws_iam_role.lb_controller.arn
}

# ---------- 8.6 Let Jenkins deploy, only in the "app" namespace ----------
resource "aws_eks_access_entry" "jenkins" {
  cluster_name  = aws_eks_cluster.main.name
  principal_arn = aws_iam_role.jenkins.arn
}

resource "aws_eks_access_policy_association" "jenkins" {
  cluster_name  = aws_eks_cluster.main.name
  principal_arn = aws_iam_role.jenkins.arn
  policy_arn    = "arn:aws:eks::aws:cluster-access-policy/AmazonEKSEditPolicy"

  access_scope {
    type       = "namespace"
    namespaces = ["app"]
  }

  depends_on = [aws_eks_access_entry.jenkins]
}
