# STEP 4: Firewalls (security groups)
# EKS creates its own "cluster security group" for the control plane and nodes.
# The load balancer controller creates the ALB's security group.
# So we only create two: Jenkins and the database.

# ---------- Jenkins: nothing can connect IN. It can connect OUT. ----------
resource "aws_security_group" "jenkins" {
  name        = "${var.project}-jenkins-sg"
  description = "Jenkins: no inbound"
  vpc_id      = aws_vpc.main.id
}

resource "aws_vpc_security_group_egress_rule" "jenkins_out" {
  security_group_id = aws_security_group.jenkins.id
  ip_protocol       = "-1" # all protocols
  cidr_ipv4         = "0.0.0.0/0"
}

# ---------- Allow Jenkins to talk to the Kubernetes API ----------
resource "aws_vpc_security_group_ingress_rule" "eks_from_jenkins" {
  security_group_id            = aws_eks_cluster.main.vpc_config[0].cluster_security_group_id
  referenced_security_group_id = aws_security_group.jenkins.id
  ip_protocol                  = "tcp"
  from_port                    = 443
  to_port                      = 443
}

# ---------- Database: only EKS can connect, only on 5432 ----------
resource "aws_security_group" "database" {
  name        = "${var.project}-db-sg"
  description = "PostgreSQL from EKS only"
  vpc_id      = aws_vpc.main.id
}

resource "aws_vpc_security_group_ingress_rule" "db_from_eks" {
  security_group_id            = aws_security_group.database.id
  referenced_security_group_id = aws_eks_cluster.main.vpc_config[0].cluster_security_group_id
  ip_protocol                  = "tcp"
  from_port                    = 5432
  to_port                      = 5432
}
