# Homework 9: The Lab 21 network in Terraform

**After Session 9 · before Session 10 · about 3 hours · 100 points (+10 bonus)**

In Session 8 you built a network by clicking. In Homework 8 you built it with a script of AWS CLI commands. Now you build the same network a third time, with Terraform, and compare the three ways. You also read a plan like a reviewer, and answer four questions about infrastructure as code.

**Before you start:** sign in, choose **eu-central-1**, open CloudShell. If `terraform -version` does not work, repeat Step 1 of Lab 23. Every name starts with your name tag. **Destroy everything at the end:** the account can hold only a few VPCs at a time, and your classmates need the space.

## Part A: Labs 23 to 25 (15 points)

Labs 23, 24 and 25 are done, and Questions 57 to 65 are answered. Paste the output of the three check commands from Lab 25, Step 6. Each must print `[]`.

## Part B: The Lab 21 network as code (45 points)

Make a new folder `~/tf/vpc` with four files: `versions.tf`, `variables.tf`, `main.tf`, `outputs.tf`, plus `terraform.tfvars` with your name tag. Your code must build exactly the Lab 21 network:

| Resource | Name tag | Details |
|---|---|---|
| VPC | `<yourname>-vpc` | `10.0.0.0/16`, from a variable `vpc_cidr` |
| Subnet | `<yourname>-public-a` | `10.0.1.0/24`, `eu-central-1a`, public IP on launch |
| Subnet | `<yourname>-public-b` | `10.0.2.0/24`, `eu-central-1b`, public IP on launch |
| Subnet | `<yourname>-private-a` | `10.0.11.0/24`, `eu-central-1a` |
| Subnet | `<yourname>-private-b` | `10.0.12.0/24`, `eu-central-1b` |
| Internet gateway | `<yourname>-igw` | in your VPC |
| Route table | `<yourname>-public-rt` | route `0.0.0.0/0` to the internet gateway, both public subnets |
| Route table | `<yourname>-private-rt` | no extra route, both private subnets |

Outputs: `vpc_id`, `public_subnet_ids` (a list of two IDs) and `private_subnet_ids`.

*Hints:* the resource types are `aws_vpc`, `aws_subnet`, `aws_internet_gateway`, `aws_route_table` (with a `route { ... }` block inside) and `aws_route_table_association`. Use references like `aws_vpc.main.id` everywhere: no ID is ever typed by hand. A list output looks like `value = [aws_subnet.public_a.id, aws_subnet.public_b.id]`. Use `versions.tf` from Lab 24 as your start.

Then:

1. `terraform init`, `fmt`, `validate`, `plan`. The plan must end with `Plan: 12 to add, 0 to change, 0 to destroy.` If your number is different, find out why before you apply.
2. `terraform apply`. Open the **Resource map** of your VPC and take a screenshot.
3. Run `terraform plan` again. It must say `No changes.`
4. Add a tag `Project = "shop"` to the provider's `default_tags`. Plan and apply. Copy the plan's summary line.
5. Count the lines: `wc -l ~/vpc.sh ~/tf/vpc/*.tf` (or wherever your Homework 8 script is).
6. `terraform destroy`. Then check, and it must print `[]`:

```bash
ME=<yourname>
aws ec2 describe-vpcs --filters "Name=tag:Name,Values=$ME-*" --query 'Vpcs[].VpcId'
```

If `apply` fails with `VpcLimitExceeded`, the account is full: wait an hour and try again, and tell your instructor in Discord.

Submit your four `.tf` files, the screenshot, the outputs of steps 3, 4 and 5, and the output of step 6. In three or four sentences: which way (console, script, Terraform) would you choose to build this network again next month, and why?

## Part C: Read a plan like a reviewer (20 points)

A teammate opens a pull request. Nobody changed the server's code, yet the plan says this:

