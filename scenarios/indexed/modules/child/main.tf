variable "input" {
  type = string
}

resource "terraform_data" "child" {
  input = var.input
}
