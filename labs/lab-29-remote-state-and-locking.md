# Lab 29: Remote state and locking

**Session 11 · 35 minutes · CloudShell (two tabs)**

**Goal:** build a safe S3 bucket for Terraform state, move a project's state from CloudShell into it, and watch the lock stop a second person from changing the same infrastructure at the same time.

**Words you will need:** backend · remote state · `use_lockfile` · lock · `terraform init -migrate-state` · bootstrap · versioning

Region **eu-central-1**. Your name tag is written `<yourname>`. Nothing in this lab needs a VPC.

**Keep the state bucket and the shared stack at the end.** Lab 30 and Lab 31 use them. Everything is destroyed in Lab 31.

## Step 1: The state bucket (bootstrap)

The bucket that stores state is itself built with Terraform. It keeps **its own** state locally: something has to exist before remote state can.

```bash
mkdir -p ~/tf/state-bucket && cd ~/tf/state-bucket
nano main.tf
```

```hcl
# Bootstrap: the bucket that will hold every other project's state.
# This small project keeps its own state locally, in this folder.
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
  region = "eu-central-1"
}

variable "name" {
  description = "Your name tag, for example sara"
  type        = string
}

resource "aws_s3_bucket" "state" {
  bucket_prefix = "${var.name}-tfstate-"
  force_destroy = true # only for the course: lets destroy remove old state versions too

  tags = {
    Name      = "${var.name}-tfstate"
    ManagedBy = "terraform"
  }
}

# Every write keeps the old version: a history of your state
resource "aws_s3_bucket_versioning" "state" {
  bucket = aws_s3_bucket.state.id

  versioning_configuration {
    status = "Enabled"
  }
}

# State files are encrypted at rest
resource "aws_s3_bucket_server_side_encryption_configuration" "state" {
  bucket = aws_s3_bucket.state.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

# Nobody on the internet can ever read it
resource "aws_s3_bucket_public_access_block" "state" {
  bucket = aws_s3_bucket.state.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

output "bucket" {
  value = aws_s3_bucket.state.bucket
}
```

```bash
echo 'name = "<yourname>"' > terraform.tfvars
terraform init
terraform apply
```

`Plan: 4 to add`. Type `yes`. Save the bucket name in a variable you can reuse, and print it:

```bash
echo "export TF_STATE_BUCKET=$(terraform output -raw bucket)" >> ~/.bashrc
source ~/.bashrc
echo $TF_STATE_BUCKET
```

**Question 75:** this project's own state stayed in `~/tf/state-bucket/terraform.tfstate`. Why can't the state bucket keep its own state inside itself from the very first `apply`?

## Step 2: A project with local state

The **shared** stack holds things many apps use. Today: one security group in the default VPC.

```bash
mkdir -p ~/tf/shared && cd ~/tf/shared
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
}

provider "aws" {
  region = "eu-central-1"

  default_tags {
    tags = {
      Owner     = var.name
      ManagedBy = "terraform"
      Stack     = "shared"
    }
  }
}

variable "name" {
  description = "Your name tag, for example sara"
  type        = string
}

data "aws_vpc" "default" {
  default = true
}

data "aws_ec2_managed_prefix_list" "instance_connect" {
  name = "com.amazonaws.eu-central-1.ec2-instance-connect"
}

# Shared by every app server: HTTP from anywhere, SSH only from Instance Connect
resource "aws_security_group" "web" {
  name        = "${var.name}-shared-web-sg"
  description = "Shared web security group"
  vpc_id      = data.aws_vpc.default.id

  ingress {
    description = "HTTP"
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  ingress {
    description     = "SSH from EC2 Instance Connect"
    from_port       = 22
    to_port         = 22
    protocol        = "tcp"
    prefix_list_ids = [data.aws_ec2_managed_prefix_list.instance_connect.id]
  }

  egress {
    description = "Everything out"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name = "${var.name}-shared-web-sg"
  }
}

output "web_sg_id" {
  value = aws_security_group.web.id
}

output "vpc_id" {
  value = data.aws_vpc.default.id
}
```

```bash
echo 'name = "<yourname>"' > terraform.tfvars
terraform init
terraform apply
ls -l terraform.tfstate
```

