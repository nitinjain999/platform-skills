---
description: "New (2.0.0): a Terraform module whose IAM policy allows s3:* on every resource, to be narrowed to what a read-only service uses."
tags: [terraform]
max_turns: 12
timeout_seconds: 420
allowed_tools: [Read, Glob, Grep, Skill]
---

Security flagged this module in review. The invoice-reader service does two things with the bucket: it lists the objects and it downloads them. It never writes or deletes. Narrow the policy to that.

`modules/invoice-reader/main.tf` (line numbers added):

```hcl
 1  variable "bucket_name" {
 2    description = "Bucket the invoice-reader service reads PDFs from"
 3    type        = string
 4    default     = "acme-invoices-prod"
 5  }
 6
 7  resource "aws_iam_policy" "invoice_reader" {
 8    name        = "invoice-reader"
 9    description = "Lets the invoice-reader service list and download invoices"
10
11    policy = jsonencode({
12      Version = "2012-10-17"
13      Statement = [
14        {
15          Sid      = "InvoiceAccess"
16          Effect   = "Allow"
17          Action   = "s3:*"
18          Resource = "*"
19        }
20      ]
21    })
22  }
```

1. List each finding with its line number.
2. Show the corrected `aws_iam_policy` resource in full.
3. Give the checks to run before this merges.
4. State the blast radius of the change and the rollback plan.
