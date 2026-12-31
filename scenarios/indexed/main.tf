terraform {
  required_version = ">= 1.10.0, < 2.0.0"
  backend "local" {}
}

resource "terraform_data" "root" {
  input = "root"
}

resource "terraform_data" "counted" {
  count = 2
  input = terraform_data.root.output
}

resource "terraform_data" "keyed" {
  for_each = toset(["east", "west"])
  input    = terraform_data.root.output
}

module "child" {
  source = "./modules/child"
  input  = terraform_data.root.output
}
