resource "aws_ecr_repository" "service" {
  for_each     = toset(["ui", "catalog", "cart", "orders", "checkout"])
  name         = "retail-${each.key}"
  force_delete = true

  image_scanning_configuration {
    scan_on_push = true
  }
}

# Schema expected by the cart service, including the index on customerId
resource "aws_dynamodb_table" "carts" {
  name         = "shopops-carts"
  billing_mode = "PAY_PER_REQUEST"
  hash_key     = "id"

  attribute {
    name = "id"
    type = "S"
  }

  attribute {
    name = "customerId"
    type = "S"
  }

  global_secondary_index {
    name            = "idx_global_customerId"
    hash_key        = "customerId"
    projection_type = "ALL"
  }
}

resource "aws_dynamodb_table" "incidents" {
  name         = "shopops-incidents"
  billing_mode = "PAY_PER_REQUEST"
  hash_key     = "id"

  attribute {
    name = "id"
    type = "S"
  }
}
