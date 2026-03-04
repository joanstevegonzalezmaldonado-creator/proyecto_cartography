# =============================================================================
# Cartography Organization Deployment - Outputs
# =============================================================================

# -----------------------------------------------------------------------------
# ECS Cluster
# -----------------------------------------------------------------------------

output "ecs_cluster_arn" {
  description = "ARN of the ECS cluster"
  value       = module.management_account.ecs_cluster_arn
}

output "ecs_cluster_name" {
  description = "Name of the ECS cluster"
  value       = module.management_account.ecs_cluster_name
}

# -----------------------------------------------------------------------------
# Neo4j
# -----------------------------------------------------------------------------

output "neo4j_endpoint" {
  description = "Neo4j Bolt endpoint URL"
  value       = module.management_account.neo4j_endpoint
}

output "neo4j_ui_url" {
  description = "Neo4j Browser UI URL"
  value       = module.management_account.neo4j_ui_url
}

output "neo4j_service_arn" {
  description = "ARN of the Neo4j ECS service"
  value       = module.management_account.neo4j_service_arn
}

# -----------------------------------------------------------------------------
# Cartography
# -----------------------------------------------------------------------------

output "cartography_task_definition_arn" {
  description = "ARN of the Cartography task definition"
  value       = module.management_account.cartography_task_definition_arn
}

output "cartography_task_role_arn" {
  description = "ARN of the Cartography task IAM role"
  value       = module.management_account.cartography_task_role_arn
}

output "cartography_schedule_rule_arn" {
  description = "ARN of the EventBridge rule for scheduled Cartography runs"
  value       = module.management_account.cartography_schedule_rule_arn
}

# -----------------------------------------------------------------------------
# IAM Roles
# -----------------------------------------------------------------------------

output "member_account_role_name" {
  description = "Name of the IAM role deployed to member accounts"
  value       = module.member_accounts.role_name
}

output "member_account_role_arn_pattern" {
  description = "ARN pattern for member account roles"
  value       = module.member_accounts.role_arn_pattern
}

output "stackset_id" {
  description = "ID of the CloudFormation StackSet for member accounts"
  value       = module.member_accounts.stackset_id
}

# -----------------------------------------------------------------------------
# Networking
# -----------------------------------------------------------------------------

output "vpc_id" {
  description = "VPC ID"
  value       = module.management_account.vpc_id
}

output "private_subnet_ids" {
  description = "Private subnet IDs"
  value       = module.management_account.private_subnet_ids
}

output "security_group_neo4j_id" {
  description = "Security group ID for Neo4j"
  value       = module.management_account.security_group_neo4j_id
}

# -----------------------------------------------------------------------------
# Secrets
# -----------------------------------------------------------------------------

output "neo4j_password_secret_arn" {
  description = "ARN of the Secrets Manager secret containing Neo4j password"
  value       = module.management_account.neo4j_password_secret_arn
}

# -----------------------------------------------------------------------------
# CloudWatch
# -----------------------------------------------------------------------------

output "cartography_log_group" {
  description = "CloudWatch Log Group for Cartography logs"
  value       = module.management_account.cartography_log_group
}

output "neo4j_log_group" {
  description = "CloudWatch Log Group for Neo4j logs"
  value       = module.management_account.neo4j_log_group
}

# -----------------------------------------------------------------------------
# Quick Start Commands
# -----------------------------------------------------------------------------

output "quick_start_commands" {
  description = "Commands to interact with the Cartography deployment"
  value = {
    trigger_sync = "aws ecs run-task --cluster ${module.management_account.ecs_cluster_name} --task-definition ${module.management_account.cartography_task_definition_arn} --launch-type FARGATE --network-configuration 'awsvpcConfiguration={subnets=[${join(",", module.management_account.private_subnet_ids)}],securityGroups=[${module.management_account.security_group_cartography_id}]}'"
    view_logs    = "aws logs tail ${module.management_account.cartography_log_group} --follow"
    neo4j_ui     = module.management_account.neo4j_ui_url
  }
}

# -----------------------------------------------------------------------------
# Blast Radius Queries
# -----------------------------------------------------------------------------

output "example_cypher_queries" {
  description = "Example Cypher queries for blast radius analysis"
  value = {
    blast_radius_basic = <<-EOQ
      MATCH p = shortestPath(
        (r:AWSRole {name:'YOUR_ROLE_NAME'})-[:ASSUMES_ROLE|CAN_READ*..4]->(target)
      ) 
      RETURN p
    EOQ

    reachable_resources_by_type = <<-EOQ
      MATCH (r:AWSRole {name:'YOUR_ROLE_NAME'})-[:ASSUMES_ROLE|CAN_READ|CAN_INVOKE|CAN_DECRYPT*..4]->(target)
      RETURN labels(target) as type, count(*) as count
      ORDER BY count DESC
    EOQ

    sensitive_s3_buckets = <<-EOQ
      MATCH p = (r:AWSRole)-[:ASSUMES_ROLE|CAN_READ*..3]->(b:S3Bucket)
      WHERE b.name CONTAINS 'pii' OR b.name CONTAINS 'backup' OR b.name CONTAINS 'financial'
      RETURN p
    EOQ

    privilege_escalation = <<-EOQ
      MATCH (r:AWSRole)-[:STS_ASSUME_ROLE_ALLOW]->(admin:AWSRole)
      WHERE admin.is_admin = true
      RETURN r.name as compromised_role, admin.name as escalated_to
    EOQ

    cross_account_access = <<-EOQ
      MATCH (r:AWSRole)-[:STS_ASSUME_ROLE_ALLOW]->(target:AWSRole)
      WHERE r.account_id <> target.account_id
      RETURN r.arn as source, target.arn as target_role, target.account_id as target_account
    EOQ
  }
}
