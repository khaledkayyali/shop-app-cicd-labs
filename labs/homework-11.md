# Homework 11: Release your module, plan the team, look ahead

**After Session 11 · before Session 12 · about 3 hours · 100 points (+10 bonus)**

You finish infrastructure as code the way teams use it: a module with versions that other projects pin, state in S3, and a written way of working for five people. Then you look ahead: what shop-app looks like as a modern, layered application, and how it would move to containers.

**Before you start:** you need your state bucket from Lab 29 (`echo $TF_STATE_BUCKET`) and a GitHub account. **At the end, destroy everything, including the state bucket** (last step).

## Part A: Labs 29 to 31 (15 points)

Labs 29, 30 and 31 are done, Questions 75 to 83 are answered, and the three checks from Lab 31 show nothing except your state bucket.

## Part B: A module with versions (40 points)

### 1. Publish version 1.0.0

1. On GitHub, create a **new public repository** called `terraform-aws-network`. A public repository lets Terraform download it without a password. It holds only code, never secrets or state.
2. Add the three files of your network module from Lab 27 (`main.tf`, `variables.tf`, `outputs.tf`) at the **top level** of the repository, and a `README.md` (your Homework 10 one is perfect).
3. **Releases**, **Create a new release**, tag `v1.0.0`, title `v1.0.0`, **Publish release**.

### 2. Use it from a project with remote state

```bash
mkdir -p ~/tf/use-module && cd ~/tf/use-module
```

Write `main.tf` with:

- the usual `terraform` block, with an S3 `backend` in your state bucket and `key = "network/terraform.tfstate"`
- the `provider "aws"` block for `eu-central-1`
- this module call, with **your** GitHub user name:

```hcl
module "network" {
  source = "github.com/<your-github-user>/terraform-aws-network?ref=v1.0.0"

  name     = "<yourname>-mod"
  vpc_cidr = "10.30.0.0/16"
}

output "vpc_id" {
  value = module.network.vpc_id
}
```

```bash
terraform init
terraform plan
```

`init` prints `Downloading git::https://github.com/...?ref=v1.0.0`. The plan must say `Plan: 12 to add`. Copy both lines. **Applying is optional**: only apply if the account has room for a VPC, and destroy it right after.

### 3. Release version 1.1.0 and upgrade

1. In the repository, add an output to `outputs.tf`:

```hcl
output "vpc_cidr" {
  description = "The VPC's address range"
  value       = aws_vpc.main.cidr_block
}
```

2. Commit, and publish a new release `v1.1.0`.
3. In `~/tf/use-module`, change `?ref=v1.0.0` to `?ref=v1.1.0`, and add an output that uses it:

```hcl
output "vpc_cidr" {
  value = module.network.vpc_cidr
}
```

```bash
terraform init -upgrade
terraform plan
```

If you applied in step 2, the plan shows **no resource changes**, only `Changes to Outputs: + vpc_cidr = "10.30.0.0/16"`. If you did not apply, it still says `Plan: 12 to add`, and `vpc_cidr` now appears in the outputs. Either way, the new version added an output and changed no resource.

4. Show that the state is in S3: `aws s3 ls "s3://$TF_STATE_BUCKET/network/"`.

Submit: the link to your repository's releases page, your `main.tf`, the `init` download line, both plan summaries, and the `aws s3 ls` output. In two or three sentences: why does a project pin `?ref=v1.1.0` instead of always using the newest code on `main`?

## Part C: A way of working for a team (20 points)

Five people will manage shop-app's infrastructure with Terraform: network, database and app, in `dev` and `prod`. Write a one-page **team runbook** (a Google Doc or a Markdown file) that answers:

1. **Layout:** which folders or repositories, which stacks, which modules, and where each stack's state lives (bucket, key).
2. **Changing something:** the steps from "I need a new security group rule" to "it is in production". Who opens what, what the pipeline runs, who reviews the plan, who applies, and when.
3. **Protecting state:** versioning, encryption, locking, who may read the state bucket, and what to do when a lock is stuck.
4. **Emergencies:** production is down at 2 a.m. and someone fixes it in the console. What must happen the next morning so Terraform and reality agree again?
5. **Rules:** five short rules every team member follows. You may use the habits from Sessions 9 to 11.

## Part D: Modern app architecture (25 points)

Answer each in 4 to 6 sentences.

1. **Layers.** Draw or describe shop-app as three layers (presentation, application, data). For each layer, name the AWS services we used in Sessions 6 to 8 and where they sat in the network (public or private subnet).
2. **Monolith or microservices?** shop-app today is one application. Give two advantages of keeping it a well-organised monolith and two reasons a company would split it into services. What would you do for a team of five?
3. **Migration.** For each situation, choose a strategy (*rehost*, *replatform*, *refactor*, *repurchase*, *retire* or *retain*) and say why in one or two sentences:
    - a) An old PHP shop on one office server must move to AWS within two weeks.
    - b) The same shop, a year later: the team wants automatic scaling and fewer servers to patch.
    - c) An internal tool nobody has opened in a year.
4. **Containers.** In Sessions 6 to 9, every server installed nginx with user data when it started. What problems does that cause (think: time, versions, "it works on my server")? How would a container image change that? *Session 12 starts here.*

## Bonus: draw the target (+10 points)

Draw shop-app's target architecture on AWS with containers: users, a load balancer in public subnets, the app running as containers in private subnets, the database in private subnets, and the state bucket and pipeline beside it. Any tool is fine (draw.io, Excalidraw, paper and a photo). Label the three layers.

## Last step: destroy

After you have copied everything you need:

```bash
cd ~/tf/use-module && terraform destroy   # only if you applied
cd ~/tf/state-bucket && terraform destroy
aws s3api list-buckets --query "Buckets[?starts_with(Name, '<yourname>-')].Name"
```

The last command must print `[]`. Your GitHub repository stays: it holds no secrets, and you can reuse the module later.

## Submit in Google Classroom

- Part A: the Lab 31 checks
- Part B: the links, files, outputs and your sentences
- Part C: your runbook
- Part D: your four answers
- (bonus) your diagram
- the final `[]`

---

Previous: [Lab 31](lab-31-import-what-was-clicked.md) · Next session: [Lab 32](lab-32-your-first-containers.md) · [All labs](../README.md)
