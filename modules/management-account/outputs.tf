# =============================================================================
# Management Account Module - Outputs
# =============================================================================

# -----------------------------------------------------------------------------
# ECS
# -----------------------------------------------------------------------------

output "ecs_cluster_arn" {
  description = "ARN of the ECS cluster"
  value       = aws_ecs_cluster.main.arn
}

output "ecs_cluster_name" {
  description = "Name of the ECS cluster"
  value       = aws_ecs_cluster.main.name
}

# -----------------------------------------------------------------------------
# Neo4j
# -----------------------------------------------------------------------------

output "neo4j_endpoint" {
  description = "Neo4j Bolt endpoint (internal)"
  value       = "bolt://neo4j.${aws_service_discovery_private_dns_namespace.main.name}:7687"
}

output "neo4j_ui_url" {
  description = "Neo4j Browser UI URL"
  value       = var.enable_public_access && var.domain_name != "" ? "https://${var.domain_name}" : (var.enable_public_access ? "https://${aws_lb.neo4j[0].dns_name}" : "Internal only - use VPN or bastion")
}

output "neo4j_service_arn" {
  description = "ARN of the Neo4j ECS service"
  value       = aws_ecs_service.neo4j.id
}

output "neo4j_password_secret_arn" {
  description = "ARN of the Neo4j password secret"
  value       = aws_secretsmanager_secret.neo4j_password.arn
}

# -----------------------------------------------------------------------------
# Cartography
# -----------------------------------------------------------------------------

output "cartography_task_definition_arn" {
  description = "ARN of the Cartography task definition"
  value       = aws_ecs_task_definition.cartography.arn
}

output "cartography_task_role_arn" {
  description = "ARN of the Cartography task role"
  value       = aws_iam_role.cartography_task.arn
}

output "cartography_schedule_rule_arn" {
  description = "ARN of the EventBridge schedule rule"
  value       = aws_cloudwatch_event_rule.cartography_sync.arn
}

# -----------------------------------------------------------------------------
# Networking
# -----------------------------------------------------------------------------

output "vpc_id" {
  description = "VPC ID"
  value       = local.vpc_id
}

output "private_subnet_ids" {
  description = "Private subnet IDs"
  value       = local.private_subnet_ids
}

output "public_subnet_ids" {
  description = "Public subnet IDs"
  value       = local.public_subnet_ids
}

output "security_group_neo4j_id" {
  description = "Security group ID for Neo4j"
  value       = aws_security_group.neo4j.id
}

output "security_group_cartography_id" {
  description = "Security group ID for Cartography"
  value       = aws_security_group.cartography.id
}

# -----------------------------------------------------------------------------
# CloudWatch
# -----------------------------------------------------------------------------

output "cartography_log_group" {
  description = "CloudWatch Log Group for Cartography"
  value       = aws_cloudwatch_log_group.cartography.name
}

output "neo4j_log_group" {
  description = "CloudWatch Log Group for Neo4j"
  value       = aws_cloudwatch_log_group.neo4j.name
}

output "dashboard_url" {
  description = "URL to CloudWatch dashboard"
  value       = "https://${local.region}.console.aws.amazon.com/cloudwatch/home?region=${local.region}#dashboards:name=${aws_cloudwatch_dashboard.cartography.dashboard_name}"
}

# -----------------------------------------------------------------------------
# Service Discovery
# -----------------------------------------------------------------------------

output "service_discovery_namespace" {
  description = "Service discovery namespace"
  value       = aws_service_discovery_private_dns_namespace.main.name
}
