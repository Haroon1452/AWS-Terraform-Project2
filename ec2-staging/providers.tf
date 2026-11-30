
terraform {
  required_version = ">= 1.5.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }
}

provider "aws" {
  region  = "eu-north-1"
  profile = "terraform-project2"

  default_tags {
    tags = {
      Project     = "AWS-Terraform-Project2"
      Environment = "staging"
      ManagedBy   = "Terraform"
    }
  }
}
