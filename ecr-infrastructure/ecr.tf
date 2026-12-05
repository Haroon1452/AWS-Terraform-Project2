
resource "aws_ecr_repository" "cicd_app" {
  name                 = "aws-cicd-app"
  image_tag_mutability = "IMMUTABLE"

  image_scanning_configuration {
    scan_on_push = true
  }

  encryption_configuration {
    encryption_type = "AES256"
  }

  tags = {
    Name        = "aws-cicd-app"
    Project     = "AWS-Terraform-Project2"
    Environment = "development"
    ManagedBy   = "Terraform"
  }
}


resource "aws_ecr_lifecycle_policy" "cicd_app" {
  repository = aws_ecr_repository.cicd_app.name

  policy = jsonencode({
    rules = [
      {
        rulePriority = 1
        description  = "Retain the latest 5 tagged application images"

        selection = {
          tagStatus      = "tagged"
          tagPatternList = ["*"]
          countType      = "imageCountMoreThan"
          countNumber    = 5
        }

        action = {
          type = "expire"
        }
      },
      {
        rulePriority = 2
        description  = "Expire eligible untagged images older than 7 days"

        selection = {
          tagStatus   = "untagged"
          countType   = "sinceImagePushed"
          countUnit   = "days"
          countNumber = 7
        }

        action = {
          type = "expire"
        }
      }
    ]
  })
}
