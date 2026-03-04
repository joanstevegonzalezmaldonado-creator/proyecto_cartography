# =============================================================================
# Management Account Module - EventBridge (Scheduled Tasks)
# =============================================================================

# -----------------------------------------------------------------------------
# EventBridge Rule - Cartography Sync Schedule
# -----------------------------------------------------------------------------

resource "aws_cloudwatch_event_rule" "cartography_sync" {
  name                = "${local.name_prefix}-cartography-sync"
  description         = "Scheduled trigger for Cartography AWS sync"
  schedule_expression = var.schedule_expression

  tags = var.tags
}

resource "aws_cloudwatch_event_target" "cartography_sync" {
  rule      = aws_cloudwatch_event_rule.cartography_sync.name
  target_id = "cartography-sync"
  arn       = aws_ecs_cluster.main.arn
  role_arn  = aws_iam_role.eventbridge.arn

  ecs_target {
    task_definition_arn = aws_ecs_task_definition.cartography.arn
    task_count          = 1
    launch_type         = "FARGATE"

    network_configuration {
      subnets          = local.private_subnet_ids
      security_groups  = [aws_security_group.cartography.id]
      assign_public_ip = false
    }
  }

  retry_policy {
    maximum_event_age_in_seconds = 3600
    maximum_retry_attempts       = 2
  }
}

# -----------------------------------------------------------------------------
# EventBridge Rule - Cartography Rules Analysis (after sync)
# -----------------------------------------------------------------------------

resource "aws_cloudwatch_event_rule" "cartography_rules" {
  count = var.enable_analysis_jobs ? 1 : 0

  name        = "${local.name_prefix}-cartography-rules"
  description = "Trigger Cartography security rules after sync completes"

  # Trigger when Cartography sync task completes successfully
  event_pattern = jsonencode({
    source      = ["aws.ecs"]
    detail-type = ["ECS Task State Change"]
    detail = {
      clusterArn = [aws_ecs_cluster.main.arn]
      taskDefinitionArn = [{
        prefix = replace(aws_ecs_task_definition.cartography.arn, "/:\\d+$/", "")
      }]
      lastStatus    = ["STOPPED"]
      stoppedReason = ["Essential container in task exited"]
      containers = {
        exitCode = [0]
      }
    }
  })

  tags = var.tags
}

resource "aws_cloudwatch_event_target" "cartography_rules" {
  count = var.enable_analysis_jobs ? 1 : 0

  rule      = aws_cloudwatch_event_rule.cartography_rules[0].name
  target_id = "cartography-rules"
  arn       = aws_ecs_cluster.main.arn
  role_arn  = aws_iam_role.eventbridge.arn

  ecs_target {
    task_definition_arn = aws_ecs_task_definition.cartography_rules[0].arn
    task_count          = 1
    launch_type         = "FARGATE"

    network_configuration {
      subnets          = local.private_subnet_ids
      security_groups  = [aws_security_group.cartography.id]
      assign_public_ip = false
    }
  }
}

# -----------------------------------------------------------------------------
# EventBridge Rule - Blast Radius Analysis (after rules complete)
# -----------------------------------------------------------------------------

resource "aws_cloudwatch_event_rule" "blast_radius_analysis" {
  count = var.enable_analysis_jobs ? 1 : 0

  name        = "${local.name_prefix}-blast-radius"
  description = "Trigger Blast Radius analysis after security rules complete"

  # Trigger when Cartography rules task completes successfully
  event_pattern = jsonencode({
    source      = ["aws.ecs"]
    detail-type = ["ECS Task State Change"]
    detail = {
      clusterArn = [aws_ecs_cluster.main.arn]
      taskDefinitionArn = [{
        prefix = replace(aws_ecs_task_definition.cartography_rules[0].arn, "/:\\d+$/", "")
      }]
      lastStatus    = ["STOPPED"]
      stoppedReason = ["Essential container in task exited"]
      containers = {
        exitCode = [0]
      }
    }
  })

  tags = var.tags
}

resource "aws_cloudwatch_event_target" "blast_radius_analysis" {
  count = var.enable_analysis_jobs ? 1 : 0

  rule      = aws_cloudwatch_event_rule.blast_radius_analysis[0].name
  target_id = "blast-radius-analysis"
  arn       = aws_ecs_cluster.main.arn
  role_arn  = aws_iam_role.eventbridge.arn

  ecs_target {
    task_definition_arn = aws_ecs_task_definition.blast_radius_analysis[0].arn
    task_count          = 1
    launch_type         = "FARGATE"

    network_configuration {
      subnets          = local.private_subnet_ids
      security_groups  = [aws_security_group.cartography.id]
      assign_public_ip = false
    }
  }
}

