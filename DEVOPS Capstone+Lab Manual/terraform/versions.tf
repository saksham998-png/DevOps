terraform {
  required_version = ">= 1.5.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }

  # remote state with locking (uncomment after creating the bucket and table)
  # backend "s3" {
  #   bucket         = "bookshelf-tf-state"
  #   key            = "capstone/terraform.tfstate"
  #   region         = "ap-south-1"
  #   dynamodb_table = "bookshelf-tf-lock"
  #   encrypt        = true
  # }
}

provider "aws" {
  region = var.region

  default_tags {
    tags = {
      Project = "bookshelf-capstone"
      Owner   = var.owner
    }
  }
}
