
# EC2 Security Group
resource "aws_security_group" "staging_ec2_sg" {
  name        = "project2-staging-ec2-sg"
  description = "Security group for EC2 Docker staging"
  vpc_id      = aws_vpc.staging_vpc.id

  tags = {
    Name = "project2-staging-ec2-sg"
  }
}

# Allow application access only from an approved IP
resource "aws_vpc_security_group_ingress_rule" "app_http" {
  security_group_id = aws_security_group.staging_ec2_sg.id

  cidr_ipv4   = var.allowed_ip_cidr
  from_port   = 3000
  to_port     = 3000
  ip_protocol = "tcp"

  description = "Node.js staging API access"
}

# Allow outbound traffic for updates, ECR and SSM
resource "aws_vpc_security_group_egress_rule" "outbound" {
  security_group_id = aws_security_group.staging_ec2_sg.id

  cidr_ipv4   = "0.0.0.0/0"
  ip_protocol = "-1"

  description = "Allow outbound traffic"
}
