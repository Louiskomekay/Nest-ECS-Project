# S3 backend with native S3 state locking (lock file stored next to the state)
terraform {
  # use_lockfile requires Terraform 1.10 or later
  required_version = ">= 1.10.0"

  backend "s3" {
    bucket       = "nest-terraform-remote-state"
    key          = "terraform-module/nestapp/ecs/terraform.tfstate"
    region       = "us-east-2"
    use_lockfile = true
    encrypt      = true
    profile      = "aws-user-us-east-2"
  }
}