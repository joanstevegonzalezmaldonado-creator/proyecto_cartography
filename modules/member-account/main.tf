# =============================================================================
# Member Account Module - StackSet Deployment
#
# This module deploys CartographyReadOnlyRole to all member accounts
# via CloudFormation StackSets.
# =============================================================================

terraform {
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 5.0.0"
    }
  }
}

locals {
  name_prefix = "${var.project_name}-${var.environment}"
  role_name   = "CartographyReadOnlyRole"
}

# -----------------------------------------------------------------------------
# StackSet Administration Role (in management account)
# -----------------------------------------------------------------------------

resource "aws_iam_role" "stackset_admin" {
  name = "${local.name_prefix}-stackset-admin"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action = "sts:AssumeRole"
        Effect = "Allow"
        Principal = {
          Service = "cloudformation.amazonaws.com"
        }
      }
    ]
  })

  tags = var.tags
}

resource "aws_iam_role_policy_attachment" "stackset_admin" {
  role       = aws_iam_role.stackset_admin.name
  policy_arn = "arn:aws:iam::aws:policy/AWSCloudFormationFullAccess"
}

resource "aws_iam_role_policy" "stackset_admin_assume" {
  name = "assume-execution-role"
  role = aws_iam_role.stackset_admin.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect   = "Allow"
        Action   = "sts:AssumeRole"
        Resource = "arn:aws:iam::*:role/AWSCloudFormationStackSetExecutionRole"
      }
    ]
  })
}

# -----------------------------------------------------------------------------
# CloudFormation StackSet
# -----------------------------------------------------------------------------

resource "aws_cloudformation_stack_set" "cartography_role" {
  name             = "${local.name_prefix}-cartography-readonly-role"
  description      = "Deploys CartographyReadOnlyRole to member accounts for blast radius analysis"
  permission_model = "SERVICE_MANAGED"

  auto_deployment {
    enabled                          = true
    retain_stacks_on_account_removal = false
  }

  capabilities = ["CAPABILITY_NAMED_IAM"]

  template_body = jsonencode({
    AWSTemplateFormatVersion = "2010-09-09"
    Description              = "CartographyReadOnlyRole for cross-account AWS asset scanning"

    Parameters = {
      ManagementAccountId = {
        Type        = "String"
        Description = "AWS Account ID of the management account running Cartography"
      }
      OrganizationId = {
        Type        = "String"
        Description = "AWS Organization ID"
      }
      CartographyRoleArn = {
        Type        = "String"
        Description = "ARN of the Cartography task role in management account"
      }
    }

    Resources = {
      CartographyReadOnlyRole = {
        Type = "AWS::IAM::Role"
        Properties = {
          RoleName    = local.role_name
          Description = "Allows Cartography in management account to scan this account"

          AssumeRolePolicyDocument = {
            Version = "2012-10-17"
            Statement = [
              {
                Effect = "Allow"
                Principal = {
                  AWS = { Ref = "CartographyRoleArn" }
                }
                Action = "sts:AssumeRole"
                Condition = {
                  StringEquals = {
                    "aws:PrincipalOrgID" = { Ref = "OrganizationId" }
                  }
                }
              }
            ]
          }

          ManagedPolicyArns = [
            "arn:aws:iam::aws:policy/ReadOnlyAccess",
            "arn:aws:iam::aws:policy/SecurityAudit"
          ]

          Policies = [
            {
              PolicyName = "CartographyAdditionalPermissions"
              PolicyDocument = {
                Version = "2012-10-17"
                Statement = [
                  # GuardDuty
                  {
                    Effect = "Allow"
                    Action = [
                      "guardduty:ListDetectors",
                      "guardduty:GetDetector",
                      "guardduty:ListFindings",
                      "guardduty:GetFindings"
                    ]
                    Resource = "*"
                  },
                  # Inspector
                  {
                    Effect = "Allow"
                    Action = [
                      "inspector2:ListFindings",
                      "inspector2:ListCoverage"
                    ]
                    Resource = "*"
                  },
                  # Security Hub
                  {
                    Effect = "Allow"
                    Action = [
                      "securityhub:GetFindings",
                      "securityhub:DescribeHub"
                    ]
                    Resource = "*"
                  },
                  # Access Analyzer
                  {
                    Effect = "Allow"
                    Action = [
                      "access-analyzer:ListAnalyzers",
                      "access-analyzer:ListFindings"
                    ]
                    Resource = "*"
                  },
                  # Config
                  {
                    Effect = "Allow"
                    Action = [
                      "config:DescribeConfigRules",
                      "config:DescribeComplianceByConfigRule"
                    ]
                    Resource = "*"
                  }
                ]
              }
            }
          ]

          Tags = [
            {
              Key   = "Project"
              Value = var.project_name
            },
            {
              Key   = "ManagedBy"
              Value = "CloudFormation StackSet"
            },
            {
              Key   = "Purpose"
              Value = "Cartography Blast Radius Analysis"
            }
          ]
        }
      }
    }

    Outputs = {
      RoleArn = {
        Description = "ARN of the CartographyReadOnlyRole"
        Value       = { "Fn::GetAtt" = ["CartographyReadOnlyRole", "Arn"] }
      }
    }
  })

  parameters = {
    ManagementAccountId = var.management_account_id
    OrganizationId      = var.organization_id
    CartographyRoleArn  = var.cartography_role_arn
  }

  operation_preferences {
    failure_tolerance_percentage = 10
    max_concurrent_percentage    = 100
  }

  lifecycle {
    ignore_changes = [administration_role_arn]
  }

  tags = var.tags
}

# -----------------------------------------------------------------------------
# StackSet Instance (deploys to target OUs)
# -----------------------------------------------------------------------------

resource "aws_cloudformation_stack_set_instance" "cartography_role" {
  count = length(var.target_organizational_units) > 0 ? 1 : 0

  stack_set_name = aws_cloudformation_stack_set.cartography_role.name

  deployment_targets {
    organizational_unit_ids = var.target_organizational_units
    account_filter_type     = length(var.excluded_accounts) > 0 ? "DIFFERENCE" : null
    accounts                = length(var.excluded_accounts) > 0 ? var.excluded_accounts : null
  }

  operation_preferences {
    failure_tolerance_percentage = 10
    max_concurrent_percentage    = 100
  }
}
