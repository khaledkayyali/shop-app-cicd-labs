# Lab 27: Your first module

**Session 10 · 45 minutes · CloudShell**

**Goal:** turn the Lab 26 network into a **module**, write a second module for the web servers, and build a whole stack from the two: a VPC with four subnets and one web server in each public subnet.

**Words you will need:** module · root module · child module · `source` · module input · module output · `module.<name>.<output>` · composition

Region **eu-central-1**. Your name tag is written `<yourname>`.

**The VPC limit.** This lab creates one VPC per person. If your instructor says the account can't hold one VPC per student, work in your breakout room: **everyone** writes the files and runs `terraform plan`; only the room's **driver** runs `apply`, shares the screen, and runs `destroy` at the end.

## Step 1: The folder layout

```text
~/tf/stack/
├── versions.tf
├── variables.tf
├── terraform.tfvars
├── main.tf            <- calls the two modules
├── outputs.tf
└── modules/
    ├── network/       <- Lab 26, made reusable
    │   ├── main.tf
    │   ├── variables.tf
    │   └── outputs.tf
    └── web/           <- Lab 24, made reusable
        ├── main.tf
        ├── variables.tf
        ├── outputs.tf
        └── web.sh.tftpl
```

```bash
mkdir -p ~/tf/stack/modules/network ~/tf/stack/modules/web
cd ~/tf/stack
```

A module is just a folder of `.tf` files. The folder you run `terraform` in is the **root module**. Folders it calls are **child modules**.

## Step 2: The network module

Copy the Lab 26 resources into the module. The `provider` block stays in the root; a module never has one.

```bash
cp ~/tf/loops/main.tf modules/network/main.tf
```

**`modules/network/variables.tf`**: the module's inputs. `vpc_cidr` has no default now: whoever calls the module must choose it.

```hcl
variable "name" {
  description = "Name tag prefix for every resource"
  type        = string
}

variable "vpc_cidr" {
  description = "The address range of the whole VPC, for example 10.0.0.0/16"
  type        = string

  validation {
    condition     = can(cidrhost(var.vpc_cidr, 0)) && endswith(var.vpc_cidr, "/16")
    error_message = "vpc_cidr must be a /16 range, for example 10.0.0.0/16."
  }
}

variable "subnets" {
  description = "One entry per subnet: its number inside the VPC, its AZ, and whether it is public"
  type = map(object({
    number = number
    az     = string
    public = bool
  }))
  default = {
    public-a  = { number = 1, az = "eu-central-1a", public = true }
    public-b  = { number = 2, az = "eu-central-1b", public = true }
    private-a = { number = 11, az = "eu-central-1a", public = false }
    private-b = { number = 12, az = "eu-central-1b", public = false }
  }
}
```

**`modules/network/outputs.tf`**: what the module gives back. Only outputs can leave a module.

```hcl
output "vpc_id" {
  description = "The VPC ID"
  value       = aws_vpc.main.id
}

output "public_subnets" {
  description = "Public subnets: name => subnet ID. The names are known before apply."
  value       = { for name, s in var.subnets : name => aws_subnet.this[name].id if s.public }
}

output "private_subnets" {
  description = "Private subnets: name => subnet ID"
  value       = { for name, s in var.subnets : name => aws_subnet.this[name].id if !s.public }
}
```

## Step 3: The web module

**`modules/web/variables.tf`**:

```hcl
variable "name" {
  description = "Name tag prefix for every resource"
  type        = string
}

variable "vpc_id" {
  description = "The VPC to put the security group in"
  type        = string
}

variable "subnets" {
  description = "Where to put servers: one server per entry, name => subnet ID"
  type        = map(string)
}

variable "instance_type" {
  description = "The server size"
  type        = string
  default     = "t3.micro"

  validation {
    condition     = contains(["t3.micro", "t2.micro"], var.instance_type)
    error_message = "The course account allows only t3.micro or t2.micro."
  }
}

variable "page_title" {
  description = "The heading on the web page"
  type        = string
  default     = "Shop App"
}
```

**`modules/web/main.tf`**: Lab 24's code, with two changes: the security group goes in `var.vpc_id`, and there is one server per entry in `var.subnets`.

```hcl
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

resource "aws_security_group" "web" {
  name        = "${var.name}-web-sg"
  description = "HTTP from anywhere, SSH only from EC2 Instance Connect"
  vpc_id      = var.vpc_id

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
    Name = "${var.name}-web-sg"
  }
}

# One server per entry in var.subnets
resource "aws_instance" "this" {
  for_each = var.subnets

  ami                    = data.aws_ami.al2023.id
  instance_type          = var.instance_type
  subnet_id              = each.value
  vpc_security_group_ids = [aws_security_group.web.id]

  user_data = templatefile("${path.module}/web.sh.tftpl", {
    page_title = var.page_title
    owner      = var.name
  })
  user_data_replace_on_change = true

  tags = {
    Name = "${var.name}-web-${each.key}"
  }
}
```

**`modules/web/outputs.tf`**:

