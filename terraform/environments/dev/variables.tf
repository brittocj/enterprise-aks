variable "subscription_id" {
  type = string
}

variable "location" {
  type    = string
  default = "Central India"
}

variable "environment" {
  type    = string
  default = "dev"
}

variable "image_tag" {
  type        = string
  default     = "v1"
  description = "Container image tag built and deployed by Terraform."
}

variable "build_and_push_images" {
  type        = bool
  default     = true
  description = "Build the sample services with the local Docker daemon and push them to ACR during terraform apply. Requires Docker Desktop, Azure CLI authentication, and AcrPush RBAC permission."
}


variable "app_hostname" {
  type        = string
  default     = "app.brittocj.com"
  description = "Public DNS hostname used for the React frontend and API ingress."
}
