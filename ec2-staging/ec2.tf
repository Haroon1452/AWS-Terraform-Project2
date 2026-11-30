
# Find the latest Amazon Linux 2023 AMI
data "aws_ami" "amazon_linux_2023" {
  most_recent = true
  owners      = ["amazon"]

  filter {
    name   = "name"
    values = ["al2023-ami-2023.*-x86_64"]
  }

  filter {
    name   = "architecture"
    values = ["x86_64"]
  }

  filter {
    name   = "virtualization-type"
    values = ["hvm"]
  }
}

# EC2 instance for Docker staging
resource "aws_instance" "staging_ec2" {


  depends_on = [
    aws_iam_role_policy_attachment.ecr_readonly,
    aws_iam_role_policy_attachment.ssm_core,
    aws_route_table_association.staging_public_assoc,
    aws_vpc_security_group_egress_rule.outbound
  ]

  ami           = data.aws_ami.amazon_linux_2023.id
  instance_type = "t3.micro"

  user_data = file("${path.module}/user-data.sh")

  subnet_id                   = aws_subnet.staging_public_subnet.id
  vpc_security_group_ids      = [aws_security_group.staging_ec2_sg.id]
  iam_instance_profile        = aws_iam_instance_profile.staging_ec2_profile.name
  associate_public_ip_address = true

  credit_specification {
    cpu_credits = "standard"
  }

  metadata_options {
    http_endpoint = "enabled"
    http_tokens   = "required"
  }

  root_block_device {
    volume_size = 10
    volume_type = "gp3"
    encrypted   = true
  }

  tags = {
    Name = "project2-staging-ec2"
  }
}
