terraform {
  required_version = ">= 1.10.0, < 2.0.0"
  backend "local" {}
}

variable "generation" {
  type    = number
  default = 1
}

resource "terraform_data" "network" {
  input = var.generation
}

resource "terraform_data" "subnet" {
  input            = terraform_data.network.output
  triggers_replace = var.generation
}

resource "terraform_data" "application" {
  input      = "application"
  depends_on = [terraform_data.subnet]
}

resource "terraform_data" "independent" {
  input = "independent"
}
