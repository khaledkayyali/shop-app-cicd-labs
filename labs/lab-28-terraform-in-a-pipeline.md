# Lab 28: Terraform in a pipeline

**Session 10 · 35 minutes · GitHub in the browser (no AWS)**

**Goal:** put the network module in your shop-app repository and add a GitHub Actions workflow that checks every pull request: formatting, init and validate. Break it on purpose twice, read the red X, then fix it and merge.

**Words you will need:** workflow · job · step · `terraform fmt -check` · `terraform init -backend=false` · `terraform validate` · pull request check

You work in **your own shop-app repository** from Sessions 4 and 5. Nothing in this lab touches AWS and nothing costs money.

## Step 1: Open the editor in the browser

1. Open your shop-app repository on GitHub.
2. Press the **`.`** (full stop) key. GitHub opens **github.dev**, a VS Code editor in the browser.
3. If the `.` key does nothing, use **Add file**, **Create new file** on the repository page instead, and type the full path, folders included, in the name box.

## Step 2: Add the infrastructure code

Create these four files. In github.dev, right-click in the file list, **New File**, and type the full path, for example `infra/modules/network/main.tf`: the folders are created for you.

**`infra/modules/network/main.tf`**, **`variables.tf`**, **`outputs.tf`**: the same three files as your network module in Lab 27, Step 2 (`main.tf` is the Lab 26 code). Copy them from the lab, or from CloudShell with `cat ~/tf/stack/modules/network/main.tf`.

**`infra/main.tf`**: one root module, everything in one file to keep it short:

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
}

variable "name" {
  description = "Name tag prefix, for example sara"
  type        = string
  default     = "shop"
}

module "network" {
  source = "./modules/network"

  name     = var.name
  vpc_cidr = "10.0.0.0/16"
}

output "public_subnets" {
  value = module.network.public_subnets
}
```

## Step 3: Add the workflow

Create **`.github/workflows/terraform.yml`**:

```yaml
name: terraform

on:
  pull_request:
    paths: ["infra/**", ".github/workflows/terraform.yml"]
  push:
    branches: [main]
    paths: ["infra/**", ".github/workflows/terraform.yml"]

permissions:
  contents: read

jobs:
  check:
    runs-on: ubuntu-latest
    defaults:
      run:
        working-directory: infra
    steps:
      - uses: actions/checkout@v4

      - uses: hashicorp/setup-terraform@v3

      - name: Format
        run: terraform fmt -check -recursive

      - name: Init (no backend, no AWS)
        run: terraform init -backend=false -input=false

      - name: Validate
        run: terraform validate
```

Read it from the top. It runs on pull requests that touch `infra/`, and on pushes to `main`. It installs Terraform, then runs three checks. Nowhere does it hold an AWS key.

## Step 4: Commit on a branch and open a pull request

In github.dev: the **Source Control** icon on the left, type a message such as `Add infra and terraform checks`, then use the branch button to **Create a new branch** called `infra-checks`, and **Commit & Push**.

On the repository page: **Compare & pull request**, **Create pull request**. Open the **Checks** tab and watch the `terraform / check` job. After about a minute it should be green.

## Step 5: Break the formatting

On the same branch, edit `infra/main.tf`. Remove the spaces that line up the `=` signs:

```hcl
module "network" {
  source = "./modules/network"

  name = var.name
  vpc_cidr = "10.0.0.0/16"
}
```

Commit and push. The check turns **red**. Open it: the **Format** step failed and printed the file name. The later steps did not run.

Fix it: put the spaces back so the `=` line up again, as in Step 2. Commit and push. Green.

*At work you never fix this by hand: you run `terraform fmt -recursive` before committing, in CloudShell or on your computer.*

## Step 6: Break a reference

Edit `infra/main.tf` again. Change the output to a name that doesn't exist:

```hcl
output "public_subnets" {
  value = module.network.public_subnet_list
}
```

Commit and push. Red again, but this time **Format** passes and **Validate** fails:

```text
Error: Unsupported attribute
  on main.tf ...
This object does not have an attribute named "public_subnet_list".
```

**Question 72:** which step failed in Step 5, and which in Step 6? What does each one check? Why can `terraform validate` run without any AWS credentials?

Fix it back to `module.network.public_subnets`. Commit, push, green.

## Step 7: Merge

Merge the pull request. On the **Actions** tab, the workflow runs once more, on `main`.

**Question 73:** why does the workflow run `terraform init -backend=false`? What would happen if it tried to use a real backend or a real AWS provider login?

**Question 74:** this pipeline never runs `plan` or `apply`. In a company, what would it need to do that safely without storing an AWS access key in GitHub? Name the pieces and the order of the steps from pull request to apply.

## Bonus: make the check required

**Settings**, **Rules** (or **Branches**), add a rule for `main` that requires the `check` status to pass before merging. Now a red Terraform check blocks the merge button, like your tests in Session 5.

## Common problems

| Problem | What to do |
|---|---|
| The workflow doesn't start | The file must be exactly `.github/workflows/terraform.yml`, and the pull request must change something under `infra/`. |
| `Format` fails on a file you didn't touch | One of the copied module files isn't formatted. The log shows which: line up its `=` signs. |
| `Module not installed` | The `source` path is wrong. It must be `./modules/network`, relative to `infra/`. |
| `Invalid workflow file` | YAML indentation: use spaces, never tabs. Copy the file again. |
| github.dev asks to sign in | Use **Add file**, **Create new file** on the repository page instead. |

## Done when

Your pull request showed a red Format, a red Validate and a green run, it is merged, and you can answer Questions 72 to 74.

## Submit in Google Classroom

The link to your merged pull request (its Checks tab shows the history), and your answers to Questions 72 to 74.

---

Previous: [Lab 27](lab-27-your-first-module.md) · Next: [Homework 10](homework-10.md) · [All labs](../README.md)
