# One-time setup, run by an administrator from their own computer.
# It creates what the pipelines need before they can run, so the pipelines
# themselves have no permission to change it.

terraform {
  required_version = ">= 1.10"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }
}

provider "aws" {
  region              = "eu-central-1"
  allowed_account_ids = ["339712880429"]

  default_tags {
    tags = {
      Project   = "travel-checklist"
      ManagedBy = "terraform-bootstrap"
    }
  }
}

# How GitHub identifies each repo to AWS. The numbers are permanent GitHub IDs,
# so a different repo that later reuses the same name is not trusted.
variable "app_subject" {
  type    = string
  default = "repo:etheodoratou@48767140/travel-checklist-app@1497744550"
}

variable "infra_subject" {
  type    = string
  default = "repo:etheodoratou@48767140/travel-checklist-infra@1497744390"
}

data "aws_caller_identity" "current" {}

locals {
  account_id  = data.aws_caller_identity.current.account_id
  site_arn    = "arn:aws:s3:::travel-checklist-test-${local.account_id}"
  state_arn   = aws_s3_bucket.state.arn
  state_key   = "test/terraform.tfstate"
  dist_arn    = "arn:aws:cloudfront::${local.account_id}:distribution/*"
  oidc_issuer = "token.actions.githubusercontent.com"

  # Which GitHub job may use each role.
  roles = {
    github-terraform-plan  = "${var.infra_subject}:pull_request"
    github-terraform-apply = "${var.infra_subject}:environment:test"
    github-app-deploy      = "${var.app_subject}:environment:test"
  }

  policies = {
    github-terraform-plan  = data.aws_iam_policy_document.plan.json
    github-terraform-apply = data.aws_iam_policy_document.apply.json
    github-app-deploy      = data.aws_iam_policy_document.deploy.json
  }
}

# --- Terraform state storage ---

resource "aws_s3_bucket" "state" {
  bucket = "travel-checklist-tfstate-${local.account_id}"

  lifecycle {
    prevent_destroy = true
  }
}

resource "aws_s3_bucket_versioning" "state" {
  bucket = aws_s3_bucket.state.id
  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_public_access_block" "state" {
  bucket                  = aws_s3_bucket.state.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

# --- GitHub connection and roles ---

resource "aws_iam_openid_connect_provider" "github" {
  url            = "https://${local.oidc_issuer}"
  client_id_list = ["sts.amazonaws.com"]
}

data "aws_iam_policy_document" "trust" {
  for_each = local.roles

  statement {
    actions = ["sts:AssumeRoleWithWebIdentity"]

    principals {
      type        = "Federated"
      identifiers = [aws_iam_openid_connect_provider.github.arn]
    }

    condition {
      test     = "StringEquals"
      variable = "${local.oidc_issuer}:aud"
      values   = ["sts.amazonaws.com"]
    }

    condition {
      test     = "StringEquals"
      variable = "${local.oidc_issuer}:sub"
      values   = [each.value]
    }
  }
}

resource "aws_iam_role" "github" {
  for_each             = local.roles
  name                 = each.key
  assume_role_policy   = data.aws_iam_policy_document.trust[each.key].json
  max_session_duration = 3600
}

resource "aws_iam_role_policy" "github" {
  for_each = local.roles
  name     = "pipeline"
  role     = aws_iam_role.github[each.key].id
  policy   = local.policies[each.key]
}

# Preview only: read the site's settings and the Terraform state.
data "aws_iam_policy_document" "plan" {
  statement {
    actions   = ["s3:GetBucket*", "s3:Get*Configuration", "s3:ListBucket", "s3:ListTagsForResource"]
    resources = [local.site_arn]
  }
  statement {
    actions   = ["s3:ListBucket"]
    resources = [local.state_arn]
  }
  statement {
    actions   = ["s3:GetObject"]
    resources = ["${local.state_arn}/${local.state_key}"]
  }
  statement {
    actions   = ["cloudfront:Get*", "cloudfront:List*"]
    resources = ["*"]
  }
}

# Create, change and delete the site's bucket and CloudFront resources.
data "aws_iam_policy_document" "apply" {
  statement {
    actions   = ["s3:*"]
    resources = [local.site_arn, "${local.site_arn}/*"]
  }
  statement {
    actions   = ["s3:ListBucket"]
    resources = [local.state_arn]
  }
  statement {
    actions   = ["s3:GetObject", "s3:PutObject"]
    resources = ["${local.state_arn}/${local.state_key}"]
  }
  statement {
    actions   = ["s3:GetObject", "s3:PutObject", "s3:DeleteObject"]
    resources = ["${local.state_arn}/${local.state_key}.tflock"]
  }
  statement {
    actions = [
      "cloudfront:Get*",
      "cloudfront:List*",
      "cloudfront:CreateDistribution*",
      "cloudfront:UpdateDistribution",
      "cloudfront:DeleteDistribution",
      "cloudfront:CreateOriginAccessControl",
      "cloudfront:UpdateOriginAccessControl",
      "cloudfront:DeleteOriginAccessControl",
      "cloudfront:TagResource",
      "cloudfront:UntagResource",
    ]
    resources = ["*"]
  }
}

# Replace the website files and clear the cache. Cannot change infrastructure.
data "aws_iam_policy_document" "deploy" {
  statement {
    actions   = ["s3:ListBucket"]
    resources = [local.site_arn]
  }
  statement {
    actions   = ["s3:GetObject", "s3:PutObject", "s3:DeleteObject"]
    resources = ["${local.site_arn}/*"]
  }
  statement {
    actions   = ["cloudfront:CreateInvalidation", "cloudfront:GetInvalidation"]
    resources = [local.dist_arn]
  }
}

output "role_arns" {
  value = { for name, role in aws_iam_role.github : name => role.arn }
}
