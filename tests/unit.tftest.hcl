# Plan-only unit tests — no AWS credentials required.
#
# Covers the allowed_repos validation and the OIDC trust condition. Both the
# default and the "dr" aws provider are mocked; policy documents return "{}"
# so resources that take a policy string get valid JSON.

mock_provider "aws" {
  mock_data "aws_iam_policy_document" {
    defaults = { json = "{}" }
  }
  mock_data "aws_partition" {
    defaults = { partition = "aws" }
  }
}

mock_provider "aws" {
  alias = "dr"
}

variables {
  account_id = "111122223333"
  github_org = "devotica-labs"
}

run "exact_subjects_accepted" {
  command = plan

  variables {
    allowed_repos = [
      "repo:devotica-labs/terraform-aws-rds:ref:refs/heads/main",
      "repo:devotica-labs/terraform-aws-rds:pull_request",
      "repo:devotica-labs/terraform-aws-rds:environment:integration",
    ]
  }

  assert {
    condition = anytrue([
      for c in data.aws_iam_policy_document.github_actions_trust.statement[0].condition :
      c.test == "StringEquals" && c.variable == "token.actions.githubusercontent.com:sub"
    ])
    error_message = "The sub condition must use StringEquals."
  }

  assert {
    condition = alltrue([
      for c in data.aws_iam_policy_document.github_actions_trust.statement[0].condition :
      c.test != "StringLike"
    ])
    error_message = "The trust policy must not use StringLike."
  }

  assert {
    condition = anytrue([
      for c in data.aws_iam_policy_document.github_actions_trust.statement[0].condition :
      c.test == "StringEquals" && c.variable == "token.actions.githubusercontent.com:aud" && toset(c.values) == toset(["sts.amazonaws.com"])
    ])
    error_message = "The aud condition must stay StringEquals sts.amazonaws.com."
  }

  assert {
    condition = anytrue([
      for c in data.aws_iam_policy_document.github_actions_trust.statement[0].condition :
      c.variable == "token.actions.githubusercontent.com:sub" && toset(c.values) == toset([
        "repo:devotica-labs/terraform-aws-rds:ref:refs/heads/main",
        "repo:devotica-labs/terraform-aws-rds:pull_request",
        "repo:devotica-labs/terraform-aws-rds:environment:integration",
      ])
    ])
    error_message = "The sub condition must list allowed_repos exactly."
  }
}

run "tag_ref_accepted" {
  command = plan

  variables {
    allowed_repos = ["repo:devotica-labs/terraform-aws-rds:ref:refs/tags/v1.2.0"]
  }
}

run "org_and_repo_wildcard_rejected" {
  command = plan

  variables {
    allowed_repos = ["repo:devotica-labs/*:*"]
  }

  expect_failures = [var.allowed_repos]
}

run "bare_wildcard_rejected" {
  command = plan

  variables {
    allowed_repos = ["repo:*"]
  }

  expect_failures = [var.allowed_repos]
}

run "suffix_wildcard_rejected" {
  command = plan

  variables {
    allowed_repos = ["repo:devotica-labs/x:*"]
  }

  expect_failures = [var.allowed_repos]
}

run "missing_suffix_rejected" {
  command = plan

  variables {
    allowed_repos = ["repo:devotica-labs/terraform-aws-rds"]
  }

  expect_failures = [var.allowed_repos]
}

run "one_bad_entry_among_good_rejected" {
  command = plan

  variables {
    allowed_repos = [
      "repo:devotica-labs/terraform-aws-rds:ref:refs/heads/main",
      "repo:devotica-labs/terraform-aws-rds:*",
    ]
  }

  expect_failures = [var.allowed_repos]
}