The state is a file in CloudShell, like every project so far. If your teammate ran `apply` from their own CloudShell, they would have **another** copy, and neither would know about the other.

## Step 3: Move the state to S3

Add a `backend` block **inside** the `terraform { }` block at the top of `main.tf`, after `required_providers`. A backend block can't use variables, so paste your real bucket name (from `echo $TF_STATE_BUCKET`):

```hcl
  backend "s3" {
    bucket       = "<paste your bucket name>"
    key          = "shared/terraform.tfstate"
    region       = "eu-central-1"
    use_lockfile = true
    encrypt      = true
  }
```

```bash
terraform fmt
terraform init -migrate-state
```

Terraform asks `Do you want to copy existing state to the new backend?`. Type `yes`. Check where the state is now:

```bash
aws s3 ls "s3://$TF_STATE_BUCKET/shared/"
terraform state list
```

You see `terraform.tfstate` in S3, and `state list` still shows your security group: Terraform now reads its memory from S3. Remove the old local copies so nobody uses them by mistake:

```bash
rm -f terraform.tfstate terraform.tfstate.backup
terraform plan
```

`No changes.`

## Step 4: The lock

Open a **second CloudShell tab**: the **+** next to the tab name (or **Actions**, **New tab**). In the new tab:

```bash
cd ~/tf/shared
```

**Tab 1:** add a tag to the security group in `main.tf`, under `Name`:

```hcl
    Purpose = "lock-demo"
```

Then run `terraform apply`, and **don't answer** the question yet. Terraform waits for your `yes` while it holds the lock.

**Tab 2:** try to plan the same project:

```bash
terraform plan
```

```text
Error: Error acquiring the state lock
...
Lock Info:
  ID:        1a2b3c4d-...
  Path:      sara-tfstate-.../shared/terraform.tfstate
  Operation: OperationTypeApply
  Who:       cloudshell-user@...
```

While tab 1 still waits, look at the lock itself:

```bash
aws s3 ls "s3://$TF_STATE_BUCKET/shared/"
```

There is a second file, `terraform.tfstate.tflock`.

**Tab 1:** type `yes`. When the apply finishes, the lock file disappears. **Tab 2:** `terraform plan` works now: `No changes.`

**Question 76:** what did tab 2 print, and what does each line of the Lock Info tell you? What could go wrong if two people applied the same project at the same moment without a lock?

## Step 5: The state's history

Versioning keeps every older state:

```bash
aws s3api list-object-versions --bucket "$TF_STATE_BUCKET" --prefix shared/terraform.tfstate --query 'Versions[].[LastModified,VersionId,IsLatest]' --output table
```

You see one row per apply.

**Question 77:** where is the state of `shared` now, and where is the state of `state-bucket`? Why do we turn on versioning, encryption and the public access block for a state bucket?

Close tab 2. **Keep everything** for Lab 30.

## Common problems

| Message | What to do |
|---|---|
| `Backend configuration changed` | Run `terraform init -migrate-state` (or `-reconfigure` if there is nothing to copy). |
| `Variables may not be used here` | You wrote `var.` inside `backend "s3"`. Paste the bucket name as text. |
| `NoSuchBucket` | The bucket name has a typo. `echo $TF_STATE_BUCKET` and paste again. |
| `Unsupported argument "use_lockfile"` | Terraform is older than 1.10. Repeat Step 1 of Lab 23 to get the latest. |
| A lock stays after a crash | Find its ID in the error, check nobody is applying, then `terraform force-unlock <ID>`. Never as a habit. |
| `$TF_STATE_BUCKET` is empty in a new tab | Run `source ~/.bashrc`. |

## Done when

`shared`'s state is in S3, you saw the lock stop tab 2, you saw the versions, and you can answer Questions 75 to 77. The state bucket and the shared stack are **still running**.

## Submit in Google Classroom

Your answers to Questions 75 to 77, and the output of `aws s3 ls "s3://$TF_STATE_BUCKET/" --recursive`.

---

Previous: [Homework 10](homework-10.md) · Next: [Lab 30](lab-30-stacks-that-share-outputs.md) · [All labs](../README.md)
