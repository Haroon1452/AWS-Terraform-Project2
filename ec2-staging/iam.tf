
# IAM role assumed by the EC2 instance
resource "aws_iam_role" "staging_ec2_role" {
  name = "project2-staging-ec2-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Principal = {
          Service = "ec2.amazonaws.com"
        }
        Action = "sts:AssumeRole"
      }
    ]
  })

  tags = {
    Name = "project2-staging-ec2-role"
  }
}

# Allow EC2 to pull Docker images from ECR
resource "aws_iam_role_policy_attachment" "ecr_readonly" {
  role       = aws_iam_role.staging_ec2_role.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonEC2ContainerRegistryReadOnly"
}

# Allow Systems Manager to manage EC2
resource "aws_iam_role_policy_attachment" "ssm_core" {
  role       = aws_iam_role.staging_ec2_role.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

# Attach IAM role to EC2 through an instance profile
resource "aws_iam_instance_profile" "staging_ec2_profile" {
  name = "project2-staging-ec2-profile"
  role = aws_iam_role.staging_ec2_role.name
}
