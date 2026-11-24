# Lab 25: Change, drift and destroy

**Session 9 · 35 minutes · CloudShell and the EC2 console**

**Goal:** change the Lab 24 server in three ways and read what each plan says: a small change, a change that replaces the server, and a change someone made by hand in the console. Then protect your code with a validation rule, and destroy everything.

**Words you will need:** update in-place · replace · `forces replacement` · drift · validation · state

Continue in the same folder as Lab 24:

```bash
cd ~/tf/web
terraform plan
```

The plan must say `No changes.` If it says `Required plugins are not installed`, run `terraform init` first.

## Step 1: A small change (update in-place)

In `versions.tf`, add one more default tag under `ManagedBy`:

```hcl
      Environment = "lab"
```

Run `terraform fmt` to line it up, then plan:

```bash
terraform fmt
terraform plan
```

Both resources show `~` and `update in-place`. Only `tags_all` changes.

```text
Plan: 0 to add, 2 to change, 0 to destroy.
```

Apply it. Your page stays at the same address, without a break.

## Step 2: A change that replaces the server

Change the page title. Add a second line to `terraform.tfvars`:

```hcl
page_title = "Shop App, version 2"
```

```bash
terraform plan
```

Look for `-/+` and `must be replaced`, and find the line marked `# forces replacement`. Look at the output `url` too: it will change.

```text
Plan: 1 to add, 0 to change, 1 to destroy.
```

Apply it, wait 1 to 2 minutes, then:

```bash
curl "$(terraform output -raw url)"
```

**Question 63:** which change in this lab was *update in-place* and which was *replace*? Why does a new page title replace the whole server? What does a replacement mean for the shop's customers?

## Step 3: Stop mistakes before they reach AWS

Somebody tries a bigger server:

```bash
terraform plan -var 'instance_type=t3.large'
```

The plan happily shows a change. Nothing stopped it. Now add a **validation** rule. In `variables.tf`, change the `instance_type` variable to:

```hcl
variable "instance_type" {
  description = "The server size"
  type        = string
  default     = "t3.micro"

  validation {
    condition     = contains(["t3.micro", "t2.micro"], var.instance_type)
    error_message = "The course account allows only t3.micro or t2.micro."
  }
}
```

Try again:

```bash
terraform plan -var 'instance_type=t3.large'
```

Now Terraform stops with your own error message, before it talks to AWS. Do not apply anything in this step.

## Step 4: Drift: a change made by hand

A colleague "just quickly" opens a port in the console:

1. **EC2**, **Security Groups**, select `<yourname>-tf-web-sg`.
2. **Inbound rules**, **Edit inbound rules**, **Add rule**: Custom TCP, port `8080`, source **Anywhere-IPv4**. **Save rules**.

Back in CloudShell:

```bash
terraform plan
```

Terraform compares three things: your code, its state, and what really exists in AWS. It found the new rule and wants to remove it. This difference between code and reality is called **drift**.

Apply it, then refresh the security group in the console: the 8080 rule is gone.

**Question 64:** what did the plan show after the console change? Why is it dangerous to change a resource by hand when Terraform manages it? What should the colleague have done instead?

## Step 5: Look inside the state

```bash
head -12 terraform.tfstate
grep '"public_ip"' terraform.tfstate
grep '"arn"' terraform.tfstate
```

The state is plain text. It holds IDs, ARNs, IP addresses and the settings of every resource. In a real project it also holds secrets: create an RDS database with Terraform, and its password is written into the state in plain text.

Create the file that keeps Terraform's private files out of Git:

```bash
cat > .gitignore <<'EOF'
.terraform/
*.tfstate
*.tfstate.*
crash.log
EOF
cat .gitignore
```

**Question 65:** name two reasons why `terraform.tfstate` must never be pushed to GitHub. If five people work on the same infrastructure, where should the state live instead? *Session 11 answers this in full.*

## Step 6: Destroy

```bash
terraform destroy
```

Read the plan: `Plan: 0 to add, 0 to change, 2 to destroy.` Type `yes`. Which goes first this time, the server or the security group? It is the reverse of the order in Lab 24.

Check in CloudShell. Every command must print `[]`:

```bash
ME=omar-awaisha   # your name tag
aws ec2 describe-instances --filters "Name=tag:Name,Values=$ME-*" "Name=instance-state-name,Values=pending,running,stopping,stopped" --query 'Reservations[].Instances[].InstanceId'
aws ec2 describe-security-groups --filters "Name=group-name,Values=$ME-tf-*" --query 'SecurityGroups[].GroupId'
aws s3api list-buckets --query "Buckets[?starts_with(Name, '$ME-')].Name"
```

Run `terraform plan` one last time. It shows `Plan: 2 to add`: your code still describes the server, and Terraform would build it again from zero in a minute. That is the point of infrastructure as code.

## Common problems

| Message | What to do |
|---|---|
| Step 1 shows `must be replaced` | You changed `page_title` too early. Undo it, plan again. |
| Step 2 shows no change | You edited `variables.tf` instead of `terraform.tfvars`, or forgot to save. |
| `Error: Invalid value for variable` in a normal plan | Your validation is wrong, or `instance_type` in a file is not `t3.micro`. |
| Step 4 shows no drift | You edited a different security group. Check the name. |
| `DependencyViolation` on destroy | Something else uses the security group, for example a server you made by hand. Terminate it, then run `destroy` again. |

## Done when

You saw `~`, `-/+` and `-` in your plans, Terraform removed the hand-made rule, all three checks print `[]`, and you can answer Questions 63 to 65.

## Submit in Google Classroom

Your answers to Questions 63 to 65, and the output of the three checks.

---

Previous: [Lab 24](lab-24-a-web-server-as-code.md) · Next: [Homework 9](homework-09.md) · [All labs](../README.md)
