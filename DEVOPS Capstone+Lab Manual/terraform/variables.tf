variable "region" {
  description = "AWS region"
  type        = string
  default     = "ap-south-1"
}

variable "owner" {
  description = "Name used in tags"
  type        = string
  default     = "saksham"
}

variable "instance_type" {
  description = "EC2 size. k3s + jenkins + monitoring needs at least 4GB RAM"
  type        = string
  default     = "t3.large"
}

variable "key_name" {
  description = "Name of an existing EC2 key pair for SSH"
  type        = string
}

variable "my_ip" {
  description = "Your public IP in CIDR form, e.g. 49.36.10.20/32. Only this IP can reach the server"
  type        = string
}

variable "app_ports" {
  description = "Ports opened to my_ip: ssh, jenkins, app, preview, grafana, prometheus"
  type        = list(number)
  default     = [22, 8080, 30080, 30081, 32000, 32090]
}
