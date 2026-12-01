# Lab 31: Import what was clicked

**Session 11 · 30 minutes · CloudShell and the EC2 console**

**Goal:** most companies already have infrastructure built by hand. Create a security group in the console, as somebody did years ago, then bring it under Terraform **without deleting it**: an `import` block, generated code, a plan that shows no changes. Rename it safely with a `moved` block. Then clean up everything from Labs 29 to 31.

**Words you will need:** import · `import` block · `-generate-config-out` · `moved` block · adopt

You need the state bucket from Lab 29 (`echo $TF_STATE_BUCKET`).

## Step 1: The "old" security group

In the **EC2 console**, **Security Groups**, **Create security group**:

- Name: `<yourname>-legacy-sg`
- Description: `Created by hand`
- VPC: the **default** VPC
- Inbound rule: **HTTPS**, source **Anywhere-IPv4**
- Leave the outbound rule as it is.

**Create security group**, then copy its ID, which starts with `sg-`.

## Step 2: A project for it

```bash
mkdir -p ~/tf/legacy && cd ~/tf/legacy
nano main.tf
```

```hcl
terraform {
  required_version = ">= 1.10"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }

  backend "s3" {
    bucket       = "<paste your bucket name>"
    key          = "legacy/terraform.tfstate"
    region       = "eu-central-1"
    use_lockfile = true
    encrypt      = true
  }
}

provider "aws" {
  region = "eu-central-1"
}
```

## Step 3: Say what to adopt

```bash
nano import.tf
```

```hcl
# Tell Terraform which real thing to adopt, and under which address
import {
  to = aws_security_group.legacy
  id = "sg-..." # paste the ID you copied
}
```

There is no `resource "aws_security_group" "legacy"` block yet. Terraform can write it for you:

```bash
terraform init
terraform plan -generate-config-out=generated.tf
```

Terraform reads the real security group and writes `generated.tf`. Open it:

```bash
cat generated.tf
```

It is long and a bit ugly: every setting, including empty lists and `null`s. **Read it.** Generated code is a draft, not finished work. Tidy it: delete lines that are `null`, and the `tags_all` line if there is one. Then:

```bash
terraform fmt
terraform plan
```

```text
  # aws_security_group.legacy will be imported
    resource "aws_security_group" "legacy" {
        ...
    }

Plan: 1 to import, 0 to add, 0 to change, 0 to destroy.
```

**Question 81:** what did `-generate-config-out` create? Why must you read and clean that file before you apply?

**Question 82:** what does the summary line say? What will happen to the real security group in AWS when you apply: will it be deleted, changed, or left as it is?

## Step 4: Adopt it

```bash
terraform apply
```

```text
Apply complete! Resources: 1 imported, 0 added, 0 changed, 0 destroyed.
```

The import is done, so the `import` block has done its job. Delete it, and check that code and reality agree:

```bash
rm import.tf
terraform plan
```

`No changes.` From now on, this security group is managed by Terraform.

## Step 5: Change it the new way

In `generated.tf`, add tags inside the resource block (replace `tags = {}` if it is there):

```hcl
  tags = {
    Name      = "<yourname>-legacy-sg"
    ManagedBy = "terraform"
  }
```

```bash
terraform plan
terraform apply
```

`~ update in-place`: only the tags change. Refresh the security group in the console: it now has a Name and the `ManagedBy` tag.

## Step 6: Rename without destroying

`legacy` is a bad name for a security group that allows HTTPS. Rename it in the code:

1. In `generated.tf`, change `resource "aws_security_group" "legacy"` to `resource "aws_security_group" "https"`.
2. Create `moved.tf`:

```hcl
# Rename the resource in code without destroying the real one
moved {
  from = aws_security_group.legacy
  to   = aws_security_group.https
}
```

```bash
terraform plan
```

```text
  # aws_security_group.legacy has moved to aws_security_group.https
Plan: 0 to add, 0 to change, 0 to destroy.
```

Try it without the `moved` block: rename `moved.tf` to `moved.tf.off` and plan again. Terraform now wants to **destroy** `legacy` and **create** `https`: the same security group, deleted and made again. Rename the file back to `moved.tf`, then `terraform apply`.

**Question 83:** name two risks of importing a security group (or a database) that production uses today. How do `terraform plan`, a `moved` block and `prevent_destroy` reduce them?

## Step 7: Clean up Labs 29 to 31

Destroy in this order: apps first, shared things next, the state bucket last.

```bash
cd ~/tf/legacy && terraform destroy
cd ~/tf/app && terraform destroy
cd ~/tf/shared && terraform destroy
```

**Homework 11 needs your state bucket.** Keep it until you have submitted the homework, then destroy it:

```bash
cd ~/tf/state-bucket && terraform destroy
```

Check now. Only your `-tfstate-` bucket may still be listed:

```bash
ME=<yourname>
aws ec2 describe-instances --filters "Name=tag:Name,Values=$ME-*" "Name=instance-state-name,Values=pending,running,stopping,stopped" --query 'Reservations[].Instances[].InstanceId'
aws ec2 describe-security-groups --filters "Name=group-name,Values=$ME-*" --query 'SecurityGroups[].GroupName'
aws s3api list-buckets --query "Buckets[?starts_with(Name, '$ME-')].Name"
```

## Common problems

| Message | What to do |
|---|---|
| `Cannot import non-existent remote object` | The ID is wrong, or the security group is in another region. Copy the ID again. |
| `Resource already managed by Terraform` | You imported twice. Delete `import.tf`; the resource is already in the state. |
| `Conflicting configuration arguments` in `generated.tf` | Delete the line the error names (often a `null` or `name_prefix`), then plan again. |
| `-generate-config-out` says the file exists | Delete `generated.tf` first, or choose a new file name. |
| `DependencyViolation` when destroying `shared` | The app server still uses the security group. Destroy `app` first. |
| The plan wants to destroy and create after a rename | The `moved` block is missing or its names don't match. |

## Done when

Your hand-made security group was imported with `Plan: 1 to import`, renamed with `0 to destroy`, everything except the state bucket is destroyed, and you can answer Questions 81 to 83.

## Submit in Google Classroom

Your answers to Questions 81 to 83, and the output of the three checks.

---

Previous: [Lab 30](lab-30-stacks-that-share-outputs.md) · Next: [Homework 11](homework-11.md) · [All labs](../README.md)
