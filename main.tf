#VPC
module "vpc" {
  source                       = "git@github.com:Louiskomekay/Nest-Terraform.git//vpc"
  aws_region                   = "us-east-2"
  project_name                 = "nestapp"
  environment                  = "dev"
  project_directory            = "nestapp"
  vpc_cidr                     = "10.0.0.0/16"
  anywhere_cidr                = "0.0.0.0/0"
  public_subnet_az1_cidr       = "10.0.0.0/24"
  public_subnet_az2_cidr       = "10.0.1.0/24"
  private_app_subnet_az1_cidr  = "10.0.2.0/24"
  private_app_subnet_az2_cidr  = "10.0.3.0/24"
  private_data_subnet_az1_cidr = "10.0.4.0/24"
  private_data_subnet_az2_cidr = "10.0.5.0/24"
}

#NAT Gateway
module "nat_gateway" {
  source                     = "git@github.com:Louiskomekay/Nest-Terraform.git//nat-gateway"
  project_name               = module.vpc.project_name
  environment                = module.vpc.environment
  public_subnet_az1_id       = module.vpc.public_subnet_az1_id
  internet_gateway           = module.vpc.internet_gateway
  vpc_id                     = module.vpc.vpc_id
  anywhere_cidr              = module.vpc.anywhere_cidr
  private_app_subnet_az1_id  = module.vpc.private_app_subnet_az1_id
  private_app_subnet_az2_id  = module.vpc.private_app_subnet_az2_id
  private_data_subnet_az1_id = module.vpc.private_data_subnet_az1_id
  private_data_subnet_az2_id = module.vpc.private_data_subnet_az2_id
}

#Security Groups
module "security_groups" {
  source        = "git@github.com:Louiskomekay/Nest-Terraform.git//security-groups"
  project_name  = module.vpc.project_name
  environment   = module.vpc.environment
  vpc_id        = module.vpc.vpc_id
  vpc_cidr      = module.vpc.vpc_cidr
  anywhere_cidr = module.vpc.anywhere_cidr
}

#EC2 Instance Connect Endpoint
module "eice" {
  source                    = "git@github.com:Louiskomekay/Nest-Terraform.git//eice"
  private_app_subnet_az2_id = module.vpc.private_app_subnet_az2_id
  eice_security_group_id    = module.security_groups.eice_security_group_id
  project_name              = module.vpc.project_name
  environment               = module.vpc.environment
}

#Secrets Manager 
module "secrets_manager" {
  source      = "git@github.com:Louiskomekay/Nest-Terraform.git//secret-manager"
  secret_name = "dev-nest-secret"
}

#RDS Database
module "rds" {
  source                     = "git@github.com:Louiskomekay/Nest-Terraform.git//rds"
  project_name               = module.vpc.project_name
  environment                = module.vpc.environment
  private_data_subnet_az1_id = module.vpc.private_data_subnet_az1_id
  private_data_subnet_az2_id = module.vpc.private_data_subnet_az2_id
  database_engine            = "mysql"
  database_engine_version    = "8.4.11"
  multi_az_deployment        = false
  rds_username               = module.secrets_manager.rds_username
  rds_password               = module.secrets_manager.rds_password
  rds_dbname                 = module.secrets_manager.rds_dbname
  database_instance_class    = "db.t4g.micro"
  database_security_group_id = module.security_groups.database_security_group_id
  availability_zones_1       = module.vpc.availability_zones_1
  publicly_accessible        = false
}

#EC2 Instance Profile with S3 Full Access
module "ec2_instance_profile" {
  source       = "git@github.com:Louiskomekay/Nest-Terraform.git//iam-roles/ec2-instance-profile"
  project_name = module.vpc.project_name
  environment  = module.vpc.environment
}

#Data Migrate Server
module "dms" {
  source                          = "git@github.com:Louiskomekay/Nest-Terraform.git//dms"
  project_name                    = module.vpc.project_name
  environment                     = module.vpc.environment
  private_app_subnet_az2_id       = module.vpc.private_app_subnet_az2_id
  dms_security_group_id           = module.security_groups.dms_security_group_id
  s3_full_access_instance_profile = module.ec2_instance_profile.s3_full_access_instance_profile
  rds_dbname                      = module.secrets_manager.rds_dbname
  rds_username                    = module.secrets_manager.rds_username
  rds_password                    = module.secrets_manager.rds_password
  rds_endpoint                    = module.rds.rds_endpoint
  amazon_linux_ami_id             = "ami-0e46f1bab509edbe1" #Make sure this is copied from your aws console because it varies by region and time
  ec2_instance_type               = "t3.micro"
  flyway_version                  = "13.12.2"
  sql_script_s3_uri               = "s3://project-files-194722430143-us-east-2-an/nest/V1__nest.sql"
}

