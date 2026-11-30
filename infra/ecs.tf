# The ECR repo lives in the bootstrap stack, so look it up by name
data "aws_ecr_repository" "app" {
  name = "vuln-demo"
}

locals {
  image = "${data.aws_ecr_repository.app.repository_url}:${var.image_tag}"

  # Environment name => the target group it registers with
  environments = {
    staging = aws_lb_target_group.staging.arn
    prod    = aws_lb_target_group.prod.arn
  }
}

# ---------- Cluster: a logical group for your services ----------
resource "aws_ecs_cluster" "main" {
  name = "${var.project}-cluster"
}

# ---------- Logs: one log group per environment, kept 7 days ----------
resource "aws_cloudwatch_log_group" "app" {
  for_each          = local.environments
  name              = "/ecs/${var.project}-${each.key}"
  retention_in_days = 7
}

# ---------- Task definition: the "recipe" for running your container ----------
resource "aws_ecs_task_definition" "app" {
  for_each                 = local.environments
  family                   = "${var.project}-${each.key}" # vuln-demo-staging / vuln-demo-prod
  requires_compatibilities = ["FARGATE"]
  network_mode             = "awsvpc"
  cpu                      = "256" # 0.25 vCPU, the smallest size
  memory                   = "512" # 0.5 GB
  execution_role_arn       = aws_iam_role.task_execution.arn

  runtime_platform {
    operating_system_family = "LINUX"
    cpu_architecture        = "X86_64" # matches the image you built on your Windows laptop
  }

  container_definitions = jsonencode([{
    name         = "app"
    image        = local.image
    essential    = true
    portMappings = [{ containerPort = 8080, protocol = "tcp" }]
    environment  = [{ name = "APP_VERSION", value = var.image_tag }]

    logConfiguration = {
      logDriver = "awslogs"
      options = {
        "awslogs-group"         = aws_cloudwatch_log_group.app[each.key].name
        "awslogs-region"        = "us-east-1"
        "awslogs-stream-prefix" = "app"
      }
    }
  }])
}

# ---------- Services: keep 1 copy of each running, behind the ALB ----------
resource "aws_ecs_service" "app" {
  for_each        = local.environments
  name            = "${var.project}-${each.key}"
  cluster         = aws_ecs_cluster.main.id
  task_definition = aws_ecs_task_definition.app[each.key].arn
  desired_count   = 1
  launch_type     = "FARGATE"

  network_configuration {
    subnets          = aws_subnet.public[*].id
    security_groups  = [aws_security_group.tasks.id]
    assign_public_ip = true # no NAT gateway, so the task needs a public IP to pull from ECR
  }

  load_balancer {
    target_group_arn = each.value
    container_name   = "app"
    container_port   = 8080
  }

  health_check_grace_period_seconds = 30 # give gunicorn time to start before health checks count

  deployment_circuit_breaker {
    enable   = true
    rollback = true # a failed deploy rolls back by itself
  }

  lifecycle {
    ignore_changes = [task_definition] # after day one, GitHub Actions deploys new images
  }

  depends_on = [aws_lb_listener.prod, aws_lb_listener.staging]
}