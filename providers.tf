provider "aws" {
  region  = "us-east-2"
  profile = "aws-user-us-east-2"

  default_tags {
    tags = {
      "Automation"  = "Terraform"
      "Project"     = "nestapp"
      "Environment" = "dev"
    }
  }
}