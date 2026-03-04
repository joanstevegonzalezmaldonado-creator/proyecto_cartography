# =============================================================================
# Management Account Module - Variables
# =============================================================================

# -----------------------------------------------------------------------------
# General
# -----------------------------------------------------------------------------

variable "project_name" {
  type = string
}

variable "environment" {
  type = string
}

variable "region" {
  type = string
}

# -----------------------------------------------------------------------------
# Organization
# -----------------------------------------------------------------------------

variable "organization_id" {
  type = string
}

variable "management_account_id" {
  type = string
}

# -----------------------------------------------------------------------------
# Neo4j
# -----------------------------------------------------------------------------

variable "neo4j_password" {
  type      = string
  sensitive = true
}

variable "neo4j_version" {
  type = string
}

variable "neo4j_memory_size" {
  type = number
}

variable "neo4j_cpu" {
  type = number
}

variable "neo4j_heap_size" {
  type = string
}

variable "neo4j_pagecache_size" {
  type = string
}

# -----------------------------------------------------------------------------
# Cartography
# -----------------------------------------------------------------------------

variable "cartography_version" {
  type = string
}

variable "cartography_memory_size" {
  type = number
}

variable "cartography_cpu" {
  type = number
}

variable "schedule_expression" {
  type = string
}

variable "aws_requested_syncs" {
  type = string
}

variable "selected_modules" {
  type = list(string)
}

variable "enable_analysis_jobs" {
  type = bool
}

# -----------------------------------------------------------------------------
# Networking
# -----------------------------------------------------------------------------

variable "create_vpc" {
  type = bool
}

variable "vpc_id" {
  type = string
}

variable "private_subnet_ids" {
  type = list(string)
}

variable "public_subnet_ids" {
  type = list(string)
}

variable "vpc_cidr" {
  type = string
}

variable "availability_zones" {
  type = list(string)
}

# -----------------------------------------------------------------------------
# Access
# -----------------------------------------------------------------------------

variable "allowed_cidr_blocks" {
  type = list(string)
}

variable "enable_public_access" {
  type = bool
}

variable "certificate_arn" {
  type = string
}

variable "route53_zone_id" {
  type = string
}

variable "domain_name" {
  type = string
}

# -----------------------------------------------------------------------------
# Observability
# -----------------------------------------------------------------------------

variable "enable_statsd" {
  type = bool
}

variable "statsd_host" {
  type = string
}

variable "statsd_port" {
  type = number
}

variable "log_retention_days" {
  type = number
}

variable "enable_cloudwatch_alarms" {
  type = bool
}

variable "alarm_sns_topic_arn" {
  type = string
}

# -----------------------------------------------------------------------------
# Storage
# -----------------------------------------------------------------------------

variable "neo4j_volume_size" {
  type = number
}

variable "enable_efs_backups" {
  type = bool
}

variable "backup_retention_days" {
  type = number
}

# -----------------------------------------------------------------------------
# Security
# -----------------------------------------------------------------------------

variable "kms_key_arn" {
  type = string
}

variable "enable_vpc_flow_logs" {
  type = bool
}

# -----------------------------------------------------------------------------
# Tags
# -----------------------------------------------------------------------------

variable "tags" {
  type = map(string)
}
