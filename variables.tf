# =============================================================================
# Cartography Organization Deployment - Variables
# =============================================================================

# -----------------------------------------------------------------------------
# General Configuration
# -----------------------------------------------------------------------------

variable "project_name" {
  description = "Name of the project, used for resource naming"
  type        = string
  default     = "cartography"
}

variable "environment" {
  description = "Environment name (e.g., prod, staging, dev)"
  type        = string
  default     = "prod"
}

variable "region" {
  description = "AWS region for deployment"
  type        = string
  default     = "us-east-1"
}

# -----------------------------------------------------------------------------
# AWS Organization Configuration
# -----------------------------------------------------------------------------

variable "organization_id" {
  description = "AWS Organization ID (e.g., o-xxxxxxxxxx)"
  type        = string
}

variable "management_account_id" {
  description = "AWS Management (Payer) Account ID"
  type        = string
}

variable "target_organizational_units" {
  description = "List of OU IDs to deploy CartographyReadOnlyRole via StackSet. Use 'r-xxxx' for root."
  type        = list(string)
  default     = []
}

variable "excluded_accounts" {
  description = "List of account IDs to exclude from CartographyReadOnlyRole deployment"
  type        = list(string)
  default     = []
}

# -----------------------------------------------------------------------------
# Neo4j Configuration
# -----------------------------------------------------------------------------

variable "neo4j_password" {
  description = "Password for Neo4j database. Will be stored in Secrets Manager."
  type        = string
  sensitive   = true
}

variable "neo4j_version" {
  description = "Neo4j Docker image version"
  type        = string
  default     = "5.15.0-community"
}

variable "neo4j_memory_size" {
  description = "Memory size for Neo4j container (in MiB)"
  type        = number
  default     = 4096
}

variable "neo4j_cpu" {
  description = "CPU units for Neo4j container (1024 = 1 vCPU)"
  type        = number
  default     = 2048
}

variable "neo4j_heap_size" {
  description = "Neo4j heap size"
  type        = string
  default     = "2G"
}

variable "neo4j_pagecache_size" {
  description = "Neo4j page cache size"
  type        = string
  default     = "1G"
}

# -----------------------------------------------------------------------------
# Cartography Configuration
# -----------------------------------------------------------------------------

variable "cartography_version" {
  description = "Cartography Docker image version"
  type        = string
  default     = "latest"
}

variable "cartography_memory_size" {
  description = "Memory size for Cartography container (in MiB)"
  type        = number
  default     = 2048
}

variable "cartography_cpu" {
  description = "CPU units for Cartography container (1024 = 1 vCPU)"
  type        = number
  default     = 1024
}

variable "schedule_expression" {
  description = "Cron or rate expression for Cartography sync schedule"
  type        = string
  default     = "rate(6 hours)"
}

variable "aws_requested_syncs" {
  description = "Comma-separated list of AWS resources to sync. Empty means all."
  type        = string
  default     = ""
}

variable "selected_modules" {
  description = "List of Cartography modules to enable (e.g., aws, github)"
  type        = list(string)
  default     = ["aws"]
}

variable "enable_analysis_jobs" {
  description = "Enable Cartography analysis jobs for blast radius calculation"
  type        = bool
  default     = true
}

# -----------------------------------------------------------------------------
# Networking Configuration
# -----------------------------------------------------------------------------

variable "create_vpc" {
  description = "Whether to create a new VPC or use an existing one"
  type        = bool
  default     = true
}

variable "vpc_id" {
  description = "Existing VPC ID (required if create_vpc = false)"
  type        = string
  default     = ""
}

variable "private_subnet_ids" {
  description = "Existing private subnet IDs (required if create_vpc = false)"
  type        = list(string)
  default     = []
}

variable "public_subnet_ids" {
  description = "Existing public subnet IDs (required if create_vpc = false)"
  type        = list(string)
  default     = []
}

variable "vpc_cidr" {
  description = "CIDR block for new VPC"
  type        = string
  default     = "10.0.0.0/16"
}

variable "availability_zones" {
  description = "List of availability zones to use"
  type        = list(string)
  default     = ["us-east-1a", "us-east-1b"]
}

# -----------------------------------------------------------------------------
# Access Configuration
# -----------------------------------------------------------------------------

variable "allowed_cidr_blocks" {
  description = "CIDR blocks allowed to access Neo4j UI"
  type        = list(string)
  default     = []
}

variable "enable_public_access" {
  description = "Enable public access to Neo4j UI via ALB"
  type        = bool
  default     = false
}

variable "certificate_arn" {
  description = "ACM certificate ARN for HTTPS (required if enable_public_access = true)"
  type        = string
  default     = ""
}

variable "route53_zone_id" {
  description = "Route53 hosted zone ID for DNS record"
  type        = string
  default     = ""
}

variable "domain_name" {
  description = "Domain name for Cartography Neo4j UI"
  type        = string
  default     = ""
}

# -----------------------------------------------------------------------------
# Observability Configuration
# -----------------------------------------------------------------------------

variable "enable_statsd" {
  description = "Enable StatsD metrics for Cartography"
  type        = bool
  default     = false
}

variable "statsd_host" {
  description = "StatsD host address"
  type        = string
  default     = "127.0.0.1"
}

variable "statsd_port" {
  description = "StatsD port"
  type        = number
  default     = 8125
}

variable "log_retention_days" {
  description = "CloudWatch Logs retention period in days"
  type        = number
  default     = 30
}

variable "enable_cloudwatch_alarms" {
  description = "Enable CloudWatch alarms for Cartography sync failures"
  type        = bool
  default     = true
}

variable "alarm_sns_topic_arn" {
  description = "SNS topic ARN for CloudWatch alarms"
  type        = string
  default     = ""
}

# -----------------------------------------------------------------------------
# Storage Configuration
# -----------------------------------------------------------------------------

variable "neo4j_volume_size" {
  description = "EFS volume size hint for Neo4j data"
  type        = number
  default     = 100
}

variable "enable_efs_backups" {
  description = "Enable AWS Backup for Neo4j EFS volume"
  type        = bool
  default     = true
}

variable "backup_retention_days" {
  description = "Number of days to retain EFS backups"
  type        = number
  default     = 30
}

# -----------------------------------------------------------------------------
# Security Configuration
# -----------------------------------------------------------------------------

variable "kms_key_arn" {
  description = "Custom KMS key ARN for encryption. If empty, AWS managed keys are used."
  type        = string
  default     = ""
}

variable "enable_vpc_flow_logs" {
  description = "Enable VPC Flow Logs"
  type        = bool
  default     = true
}

# -----------------------------------------------------------------------------
# Tags
# -----------------------------------------------------------------------------

variable "tags" {
  description = "Additional tags to apply to all resources"
  type        = map(string)
  default     = {}
}

variable "mandatory_tags" {
  description = "Mandatory company tags"
  type        = map(string)
  default = {
    Project     = "Cartography"
    ManagedBy   = "Terraform"
    Application = "blast-radius-analysis"
  }
}