```text
  # aws_instance.web must be replaced
-/+ resource "aws_instance" "web" {
      ~ ami        = "ami-0aa1b2c3d4e5f6a7b" -> "ami-0ff9e8d7c6b5a4f3e" # forces replacement
      ~ id         = "i-0123456789abcdef0" -> (known after apply)
      ~ public_ip  = "3.120.45.67" -> (known after apply)
        tags       = {
            "Name" = "sara-tf-web"
        }
        # (21 unchanged attributes hidden)
    }

  # aws_s3_bucket.logs will be destroyed
  # (because aws_s3_bucket.logs is not in configuration)
  - resource "aws_s3_bucket" "logs" {
      - bucket = "sara-logs-2026" -> null
        # (9 unchanged attributes hidden)
    }

  # aws_s3_bucket.reports will be created
  + resource "aws_s3_bucket" "reports" {
      + bucket = "sara-reports-2026"
      + id     = (known after apply)
      + arn    = (known after apply)
    }

  # aws_security_group.web will be updated in-place
  ~ resource "aws_security_group" "web" {
      ~ tags = {
          + "Environment" = "prod"
            "Name"        = "sara-tf-web-sg"
        }
        # (8 unchanged attributes hidden)
    }

Plan: 2 to add, 1 to change, 2 to destroy.
```

1. For each of the four resources, say in one sentence what will happen.
2. Only one bucket is created and one destroyed. Why does the summary say **2** to add and **2** to destroy?
3. Nobody changed the server's code, but its `ami` changed. Look at `data "aws_ami"` in your Lab 24 code: how can this happen? Is it good or bad, and how could you stop it from surprising you?
4. Which change will the shop's customers notice, and how? Name one way to make it safer.
5. The `logs` bucket will be destroyed because it is no longer in the code. What should the reviewer ask before approving? What happens if the bucket still holds files?

## Part D: Four questions about infrastructure as code (20 points)

Answer each in 4 to 6 sentences, in your own words.

1. **Imperative or declarative?** Your `vpc.sh` and your `main.tf` build the same network. What happens with each one if you run it twice? What happens with each if a teammate deletes one subnet by hand, and you run it again?
2. **Terraform or OpenTofu?** Where did OpenTofu come from, and what is the difference in license? Can the same `.tf` code run on both? Give one reason a company might choose each.
3. **Terraform, CloudFormation or Ansible?** Give one situation where each is the best choice.
4. **The state file.** A teammate wants to commit `terraform.tfstate` to GitHub "so everyone has it". Reply to them: two risks, and what teams do instead.

## Bonus: the same code with OpenTofu (+10 points)

Install OpenTofu next to Terraform:

```bash
V=$(curl -s https://api.github.com/repos/opentofu/opentofu/releases/latest | jq -r .tag_name | tr -d v)
curl -sSfLo /tmp/tofu.zip "https://github.com/opentofu/opentofu/releases/download/v${V}/tofu_${V}_linux_amd64.zip"
unzip -o -q /tmp/tofu.zip tofu -d ~/bin && rm /tmp/tofu.zip
tofu version
```

Copy your Part B folder **without** its state, and run it with `tofu`:

```bash
mkdir -p ~/tf/vpc-tofu
cp ~/tf/vpc/*.tf ~/tf/vpc/terraform.tfvars ~/tf/vpc-tofu/
cd ~/tf/vpc-tofu
tofu init && tofu plan
```

Then `tofu apply`, check the Resource map, and `tofu destroy`. Submit the output of `tofu version`, the plan summary line, and one difference you noticed. *Never run `terraform` and `tofu` at the same time on the same network.*

## Submit in Google Classroom

- the output from Part A
- the files and outputs from Part B, and your three or four sentences
- your answers to Parts C and D
- (bonus) the OpenTofu outputs

---

Previous: [Lab 25](lab-25-change-drift-and-destroy.md) · Next session: [Lab 26](lab-26-loops-and-expressions.md) · [All labs](../README.md)
