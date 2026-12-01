output "server_public_ip" {
  value = aws_instance.server.public_ip
}

output "backup_bucket" {
  value = aws_s3_bucket.backups.bucket
}

output "ssh_command" {
  value = "ssh -i ~/.ssh/${var.key_name}.pem ubuntu@${aws_instance.server.public_ip}"
}

output "jenkins_url" {
  value = "http://${aws_instance.server.public_ip}:8080"
}

output "app_url" {
  value = "http://${aws_instance.server.public_ip}:30080"
}
