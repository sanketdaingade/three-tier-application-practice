
output "public_ip" {

  value = aws_instance.three-tier-app-server.public_ip
}

output "ssh_command" {
  description = "SSH command to connect to the EC2 instance"

  value = "ssh -i docker-key.pem ec2-user@${aws_instance.three-tier-app-server.public_ip}"
}