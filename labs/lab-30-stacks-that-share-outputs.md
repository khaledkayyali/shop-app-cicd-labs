# Lab 30: Stacks that share outputs

**Session 11 · 35 minutes · CloudShell**

**Goal:** split infrastructure into two projects, each with its own state in S3. The **app** stack reads the **shared** stack's outputs from S3, without copying any ID by hand. Then try a workspace and see where its state goes.

**Words you will need:** stack · `terraform_remote_state` · blast radius · workspace · `terraform.workspace`

You need Lab 29: the state bucket (`echo $TF_STATE_BUCKET`) and the `shared` stack, both still running.

## Step 1: The app stack

```bash
mkdir -p ~/tf/app && cd ~/tf/app
nano main.tf
```

Paste this, and put your bucket name in the `backend` block:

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
    key          = "app/terraform.tfstate"
    region       = "eu-central-1"
    use_lockfile = true
    encrypt      = true
  }
}

provider "aws" {
  region = "eu-central-1"

  default_tags {
    tags = {
      Owner     = var.name
      ManagedBy = "terraform"
      Stack     = "app"
    }
  }
}

variable "name" {
  description = "Your name tag, for example sara"
  type        = string
}

variable "state_bucket" {
  description = "The bucket that holds the shared stack's state"
  type        = string
}

# Read the outputs of the shared stack, from its state in S3
data "terraform_remote_state" "shared" {
  backend = "s3"

  config = {
    bucket = var.state_bucket
    key    = "shared/terraform.tfstate"
    region = "eu-central-1"
  }
}

data "aws_ami" "al2023" {
  most_recent = true
  owners      = ["amazon"]

  filter {
    name   = "name"
    values = ["al2023-ami-2023.*-x86_64"]
  }
}

resource "aws_instance" "app" {
  ami                    = data.aws_ami.al2023.id
  instance_type          = "t3.micro"
  vpc_security_group_ids = [data.terraform_remote_state.shared.outputs.web_sg_id]

  user_data = <<-EOT
    #!/bin/bash
    dnf install -y nginx
    echo "<h1>Shop App: app stack, workspace ${terraform.workspace}</h1>" > /usr/share/nginx/html/index.html
    systemctl enable --now nginx
  EOT

  tags = {
    Name = "${var.name}-app-${terraform.workspace}"
  }
}

output "url" {
  value = "http://${aws_instance.app.public_ip}"
}
```

Notice two things: the **backend** needs the bucket name as plain text, but the **data source** can take it from a variable.

```bash
cat > terraform.tfvars <<EOF
name         = "<yourname>"
state_bucket = "$TF_STATE_BUCKET"
EOF
cat terraform.tfvars
```

## Step 2: Plan, apply, open

```bash
terraform init
terraform plan
```

At the top, Terraform reads `data.terraform_remote_state.shared` from S3. The server's security group is already known: `vpc_security_group_ids = ["sg-0..."]`, the ID from the shared stack.

```bash
terraform apply
```

Wait 1 to 2 minutes, then:

```bash
curl "$(terraform output -raw url)"
aws s3 ls "s3://$TF_STATE_BUCKET/" --recursive
```

The page says `workspace default`. The bucket now holds two states: `shared/` and `app/`.

**Question 78:** how did the app stack get the security group's ID? What can the app stack read from the shared stack's state besides its outputs, and why is that a security concern? Name one other way to find the security group without `terraform_remote_state`.

## Step 3: Who goes first?

Answer this without running it. The shared security group is attached to your app server.

- To **build** everything from zero, which stack must be applied first?
- To **delete** everything, which stack must be destroyed first? What would AWS say if you destroyed `shared` first?

**Question 79:** write your answers to both. Why do companies split one big project into several stacks at all? Use the words *blast radius* and *speed*.

## Step 4: A workspace

A workspace is a second, empty state for the same code.

```bash
terraform workspace list
terraform workspace new test
terraform plan
```

The plan wants to create **a new server**: `Plan: 1 to add`. In workspace `test`, Terraform has never built anything. The `Name` tag would be `<yourname>-app-test`. **Do not apply.**

Where would its state live?

```bash
terraform workspace show
aws s3 ls "s3://$TF_STATE_BUCKET/" --recursive
```

Each workspace other than `default` keeps its state under `env:/<workspace>/`, here `env:/test/app/terraform.tfstate`. Depending on the Terraform version, the file appears when the workspace is created or at its first apply.

Go back and delete the test workspace:

```bash
terraform workspace select default
terraform workspace delete test
terraform plan
```

`No changes.`: you are back on your running server.

**Question 80:** in workspace `test` the plan wanted a new server. Why? Where would its state be stored? Give one reason a team might prefer **separate folders** (like `envs/dev` and `envs/prod` in Homework 10) over workspaces.

**Keep the app and shared stacks** for now. Lab 31 ends with the cleanup.

## Common problems

| Message | What to do |
|---|---|
| `Unable to find remote state` | The `key` or bucket in `config` is wrong, or the shared stack's state is still local: finish Lab 29, Step 3. |
| `This object does not have an attribute named "web_sg_id"` | The shared stack has no such output. Check `terraform output` in `~/tf/shared`. |
| `No value for required variable` | `terraform.tfvars` is missing `state_bucket`. |
| `$TF_STATE_BUCKET` is empty | `source ~/.bashrc`, or copy the name from `~/tf/state-bucket` with `terraform output -raw bucket`. |
| `Workspace "test" is your active workspace` | Run `terraform workspace select default` first, then delete. |

## Done when

Your app server serves a page using the shared security group, you answered the order question, you saw a workspace start empty, and you can answer Questions 78 to 80.

## Submit in Google Classroom

Your answers to Questions 78 to 80, and the output of `curl "$(terraform output -raw url)"`.

---

Previous: [Lab 29](lab-29-remote-state-and-locking.md) · Next: [Lab 31](lab-31-import-what-was-clicked.md) · [All labs](../README.md)
