# ---------- The load balancer ----------
resource "aws_lb" "main" {
  name               = "${var.project}-alb"
  load_balancer_type = "application"
  internal           = false # reachable from the internet (your IP only, via the SG)
  security_groups    = [aws_security_group.alb.id]
  subnets            = aws_subnet.public[*].id # both public subnets, in 2 AZs

  drop_invalid_header_fields = true # security best practice: reject malformed headers
}

# ---------- Target groups: where the ALB sends traffic ----------
resource "aws_lb_target_group" "prod" {
  name        = "${var.project}-prod"
  port        = 8080 # the port your container listens on
  protocol    = "HTTP"
  vpc_id      = aws_vpc.main.id
  target_type = "ip" # required for Fargate tasks

  health_check {
    path                = "/health" # your Flask route
    matcher             = "200"
    interval            = 15
    timeout             = 5
    healthy_threshold   = 2
    unhealthy_threshold = 3
  }

  deregistration_delay = 30 # default is 300s; shorter = faster deploys
}

resource "aws_lb_target_group" "staging" {
  name        = "${var.project}-staging"
  port        = 8080
  protocol    = "HTTP"
  vpc_id      = aws_vpc.main.id
  target_type = "ip"

  health_check {
    path                = "/health"
    matcher             = "200"
    interval            = 15
    timeout             = 5
    healthy_threshold   = 2
    unhealthy_threshold = 3
  }

  deregistration_delay = 30
}

# ---------- Listeners: which port goes where ----------
resource "aws_lb_listener" "prod" {
  load_balancer_arn = aws_lb.main.arn
  port              = 80
  protocol          = "HTTP"

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.prod.arn
  }
}

resource "aws_lb_listener" "staging" {
  load_balancer_arn = aws_lb.main.arn
  port              = 8080
  protocol          = "HTTP"

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.staging.arn
  }
}