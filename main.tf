# =============================================================================
# Cartography Organization Deployment - Main Module
# 
# This module deploys Cartography across an AWS Organization for
# IAM Blast Radius analysis and security visualization.
#
# Architecture:
# - Management Account: Neo4j (Fargate) + Cartography (Fargate scheduled task)
# - Member Accounts: CartographyReadOnlyRole via CloudFormation StackSet
# =============================================================================

terraform {
  required_version = ">= 1.5.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 5.0.0"
    }
    random = {
      source  = "hashicorp/random"
      version = ">= 3.0.0"
    }
  }
}

# =============================================================================
# Provider Configuration
# =============================================================================

provider "aws" {
  region = var.region

  default_tags {
    tags = merge(var.mandatory_tags, var.tags, {
      Environment = var.environment
      Region      = var.region
    })
  }
}

# =============================================================================
# Data Sources
# =============================================================================

data "aws_caller_identity" "current" {}

data "aws_region" "current" {}

data "aws_organizations_organization" "current" {
  count = var.organization_id != "" ? 0 : 1
}

locals {
  account_id      = data.aws_caller_identity.current.account_id
  region          = var.region
  organization_id = var.organization_id != "" ? var.organization_id : try(data.aws_organizations_organization.current[0].id, "")

  name_prefix = "${var.project_name}-${var.environment}"

  common_tags = merge(var.mandatory_tags, var.tags, {
    Project     = var.project_name
    Environment = var.environment
    ManagedBy   = "Terraform"
  })
}

# =============================================================================
# Management Account Infrastructure
# =============================================================================

module "management_account" {
  source = "./modules/management-account"

  project_name = var.project_name
  environment  = var.environment
  region       = var.region

  # Organization
  organization_id       = local.organization_id
  management_account_id = var.management_account_id

  # Neo4j
  neo4j_password       = var.neo4j_password
  neo4j_version        = var.neo4j_version
  neo4j_memory_size    = var.neo4j_memory_size
  neo4j_cpu            = var.neo4j_cpu
  neo4j_heap_size      = var.neo4j_heap_size
  neo4j_pagecache_size = var.neo4j_pagecache_size

  # Cartography
  cartography_version     = var.cartography_version
  cartography_memory_size = var.cartography_memory_size
  cartography_cpu         = var.cartography_cpu
  schedule_expression     = var.schedule_expression
  aws_requested_syncs     = var.aws_requested_syncs
  selected_modules        = var.selected_modules
  enable_analysis_jobs    = var.enable_analysis_jobs

  # Networking
  create_vpc         = var.create_vpc
  vpc_id             = var.vpc_id
  private_subnet_ids = var.private_subnet_ids
  public_subnet_ids  = var.public_subnet_ids
  vpc_cidr           = var.vpc_cidr
  availability_zones = var.availability_zones

  # Access
  allowed_cidr_blocks  = var.allowed_cidr_blocks
  enable_public_access = var.enable_public_access
  certificate_arn      = var.certificate_arn
  route53_zone_id      = var.route53_zone_id
  domain_name          = var.domain_name

  # Observability
  enable_statsd            = var.enable_statsd
  statsd_host              = var.statsd_host
  statsd_port              = var.statsd_port
  log_retention_days       = var.log_retention_days
  enable_cloudwatch_alarms = var.enable_cloudwatch_alarms
  alarm_sns_topic_arn      = var.alarm_sns_topic_arn

  # Storage
  neo4j_volume_size     = var.neo4j_volume_size
  enable_efs_backups    = var.enable_efs_backups
  backup_retention_days = var.backup_retention_days

  # Security
  kms_key_arn          = var.kms_key_arn
  enable_vpc_flow_logs = var.enable_vpc_flow_logs

  tags = local.common_tags
}

# =============================================================================
# Member Account Roles via StackSet
# =============================================================================

module "member_accounts" {
  source = "./modules/member-account"

  project_name = var.project_name
  environment  = var.environment

  organization_id             = local.organization_id
  management_account_id       = var.management_account_id
  cartography_role_arn        = module.management_account.cartography_task_role_arn
  target_organizational_units = var.target_organizational_units
  excluded_accounts           = var.excluded_accounts

  tags = local.common_tags

  depends_on = [module.management_account]
}

# =============================================================================
# Security Rules Deployment (Optional)
# =============================================================================

resource "null_resource" "initial_sync" {
  count = var.enable_analysis_jobs ? 1 : 0

  triggers = {
    cluster_arn = module.management_account.ecs_cluster_arn
  }

  provisioner "local-exec" {
    command = <<-EOT
      echo "Cartography deployment complete!"
      echo "Neo4j UI: ${module.management_account.neo4j_endpoint}"
      echo "First sync will run according to schedule: ${var.schedule_expression}"
      echo ""
      echo "To trigger an immediate sync, run:"
      echo "aws ecs run-task --cluster ${module.management_account.ecs_cluster_name} --task-definition ${module.management_account.cartography_task_definition_arn}"
    EOT
  }
}