#Request public SSL certificate from ACM for the domain and its subdomains
module "ssl_certificate" {
  source            = "git@github.com:Louiskomekay/Nest-Terraform.git//acm"
  domain_name       = "louiskomekay.click"
  alternative_names = "*.louiskomekay.click"
}

#Application Load Balancer
module "alb" {
  source                = "git@github.com:Louiskomekay/Nest-Terraform.git//alb"
  project_name          = module.vpc.project_name
  environment           = module.vpc.environment
  alb_security_group_id = module.security_groups.alb_security_group_id
  public_subnet_az1_id  = module.vpc.public_subnet_az1_id
  public_subnet_az2_id  = module.vpc.public_subnet_az2_id
  target_type           = "ip" #This is because the target group will be pointing to ECS tasks which are registered with IP addresses, not instance IDs
  vpc_id                = module.vpc.vpc_id
  health_check_path     = "/index.php"
  certificate_arn       = module.ssl_certificate.certificate_arn
}

#Ecs Task Execution Role and Task Role
module "ecs_task_profile" {
  source       = "git@github.com:Louiskomekay/Nest-Terraform.git//iam-roles/ecs-task-profile"
  project_name = module.vpc.project_name
  environment  = module.vpc.environment
}

#Create ECS Cluster, Task Definition, and Service
module "ecs" {
  source                       = "git@github.com:Louiskomekay/Nest-Terraform.git//ecs"
  environment                  = module.vpc.environment
  project_name                 = module.vpc.project_name
  ecs_task_execution_role_arn = module.ecs_task_profile.ecs_task_execution_role_arn
  ecs_task_role_arn           = module.ecs_task_profile.ecs_task_role_arn
  architecture = "X86_64"
  container_image = "194722430143.dkr.ecr.us-east-2.amazonaws.com/louiskome_nest:latest"
  region = "us-east-2"
  private_app_subnet_az1_id = module.vpc.private_app_subnet_az1_id
  private_app_subnet_az2_id = module.vpc.private_app_subnet_az2_id
  webapp_security_group_id = module.security_groups.webapp_security_group_id
  alb_target_group_arn = module.alb.alb_target_group_arn
  depends_on = [module.dms]
}

# Route 53 Record for the domain name and its subdomains
module "route_53" {
  source                              = "git@github.com:Louiskomekay/Nest-Terraform.git//route-53"
  domain_name                         = module.ssl_certificate.domain_name
  record_name                         = "www"
  application_load_balancer_dns_name = module.alb.alb_dns_name
  application_load_balancer_zone_id  = module.alb.alb_zone_id
  }

# Route 53 Record for the apex (root) domain, e.g. louiskomekay.click
module "route_53_apex" {
  source                             = "git@github.com:Louiskomekay/Nest-Terraform.git//route-53"
  domain_name                        = module.ssl_certificate.domain_name
  record_name                        = module.ssl_certificate.domain_name
  application_load_balancer_dns_name = module.alb.alb_dns_name
  application_load_balancer_zone_id  = module.alb.alb_zone_id
}

# Redirect the apex domain to www on the ALB so the site has one canonical address
data "aws_lb_listener" "https" {
  load_balancer_arn = module.alb.application_load_balancer_arn
  port              = 443
}

resource "aws_lb_listener_rule" "apex_to_www" {
  listener_arn = data.aws_lb_listener.https.arn
  priority     = 1

  action {
    type = "redirect"

    redirect {
      host        = "${module.route_53.record_name}.${module.ssl_certificate.domain_name}"
      port        = "443"
      protocol    = "HTTPS"
      status_code = "HTTP_301"
    }
  }

  condition {
    host_header {
      values = [module.ssl_certificate.domain_name]
    }
  }
}

# Website URL Output
output "website_url" {
  value = join("", ["https://", module.route_53.record_name, ".", module.ssl_certificate.domain_name])
}