# -----------------------------------------------------------------------------
# CloudWatch Alarms
# -----------------------------------------------------------------------------

resource "aws_cloudwatch_metric_alarm" "cartography_sync_failures" {
  count = var.enable_cloudwatch_alarms ? 1 : 0

  alarm_name          = "${local.name_prefix}-cartography-sync-failures"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 1
  metric_name         = "FailedTasks"
  namespace           = "ECS/ContainerInsights"
  period              = 3600
  statistic           = "Sum"
  threshold           = 0
  alarm_description   = "Cartography sync task failed"

  dimensions = {
    ClusterName = aws_ecs_cluster.main.name
    ServiceName = "cartography"
  }

  alarm_actions = var.alarm_sns_topic_arn != "" ? [var.alarm_sns_topic_arn] : []
  ok_actions    = var.alarm_sns_topic_arn != "" ? [var.alarm_sns_topic_arn] : []

  tags = var.tags
}

resource "aws_cloudwatch_metric_alarm" "neo4j_cpu_high" {
  count = var.enable_cloudwatch_alarms ? 1 : 0

  alarm_name          = "${local.name_prefix}-neo4j-cpu-high"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 2
  metric_name         = "CpuUtilized"
  namespace           = "ECS/ContainerInsights"
  period              = 300
  statistic           = "Average"
  threshold           = 80
  alarm_description   = "Neo4j CPU utilization is high"

  dimensions = {
    ClusterName = aws_ecs_cluster.main.name
    ServiceName = aws_ecs_service.neo4j.name
  }

  alarm_actions = var.alarm_sns_topic_arn != "" ? [var.alarm_sns_topic_arn] : []

  tags = var.tags
}

resource "aws_cloudwatch_metric_alarm" "neo4j_memory_high" {
  count = var.enable_cloudwatch_alarms ? 1 : 0

  alarm_name          = "${local.name_prefix}-neo4j-memory-high"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 2
  metric_name         = "MemoryUtilized"
  namespace           = "ECS/ContainerInsights"
  period              = 300
  statistic           = "Average"
  threshold           = 80
  alarm_description   = "Neo4j memory utilization is high"

  dimensions = {
    ClusterName = aws_ecs_cluster.main.name
    ServiceName = aws_ecs_service.neo4j.name
  }

  alarm_actions = var.alarm_sns_topic_arn != "" ? [var.alarm_sns_topic_arn] : []

  tags = var.tags
}

# -----------------------------------------------------------------------------
# CloudWatch Dashboard
# -----------------------------------------------------------------------------

resource "aws_cloudwatch_dashboard" "cartography" {
  dashboard_name = "${local.name_prefix}-dashboard"

  dashboard_body = jsonencode({
    widgets = [
      {
        type   = "text"
        x      = 0
        y      = 0
        width  = 24
        height = 1
        properties = {
          markdown = "# Cartography Blast Radius Analysis Dashboard"
        }
      },
      {
        type   = "metric"
        x      = 0
        y      = 1
        width  = 12
        height = 6
        properties = {
          title  = "Neo4j CPU & Memory"
          region = local.region
          metrics = [
            ["ECS/ContainerInsights", "CpuUtilized", "ClusterName", aws_ecs_cluster.main.name, "ServiceName", aws_ecs_service.neo4j.name],
            [".", "MemoryUtilized", ".", ".", ".", "."]
          ]
          period = 300
          stat   = "Average"
        }
      },
      {
        type   = "metric"
        x      = 12
        y      = 1
        width  = 12
        height = 6
        properties = {
          title  = "Cartography Task Executions"
          region = local.region
          metrics = [
            ["ECS/ContainerInsights", "TaskCount", "ClusterName", aws_ecs_cluster.main.name, "TaskDefinitionFamily", "${local.name_prefix}-cartography"]
          ]
          period = 3600
          stat   = "Sum"
        }
      },
      {
        type   = "log"
        x      = 0
        y      = 7
        width  = 24
        height = 6
        properties = {
          title  = "Cartography Logs (Last Hour)"
          region = local.region
          query  = "SOURCE '${aws_cloudwatch_log_group.cartography.name}' | fields @timestamp, @message | sort @timestamp desc | limit 100"
        }
      }
    ]
  })
}
