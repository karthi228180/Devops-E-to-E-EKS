# STEP 9: Load balancer controller
# There is no "aws_lb" resource here on purpose:
#   1. Terraform installs this controller
#   2. You apply k8s/platform.yaml, which contains an "Ingress"
#   3. The controller reads the Ingress and creates the load balancer
# It also keeps the load balancer updated when pods change.
resource "helm_release" "lb_controller" {
  name       = "aws-load-balancer-controller"
  repository = "https://aws.github.io/eks-charts"
  chart      = "aws-load-balancer-controller"
  version    = "3.7.0" # keep equal to the policy version in 07-iam.tf
  namespace  = "kube-system"

  set = [
    { name = "clusterName", value = aws_eks_cluster.main.name },
    { name = "region", value = var.region },
    { name = "vpcId", value = aws_vpc.main.id },
    { name = "serviceAccount.name", value = "aws-load-balancer-controller" },
  ]

  depends_on = [
    aws_eks_node_group.main,
    aws_eks_addon.coredns,
    aws_eks_pod_identity_association.lb_controller,
    aws_iam_role_policy.lb_controller,
  ]
}
