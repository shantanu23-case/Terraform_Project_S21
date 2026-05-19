output "aws_security_group" {
  value = aws_security_group.ecs_sg
}

output "Cluster" {
  value = aws_ecs_cluster.main
}

output "region" {
  value = aws_ecs_task_definition.app
}