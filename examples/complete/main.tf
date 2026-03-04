# =============================================================================
# Cartography Blast Radius - Complete Example
#
# This example shows all available options for a production deployment.
# =============================================================================

# Use existing VPC
data "aws_vpc" "existing" {
  tags = {
    Name = "production-vpc"
  }
}

data "aws_subnets" "private" {
  filter {
    name   = "vpc-id"
    values = [data.aws_vpc.existing.id]
  }
  filter {
    name   = "tag:Type"
    values = ["Private"]
  }
}

data "aws_subnets" "public" {
  filter {
    name   = "vpc-id"
    values = [data.aws_vpc.existing.id]
  }
  filter {
    name   = "tag:Type"
    values = ["Public"]
  }
}

# SNS Topic for alerts
resource "aws_sns_topic" "alerts" {
  name = "cartography-alerts"
}

# KMS Key for encryption
resource "aws_kms_key" "cartography" {
  description             = "KMS key for Cartography data encryption"
  deletion_window_in_days = 30
  enable_key_rotation     = true
}

# Certificate for public access
data "aws_acm_certificate" "wildcard" {
  domain   = "*.example.com"
  statuses = ["ISSUED"]
}

data "aws_route53_zone" "main" {
  name = "example.com"
}

# =============================================================================
# Module Deployment
# =============================================================================

module "cartography" {
  source = "../../"

  # General
  project_name = "cartography"
  environment  = "prod"
  region       = "us-east-1"

  # Organization
  organization_id       = "o-xxxxxxxxxx"
  management_account_id = "123456789012"

  # Deploy to specific OUs, excluding sandbox accounts
  target_organizational_units = [
    "ou-xxxx-production",
    "ou-xxxx-development"
  ]
  excluded_accounts = [
    "111111111111", # Sandbox
    "222222222222"  # Test
  ]

  # Neo4j Configuration
  neo4j_password       = var.neo4j_password
  neo4j_version        = "5.15.0-community"
  neo4j_memory_size    = 8192 # 8 GB
  neo4j_cpu            = 4096 # 4 vCPU
  neo4j_heap_size      = "4G"
  neo4j_pagecache_size = "2G"

  # Cartography Configuration
  cartography_version     = "0.96.1" # Pin to specific version
  cartography_memory_size = 4096     # 4 GB
  cartography_cpu         = 2048     # 2 vCPU
  schedule_expression     = "rate(4 hours)"

  # Selective sync for faster execution
  aws_requested_syncs = "iam,s3,ec2:instance,lambda,kms,dynamodb,organizations"

  selected_modules     = ["aws"]
  enable_analysis_jobs = true

  # Use existing VPC
  create_vpc         = false
  vpc_id             = data.aws_vpc.existing.id
  private_subnet_ids = data.aws_subnets.private.ids
  public_subnet_ids  = data.aws_subnets.public.ids

  # Public access via ALB with HTTPS
  enable_public_access = true
  allowed_cidr_blocks  = ["10.0.0.0/8", "192.168.0.0/16"]
  certificate_arn      = data.aws_acm_certificate.wildcard.arn
  route53_zone_id      = data.aws_route53_zone.main.zone_id
  domain_name          = "cartography.example.com"

  # Observability
  enable_statsd            = true
  statsd_host              = "datadog-agent.monitoring.local"
  statsd_port              = 8125
  log_retention_days       = 90
  enable_cloudwatch_alarms = true
  alarm_sns_topic_arn      = aws_sns_topic.alerts.arn

  # Storage & Backup
  neo4j_volume_size     = 200
  enable_efs_backups    = true
  backup_retention_days = 60

  # Security
  kms_key_arn          = aws_kms_key.cartography.arn
  enable_vpc_flow_logs = true

  # Tags
  tags = {
    Team        = "Security"
    CostCenter  = "Security-123"
    Owner       = "security@example.com"
    Environment = "Production"
    Compliance  = "SOC2"
  }

  mandatory_tags = {
    Project     = "Cartography"
    ManagedBy   = "Terraform"
    Application = "blast-radius-analysis"
    DataClass   = "Internal"
    Backup      = "Required"
  }
}

# =============================================================================
# Variables
# =============================================================================

variable "neo4j_password" {
  type      = string
  sensitive = true
}

# =============================================================================
# Outputs
# =============================================================================

output "neo4j_ui_url" {
  description = "URL to access Neo4j Bloom UI"
  value       = module.cartography.neo4j_ui_url
}

output "neo4j_bolt_endpoint" {
  description = "Neo4j Bolt endpoint for applications"
  value       = module.cartography.neo4j_endpoint
}

output "dashboard_url" {
  description = "CloudWatch Dashboard URL"
  value       = "https://us-east-1.console.aws.amazon.com/cloudwatch/home?region=us-east-1#dashboards:name=${module.cartography.ecs_cluster_name}-dashboard"
}

output "trigger_manual_sync" {
  description = "Command to trigger manual Cartography sync"
  value       = module.cartography.quick_start_commands.trigger_sync
}

output "view_logs" {
  description = "Command to view Cartography logs"
  value       = module.cartography.quick_start_commands.view_logs
}

output "blast_radius_query" {
  description = "Example Cypher query for blast radius analysis"
  value       = module.cartography.example_cypher_queries.blast_radius_basic
}

output "stackset_info" {
  description = "StackSet deployment info"
  value = {
    stackset_id  = module.cartography.stackset_id
    role_name    = module.cartography.member_account_role_name
    role_pattern = module.cartography.member_account_role_arn_pattern
  }
}
