# Lab 24: A web server as code

**Session 9 · 40 minutes · CloudShell**

**Goal:** describe the Lab 17 web server in Terraform: a security group and a server, with variables, data sources, a template and outputs. Build it with one command and open it in the browser.

**Words you will need:** variable · `terraform.tfvars` · data source · local · output · reference · dependency

Region **eu-central-1**, the **default VPC**. Your name tag is written `<yourname>`.

**Keep everything at the end.** Lab 25 changes this server, then deletes it.

## Step 1: Six files in one folder

```bash
mkdir -p ~/tf/web && cd ~/tf/web
```

Terraform reads **every `.tf` file** in the folder as one project. The file names are only for people: we split the code by job. Create each file with `nano <filename>`, paste, save (**Ctrl+O**, Enter, **Ctrl+X**).

**`versions.tf`**: which Terraform, which provider, and tags for everything:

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

  # Every resource this provider creates gets these tags.
  default_tags {
    tags = {
      Owner     = var.name
      ManagedBy = "terraform"
    }
  }
}
```

**`variables.tf`**: the inputs. A variable with a `default` is optional; one without must be given:

```hcl
variable "name" {
  description = "Your name tag, for example sara. Every resource name starts with it."
  type        = string
}

variable "instance_type" {
  description = "The server size"
  type        = string
  default     = "t3.micro"
}

variable "page_title" {
  description = "The heading on the web page"
  type        = string
  default     = "Shop App, built by Terraform"
}
```

**`terraform.tfvars`**: your values. Terraform reads this file by itself:

```hcl
name = "<yourname>"
```

**`main.tf`**: what to read and what to build:

```hcl
# Things that already exist: Terraform reads them, it does not create them.
data "aws_vpc" "default" {
  default = true
}

data "aws_ami" "al2023" {
  most_recent = true
  owners      = ["amazon"]

  filter {
    name   = "name"
    values = ["al2023-ami-2023.*-x86_64"]
  }
}

data "aws_ec2_managed_prefix_list" "instance_connect" {
  name = "com.amazonaws.eu-central-1.ec2-instance-connect"
}

locals {
  prefix = "${var.name}-tf"
}

# Things Terraform creates and manages.
resource "aws_security_group" "web" {
  name        = "${local.prefix}-web-sg"
  description = "HTTP from anywhere, SSH only from EC2 Instance Connect"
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
    Name = "${local.prefix}-web-sg"
  }
}

resource "aws_instance" "web" {
  ami                    = data.aws_ami.al2023.id
  instance_type          = var.instance_type
  vpc_security_group_ids = [aws_security_group.web.id]

  user_data = templatefile("${path.module}/web.sh.tftpl", {
    page_title = var.page_title
    owner      = var.name
  })
  user_data_replace_on_change = true

  tags = {
    Name = "${local.prefix}-web"
  }
}
```

**`web.sh.tftpl`**: the user data from Lab 17, as a template. Terraform fills in `${page_title}` and `${owner}`:

```bash
#!/bin/bash
dnf install -y nginx
TOKEN=$(curl -s -X PUT "http://169.254.169.254/latest/api/token" -H "X-aws-ec2-metadata-token-ttl-seconds: 300")
ID=$(curl -s -H "X-aws-ec2-metadata-token: $TOKEN" http://169.254.169.254/latest/meta-data/instance-id)
AZ=$(curl -s -H "X-aws-ec2-metadata-token: $TOKEN" http://169.254.169.254/latest/meta-data/placement/availability-zone)
cat > /usr/share/nginx/html/index.html <<HTML
<h1>${page_title}</h1>
<p>Owner: ${owner}. Built by Terraform.</p>
<p>Served by $ID in $AZ</p>
HTML
systemctl enable --now nginx
```

*Careful:* in a template, `${...}` belongs to Terraform. That is why the shell variables in this file are written `$ID` and `$AZ`, without braces.

**`outputs.tf`**: what to print at the end:

```hcl
output "url" {
  description = "Open this in a browser 1 to 2 minutes after apply"
  value       = "http://${aws_instance.web.public_ip}"
}

output "instance_id" {
  value = aws_instance.web.id
}

output "ami_name" {
  description = "The newest Amazon Linux 2023 image, found by the data source"
  value       = data.aws_ami.al2023.name
}
```

Check you have six files:

```bash
ls
```

## Step 2: Init, tidy, check

```bash
terraform init
terraform fmt
terraform validate
```

`fmt` prints the names of the files it fixed. Nothing printed means your code was already tidy. `validate` must say `Success!`.

## Step 3: Plan

```bash
terraform plan
```

At the top, Terraform **reads** the three data sources: your default VPC, the newest Amazon Linux image, and the Instance Connect address list. Then it shows two resources with `+`.

```text
Plan: 2 to add, 0 to change, 0 to destroy.
```

**Question 60:** which values in your plan came from data sources, not from you? Why is a data source for the image better than pasting an image ID like `ami-0abc123...` into the code?

## Step 4: Apply and open it

```bash
terraform apply
```

Type `yes`. Watch the order: which resource does Terraform create first? At the end you see the three outputs. Wait 1 to 2 minutes for nginx to install, then:

```bash
curl "$(terraform output -raw url)"
```

You see your page with your name. Open the `url` in your browser too.

**Question 61:** Terraform created the security group before the server, and you never wrote an order. How did it know? What would happen if it tried the other way round?

## Step 5: Explore

```bash
terraform state list
terraform output
terraform console
```

`terraform console` lets you try expressions. Type each line and press Enter:

```text
local.prefix
var.instance_type
data.aws_ami.al2023.name
upper(var.name)
aws_instance.web.public_ip
exit
```

## Step 6: Where does `name` come from?

Move your values file away for a moment and plan:

```bash
mv terraform.tfvars /tmp/
terraform plan
```

Terraform stops and asks `var.name Enter a value:`. Press **Ctrl+C**, then put the file back:

```bash
mv /tmp/terraform.tfvars .
```

You can also give a value on the command line, which wins over the file: `terraform plan -var 'name=test'`. Try it and look at the names in the plan. Do **not** apply it.

**Question 62:** what is the difference between a **variable**, a **local** and an **output**? Give one example of each from your files.

## Common problems

| Message | What to do |
|---|---|
| `No value for required variable` | `terraform.tfvars` is missing or has a typo in `name`. |
| `Invalid template interpolation value` or `vars map does not contain key` | In `web.sh.tftpl`, a shell variable is written `${ID}`. Write `$ID`. |
| `UnauthorizedOperation` on `RunInstances` | `instance_type` is not `t3.micro`. |
| `InvalidGroup.Duplicate` | A security group with that name already exists, maybe from an earlier try. Delete it in the console, or change `name`. |
| `curl` says `Connection refused` | nginx is still installing. Wait a minute. |
| `Required plugins are not installed` | CloudShell restarted. Run `terraform init`. |

## Done when

Your page opens in the browser, you tried `terraform console`, and you can answer Questions 60 to 62. **Do not destroy yet:** Lab 25 continues in this folder.

## Submit in Google Classroom

Your answers to Questions 60 to 62, and a screenshot of your page in the browser.

---

Previous: [Lab 23](lab-23-terraform-first-steps.md) · Next: [Lab 25](lab-25-change-drift-and-destroy.md) · [All labs](../README.md)
