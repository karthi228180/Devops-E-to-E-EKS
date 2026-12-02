# STEP 10: Jenkins server (EC2) in a private subnet
# Latest Ubuntu 24.04 image ID, published by Canonical
data "aws_ssm_parameter" "ubuntu" {
  name = "/aws/service/canonical/ubuntu/server/24.04/stable/current/amd64/hvm/ebs-gp3/ami-id"
}

resource "aws_instance" "jenkins" {
  ami                    = nonsensitive(data.aws_ssm_parameter.ubuntu.value)
  instance_type          = "t3.large"
  subnet_id              = aws_subnet.private[0].id
  vpc_security_group_ids = [aws_security_group.jenkins.id]
  iam_instance_profile   = aws_iam_instance_profile.jenkins.name
  user_data              = file("${path.module}/userdata/jenkins.sh") # installs the tools

  metadata_options {
    http_tokens                 = "required"
    http_put_response_hop_limit = 1
  }

  root_block_device {
    volume_size = 40
    volume_type = "gp3"
    encrypted   = true
  }

  tags = { Name = "${var.project}-jenkins" }

  lifecycle {
    ignore_changes = [ami] # do not rebuild Jenkins when a newer image appears
  }

  # Internet access must be ready before the install script runs
  depends_on = [
    aws_nat_gateway.main,
    aws_route_table_association.private,
    aws_route_table_association.public,
    aws_vpc_security_group_egress_rule.jenkins_out,
  ]
}
