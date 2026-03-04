# =============================================================================
# Management Account Module - IAM Roles
# =============================================================================

# -----------------------------------------------------------------------------
# ECS Execution Role (used by ECS to pull images, write logs)
# -----------------------------------------------------------------------------

resource "aws_iam_role" "ecs_execution" {
  name = "${local.name_prefix}-ecs-execution-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action = "sts:AssumeRole"
        Effect = "Allow"
        Principal = {
          Service = "ecs-tasks.amazonaws.com"
        }
      }
    ]
  })

  tags = var.tags
}

resource "aws_iam_role_policy_attachment" "ecs_execution" {
  role       = aws_iam_role.ecs_execution.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AmazonECSTaskExecutionRolePolicy"
}

resource "aws_iam_role_policy" "ecs_execution_secrets" {
  name = "secrets-access"
  role = aws_iam_role.ecs_execution.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "secretsmanager:GetSecretValue"
        ]
        Resource = [
          aws_secretsmanager_secret.neo4j_password.arn,
          aws_secretsmanager_secret.neo4j_auth.arn
        ]
      },
      {
        Effect = "Allow"
        Action = [
          "ssm:GetParameters"
        ]
        Resource = [
          aws_ssm_parameter.aws_config.arn
        ]
      }
    ]
  })
}

# -----------------------------------------------------------------------------
# Cartography Task Role (permissions for Cartography to scan AWS)
# -----------------------------------------------------------------------------

resource "aws_iam_role" "cartography_task" {
  name = "${local.name_prefix}-cartography-task-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action = "sts:AssumeRole"
        Effect = "Allow"
        Principal = {
          Service = "ecs-tasks.amazonaws.com"
        }
      }
    ]
  })

  tags = var.tags
}

# Allow ECS Exec for debugging
resource "aws_iam_role_policy" "cartography_ecs_exec" {
  name = "ecs-exec"
  role = aws_iam_role.cartography_task.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "ssmmessages:CreateControlChannel",
          "ssmmessages:CreateDataChannel",
          "ssmmessages:OpenControlChannel",
          "ssmmessages:OpenDataChannel"
        ]
        Resource = "*"
      }
    ]
  })
}

# Read-only access to management account
resource "aws_iam_role_policy_attachment" "cartography_readonly" {
  role       = aws_iam_role.cartography_task.name
  policy_arn = "arn:aws:iam::aws:policy/ReadOnlyAccess"
}

# SecurityAudit for additional security-related permissions
resource "aws_iam_role_policy_attachment" "cartography_security_audit" {
  role       = aws_iam_role.cartography_task.name
  policy_arn = "arn:aws:iam::aws:policy/SecurityAudit"
}

# Permission to assume roles in member accounts
resource "aws_iam_role_policy" "cartography_assume_role" {
  name = "assume-member-account-roles"
  role = aws_iam_role.cartography_task.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = "sts:AssumeRole"
        Resource = [
          "arn:aws:iam::*:role/CartographyReadOnlyRole"
        ]
        Condition = {
          StringEquals = {
            "aws:PrincipalOrgID" = var.organization_id
          }
        }
      }
    ]
  })
}

# Permission to list organization accounts
resource "aws_iam_role_policy" "cartography_organizations" {
  name = "organizations-list"
  role = aws_iam_role.cartography_task.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "organizations:ListAccounts",
          "organizations:ListAccountsForParent",
          "organizations:DescribeAccount",
          "organizations:DescribeOrganization",
          "organizations:ListOrganizationalUnitsForParent",
          "organizations:ListRoots"
        ]
        Resource = "*"
      }
    ]
  })
}

# Additional permissions for specific Cartography intel modules
resource "aws_iam_role_policy" "cartography_additional" {
  name = "additional-permissions"
  role = aws_iam_role.cartography_task.id

  policy = jsonencode({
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
      # Config
      {
        Effect = "Allow"
        Action = [
          "config:DescribeConfigRules",
          "config:DescribeComplianceByConfigRule"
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
      }
    ]
  })
}

# -----------------------------------------------------------------------------
# EventBridge Role (for scheduled task execution)
# -----------------------------------------------------------------------------

resource "aws_iam_role" "eventbridge" {
  name = "${local.name_prefix}-eventbridge-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action = "sts:AssumeRole"
        Effect = "Allow"
        Principal = {
          Service = "events.amazonaws.com"
        }
      }
    ]
  })

  tags = var.tags
}

resource "aws_iam_role_policy" "eventbridge" {
  name = "run-ecs-task"
  role = aws_iam_role.eventbridge.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = "ecs:RunTask"
        Resource = concat(
          [
            aws_ecs_task_definition.cartography.arn,
            "${replace(aws_ecs_task_definition.cartography.arn, "/:\\d+$/", ":*")}"
          ],
          # Include analysis tasks when enabled
          var.enable_analysis_jobs ? [
            aws_ecs_task_definition.cartography_rules[0].arn,
            "${replace(aws_ecs_task_definition.cartography_rules[0].arn, "/:\\d+$/", ":*")}",
            aws_ecs_task_definition.blast_radius_analysis[0].arn,
            "${replace(aws_ecs_task_definition.blast_radius_analysis[0].arn, "/:\\d+$/", ":*")}"
          ] : []
        )
        Condition = {
          ArnLike = {
            "ecs:cluster" = aws_ecs_cluster.main.arn
          }
        }
      },
      {
        Effect = "Allow"
        Action = "iam:PassRole"
        Resource = [
          aws_iam_role.ecs_execution.arn,
          aws_iam_role.cartography_task.arn
        ]
      }
    ]
  })
}
