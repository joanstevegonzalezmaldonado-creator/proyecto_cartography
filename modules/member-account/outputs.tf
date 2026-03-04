# =============================================================================
# Member Account Module - Outputs
# =============================================================================

output "stackset_id" {
  description = "ID of the CloudFormation StackSet"
  value       = aws_cloudformation_stack_set.cartography_role.id
}

output "stackset_arn" {
  description = "ARN of the CloudFormation StackSet"
  value       = aws_cloudformation_stack_set.cartography_role.arn
}

output "role_name" {
  description = "Name of the IAM role deployed to member accounts"
  value       = local.role_name
}

output "role_arn_pattern" {
  description = "ARN pattern for member account roles"
  value       = "arn:aws:iam::*:role/${local.role_name}"
}

output "stackset_admin_role_arn" {
  description = "ARN of the StackSet administration role"
  value       = aws_iam_role.stackset_admin.arn
}