```hcl
output "urls" {
  description = "One URL per server: name => http://public-ip"
  value       = { for name, server in aws_instance.this : name => "http://${server.public_ip}" }
}

output "security_group_id" {
  value = aws_security_group.web.id
}
```

Copy the page template from Lab 24:

```bash
cp ~/tf/web/web.sh.tftpl modules/web/
```

No Lab 24 folder? Create `modules/web/web.sh.tftpl` from Lab 24, Step 1.

## Step 4: The root module puts them together

**`versions.tf`**: copy it from Lab 26:

```bash
cp ~/tf/loops/versions.tf .
```

**`variables.tf`**:

```hcl
variable "name" {
  description = "Your name tag, for example sara"
  type        = string
}
```

**`terraform.tfvars`**: `name = "<yourname>"`

**`main.tf`**:

```hcl
# The whole stack: a network and a web tier, built from two modules.

module "network" {
  source = "./modules/network"

  name     = var.name
  vpc_cidr = "10.0.0.0/16"
}

module "web" {
  source = "./modules/web"

  name       = var.name
  vpc_id     = module.network.vpc_id
  subnets    = module.network.public_subnets
  page_title = "Shop App, built from modules"
}
```

**`outputs.tf`**:

```hcl
output "vpc_id" {
  value = module.network.vpc_id
}

output "urls" {
  value = module.web.urls
}
```

Read `main.tf` again. The whole stack is about 15 lines. The details live in the modules.

## Step 5: Init and plan

```bash
terraform init
terraform fmt -recursive
terraform validate
terraform plan
```

`init` now also says `Initializing modules...`. The plan ends with:

```text
Plan: 15 to add, 0 to change, 0 to destroy.
```

Look at the addresses:

```text
  # module.network.aws_subnet.this["public-a"] will be created
  # module.web.aws_instance.this["public-b"] will be created
```

**Question 69:** what is the difference between the root module and a child module? How does a value get **into** the web module, and how does the VPC ID get **out of** the network module?

## Step 6: Apply and open both servers

Everyone, or only the driver (see the top of the lab):

```bash
terraform apply
```

At the end you see two URLs, one per public subnet. Wait 1 to 2 minutes, then:

```bash
terraform output urls
curl "$(terraform output -json urls | jq -r '.["public-a"]')"
curl "$(terraform output -json urls | jq -r '.["public-b"]')"
```

Each page says it is served from a different Availability Zone.

**Question 70:** the network module returns `public_subnets` as a **map** of names to IDs, not a plain list of IDs. Why does the web module need names it can know before apply? *Hint: think about `for_each` and what Terraform knows during `plan`.*

## Step 7: Use the module twice (plan only)

Add a second copy of the network to `main.tf`:

```hcl
module "network_test" {
  source = "./modules/network"

  name     = "${var.name}-test"
  vpc_cidr = "10.1.0.0/16"
}
```

```bash
terraform init
terraform plan
```

`Plan: 12 to add`: a whole second network, from four lines. Now try a bad value: change `10.1.0.0/16` to `10.1.0.0/24` and plan again. The module's validation stops you.

**Remove the `network_test` block** and plan once more: `No changes.`

**Question 71:** explain each part of the address `module.web.aws_instance.this["public-a"]`. What would you need to build a `dev` and a `prod` copy of this stack?

## Step 8: Destroy

```bash
terraform destroy
```

`Plan: 0 to add, 0 to change, 15 to destroy.` The servers go first, the VPC last. Then check, and each must print `[]`:

```bash
ME=<yourname>
aws ec2 describe-instances --filters "Name=tag:Name,Values=$ME-*" "Name=instance-state-name,Values=pending,running,stopping,stopped" --query 'Reservations[].Instances[].InstanceId'
aws ec2 describe-vpcs --filters "Name=tag:Name,Values=$ME-*" --query 'Vpcs[].VpcId'
```

## Common problems

| Message | What to do |
|---|---|
| `Module not installed` | You added or changed a module. Run `terraform init`. |
| `Unsupported argument "vpc_cidr"` | The argument isn't declared in the module's `variables.tf`, or the name has a typo. |
| `Unsupported attribute` on `module.network.public_subnets` | The output is missing from `modules/network/outputs.tf`. |
| `Invalid for_each argument ... cannot be determined until apply` | The module was given a list of IDs. Use the `public_subnets` map from Step 2. |
| `VpcLimitExceeded` | The account is full. Work in your breakout room: plan only, the driver applies. |
| `Invalid template interpolation value` | `web.sh.tftpl` is missing in `modules/web/`, or uses `${ID}` instead of `$ID`. |

## Done when

You built two servers from two modules (or watched your driver do it), saw the validation stop a bad value, destroyed everything, and can answer Questions 69 to 71.

## Submit in Google Classroom

Your answers to Questions 69 to 71, and the output of `terraform output urls`.

---

Previous: [Lab 26](lab-26-loops-and-expressions.md) · Next: [Lab 28](lab-28-terraform-in-a-pipeline.md) · [All labs](../README.md)
