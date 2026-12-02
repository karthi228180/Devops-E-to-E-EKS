# STEP 2: Values you can change. You only MUST set my_ip and alert_email.
variable "region" {
  type    = string
  default = "ap-south-1" # also set in 01-providers.tf (backend) and the Jenkinsfile
}

variable "project" {
  type    = string
  default = "formapp" # used in resource names; other files expect this value
}

variable "my_ip" {
  description = "Your public IP with /32, e.g. 203.0.113.10/32"
  type        = string

  validation {
    condition     = can(cidrhost(var.my_ip, 0)) && endswith(var.my_ip, "/32")
    error_message = "Use a single IP ending in /32."
  }
}

variable "alert_email" {
  description = "Where CloudWatch alarms are sent"
  type        = string
}

variable "enable_alb_alarms" {
  description = "Keep false on the first apply. Set true after the load balancer exists."
  type        = bool
  default     = false
}
