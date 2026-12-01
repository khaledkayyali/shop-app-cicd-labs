# Lab 26: Loops and expressions

**Session 10 · 35 minutes · CloudShell**

**Goal:** write the Lab 21 network again, but with one `aws_subnet` block for all four subnets. Read the plan addresses `for_each` gives you, see why `count` is risky for lists that change, and try `for` expressions in `terraform console`.

**Words you will need:** `for_each` · `each.key` · `each.value` · `count` · `count.index` · map · object · `for` expression · conditional `? :` · `cidrsubnet()`

Region **eu-central-1**. Your name tag is written `<yourname>`.

**Nothing is created in AWS.** The network is plan only, and the `count` experiment uses a resource that lives only in the state. It costs nothing and needs no VPC space. Lab 27 builds a network for real.

## Step 1: Four files

Start a new folder. If CloudShell restarted, run `terraform -version` first: if it is missing, repeat Step 1 of Lab 23.

```bash
mkdir -p ~/tf/loops && cd ~/tf/loops
```

**`versions.tf`**: the same as Lab 24:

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
    }
  }
}
```

**`variables.tf`**: the four subnets are now **data**, one entry each:

```hcl
variable "name" {
  description = "Your name tag, for example sara"
  type        = string
}

variable "vpc_cidr" {
  description = "The address range of the whole VPC"
  type        = string
  default     = "10.0.0.0/16"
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

**`main.tf`**: one block per *kind* of thing, not per thing:

```hcl
resource "aws_vpc" "main" {
  cidr_block = var.vpc_cidr

  tags = {
    Name = "${var.name}-vpc"
  }
}

# One block, one subnet per entry in var.subnets
resource "aws_subnet" "this" {
  for_each = var.subnets

  vpc_id                  = aws_vpc.main.id
  cidr_block              = cidrsubnet(var.vpc_cidr, 8, each.value.number)
  availability_zone       = each.value.az
  map_public_ip_on_launch = each.value.public

  tags = {
    Name = "${var.name}-${each.key}"
    Tier = each.value.public ? "public" : "private"
  }
}

resource "aws_internet_gateway" "main" {
  vpc_id = aws_vpc.main.id

  tags = {
    Name = "${var.name}-igw"
  }
}

resource "aws_route_table" "public" {
  vpc_id = aws_vpc.main.id

  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.main.id
  }

  tags = {
    Name = "${var.name}-public-rt"
  }
}

resource "aws_route_table" "private" {
  vpc_id = aws_vpc.main.id

  tags = {
    Name = "${var.name}-private-rt"
  }
}

# Each subnet joins the public or the private route table
resource "aws_route_table_association" "this" {
  for_each = aws_subnet.this

  subnet_id      = each.value.id
  route_table_id = var.subnets[each.key].public ? aws_route_table.public.id : aws_route_table.private.id
}
```

**`outputs.tf`**: three `for` expressions:

```hcl
output "vpc_id" {
  value = aws_vpc.main.id
}

# A map: subnet name => subnet ID
output "subnet_ids" {
  value = { for name, subnet in aws_subnet.this : name => subnet.id }
}

# A list: only the public subnets' IDs
output "public_subnet_ids" {
  value = [for name, subnet in aws_subnet.this : subnet.id if var.subnets[name].public]
}

# A map: subnet name => its address range
output "cidrs" {
  value = { for name, subnet in aws_subnet.this : name => subnet.cidr_block }
}
```

And `terraform.tfvars` with `name = "<yourname>"`.

## Step 2: Plan and read the addresses

```bash
terraform init
terraform fmt
terraform plan
```

The summary is the same as Homework 9: `Plan: 12 to add, 0 to change, 0 to destroy.` But look at the addresses:

```text
  # aws_subnet.this["private-a"] will be created
  # aws_subnet.this["public-a"] will be created
  # aws_route_table_association.this["public-a"] will be created
```

Count the lines: `wc -l *.tf`. Compare with your Homework 9 files.

**Question 66:** what address does Terraform give the `public-a` subnet? Where does the text inside `[" "]` come from? Which `cidr_block` will `private-b` get, and which function calculated it?

## Step 3: Try expressions in the console

```bash
terraform console
```

Type each line and press Enter:

```text
var.subnets["public-b"].az
cidrsubnet(var.vpc_cidr, 8, 11)
[for name, s in var.subnets : name if s.public]
{ for name, s in var.subnets : name => s.az }
length(var.subnets)
var.subnets["private-a"].public ? "goes to the IGW" : "stays inside"
exit
```

**Question 67:** which of the lines above gave a **list** `[ ]`, and which gave a **map** `{ }`? When would you want each in an output?

## Step 4: `count` and the problem with lists

This step uses `terraform_data`, a resource built into Terraform itself. It creates nothing in AWS, so you can apply it freely and watch what Terraform would do to real servers.

```bash
mkdir -p ~/tf/count-demo && cd ~/tf/count-demo
nano main.tf
```

```hcl
variable "zones" {
  type    = list(string)
  default = ["1a", "1b", "1c"]
}

# Numbered: [0], [1], [2]
resource "terraform_data" "by_count" {
  count            = length(var.zones)
  triggers_replace = var.zones[count.index]
}

# Named: ["1a"], ["1b"], ["1c"]
resource "terraform_data" "by_name" {
  for_each         = toset(var.zones)
  triggers_replace = each.value
}
```

```bash
terraform init
terraform apply
```

Type `yes`. Six "resources" exist now, only in the state. Now remove the first zone: change the default to `["1b", "1c"]` and plan:

```bash
terraform plan
```

Read it carefully:

- `by_count[0]` and `by_count[1]` **must be replaced**: item 0 is now "1b", item 1 is now "1c". Everything shifted one place. `by_count[2]` is destroyed.
- `by_name["1a"]` is destroyed. The other two are not touched.

With real subnets, `count` would have replaced two healthy subnets and every server in them. Clean up and go back:

```bash
terraform destroy
cd ~/tf/loops
```

## Step 5: Add a subnet with one line

Add a fifth entry to the `default` map in `variables.tf`:

```hcl
    public-c  = { number = 3, az = "eu-central-1c", public = true }
```

```bash
terraform fmt
terraform plan
```

The summary grows by exactly two: the subnet and its association.

**Question 68:** in Step 4, how many items did `count` replace when one zone was removed, and how many did `for_each` touch? In Step 5, how many resources did the fifth subnet add? Which one, `count` or `for_each`, would you use for subnets, and why?

Remove the `public-c` line again. **Do not apply.**

## Common problems

| Message | What to do |
|---|---|
| `Invalid for_each argument` | `for_each` needs a map or a set of strings. A plain list must be wrapped: `toset(var.zones)`. |
| `each.value.number` is not found | A typo in `variables.tf`: every entry needs `number`, `az` and `public`. |
| `The given key does not identify an element` | The name inside `var.subnets[...]` doesn't match a key. Check spelling. |
| `Required plugins are not installed` | CloudShell restarted. Run `terraform init`. |

## Done when

Your plan says `12 to add`, you tried every line in the console, you saw `count` replace items that did not change, and you can answer Questions 66 to 68. Nothing was created in AWS.

## Submit in Google Classroom

Your answers to Questions 66 to 68, and the output of `wc -l *.tf`.

---

Previous: [Homework 9](homework-09.md) · Next: [Lab 27](lab-27-your-first-module.md) · [All labs](../README.md)
