output "instance_id" {
  description = "EC2 ID for Session Manager."
  value       = aws_instance.app.id
}

output "vpc_id" {
  description = "VPC ID for inventory and cleanup checks."
  value       = aws_vpc.lab.id
}

output "public_subnet_id" {
  description = "Public subnet with an internet gateway route."
  value       = aws_subnet.public.id
}
