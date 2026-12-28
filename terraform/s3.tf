data "aws_caller_identity" "current" {}

resource "aws_s3_bucket" "ssm" {
  bucket        = "${var.name_prefix}-ssm-${data.aws_caller_identity.current.account_id}-${var.aws_region}"
  force_destroy = true

  tags = merge(local.common_tags, {
    Name = "${var.name_prefix}-ssm-bucket"
  })
}

resource "aws_s3_bucket_public_access_block" "ssm" {
  bucket = aws_s3_bucket.ssm.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_server_side_encryption_configuration" "ssm" {
  bucket = aws_s3_bucket.ssm.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

resource "aws_s3_bucket_lifecycle_configuration" "ssm" {
  bucket = aws_s3_bucket.ssm.id

  rule {
    id     = "cleanup-ssm-temp"
    status = "Enabled"

    filter {}

    expiration {
      days = 1
    }
  }
}

resource "aws_iam_role_policy" "ssm_s3_access" {
  name = "${var.name_prefix}-ssm-s3-access"
  role = aws_iam_role.node.id # Match your EC2 IAM role name

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "s3:GetObject",
          "s3:PutObject",
          "s3:DeleteObject",
          "s3:AbortMultipartUpload",
          "s3:ListBucket"
        ]
        Resource = [
          aws_s3_bucket.ssm.arn,
          "${aws_s3_bucket.ssm.arn}/*"
        ]
      }
    ]
  })
}