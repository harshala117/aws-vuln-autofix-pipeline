output "alb_dns_name" {
  value = aws_lb.main.dns_name
}

output "prod_url" {
  value = "http://${aws_lb.main.dns_name}/health"
}

output "staging_url" {
  value = "http://${aws_lb.main.dns_name}:8080/health"
}

output "cluster_name" {
  value = aws_ecs_cluster.main.name
}
output "github_deploy_role_arn" {
  value = aws_iam_role.github_deploy.arn
}